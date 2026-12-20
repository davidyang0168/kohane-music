import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/play_mode.dart';
import '../providers/player_provider.dart';
import '../../../../core/widgets/kohane_cover_flight.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../favorites/data/repositories/favorite_repository.dart';
import '../../../favorites/presentation/providers/favorite_provider.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/models/song_source.dart';
import '../../../songs/data/services/audio_metadata_reader.dart';
import '../../../songs/data/services/sidecar_media_resolver.dart';

/// 音乐播放器页面。
///
/// 当前歌曲信息直接从 currentSongProvider 获取。
///
/// 播放状态从 playerControllerProvider 获取。
///
/// 播放控制通过外部回调完成。
class MusicPlayerPage extends ConsumerStatefulWidget {
  /// 当前播放模式。
  final PlayMode playMode;

  // ===============================================================
  // 保留原来的控制回调。
  // ===============================================================

  final VoidCallback? onBackPressed;
  final VoidCallback? onPlayPausePressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback? onNextPressed;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<PlayMode>? onPlayModeChanged;

  /// 点击封面区域：切换到歌词页（与左右划屏同一套 PageView 动画）。
  final VoidCallback? onCoverTap;

  /// 本实例在无限循环 PageView 中的物理页索引。
  ///
  /// 与 [activePlayerPhysicalIndex] 比较：仅相等时挂载静态
  /// [KohaneDiscCoverSlot.playerCoverKey]，避免 KeepAlive 残留实例与
  /// 新实例同时持有同一 GlobalKey 触发 `_elements.contains(element)`。
  final int? physicalPageIndex;

  /// 当前应持有 playerCoverKey 的物理页索引（由 PlayerMainPage 更新）。
  ///
  /// 各 MusicPlayerPage 内部 listen，KeepAlive 离屏实例也能在索引变化时
  /// 自行摘掉 GlobalKey，无需依赖父级对远页的 rebuild。
  static final ValueNotifier<int?> activePlayerPhysicalIndex =
      ValueNotifier<int?>(null);

  const MusicPlayerPage({
    super.key,
    this.playMode = PlayMode.sequence,
    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
    this.onCoverTap,
    this.physicalPageIndex,
  });

  @override
  ConsumerState<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends ConsumerState<MusicPlayerPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  /// 当前封面加载 Future（按歌曲 id 缓存，避免 rebuild 重复读盘闪白）。
  Future<_CoverBytes>? _coverFuture;

  /// 与 [_coverFuture] 对应的歌曲 id（正在加载 / 已请求的目标曲）。
  String? _coverSongId;

  /// 💡 最近一次成功解码的封面（切歌时先保留旧图，新图就绪再替换，避免上下区域闪黑）。
  _CoverBytes? _displayedCover;

  /// 正在执行「飞回圆盘」关闭，防止重复触发。
  bool _isClosingWithFlight = false;

  @override
  void initState() {
    super.initState();
    KohaneDiscCoverSlot.onPlayerCloseRequested = _handleBackPressed;
  }

  @override
  void dispose() {
    if (KohaneDiscCoverSlot.onPlayerCloseRequested == _handleBackPressed) {
      KohaneDiscCoverSlot.onPlayerCloseRequested = null;
    }
    // 页面销毁时确保可见状态复位，避免残留隐藏。
    KohaneDiscCoverSlot.playerCoverVisible.value = true;
    KohaneDiscCoverSlot.discCoverVisible.value = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final playbackState = ref.watch(playerControllerProvider);

    final songAsync = ref.watch(currentSongProvider);

    final isPlaying = playbackState?.isPlaying ?? false;

    final position = Duration(milliseconds: playbackState?.positionMs ?? 0);

    final song = songAsync.hasValue ? songAsync.value : null;

    final title = song?.title?.trim().isNotEmpty == true
        ? song!.title!
        : song?.fileName ?? '暂无正在播放的歌曲';

    final artist = song?.artist?.trim().isNotEmpty == true
        ? song!.artist!
        : '未知歌手';

    final SongSource? source = playbackState?.source;

    final String? songId = song?.id;

    final String? extension = song?.extension;

    final fallbackCoverPath =
        song?.coverThumbnailPath;

    return songAsync.when(
      loading: () {
        return _buildPage(
          title: title,
          artist: artist,
          highResCover: null,
          blurCover: null,
          fallbackCoverPath: fallbackCoverPath,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
          source: source,
          songId: songId,
          extension: extension,
        );
      },
      error: (error, stack) {
        return _buildPage(
          title: '加载歌曲失败',
          artist: '未知歌手',
          highResCover: null,
          blurCover: null,
          fallbackCoverPath: null,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
          source: source,
          songId: songId,
          extension: extension,
        );
      },
      data: (song) {
        if (song == null) {
          return _buildPage(
            title: '暂无正在播放的歌曲',
            artist: '未知歌手',
            highResCover: null,
            blurCover: null,
            fallbackCoverPath: null,
            isPlaying: isPlaying,
            position: position,
            duration: Duration.zero,
            source: source,
            songId: null,
            extension: extension,
          );
        }

        // 仅在歌曲切换时重新加载封面。
        // 💡 不经 FutureBuilder：加载中保留上一帧封面，避免 snapshot.data 变 null
        // 导致模糊底/中间封面上下透明区闪黑（概率一次或两次）。
        if (_coverSongId != song.id) {
          final String loadingId = song.id;
          _coverSongId = loadingId;
          _coverFuture = _loadCover(song);
          _coverFuture!.then((cover) {
            if (!mounted || _coverSongId != loadingId) return;
            setState(() {
              _displayedCover = cover;
            });
          });
        }

        final cover = _displayedCover;

        return _buildPage(
          title: title,
          artist: artist,
          highResCover: cover?.highRes,
          blurCover: cover?.blur,
          fallbackCoverPath: song.coverThumbnailPath,
          isPlaying: isPlaying,
          position: position,
          duration: _parseDuration(song.duration),
          source: source,
          songId: song.id,
          extension: extension,
        );
      },
    );
  }

