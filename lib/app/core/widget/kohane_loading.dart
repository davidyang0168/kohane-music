import 'package:flutter/material.dart';

/// 项目统一加载指示：三个点依次弹跳 / 淡入淡出。
///
/// 数据加载、列表空态等待等场景使用本组件，
/// 不要再用系统 [CircularProgressIndicator]。
///
/// 示例：
/// ```dart
/// loading: () => const Center(child: KohaneLoading()),
/// // 或带文案
/// const KohaneLoading(message: '数据加载中'),
/// ```
class KohaneLoading extends StatefulWidget {
  /// 可选说明文案（显示在点下方）。
  final String? message;

  /// 点的颜色，默认品牌紫。
  final Color color;

  /// 单个点的直径。
  final double dotSize;

  /// 点之间的间距。
  final double spacing;

  /// 一轮动画时长。
  final Duration duration;

  const KohaneLoading({
    super.key,
    this.message,
    this.color = const Color(0xFF6C5CE7),
    this.dotSize = 8,
    this.spacing = 6,
    this.duration = const Duration(milliseconds: 900),
  });

  /// 居中铺满的便捷构造（页面级加载）。
  const KohaneLoading.page({
    super.key,
    this.message = '数据加载中',
    this.color = const Color(0xFF6C5CE7),
    this.dotSize = 8,
    this.spacing = 6,
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  State<KohaneLoading> createState() => _KohaneLoadingState();
}

class _KohaneLoadingState extends State<KohaneLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant KohaneLoading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dots = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            // 三个点相位错开 1/3 周期：依次弹起并变亮。
            final t = (_controller.value + i / 3.0) % 1.0;
            // 0~0.5 上升，0.5~1 下落。
            final wave = t < 0.5 ? (t * 2) : (2 - t * 2);
            final scale = 0.65 + 0.35 * wave;
            final opacity = 0.35 + 0.65 * wave;

            return Padding(
              padding: EdgeInsets.only(
                left: i == 0 ? 0 : widget.spacing,
              ),
              child: Transform.translate(
                offset: Offset(0, -4 * wave),
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: widget.dotSize,
                      height: widget.dotSize,
                      decoration: BoxDecoration(
                        color: widget.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );

    final message = widget.message;
    if (message == null || message.isEmpty) {
      return dots;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        dots,
        const SizedBox(height: 12),
        Text(
          message,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: widget.color.withValues(alpha: 0.75),
          ),
        ),
      ],
    );
  }
}
