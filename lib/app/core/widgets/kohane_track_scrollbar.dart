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
  final int? segmentInterval;
  final Color? themeColor;
  final Color? secondaryColor;
  final int hideDelayMillis;

  /// 轨道距顶部的留白（避开 AppBar / 圆角头图）。
  final double? trackTopInset;

  /// 轨道距底部的留白（避开底栏）。
  final double? trackBottomInset;

  const KohaneTrackScrollbar({
    super.key,
    required this.controller,
    required this.child,
    required this.totalCount,
    required this.playingIndex,
    this.segmentInterval,
    this.themeColor,
    this.secondaryColor,
    this.hideDelayMillis = 800,
    this.trackTopInset,
    this.trackBottomInset,
  });

  @override
  State<KohaneTrackScrollbar> createState() => _KohaneTrackScrollbarState();
}

class _KohaneTrackScrollbarState extends State<KohaneTrackScrollbar> {
  bool _isVisible = false;
  Timer? _hideTimer;
  bool _isDragging = false;
  final GlobalKey _trackKey = GlobalKey();

  double get _hitWidth => 28.w;

  double get _topInset => widget.trackTopInset ?? 80.h;
  double get _bottomInset => widget.trackBottomInset ?? 100.h;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant KohaneTrackScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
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
    if (!mounted) return;
    setState(() => _isVisible = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(Duration(milliseconds: widget.hideDelayMillis), () {
      if (mounted && !_isDragging) {
        setState(() => _isVisible = false);
      }
    });
  }