  // =================================================================
  // 页面
  // =================================================================

  Widget _buildPage({
    required String title,
    required String artist,
    required Uint8List? highResCover,
    required Uint8List? blurCover,
    required String? fallbackCoverPath,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
    required SongSource? source,
    required String? songId,
    required String? extension,
  }) {
    final screenSize = MediaQuery.of(context).size;
    // 返回/转场瞬间 MediaQuery 可能为 0 或 NaN，避免除零导致 Stack 高度 NaN。
    final screenHeight =
        (screenSize.height.isFinite && screenSize.height > 0)
            ? screenSize.height
            : 1.0;

    final statusBarHeight = MediaQuery.of(context).padding.top;

    final topBarHeight = statusBarHeight + 56.0;

    const bottomControlsHeight = 300.0;

    final double topStop = (topBarHeight + 20) / screenHeight;

    double bottomStop =
        (screenHeight - bottomControlsHeight - 40) / screenHeight;

    if (!topStop.isFinite || !bottomStop.isFinite) {
      bottomStop = 1.0;
    } else {
      bottomStop = bottomStop.clamp(topStop + 0.1, 1.0);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.maxHeight.isFinite ||
              constraints.maxHeight <= 0 ||
              !constraints.maxWidth.isFinite) {
            return const SizedBox.shrink();
          }
          return Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: _buildBlurBackground(blurCover, fallbackCoverPath),
            ),
          ),
          Positioned(
            top: topBarHeight,
            bottom: bottomControlsHeight,
            left: 0,
            right: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onCoverTap,
              // 仅「活跃物理页」实例挂载静态 GlobalKey；离屏 KeepAlive 实例
              // 通过 activePlayerPhysicalIndex 自行摘掉，避免双持有断言红屏。
              child: ValueListenableBuilder<int?>(
                valueListenable: MusicPlayerPage.activePlayerPhysicalIndex,
                builder: (context, activeIndex, child) {
                  final useKey = widget.physicalPageIndex != null &&
                      widget.physicalPageIndex == activeIndex;
                  return KeyedSubtree(
                    key: useKey
                        ? KohaneDiscCoverSlot.playerCoverKey
                        : null,
                    child: child ?? const SizedBox.shrink(),
                  );
                },
                child: ValueListenableBuilder<bool>(
                  valueListenable: KohaneDiscCoverSlot.playerCoverVisible,
                  builder: (context, visible, child) {
                    return Opacity(
                      opacity: visible ? 1 : 0,
                      child: child ?? const SizedBox.shrink(),
                    );
                  },
                  child: RepaintBoundary(
                    child: _buildCenterCover(
                      highResCover,
                      fallbackPath: fallbackCoverPath,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.black54,
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black87,
                    ],
                    stops: [0.0, topStop + 0.2, bottomStop - 0.2, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: TopOverlayLayer(
              title: title,
              artist: artist,
              isPlaying: isPlaying,
              position: position,
              duration: duration,
              playMode: widget.playMode,
              source: source,
              songId: songId,
              extension: extension,
              onBackPressed: _handleBackPressed,
              onPlayPausePressed: widget.onPlayPausePressed,
              onPreviousPressed: widget.onPreviousPressed,
              onNextPressed: widget.onNextPressed,
              onSeek: widget.onSeek,
              onPlayModeChanged: widget.onPlayModeChanged,
            ),
          ),
        ],
          );
        },
      ),
    );
  }

  /// 返回：封面飞回圆盘 + 详情淡出 + 四钮外扩；到位瞬间详情已透明并 pop。
  void _handleBackPressed() {
    if (_isClosingWithFlight ||
        KohaneCoverFlight.isBusy ||
        KohaneDiscCoverSlot.isClosingToDisc) {
      return;
    }

    final fromRect =
        KohaneDiscCoverSlot.playerCoverRect ??
        KohaneDiscCoverSlot.estimatePlayerCoverRect(context);

    final toRect =
        KohaneDiscCoverSlot.stableRect ?? KohaneDiscCoverSlot.globalRect;

    final songAsync = ref.read(currentSongProvider);
    final song = songAsync.hasValue ? songAsync.value : null;
    final coverPath =
        song?.coverThumbnailPath;

    if (toRect == null) {
      KohaneDiscCoverSlot.playerPageOpacity.value = 0;
      KohaneDiscCoverSlot.barCollapse.value = 0;
      KohaneDiscCoverSlot.playerCoverVisible.value = true;
      KohaneDiscCoverSlot.discCoverVisible.value = true;
      KohaneDiscCoverSlot.onPlayerCloseFlightCompleted?.call();
      return;
    }

    _isClosingWithFlight = true;

    final Widget flightChild;
    if (coverPath != null &&
        coverPath.isNotEmpty &&
        File(coverPath).existsSync()) {
      flightChild = Image.file(
        File(coverPath),
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else {
      flightChild = const ColoredBox(color: Colors.black);
    }

    KohaneCoverFlight.runPlayerToDisc(
      context: context,
      fromRect: fromRect,
      toRect: toRect,
      child: flightChild,
      onCompleted: () {
        _isClosingWithFlight = false;
        // 详情 opacity 已在动画中到 0；立刻真正 pop。
        KohaneDiscCoverSlot.onPlayerCloseFlightCompleted?.call();
      },
    );
  }

  // =================================================================
  // 封面
  // =================================================================

  Future<_CoverBytes> _loadCover(SongModel song) async {
    Uint8List? highRes;
    Uint8List? blur;

    final thumbnailPath = song.coverThumbnailPath;

    // 1) 音频内嵌现解压。
    try {
      highRes = await const AudioMetadataReader().readEmbeddedCover(
        path: song.path,
        extension: song.extension,
      );
    } catch (_) {
      highRes = null;
    }

    // 2) 内嵌没有：同目录 / 配置目录外部封面。
    if (highRes == null || highRes.isEmpty) {
      try {
        highRes = await SidecarMediaResolver.readCoverBytes(song.path);
      } catch (_) {
        highRes = null;
      }
    }

    // 模糊层 / 占位：缩略图。
    if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
      try {
        blur = await _readFile(thumbnailPath);
      } catch (_) {
        blur = null;
      }
    }

    // 高清失败时用缩略图兜底，避免空白。
    if ((highRes == null || highRes.isEmpty) && blur != null) {
      highRes = blur;
    }

    return _CoverBytes(highRes: highRes, blur: blur);
  }

  Future<Uint8List> _readFile(String path) async {
    final file = File(path);

    return file.readAsBytes();
  }

  // =================================================================
  // Duration
  // =================================================================

  Duration _parseDuration(String value) {
    final milliseconds = int.tryParse(value);

    if (milliseconds != null) {
      return Duration(milliseconds: milliseconds);
    }

    final parts = value.split(':');

    if (parts.length == 3) {
      final hours = int.tryParse(parts[0]) ?? 0;

      final minutes = int.tryParse(parts[1]) ?? 0;

      final seconds = double.tryParse(parts[2]) ?? 0;

      return Duration(
        hours: hours,
        minutes: minutes,
        milliseconds: (seconds * 1000).round(),
      );
    }

    if (parts.length == 2) {
      final minutes = int.tryParse(parts[0]) ?? 0;

      final seconds = double.tryParse(parts[2]) ?? 0;

      return Duration(minutes: minutes, milliseconds: (seconds * 1000).round());
    }

    return Duration.zero;
  }

  // =================================================================
  // 中间封面
  // =================================================================

  Widget _buildCenterCover(
    Uint8List? highResBytes, {
    String? fallbackPath,
  }) {
    // 高清字节未就绪时，先用本地文件路径占位，避免白屏/白图标闪烁。
    final Widget imageChild;
    if (highResBytes != null) {
      imageChild = Image.memory(
        highResBytes,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        cacheWidth: 800,
      );
    } else if (fallbackPath != null &&
        fallbackPath.isNotEmpty &&
        File(fallbackPath).existsSync()) {
      imageChild = Image.file(
        File(fallbackPath),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
      );
    } else {
      imageChild = const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Icon(Icons.music_note, size: 80, color: Colors.white24),
        ),
      );
    }

    return ShaderMask(
      shaderCallback: (Rect bounds) {
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black,
            Colors.black,
            Colors.transparent,
          ],
          stops: [0.0, 0.35, 0.55, 1.0],
        ).createShader(bounds);
      },
      blendMode: BlendMode.dstIn,
      child: imageChild,
    );
  }

  // =================================================================
  // 模糊背景
  // =================================================================
  // =================================================================
  // 模糊背景
  // =================================================================
  //
  // 关键：
  //
  // ImageFiltered + Gaussian Blur 会在图片边缘产生扩散区域。
  // 如果图片刚好铺满屏幕，模糊后边缘可能露出 Scaffold 背景。
  //
  // 解决方式：
  //
  // 1. ClipRect：限制最终绘制区域
  // 2. Transform.scale：先把图片放大
  // 3. ImageFiltered：再进行高斯模糊
  //
  // 这样模糊后的边缘永远不会露出黑边。
  // =================================================================

  Widget _buildBlurBackground(
    Uint8List? blurBytes, [
    String? fallbackPath,
  ]) {
    final Widget imageChild;
    if (blurBytes != null) {
      imageChild = Image.memory(
        blurBytes,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        cacheWidth: 300,
      );
    } else if (fallbackPath != null &&
        fallbackPath.isNotEmpty &&
        File(fallbackPath).existsSync()) {
      imageChild = Image.file(
        File(fallbackPath),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
      );
    } else {
      return const ColoredBox(color: Colors.black);
    }

    return ClipRect(
      child: Transform.scale(
        // -------------------------------------------------------------
        // 给高斯模糊预留边缘空间。
        //
        // 50 sigma 的模糊扩散范围比较大，
        // 1.15 可以避免左右边缘露底。
        // -------------------------------------------------------------
        scale: 2,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
          child: imageChild,
        ),
      ),
    );
  }
}

