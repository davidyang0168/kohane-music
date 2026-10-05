import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/play_mode.dart';
import '../player_provider.dart';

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

  const MusicPlayerPage({
    super.key,
    this.playMode = PlayMode.sequence,
    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
  });

  @override
  ConsumerState<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends ConsumerState<MusicPlayerPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // =============================================================
    // 当前播放器状态
    // =============================================================

    final playbackState = ref.watch(playerControllerProvider);

    // =============================================================
    // 当前歌曲
    // =============================================================

    final songAsync = ref.watch(currentSongProvider);

    // =============================================================
    // 播放状态
    // =============================================================

    final isPlaying = playbackState?.isPlaying ?? false;

    final position = Duration(milliseconds: playbackState?.positionMs ?? 0);

    // =============================================================
    // 当前歌曲信息
    // =============================================================

    final song = songAsync.hasValue ? songAsync.value : null;

    final title = song?.title?.trim().isNotEmpty == true
        ? song!.title!
        : song?.fileName ?? '暂无正在播放的歌曲';

    final artist = song?.artist?.trim().isNotEmpty == true
        ? song!.artist!
        : '未知歌手';

    // =============================================================
    // 页面
    // =============================================================

    return songAsync.when(
      loading: () {
        return _buildPage(
          title: title,
          artist: artist,
          highResCover: null,
          blurCover: null,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
        );
      },

      error: (error, stack) {
        return _buildPage(
          title: '加载歌曲失败',
          artist: '未知歌手',
          highResCover: null,
          blurCover: null,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
        );
      },

      data: (song) {
        if (song == null) {
          return _buildPage(
            title: '暂无正在播放的歌曲',
            artist: '未知歌手',
            highResCover: null,
            blurCover: null,
            isPlaying: isPlaying,
            position: position,
            duration: Duration.zero,
          );
        }

        return FutureBuilder<_CoverBytes>(
          future: _loadCover(song),

          builder: (context, snapshot) {
            final cover = snapshot.data;

            return _buildPage(
              title: title,
              artist: artist,
              highResCover: cover?.highRes,
              blurCover: cover?.blur,
              isPlaying: isPlaying,
              position: position,
              duration: _parseDuration(song.duration),
            );
          },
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
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) {
    final screenSize = MediaQuery.of(context).size;
    final screenHeight = screenSize.height;

    final statusBarHeight = MediaQuery.of(context).padding.top;

    final topBarHeight = statusBarHeight + 56.0;

    const bottomControlsHeight = 300.0;

    final double topStop = (topBarHeight + 20) / screenHeight;

    double bottomStop =
        (screenHeight - bottomControlsHeight - 40) / screenHeight;

    bottomStop = bottomStop.clamp(topStop + 0.1, 1.0);

    return Scaffold(
      backgroundColor: Colors.transparent,

      body: Stack(
        children: [
          // ===========================================================
          // 1. 高斯模糊背景
          // ===========================================================
          Positioned.fill(
            child: RepaintBoundary(child: _buildBlurBackground(blurCover)),
          ),

          // ===========================================================
          // 2. 中间封面
          // ===========================================================
          Positioned(
            top: topBarHeight,
            bottom: bottomControlsHeight,
            left: 0,
            right: 0,

            child: RepaintBoundary(child: _buildCenterCover(highResCover)),
          ),

          // ===========================================================
          // 3. 动态明暗保护
          // ===========================================================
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

          // ===========================================================
          // 4. UI
          // ===========================================================
          Positioned.fill(
            child: TopOverlayLayer(
              title: title,
              artist: artist,
              isPlaying: isPlaying,
              position: position,
              duration: duration,
              playMode: widget.playMode,
              onBackPressed: widget.onBackPressed,
              onPlayPausePressed: widget.onPlayPausePressed,
              onPreviousPressed: widget.onPreviousPressed,
              onNextPressed: widget.onNextPressed,
              onSeek: widget.onSeek,
              onPlayModeChanged: widget.onPlayModeChanged,
            ),
          ),
        ],
      ),
    );
  }

  // =================================================================
  // 封面
  // =================================================================

  Future<_CoverBytes> _loadCover(dynamic song) async {
    Uint8List? highRes;
    Uint8List? blur;

    final originalPath = song.coverOriginalPath;

    final thumbnailPath = song.coverThumbnailPath;

    if (originalPath != null && originalPath.isNotEmpty) {
      try {
        highRes = await _readFile(originalPath);
      } catch (_) {
        highRes = null;
      }
    }

    if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
      try {
        blur = await _readFile(thumbnailPath);
      } catch (_) {
        blur = null;
      }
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

  Widget _buildCenterCover(Uint8List? highResBytes) {
    if (highResBytes == null) {
      return const Center(
        child: Icon(Icons.music_note, size: 80, color: Colors.white24),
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

      child: Image.memory(
        highResBytes,

        width: double.infinity,
        height: double.infinity,

        fit: BoxFit.cover,
        alignment: Alignment.center,

        gaplessPlayback: true,

        cacheWidth: 800,
      ),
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

  Widget _buildBlurBackground(Uint8List? blurBytes) {
    if (blurBytes == null) {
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

          child: Image.memory(
            blurBytes,

            width: double.infinity,
            height: double.infinity,

            fit: BoxFit.cover,
            alignment: Alignment.center,

            gaplessPlayback: true,

            cacheWidth: 300,
          ),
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
class TopOverlayLayer extends StatelessWidget {
  final String title;
  final String artist;

  final bool isPlaying;

  final Duration position;
  final Duration duration;

  final PlayMode playMode;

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

    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    // 判定当前全局模式是处于左侧功能区（随机/顺序）还是右侧功能区（单曲/列表循环）
    final isLeftActive =
        playMode == PlayMode.shuffle || playMode == PlayMode.sequence;
    final isRightActive =
        playMode == PlayMode.singleLoop || playMode == PlayMode.loop;

    // 左侧显示的 Icon 和提示文字（如果在右侧模式，显示默认的顺序或随机图标）
    final leftMode = isLeftActive ? playMode : PlayMode.sequence;
    // 右侧显示的 Icon 和提示文字
    final rightMode = isRightActive ? playMode : PlayMode.loop;

    return SafeArea(
      child: Column(
        children: [
          // ===========================================================
          // 顶部
          // ===========================================================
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

                const Text(
                  '常听',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),

                const SizedBox(width: 48),
              ],
            ),
          ),

          const Spacer(),

          // ===========================================================
          // 歌曲信息
          // ===========================================================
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
                    Text(
                      artist,

                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(width: 8),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),

                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(4),
                      ),

                      child: const Text(
                        '关注',

                        style: TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ===========================================================
          // 进度条
          // ===========================================================
          _PlayLineAndTime(
            position: position,
            duration: duration,
            onSeek: onSeek,
          ),

          const SizedBox(height: 12),

          // ===========================================================
          // 控制按钮
          // ===========================================================
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),

            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,

              children: [
                // -----------------------------------------------------
                // 随机 / 顺序
                // -----------------------------------------------------
                IconButton(
                  icon: Icon(
                    leftMode.icon,
                    color: isLeftActive ? Colors.white : Colors.white38,
                  ),

                  tooltip: isLeftActive ? leftMode.label : '随机 / 顺序播放',

                  onPressed: () {
                    if (onPlayModeChanged == null) return;

                    // 若当前不在左侧模式组，点击直接切到 leftMode (顺序播放)
                    if (!isLeftActive) {
                      onPlayModeChanged!(leftMode);
                      return;
                    }

                    // 若当前处于左侧模式组，在 shuffle 和 sequence 间互相切换
                    final nextMode = playMode == PlayMode.shuffle
                        ? PlayMode.sequence
                        : PlayMode.shuffle;

                    onPlayModeChanged!(nextMode);
                  },
                ),

                // -----------------------------------------------------
                // 上一首
                // -----------------------------------------------------
                IconButton(
                  icon: const Icon(
                    Icons.skip_previous,
                    color: Colors.white,
                    size: 36,
                  ),

                  onPressed: onPreviousPressed,
                ),

                // -----------------------------------------------------
                // 播放 / 暂停
                // -----------------------------------------------------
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

                // -----------------------------------------------------
                // 下一首
                // -----------------------------------------------------
                IconButton(
                  icon: const Icon(
                    Icons.skip_next,
                    color: Colors.white,
                    size: 36,
                  ),

                  onPressed: onNextPressed,
                ),

                // -----------------------------------------------------
                // 单曲 / 列表循环
                // -----------------------------------------------------
                IconButton(
                  icon: Icon(
                    rightMode.icon,
                    color: isRightActive ? Colors.white : Colors.white38,
                  ),

                  tooltip: isRightActive ? rightMode.label : '单曲 / 列表循环',

                  onPressed: () {
                    if (onPlayModeChanged == null) return;

                    // 若当前不在右侧模式组，点击直接切到 rightMode (列表循环)
                    if (!isRightActive) {
                      onPlayModeChanged!(rightMode);
                      return;
                    }

                    // 若当前处于右侧模式组，在 singleLoop 和 loop 间互相切换
                    final nextMode = playMode == PlayMode.singleLoop
                        ? PlayMode.loop
                        : PlayMode.singleLoop;

                    onPlayModeChanged!(nextMode);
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
}

/// 支持响应手势与实时拖动的进度条组件。
class _PlayLineAndTime extends StatefulWidget {
  final Duration position;
  final Duration duration;

  final ValueChanged<Duration>? onSeek;

  const _PlayLineAndTime({
    required this.position,
    required this.duration,
    this.onSeek,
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

                const Text(
                  '无损',

                  style: TextStyle(color: Colors.white38, fontSize: 12),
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
