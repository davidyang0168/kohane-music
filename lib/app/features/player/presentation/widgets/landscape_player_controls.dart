import 'package:flutter/material.dart';

import '../../data/models/play_mode.dart';

/// 横屏歌词页底部控件区：进度条 + 播放控制按钮（+ 可选收藏按钮）。
///
/// 纯展示组件：所有业务动作通过回调交给调用方（播放控制由
/// PlayerMainPage 转发给 PlayerController；收藏切换同理），
/// 本组件内不包含任何 Repository / Provider 调用。
///
/// 外观与交互对齐播放详情页（music_player_page.dart 的 TopOverlayLayer）：
/// - 进度条支持拖动 Seek，拖动时实时显示目标位置；
/// - 两侧播放模式按钮的切换规则与详情页一致（横屏下不弹 Toast 提示）；
/// - [isFavorite] 为 null 时不显示收藏按钮。
///
/// 显隐控制由 LyricsPage 负责（点击屏幕显示，无操作自动隐藏，
/// 手指按着不隐藏，锁定状态下不出现）。
class LandscapePlayerControls extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final PlayMode playMode;

  /// 当前歌曲收藏状态；null 表示不显示收藏按钮
  final bool? isFavorite;

  final ValueChanged<Duration>? onSeek;
  final VoidCallback? onPlayPausePressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback? onNextPressed;
  final ValueChanged<PlayMode>? onPlayModeChanged;
  final VoidCallback? onToggleFavorite;

  const LandscapePlayerControls({
    super.key,
    required this.position,
    required this.duration,
    required this.isPlaying,
    required this.playMode,
    this.isFavorite,
    this.onSeek,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onPlayModeChanged,
    this.onToggleFavorite,
  });

  @override
  State<LandscapePlayerControls> createState() =>
      _LandscapePlayerControlsState();
}

class _LandscapePlayerControlsState extends State<LandscapePlayerControls> {
  // 进度条拖动状态（与详情页 _PlayLineAndTime 同一套交互）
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

    // 与详情页一致：左键=随机/顺序，右键=单曲/列表循环
    final isLeftActive =
        widget.playMode == PlayMode.shuffle ||
        widget.playMode == PlayMode.sequence;
    final isRightActive =
        widget.playMode == PlayMode.singleLoop ||
        widget.playMode == PlayMode.loop;

    final leftMode = isLeftActive ? widget.playMode : PlayMode.sequence;
    final rightMode = isRightActive ? widget.playMode : PlayMode.loop;

    return Padding(
      padding: const EdgeInsets.only(left: 24, right: 24, bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ---------------------------------------------------------
          // 进度条 + 时间
          // ---------------------------------------------------------
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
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
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        _formatDuration(widget.duration),
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // ---------------------------------------------------------
          // 播放模式1 / 上一首 / 播放暂停 / 下一首 / 播放模式2 / 收藏
          // ---------------------------------------------------------
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: Icon(
                  leftMode.icon,
                  color: isLeftActive ? Colors.white : Colors.white38,
                ),
                tooltip: isLeftActive ? leftMode.label : '随机 / 顺序播放',
                onPressed: () => _onLeftModePressed(isLeftActive),
              ),
              IconButton(
                icon: const Icon(
                  Icons.skip_previous,
                  color: Colors.white,
                  size: 36,
                ),
                onPressed: widget.onPreviousPressed,
              ),
              IconButton(
                iconSize: 56,
                icon: Icon(
                  widget.isPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_filled,
                  color: Colors.white,
                ),
                onPressed: widget.onPlayPausePressed,
              ),
              IconButton(
                icon: const Icon(
                  Icons.skip_next,
                  color: Colors.white,
                  size: 36,
                ),
                onPressed: widget.onNextPressed,
              ),
              IconButton(
                icon: Icon(
                  rightMode.icon,
                  color: isRightActive ? Colors.white : Colors.white38,
                ),
                tooltip: isRightActive ? rightMode.label : '单曲 / 列表循环',
                onPressed: () => _onRightModePressed(isRightActive),
              ),
              // 💡 收藏按钮：isFavorite 为 null 时不显示
              if (widget.isFavorite != null)
                GestureDetector(
                  onTap: widget.onToggleFavorite,
                  child: Icon(
                    widget.isFavorite!
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 26,
                    color: widget.isFavorite!
                        ? const Color(0xFFE53935)
                        : Colors.white70,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // 左侧播放模式（随机 / 顺序）切换：规则与详情页一致（横屏不弹 Toast）
  // ---------------------------------------------------------
  void _onLeftModePressed(bool isLeftActive) {
    if (widget.onPlayModeChanged == null) {
      return;
    }

    final PlayMode nextMode;

    if (!isLeftActive) {
      nextMode = PlayMode.sequence;
    } else {
      nextMode = widget.playMode == PlayMode.shuffle
          ? PlayMode.sequence
          : PlayMode.shuffle;
    }

    widget.onPlayModeChanged!(nextMode);
  }

  // ---------------------------------------------------------
  // 右侧播放模式（单曲 / 列表循环）切换：规则与详情页一致（横屏不弹 Toast）
  // ---------------------------------------------------------
  void _onRightModePressed(bool isRightActive) {
    if (widget.onPlayModeChanged == null) {
      return;
    }

    final PlayMode nextMode;

    if (!isRightActive) {
      nextMode = PlayMode.loop;
    } else {
      nextMode = widget.playMode == PlayMode.singleLoop
          ? PlayMode.loop
          : PlayMode.singleLoop;
    }

    widget.onPlayModeChanged!(nextMode);
  }
}

/// 时间格式化为 mm:ss（与详情页同一格式）
String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');

  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');

  return '$minutes:$seconds';
}
