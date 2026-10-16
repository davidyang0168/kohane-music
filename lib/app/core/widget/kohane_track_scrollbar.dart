import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 右侧轨道滚动条（歌曲列表 / 播放队列共用）。
///
/// 触摸说明：
/// - 右侧始终保留可点热区（视觉可隐藏，热区不关闭），避免「点了没反应」。
/// - 用 [Listener] 直接吃指针，减少与列表 Scrollable 的手势竞技延迟。
/// - 拖动中置位 [isDraggingNotifier]，播放器 PageView 据此禁止左右滑。
class KohaneTrackScrollbar extends StatefulWidget {
  /// 是否正在拖动滚动条（播放队列在 PageView 内时用于锁左右滑）。
  static final ValueNotifier<bool> isDraggingNotifier = ValueNotifier(false);

  final ScrollController controller;
  final Widget child;
  final int totalCount;
  final int playingIndex;
  final int? segmentInterval; // 默认 null，null 时根据 totalCount 动态计算
  final Color? themeColor; // 滑块与轨道的主颜色
  final Color? secondaryColor; // 当前播放指示器、分割线与数字标签的颜色
  final int hideDelayMillis; // 滚动条自动消失毫秒数

  const KohaneTrackScrollbar({
    super.key,
    required this.controller,
    required this.child,
    required this.totalCount,
    required this.playingIndex,
    this.segmentInterval,
    this.themeColor,
    this.secondaryColor,
    this.hideDelayMillis = 1600,
  });

  @override
  State<KohaneTrackScrollbar> createState() => _KohaneTrackScrollbarState();
}

class _KohaneTrackScrollbarState extends State<KohaneTrackScrollbar> {
  bool _isVisible = false;
  Timer? _hideTimer;
  bool _isDragging = false;
  final GlobalKey _trackKey = GlobalKey();

