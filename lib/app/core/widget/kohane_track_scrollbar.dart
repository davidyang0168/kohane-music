import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class KohaneTrackScrollbar extends StatefulWidget {
  final ScrollController controller;
  final Widget child;
  final int totalCount;
  final int playingIndex;
  final int? segmentInterval; // 默认 null，null 时根据 totalCount 动态计算
  final Color? themeColor; // 滑块与轨道的主颜色
  final Color? secondaryColor; // 当前播放指示器、分割线与数字标签的颜色

  const KohaneTrackScrollbar({
    super.key,
    required this.controller,
    required this.child,
    required this.totalCount,
    required this.playingIndex,
    this.segmentInterval,
    this.themeColor,
    this.secondaryColor,
  });

  @override
  State<KohaneTrackScrollbar> createState() => _KohaneTrackScrollbarState();
}

class _KohaneTrackScrollbarState extends State<KohaneTrackScrollbar> {
  bool _isVisible = false;
  Timer? _hideTimer;
  bool _isDragging = false;
  final GlobalKey _trackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_isDragging) return;
    _showScrollbarTemporarily(const Duration(milliseconds: 1500));
  }

  void _showScrollbarTemporarily(Duration duration) {
    if (!_isVisible) {
      setState(() => _isVisible = true);
    }
    _hideTimer?.cancel();
    _hideTimer = Timer(duration, () {
      if (mounted && !_isDragging) {
        setState(() => _isVisible = false);
      }
    });
  }

  /// 动态计算刻度间隔
  int _calculateInterval(int total) {
    if (widget.segmentInterval != null && widget.segmentInterval! > 0) {
      return widget.segmentInterval!;
    }
    if (total <= 30) return 5;
    if (total <= 100) return 10;
    if (total <= 300) return 20;
    return 50;
  }

  /// 使用全局屏幕坐标点精准计算滚动目标偏移量
  void _handleGlobalTouch(Offset globalPosition) {
    if (!widget.controller.hasClients) return;
    final maxScroll = widget.controller.position.maxScrollExtent;
    if (maxScroll <= 0) return;

    final RenderBox? renderBox =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;

    final localOffset = renderBox.globalToLocal(globalPosition);
    final trackHeight = renderBox.size.height;
    if (trackHeight <= 0) return;

    final clampedY = localOffset.dy.clamp(0.0, trackHeight);
    final double progress = clampedY / trackHeight;
    final double targetOffset = progress * maxScroll;

    widget.controller.jumpTo(targetOffset);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 主列表
        widget.child,

        // 右侧浮动滚动条
        Positioned(
          top: 80.h,
          bottom: 100.h,
          right: 8.w,
          child: AnimatedOpacity(
            opacity: _isVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 250),
            child: IgnorePointer(
              ignoring: !_isVisible,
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
    final double scrollProgress = maxScroll > 0
        ? currentScroll / maxScroll
        : 0.0;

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

        final double indicatorHeight = (trackHeight * 0.15).clamp(44.h, 80.h);
        final double indicatorTop =
            (trackHeight - indicatorHeight) * scrollProgress;
        final double playingTop = isPlayingValid
            ? trackHeight * playingRatio
            : -1;

        return GestureDetector(
          key: _trackKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            _isDragging = true;
            _showScrollbarTemporarily(const Duration(seconds: 5));
            _handleGlobalTouch(details.globalPosition);
          },
          onTapUp: (_) {
            _isDragging = false;
            _showScrollbarTemporarily(const Duration(seconds: 5));
          },
          onTapCancel: () {
            _isDragging = false;
            _showScrollbarTemporarily(const Duration(seconds: 5));
          },
          onVerticalDragStart: (details) {
            _isDragging = true;
            _showScrollbarTemporarily(const Duration(seconds: 5));
            _handleGlobalTouch(details.globalPosition);
          },
          onVerticalDragUpdate: (details) {
            _showScrollbarTemporarily(const Duration(seconds: 5));
            _handleGlobalTouch(details.globalPosition);
          },
          onVerticalDragEnd: (_) {
            _isDragging = false;
            _showScrollbarTemporarily(const Duration(seconds: 5));
          },
          child: Container(
            width: 44.w, // 放宽热区与数字渲染区域
            height: trackHeight,
            alignment: Alignment.centerRight,
            padding: EdgeInsets.only(right: 6.w),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                // 1. 底层：轨道背景细线
                Container(
                  width: 4.w,
                  height: trackHeight,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),

                // 2. 第二层：分割刻度线 + 数字标识
                ...List.generate(segmentCount, (index) {
                  final itemIndex = (index + 1) * interval;
                  // 避免最后一个数字贴边越界
                  if (itemIndex >= widget.totalCount)
                    return const SizedBox.shrink();

                  final topRatio = itemIndex / widget.totalCount;
                  final topPosition = trackHeight * topRatio;

                  return Positioned(
                    top: topPosition - 6.h,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // 刻度数字
                        Text(
                          '$itemIndex',
                          style: TextStyle(
                            fontSize: 9.sp,
                            fontWeight: FontWeight.w600,
                            color: Colors.black12,
                            height: 1.0,
                          ),
                        ),
                        SizedBox(width: 3.w),
                        // 刻度线
                        Container(
                          width: 6.w,
                          height: 1.5.h,
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(1.r),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // 3. 第三层：当前滚动位置滑块长条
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
                          color: primaryColor.withOpacity(0.35),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),

                // 4. 最顶层：当前播放歌曲高亮指示器（不被滑块遮挡）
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
                            color: accentColor.withOpacity(0.8),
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
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