  /// 安全读取滚动度量；列表未挂载 / 未 layout 时返回 null。
  ({double pixels, double maxScrollExtent, double viewportDimension})?
      _metrics() {
    final controller = widget.controller;
    if (!controller.hasClients) return null;
    if (controller.positions.isEmpty) return null;

    final ScrollPosition position;
    try {
      position = controller.position;
    } catch (_) {
      return null;
    }

    if (!position.hasContentDimensions) return null;
    if (!position.hasPixels) return null;

    final max = position.maxScrollExtent;
    final pixels = position.pixels;
    final viewport = position.viewportDimension;
    if (max.isNaN ||
        pixels.isNaN ||
        viewport.isNaN ||
        max.isInfinite ||
        pixels.isInfinite ||
        viewport.isInfinite) {
      return null;
    }

    return (
      pixels: pixels,
      maxScrollExtent: max < 0 ? 0.0 : max,
      viewportDimension: viewport < 0 ? 0.0 : viewport,
    );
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

  void _handleGlobalTouch(Offset globalPosition) {
    final m = _metrics();
    if (m == null) return;
    final maxScroll = m.maxScrollExtent;
    if (maxScroll <= 0) return;

    final RenderBox? renderBox =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final localOffset = renderBox.globalToLocal(globalPosition);
    final trackHeight = renderBox.size.height;
    if (trackHeight <= 0) return;

    final double indicatorHeight = (trackHeight * 0.15).clamp(44.h, 80.h);
    final double usable =
        (trackHeight - indicatorHeight).clamp(1.0, trackHeight);
    final double y = localOffset.dy.clamp(0.0, trackHeight);
    final double progress =
        ((y - indicatorHeight / 2) / usable).clamp(0.0, 1.0);

    final target = (progress * maxScroll).clamp(0.0, maxScroll);
    try {
      widget.controller.jumpTo(target);
    } catch (_) {}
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

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification ||
        notification is ScrollStartNotification ||
        notification is OverscrollNotification) {
      if (!_isDragging) {
        _showScrollbarTemporarily();
      }
    }
    if (notification is ScrollMetricsNotification) {
      if (mounted) setState(() {});
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 返回转场时父高可能为 NaN/非有限，Positioned(top+bottom) 会让 Stack 断言失败。
          if (!constraints.maxHeight.isFinite ||
              constraints.maxHeight <= 0 ||
              !constraints.maxWidth.isFinite) {
            return widget.child;
          }
          final top = _topInset.isFinite ? _topInset : 0.0;
          final bottom = _bottomInset.isFinite ? _bottomInset : 0.0;
          return Stack(
            children: [
              widget.child,
              Positioned(
                top: top,
                bottom: bottom,
                right: 0,
                width: _hitWidth.isFinite ? _hitWidth : 28.0,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: AnimatedOpacity(
                    opacity: _isVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: _buildTrackBody(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTrackBody() {
    if (widget.totalCount <= 0) {
      return const SizedBox.shrink();
    }

    final m = _metrics();
    if (m == null) {
      return const SizedBox.expand();
    }

    final Color primaryColor = widget.themeColor ?? const Color(0xFF6C5CE7);
    final Color accentColor = widget.secondaryColor ?? const Color(0xFFA29BFE);

    final double maxScroll = m.maxScrollExtent;
    final double currentScroll = m.pixels.clamp(
      0.0,
      maxScroll > 0 ? maxScroll : 0.0,
    );
    final double scrollProgress =
        maxScroll > 0 ? (currentScroll / maxScroll).clamp(0.0, 1.0) : 0.0;

    final bool isPlayingValid =
        widget.playingIndex >= 0 && widget.playingIndex < widget.totalCount;

    final int interval = _calculateInterval(widget.totalCount);
    final int segmentCount = (widget.totalCount / interval).floor();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double trackHeight = constraints.maxHeight;
        if (trackHeight <= 0 || !trackHeight.isFinite) {
          return const SizedBox.shrink();
        }

        final double indicatorHeight =
            (trackHeight * 0.15).clamp(44.h, 80.h).clamp(0.0, trackHeight);
        final double travel =
            (trackHeight - indicatorHeight).clamp(0.0, trackHeight);
        // 滑块完整落在轨道内，避免 progress 边界或低估 extent 时画出屏幕。
        final double indicatorTop =
            (travel * scrollProgress).clamp(0.0, travel);

        // 当前曲圆点：只跟刻度同一套坐标。
        // 刻度：top = trackHeight * (itemIndex / totalCount)
        // 圆点用同一公式，与刻度数字对齐。
        final double playingDotSize = 10.r;
        final double playingDotTop;
        if (isPlayingValid && widget.totalCount > 0) {
          final double topPosition =
              trackHeight * (widget.playingIndex / widget.totalCount);
          playingDotTop = (topPosition - playingDotSize / 2)
              .clamp(0.0, trackHeight - playingDotSize);
        } else {
          playingDotTop = -1.0;
        }

        return Container(
          key: _trackKey,
          width: _hitWidth,
          height: trackHeight,
          alignment: Alignment.centerRight,
          padding: EdgeInsets.only(right: 4.w),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topRight,
            children: [
              Positioned(
                right: 2.w,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3.w,
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              if (maxScroll > 0)
                ...List.generate(segmentCount, (index) {
                  final itemIndex = (index + 1) * interval;
                  if (itemIndex >= widget.totalCount) {
                    return const SizedBox.shrink();
                  }
                  final topPosition =
                      trackHeight * (itemIndex / widget.totalCount);
                  return Positioned(
                    top: topPosition - 6.h,
                    right: 8.w,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$itemIndex',
                          style: TextStyle(
                            fontSize: 9.sp,
                            fontWeight: FontWeight.w600,
                            color: accentColor.withValues(alpha: 0.35),
                            height: 1.0,
                          ),
                        ),
                        SizedBox(width: 2.w),
                        Container(
                          width: 5.w,
                          height: 1.5.h,
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(1.r),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              // 滑块在圆点之下，避免挡住当前曲高亮
              if (maxScroll > 0)
                Positioned(
                  top: indicatorTop,
                  right: 0,
                  child: Container(
                    width: 8.w,
                    height: indicatorHeight,
                    decoration: BoxDecoration(
                      color: primaryColor,
                      borderRadius: BorderRadius.circular(4.r),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              // 当前播放曲圆点：最顶层 + 高亮
              if (playingDotTop >= 0)
                Positioned(
                  top: playingDotTop,
                  right: -0.5.w,
                  child: Container(
                    width: playingDotSize,
                    height: playingDotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor,
                      border: Border.all(color: Colors.white, width: 2.r),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.95),
                          blurRadius: 8,
                          spreadRadius: 1.5,
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.5),
                          blurRadius: 2,
                          spreadRadius: 0.5,
                        ),
                      ],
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