  /// 热区宽度（逻辑像素经 ScreenUtil 缩放）。
  double get _hitWidth => 56.w;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant KohaneTrackScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    _hideTimer?.cancel();
    if (_isDragging) {
      _setDragging(false);
    }
    super.dispose();
  }

  void _onScroll() {
    if (_isDragging) return;
    _showScrollbarTemporarily();
  }

  void _showScrollbarTemporarily() {
    if (!_isVisible) {
      setState(() => _isVisible = true);
    }
    _hideTimer?.cancel();
    _hideTimer = Timer(Duration(milliseconds: widget.hideDelayMillis), () {
      if (mounted && !_isDragging) {
        setState(() => _isVisible = false);
      }
    });
  }

  int _calculateInterval(int total) {
    if (widget.segmentInterval != null && widget.segmentInterval! > 0) {
      return widget.segmentInterval!;
    }
    if (total <= 30) return 5;
    if (total <= 100) return 10;
    if (total <= 300) return 20;
    return 50;
  }

  /// 全局坐标 → 列表偏移（按滑块中心映射，拖动更跟手）。
  void _handleGlobalTouch(Offset globalPosition) {
    if (!widget.controller.hasClients) return;
    final maxScroll = widget.controller.position.maxScrollExtent;
    if (maxScroll <= 0) return;

    final RenderBox? renderBox =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final localOffset = renderBox.globalToLocal(globalPosition);
    final trackHeight = renderBox.size.height;
    if (trackHeight <= 0) return;

    // 滑块高度与绘制一致，触摸点按「滑块中心」映射进度。
    final double indicatorHeight = (trackHeight * 0.15).clamp(44.h, 80.h);
    final double usable = (trackHeight - indicatorHeight).clamp(1.0, trackHeight);
    final double y = localOffset.dy.clamp(0.0, trackHeight);
    final double progress =
        ((y - indicatorHeight / 2) / usable).clamp(0.0, 1.0);

    widget.controller.jumpTo(progress * maxScroll);
  }

  void _setDragging(bool value) {
    _isDragging = value;
    if (KohaneTrackScrollbar.isDraggingNotifier.value != value) {
      KohaneTrackScrollbar.isDraggingNotifier.value = value;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _setDragging(true);
    _showScrollbarTemporarily();
    _handleGlobalTouch(event.position);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_isDragging) return;
    _showScrollbarTemporarily();
    _handleGlobalTouch(event.position);
  }

  void _onPointerUp(PointerUpEvent event) {
    _setDragging(false);
    _showScrollbarTemporarily();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _setDragging(false);
    _showScrollbarTemporarily();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,

        // 右侧热区：始终可点（视觉可隐藏），贴屏幕右缘加宽。
        Positioned(
          top: 80.h,
          bottom: 100.h,
          right: 0,
          width: _hitWidth,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerCancel,
            child: AnimatedOpacity(
              opacity: _isVisible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 220),
              // 隐藏时仍参与命中，不再 IgnorePointer。
              child: AnimatedBuilder(
                animation: widget.controller,
                builder: (context, _) => _buildTrackBody(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTrackBody() {
    if (!widget.controller.hasClients || widget.totalCount <= 0) {
      return const SizedBox.shrink();
    }

    final Color primaryColor = widget.themeColor ?? const Color(0xFF6C5CE7);
    final Color accentColor = widget.secondaryColor ?? const Color(0xFFA29BFE);

    final double maxScroll = widget.controller.position.maxScrollExtent;
    final double currentScroll = widget.controller.offset.clamp(
      0.0,
      maxScroll > 0 ? maxScroll : 1.0,
    );
    final double scrollProgress =
        maxScroll > 0 ? currentScroll / maxScroll : 0.0;

    final bool isPlayingValid =
        widget.playingIndex >= 0 && widget.playingIndex < widget.totalCount;
    final double playingRatio = isPlayingValid
        ? widget.playingIndex / widget.totalCount
        : -1;

    final int interval = _calculateInterval(widget.totalCount);
    final int segmentCount = (widget.totalCount / interval).floor();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double trackHeight = constraints.maxHeight;
        if (trackHeight <= 0) {
          return const SizedBox.shrink();
        }

        final double indicatorHeight =
            (trackHeight * 0.15).clamp(44.h, 80.h);
        final double indicatorTop =
            (trackHeight - indicatorHeight) * scrollProgress;
        final double playingTop =
            isPlayingValid ? trackHeight * playingRatio : -1;

        return Container(
          key: _trackKey,
          width: _hitWidth,
          height: trackHeight,
          alignment: Alignment.centerRight,
          padding: EdgeInsets.only(right: 8.w),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // 轨道细线
              Container(
                width: 4.w,
                height: trackHeight,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),

              // 刻度
              ...List.generate(segmentCount, (index) {
                final itemIndex = (index + 1) * interval;
                if (itemIndex >= widget.totalCount) {
                  return const SizedBox.shrink();
                }

                final topPosition =
                    trackHeight * (itemIndex / widget.totalCount);

                return Positioned(
                  top: topPosition - 6.h,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$itemIndex',
                        style: TextStyle(
                          fontSize: 9.sp,
                          fontWeight: FontWeight.w600,
                          color: accentColor.withValues(alpha: 0.2),
                          height: 1.0,
                        ),
                      ),
                      SizedBox(width: 3.w),
                      Container(
                        width: 6.w,
                        height: 1.5.h,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(1.r),
                        ),
                      ),
                    ],
                  ),
                );
              }),

              // 滑块
              Positioned(
                top: indicatorTop,
                child: Container(
                  width: 10.w,
                  height: indicatorHeight,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(5.r),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.35),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),

              // 当前播放指示
              if (isPlayingValid)
                Positioned(
                  top: (playingTop - 7.h).clamp(0.0, trackHeight - 14.h),
                  child: Container(
                    width: 14.w,
                    height: 14.w,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor,
                      border: Border.all(color: Colors.white, width: 2.r),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.8),
                          blurRadius: 6,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 4.w,
                        height: 4.w,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
