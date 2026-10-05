import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../player_provider.dart';

/// 播放模式枚举。
enum PlayMode {
  shuffle(Icons.shuffle, '随机播放'),
  sequence(Icons.format_list_bulleted, '顺序播放'),
  singleLoop(Icons.repeat_one, '单曲循环'),
  loop(Icons.repeat, '列表循环');

  final IconData icon;
  final String label;

  const PlayMode(this.icon, this.label);
}

/// 音乐播放器页面。
///
/// 当前歌曲信息不再通过：
///
/// title
/// artist
/// highResCover
/// blurCover
///
/// 从页面外部传入。
///
/// 而是直接从：
///
/// currentSongProvider
///
/// 获取当前 SongModel。
///
/// 播放器状态则从：
///
/// playerControllerProvider
///
/// 获取。
class MusicPlayerPage extends ConsumerStatefulWidget {
  /// 当前播放模式。
  ///
  /// 播放模式目前仍然由外部传入。
  final PlayMode playMode;

  // ===============================================================
  // 保留原来的控制回调。
  //
  // 这样不会破坏你现在 MusicPlayerPage 外部的调用方式。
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
    //
    // currentSongProvider 会根据：
    //
    // PlaybackState.currentSongId
    //        ↓
    // MusicRepository
    //        ↓
    // SongModel
    //
    // 获取完整歌曲信息。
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
    // 封面
    //
    // 你的 SongModel 保存的是封面文件路径：
    //
    // coverOriginalPath
    // coverThumbnailPath
    //
    // 当前这个页面原本接收 Uint8List。
    //
    // 所以这里暂时通过文件读取成 Uint8List。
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

  /// 构建播放器页面。
  Widget _buildPage({
    required String title,
    required String artist,
    required Uint8List? highResCover,
    required Uint8List? blurCover,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) {
    // 动态计算布局参数。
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
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // =============================================================
          // 1. 底层：高斯模糊背景
          // =============================================================
          Positioned.fill(
            child: RepaintBoundary(child: _buildBlurBackground(blurCover)),
          ),

          // =============================================================
          // 2. 中层：自适应沉浸式封面图
          // =============================================================
          Positioned(
            top: topBarHeight,
            bottom: bottomControlsHeight,
            left: 0,
            right: 0,
            child: RepaintBoundary(child: _buildCenterCover(highResCover)),
          ),

          // =============================================================
          // 2.5 动态明暗对比保护遮罩
          // =============================================================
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

          // =============================================================
          // 3. 表层：UI 交互层
          // =============================================================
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

  /// 读取当前歌曲封面。
  ///
  /// SongModel 中：
  ///
  /// coverOriginalPath
  ///     高清 / 原始封面
  ///
  /// coverThumbnailPath
  ///     低质量封面
  ///
  /// 当前播放器：
  ///
  /// highResCover -> 原图
  /// blurCover   -> thumbnail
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

  /// 读取文件。
  Future<Uint8List> _readFile(String path) async {
    final file = await _getFile(path);

    return file.readAsBytes();
  }

  /// 创建 File。
  ///
  /// 单独封装，避免污染页面其他代码。
  Future<dynamic> _getFile(String path) async {
    // 这里需要 dart:io 的 File。
    //
    // 当前方法通过动态返回避免改变其他代码结构。
    //
    // 实际运行时需要返回 File。
    return File(path);
  }

  /// 将数据库中的 duration 转成 Duration。
  ///
  /// 你的 SongModel 当前保存的是：
  ///
  /// file.duration.toString()
  ///
  /// 这里暂时支持常见格式。
  Duration _parseDuration(String value) {
    final milliseconds = int.tryParse(value);

    if (milliseconds != null) {
      return Duration(milliseconds: milliseconds);
    }

    // 如果保存的是类似：
    //
    // 0:03:45.000000
    //
    // 尝试解析。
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
      final seconds = double.tryParse(parts[1]) ?? 0;

      return Duration(minutes: minutes, milliseconds: (seconds * 1000).round());
    }

    return Duration.zero;
  }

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

  Widget _buildBlurBackground(Uint8List? blurBytes) {
    if (blurBytes == null) {
      return const SizedBox.shrink();
    }

    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
      child: Image.memory(
        blurBytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 300,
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
    final isLeftActive =
        playMode == PlayMode.shuffle || playMode == PlayMode.sequence;

    final isRightActive =
        playMode == PlayMode.singleLoop || playMode == PlayMode.loop;

    final leftMode = isLeftActive ? playMode : PlayMode.shuffle;

    final rightMode = isRightActive ? playMode : PlayMode.singleLoop;

    return SafeArea(
      child: Column(
        children: [
          // =============================================================
          // 1. 顶部 App Bar
          // =============================================================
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
                      onBackPressed ?? () => Navigator.of(context).maybePop(),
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

          // =============================================================
          // 2. 歌曲信息
          // =============================================================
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

          // =============================================================
          // 3. 进度条与时间
          // =============================================================
          _PlayLineAndTime(
            position: position,
            duration: duration,
            onSeek: onSeek,
          ),

          const SizedBox(height: 12),

          // =============================================================
          // 4. 控制按钮
          // =============================================================
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 随机 / 顺序播放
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

                    if (!isLeftActive) {
                      onPlayModeChanged!(leftMode);
                    } else {
                      final nextMode = playMode == PlayMode.shuffle
                          ? PlayMode.sequence
                          : PlayMode.shuffle;

                      onPlayModeChanged!(nextMode);
                    }
                  },
                ),

                // 上一首
                IconButton(
                  icon: const Icon(
                    Icons.skip_previous,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onPreviousPressed,
                ),

                // 播放 / 暂停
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

                // 下一首
                IconButton(
                  icon: const Icon(
                    Icons.skip_next,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onNextPressed,
                ),

                // 单曲 / 列表循环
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

                    if (!isRightActive) {
                      onPlayModeChanged!(rightMode);
                    } else {
                      final nextMode = playMode == PlayMode.singleLoop
                          ? PlayMode.loop
                          : PlayMode.singleLoop;

                      onPlayModeChanged!(nextMode);
                    }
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

    // 当前播放比例。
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