/// 当前歌曲封面数据。
class _CoverBytes {
  const _CoverBytes({this.highRes, this.blur});

  final Uint8List? highRes;
  final Uint8List? blur;
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');

  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');

  return '$minutes:$seconds';
}

/// 播放器顶部控制层。
class TopOverlayLayer extends ConsumerWidget {
  final String title;
  final String artist;

  final bool isPlaying;

  final Duration position;
  final Duration duration;

  final PlayMode playMode;

  /// 当前播放队列来源（展示用 name，不在 UI 里判断 SongSourceType）。
  final SongSource? source;

  /// 当前歌曲 ID，用于收藏状态。
  final String? songId;
  final String? extension;

  final VoidCallback? onBackPressed;
  final VoidCallback? onPlayPausePressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback? onNextPressed;

  final ValueChanged<Duration>? onSeek;

  final ValueChanged<PlayMode>? onPlayModeChanged;

  const TopOverlayLayer({
    super.key,
    required this.title,
    required this.artist,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.playMode,
    this.source,
    this.songId,
    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
    this.extension,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLeftActive =
        playMode == PlayMode.shuffle || playMode == PlayMode.sequence;
    final isRightActive =
        playMode == PlayMode.singleLoop || playMode == PlayMode.loop;

    final leftMode = isLeftActive ? playMode : PlayMode.sequence;
    final rightMode = isRightActive ? playMode : PlayMode.loop;

    final sourceTitle = source?.name?.trim().isNotEmpty == true
        ? source!.name!.trim()
        : '播放列表';

    final isFavorite = songId == null
        ? false
        : ref
              .watch(favoriteStatusProvider(songId!))
              .maybeWhen(data: (value) => value, orElse: () => false);

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                  onPressed:
                      onBackPressed ??
                      () {
                        Navigator.of(context).maybePop();
                      },
                ),
                Flexible(
                  child: Text(
                    sourceTitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        artist,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (songId != null) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          unawaited(
                            _toggleFavorite(
                              context: context,
                              ref: ref,
                              songId: songId!,
                              isFavorite: isFavorite,
                            ),
                          );
                        },
                        child: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 22,
                          color: isFavorite
                              ? const Color(0xFFE53935)
                              : Colors.white70,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _PlayLineAndTime(
            position: position,
            duration: duration,
            onSeek: onSeek,
            extension: extension,
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: Icon(
                    leftMode.icon,
                    color: isLeftActive ? Colors.white : Colors.white38,
                  ),
                  tooltip: isLeftActive ? leftMode.label : '随机 / 顺序播放',
                  onPressed: () {
                    if (onPlayModeChanged == null) {
                      return;
                    }

                    final PlayMode nextMode;

                    if (!isLeftActive) {
                      nextMode = leftMode;
                    } else {
                      nextMode = playMode == PlayMode.shuffle
                          ? PlayMode.sequence
                          : PlayMode.shuffle;
                    }

                    onPlayModeChanged!(nextMode);

                    KohaneToast.info(
                      context,
                      nextMode.label,
                      position: KohaneToastPosition.bottom,
                      bottomOffset: 100,
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(
                    Icons.skip_previous,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onPreviousPressed,
                ),
                IconButton(
                  iconSize: 56,
                  icon: Icon(
                    isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                    color: Colors.white,
                  ),
                  onPressed: onPlayPausePressed,
                ),
                IconButton(
                  icon: const Icon(
                    Icons.skip_next,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onNextPressed,
                ),
                IconButton(
                  icon: Icon(
                    rightMode.icon,
                    color: isRightActive ? Colors.white : Colors.white38,
                  ),
                  tooltip: isRightActive ? rightMode.label : '单曲 / 列表循环',
                  onPressed: () {
                    if (onPlayModeChanged == null) {
                      return;
                    }

                    final PlayMode nextMode;

                    if (!isRightActive) {
                      nextMode = rightMode;
                    } else {
                      nextMode = playMode == PlayMode.singleLoop
                          ? PlayMode.loop
                          : PlayMode.singleLoop;
                    }

                    onPlayModeChanged!(nextMode);

                    KohaneToast.info(
                      context,
                      nextMode.label,
                      position: KohaneToastPosition.bottom,
                      bottomOffset: 100,
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _toggleFavorite({
    required BuildContext context,
    required WidgetRef ref,
    required String songId,
    required bool isFavorite,
  }) async {
    final repository = FavoriteRepository();

    if (isFavorite) {
      await repository.removeFavorite(songId);
    } else {
      await repository.addFavorite(songId);
    }

    if (!context.mounted) {
      return;
    }

    ref.invalidate(favoriteSongsProvider);
    ref.invalidate(favoriteCountProvider);
    ref.invalidate(favoriteStatusProvider(songId));

    KohaneToast.favorite(
      context,
      isFavorite ? '已取消收藏' : '已添加到我的收藏',
      added: !isFavorite,
      position: KohaneToastPosition.bottom,
      bottomOffset: 100,
    );
  }
}

/// 支持响应手势与实时拖动的进度条组件。
class _PlayLineAndTime extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration>? onSeek;
  final String? extension;

  const _PlayLineAndTime({
    required this.position,
    required this.duration,
    this.onSeek,
    this.extension,
  });

  @override
  State<_PlayLineAndTime> createState() => _PlayLineAndTimeState();
}

class _PlayLineAndTimeState extends State<_PlayLineAndTime> {
  bool _isDragging = false;

  double _dragValue = 0.0;

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;

    final currentMs = widget.position.inMilliseconds;

    final double progress = totalMs > 0
        ? (currentMs / totalMs).clamp(0.0, 1.0)
        : 0.0;

    final displayProgress = _isDragging ? _dragValue : progress;

    final currentPosition = _isDragging
        ? Duration(milliseconds: (totalMs * _dragValue).round())
        : widget.position;

    final extensionText = widget.extension?.trim().isNotEmpty == true
        ? widget.extension!.trim().toUpperCase()
        : '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: displayProgress.clamp(0.0, 1.0),
              onChangeStart: (value) {
                setState(() {
                  _isDragging = true;
                  _dragValue = value;
                });
              },
              onChanged: (value) {
                setState(() {
                  _dragValue = value;
                });
              },
              onChangeEnd: (value) {
                final targetPosition = Duration(
                  milliseconds: (totalMs * value).round(),
                );

                widget.onSeek?.call(targetPosition);

                setState(() {
                  _isDragging = false;
                });
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDuration(currentPosition),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
                Text(
                  extensionText,
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
                Text(
                  _formatDuration(widget.duration),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
