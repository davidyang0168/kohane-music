import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kohane_bottom_inset.dart';

/// Toast 显示位置。
enum KohaneToastPosition { top, center, bottom }

/// Kohane 通用 Toast。
///
/// 这是一个纯 UI 通用组件，不包含任何业务逻辑。
///
/// 示例：
///
/// ```dart
/// KohaneToast.show(
///   context,
///   message: '已添加到我的收藏',
///   icon: Icons.favorite_rounded,
///   iconColor: Colors.white,
///   backgroundColor: const Color(0xE82A2A32),
///   duration: const Duration(seconds: 2),
///   position: KohaneToastPosition.bottom,
/// );
/// ```
class KohaneToast {
  KohaneToast._();

  /// 当前显示的 Toast。
  static OverlayEntry? _currentEntry;

  /// 当前 Toast 定时器。
  static Timer? _timer;

  // ============================================================
  // 默认配置
  // ============================================================

  static const Color defaultBackgroundColor = Color(0xE82A2A32);

  static const Color defaultTextColor = Colors.white;

  static const Color defaultIconColor = Colors.white;

  static const Color defaultIconBackgroundColor = Color(0x1AFFFFFF);

  static const Color defaultBorderColor = Color(0x14FFFFFF);

  static const Duration defaultDuration = Duration(seconds: 2);

  static const Duration defaultAnimationDuration = Duration(milliseconds: 220);

  // ============================================================
  // 显示 Toast
  // ============================================================

  static void show(
    BuildContext context, {
    required String message,

    // ============================================================
    // 图标
    // ============================================================
    IconData? icon = Icons.info_outline_rounded,

    Color iconColor = defaultIconColor,

    Color iconBackgroundColor = defaultIconBackgroundColor,

    double iconSize = 18,

    double iconContainerSize = 32,

    bool showIcon = true,

    // ============================================================
    // 颜色
    // ============================================================
    Color backgroundColor = defaultBackgroundColor,

    Color textColor = defaultTextColor,

    Color borderColor = defaultBorderColor,

    // ============================================================
    // 时间
    // ============================================================
    Duration duration = defaultDuration,

    // ============================================================
    // 位置
    // ============================================================
    KohaneToastPosition position = KohaneToastPosition.bottom,

    double horizontalMargin = 24,

    double topOffset = 36,

    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,

    // ============================================================
    // 尺寸
    // ============================================================
    double maxWidth = 420,

    double borderRadius = 18,

    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),

    // ============================================================
    // 文字
    // ============================================================
    double fontSize = 14,

    FontWeight fontWeight = FontWeight.w500,

    double lineHeight = 1.3,

    int maxLines = 2,

    // ============================================================
    // 边框
    // ============================================================
    double borderWidth = 0.8,

    // ============================================================
    // 阴影
    // ============================================================
    List<BoxShadow>? boxShadow,

    // ============================================================
    // 动画
    // ============================================================
    bool enableAnimation = true,

    Duration animationDuration = defaultAnimationDuration,

    Curve animationCurve = Curves.easeOutCubic,
  }) {
    // 先关闭之前的 Toast。
    _removeCurrent();

    final overlay = Overlay.maybeOf(context);

    if (overlay == null) {
      return;
    }

    final entry = OverlayEntry(
      builder: (context) {
        return _KohaneToastView(
          message: message,

          icon: icon,
          iconColor: iconColor,
          iconBackgroundColor: iconBackgroundColor,
          iconSize: iconSize,
          iconContainerSize: iconContainerSize,
          showIcon: showIcon,

          backgroundColor: backgroundColor,
          textColor: textColor,
          borderColor: borderColor,

          position: position,

          horizontalMargin: horizontalMargin,
          topOffset: topOffset,
          bottomOffset: bottomOffset,

          maxWidth: maxWidth,
          borderRadius: borderRadius,
          padding: padding,

          fontSize: fontSize,
          fontWeight: fontWeight,
          lineHeight: lineHeight,
          maxLines: maxLines,

          borderWidth: borderWidth,

          boxShadow: boxShadow,

          enableAnimation: enableAnimation,
          animationDuration: animationDuration,
          animationCurve: animationCurve,
        );
      },
    );

    _currentEntry = entry;

    overlay.insert(entry);

    _timer = Timer(duration, _removeCurrent);
  }

  // ============================================================
  // 快捷方法
  // ============================================================
  // ============================================================
  // 快捷方法
  // ============================================================

  /// 成功提示。
  static void success(
    BuildContext context,
    String message, {
    IconData? icon = Icons.check_circle_outline_rounded,
    Color iconColor = const Color(0xFF69E69A),
    Color iconBackgroundColor = defaultIconBackgroundColor,
    double iconSize = 18,
    double iconContainerSize = 32,
    bool showIcon = true,
    Color backgroundColor = defaultBackgroundColor,
    Color textColor = defaultTextColor,
    Color borderColor = defaultBorderColor,
    Duration duration = defaultDuration,
    KohaneToastPosition position = KohaneToastPosition.bottom,
    double horizontalMargin = 24,
    double topOffset = 36,
    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,
    double maxWidth = 420,
    double borderRadius = 18,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    double lineHeight = 1.3,
    int maxLines = 2,
    double borderWidth = 0.8,
    List<BoxShadow>? boxShadow,
    bool enableAnimation = true,
    Duration animationDuration = defaultAnimationDuration,
    Curve animationCurve = Curves.easeOutCubic,
  }) {
    show(
      context,
      message: message,
      icon: icon,
      iconColor: iconColor,
      iconBackgroundColor: iconBackgroundColor,
      iconSize: iconSize,
      iconContainerSize: iconContainerSize,
      showIcon: showIcon,
      backgroundColor: backgroundColor,
      textColor: textColor,
      borderColor: borderColor,
      duration: duration,
      position: position,
      horizontalMargin: horizontalMargin,
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      maxWidth: maxWidth,
      borderRadius: borderRadius,
      padding: padding,
      fontSize: fontSize,
      fontWeight: fontWeight,
      lineHeight: lineHeight,
      maxLines: maxLines,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      enableAnimation: enableAnimation,
      animationDuration: animationDuration,
      animationCurve: animationCurve,
    );
  }

  /// 失败提示。
  static void error(
    BuildContext context,
    String message, {
    IconData? icon = Icons.error_outline_rounded,
    Color iconColor = const Color(0xFFFF6B6B),
    Color iconBackgroundColor = defaultIconBackgroundColor,
    double iconSize = 18,
    double iconContainerSize = 32,
    bool showIcon = true,
    Color backgroundColor = defaultBackgroundColor,
    Color textColor = defaultTextColor,
    Color borderColor = defaultBorderColor,
    Duration duration = defaultDuration,
    KohaneToastPosition position = KohaneToastPosition.bottom,
    double horizontalMargin = 24,
    double topOffset = 36,
    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,
    double maxWidth = 420,
    double borderRadius = 18,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    double lineHeight = 1.3,
    int maxLines = 2,
    double borderWidth = 0.8,
    List<BoxShadow>? boxShadow,
    bool enableAnimation = true,
    Duration animationDuration = defaultAnimationDuration,
    Curve animationCurve = Curves.easeOutCubic,
  }) {
    show(
      context,
      message: message,
      icon: icon,
      iconColor: iconColor,
      iconBackgroundColor: iconBackgroundColor,
      iconSize: iconSize,
      iconContainerSize: iconContainerSize,
      showIcon: showIcon,
      backgroundColor: backgroundColor,
      textColor: textColor,
      borderColor: borderColor,
      duration: duration,
      position: position,
      horizontalMargin: horizontalMargin,
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      maxWidth: maxWidth,
      borderRadius: borderRadius,
      padding: padding,
      fontSize: fontSize,
      fontWeight: fontWeight,
      lineHeight: lineHeight,
      maxLines: maxLines,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      enableAnimation: enableAnimation,
      animationDuration: animationDuration,
      animationCurve: animationCurve,
    );

    if (!kReleaseMode) {
      debugPrint(message);
    }
  }

  /// 警告提示。
  static void warning(
    BuildContext context,
    String message, {
    IconData? icon = Icons.warning_amber_rounded,
    Color iconColor = const Color(0xFFFFD166),
    Color iconBackgroundColor = defaultIconBackgroundColor,
    double iconSize = 18,
    double iconContainerSize = 32,
    bool showIcon = true,
    Color backgroundColor = defaultBackgroundColor,
    Color textColor = defaultTextColor,
    Color borderColor = defaultBorderColor,
    Duration duration = defaultDuration,
    KohaneToastPosition position = KohaneToastPosition.bottom,
    double horizontalMargin = 24,
    double topOffset = 36,
    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,
    double maxWidth = 420,
    double borderRadius = 18,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    double lineHeight = 1.3,
    int maxLines = 2,
    double borderWidth = 0.8,
    List<BoxShadow>? boxShadow,
    bool enableAnimation = true,
    Duration animationDuration = defaultAnimationDuration,
    Curve animationCurve = Curves.easeOutCubic,
  }) {
    show(
      context,
      message: message,
      icon: icon,
      iconColor: iconColor,
      iconBackgroundColor: iconBackgroundColor,
      iconSize: iconSize,
      iconContainerSize: iconContainerSize,
      showIcon: showIcon,
      backgroundColor: backgroundColor,
      textColor: textColor,
      borderColor: borderColor,
      duration: duration,
      position: position,
      horizontalMargin: horizontalMargin,
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      maxWidth: maxWidth,
      borderRadius: borderRadius,
      padding: padding,
      fontSize: fontSize,
      fontWeight: fontWeight,
      lineHeight: lineHeight,
      maxLines: maxLines,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      enableAnimation: enableAnimation,
      animationDuration: animationDuration,
      animationCurve: animationCurve,
    );
  }

  /// 信息提示。
  static void info(
    BuildContext context,
    String message, {
    IconData? icon = Icons.info_outline_rounded,
    Color iconColor = const Color(0xFF74B9FF),
    Color iconBackgroundColor = defaultIconBackgroundColor,
    double iconSize = 18,
    double iconContainerSize = 32,
    bool showIcon = true,
    Color backgroundColor = defaultBackgroundColor,
    Color textColor = defaultTextColor,
    Color borderColor = defaultBorderColor,
    Duration duration = defaultDuration,
    KohaneToastPosition position = KohaneToastPosition.bottom,
    double horizontalMargin = 24,
    double topOffset = 36,
    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,
    double maxWidth = 420,
    double borderRadius = 18,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    double lineHeight = 1.3,
    int maxLines = 2,
    double borderWidth = 0.8,
    List<BoxShadow>? boxShadow,
    bool enableAnimation = true,
    Duration animationDuration = defaultAnimationDuration,
    Curve animationCurve = Curves.easeOutCubic,
  }) {
    show(
      context,
      message: message,
      icon: icon,
      iconColor: iconColor,
      iconBackgroundColor: iconBackgroundColor,
      iconSize: iconSize,
      iconContainerSize: iconContainerSize,
      showIcon: showIcon,
      backgroundColor: backgroundColor,
      textColor: textColor,
      borderColor: borderColor,
      duration: duration,
      position: position,
      horizontalMargin: horizontalMargin,
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      maxWidth: maxWidth,
      borderRadius: borderRadius,
      padding: padding,
      fontSize: fontSize,
      fontWeight: fontWeight,
      lineHeight: lineHeight,
      maxLines: maxLines,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      enableAnimation: enableAnimation,
      animationDuration: animationDuration,
      animationCurve: animationCurve,
    );
  }

  /// 收藏提示。
  ///
  /// [added] = true：添加收藏
  /// [added] = false：取消收藏
  static void favorite(
    BuildContext context,
    String message, {
    required bool added,
    IconData? icon,
    Color? iconColor,
    Color addedIconColor = const Color(0xFFFF6B81),
    Color removedIconColor = const Color(0xFFB2BEC3),
    Color iconBackgroundColor = defaultIconBackgroundColor,
    double iconSize = 18,
    double iconContainerSize = 32,
    bool showIcon = true,
    Color backgroundColor = defaultBackgroundColor,
    Color textColor = defaultTextColor,
    Color borderColor = defaultBorderColor,
    Duration duration = defaultDuration,
    KohaneToastPosition position = KohaneToastPosition.bottom,
    double horizontalMargin = 24,
    double topOffset = 36,
    // 贴底时在导航条/圆盘占用之上再额外抬高；导航占用由 KohaneBottomInset 自动算。
    double bottomOffset = 0,
    double maxWidth = 420,
    double borderRadius = 18,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 10,
    ),
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    double lineHeight = 1.3,
    int maxLines = 2,
    double borderWidth = 0.8,
    List<BoxShadow>? boxShadow,
    bool enableAnimation = true,
    Duration animationDuration = defaultAnimationDuration,
    Curve animationCurve = Curves.easeOutCubic,
  }) {
    show(
      context,
      message: message,
      icon:
          icon ?? (added ? Icons.favorite_rounded : Icons.heart_broken_rounded),
      iconColor: iconColor ?? (added ? addedIconColor : removedIconColor),
      iconBackgroundColor: iconBackgroundColor,
      iconSize: iconSize,
      iconContainerSize: iconContainerSize,
      showIcon: showIcon,
      backgroundColor: backgroundColor,
      textColor: textColor,
      borderColor: borderColor,
      duration: duration,
      position: position,
      horizontalMargin: horizontalMargin,
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      maxWidth: maxWidth,
      borderRadius: borderRadius,
      padding: padding,
      fontSize: fontSize,
      fontWeight: fontWeight,
      lineHeight: lineHeight,
      maxLines: maxLines,
      borderWidth: borderWidth,
      boxShadow: boxShadow,
      enableAnimation: enableAnimation,
      animationDuration: animationDuration,
      animationCurve: animationCurve,
    );
  }

  // ============================================================
  // 手动关闭
  // ============================================================

  static void dismiss() {
    _removeCurrent();
  }

  // ============================================================
  // 内部方法
  // ============================================================

  static void _removeCurrent() {
    _timer?.cancel();
    _timer = null;

    _currentEntry?.remove();
    _currentEntry = null;
  }
}

/// Toast UI。
class _KohaneToastView extends StatefulWidget {
  const _KohaneToastView({
    required this.message,

    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
    required this.iconSize,
    required this.iconContainerSize,
    required this.showIcon,

    required this.backgroundColor,
    required this.textColor,
    required this.borderColor,

    required this.position,

    required this.horizontalMargin,
    required this.topOffset,
    required this.bottomOffset,

    required this.maxWidth,
    required this.borderRadius,
    required this.padding,

    required this.fontSize,
    required this.fontWeight,
    required this.lineHeight,
    required this.maxLines,

    required this.borderWidth,

    required this.boxShadow,

    required this.enableAnimation,
    required this.animationDuration,
    required this.animationCurve,
  });

  final String message;

  final IconData? icon;
  final Color iconColor;
  final Color iconBackgroundColor;
  final double iconSize;
  final double iconContainerSize;
  final bool showIcon;

  final Color backgroundColor;
  final Color textColor;
  final Color borderColor;

  final KohaneToastPosition position;

  final double horizontalMargin;
  final double topOffset;
  final double bottomOffset;

  final double maxWidth;
  final double borderRadius;
  final EdgeInsets padding;

  final double fontSize;
  final FontWeight fontWeight;
  final double lineHeight;
  final int maxLines;

  final double borderWidth;

  final List<BoxShadow>? boxShadow;

  final bool enableAnimation;
  final Duration animationDuration;
  final Curve animationCurve;

  @override
  State<_KohaneToastView> createState() => _KohaneToastViewState();
}

class _KohaneToastViewState extends State<_KohaneToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _opacity;

  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
      reverseDuration: widget.animationDuration,
    );

    _opacity = CurvedAnimation(
      parent: _controller,
      curve: widget.animationCurve,
      reverseCurve: Curves.easeIn,
    );

    _slide = Tween<Offset>(begin: const Offset(0, 0.18), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _controller, curve: widget.animationCurve),
        );

    if (widget.enableAnimation) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    // ============================================================
    // Toast 本体
    // ============================================================

    final toastContent = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: widget.borderColor,
                width: widget.borderWidth,
              ),
              boxShadow:
                  widget.boxShadow ??
                  [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.22),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showIcon && widget.icon != null) ...[
                  Container(
                    width: widget.iconContainerSize,
                    height: widget.iconContainerSize,
                    decoration: BoxDecoration(
                      color: widget.iconBackgroundColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.icon,
                      size: widget.iconSize,
                      color: widget.iconColor,
                    ),
                  ),
                  const SizedBox(width: 11),
                ],
                Flexible(
                  child: Text(
                    widget.message,
                    maxLines: widget.maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.textColor,
                      fontSize: widget.fontSize,
                      fontWeight: widget.fontWeight,
                      height: widget.lineHeight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // ============================================================
    // 动画内容
    //
    // 注意：
    //
    // Positioned 必须直接作为 Overlay / Stack 的子组件。
    //
    // 所以这里不能：
    //
    // FadeTransition
    //   └── Positioned
    //
    // 而应该：
    //
    // Positioned
    //   └── FadeTransition
    //       └── SlideTransition
    //
    // ============================================================

    Widget animatedContent = toastContent;

    if (widget.enableAnimation) {
      animatedContent = FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _slide, child: toastContent),
      );
    }

    // ============================================================
    // Top
    // ============================================================

    if (widget.position == KohaneToastPosition.top) {
      return Positioned(
        left: widget.horizontalMargin,
        right: widget.horizontalMargin,
        top: mediaQuery.padding.top + widget.topOffset,
        child: animatedContent,
      );
    }

    // ============================================================
    // Center
    // ============================================================

    if (widget.position == KohaneToastPosition.center) {
      return Positioned.fill(child: Center(child: animatedContent));
    }

    // ============================================================
    // Bottom
    // ============================================================
    //
    // 底部留白：优先用导航条/圆盘占用高度（KohaneBottomInset），
    // 再叠加调用方传入的 bottomOffset；无 Provider 时回退安全区。

    double bottomPad = mediaQuery.padding.bottom + widget.bottomOffset;

    try {
      final width = MediaQuery.sizeOf(context).width;
      final navInset = ProviderScope.containerOf(context).read(
        kohaneBottomInsetProvider(width),
      );
      bottomPad = navInset + widget.bottomOffset;
    } catch (_) {
      // Overlay 外或无 ProviderScope：保持安全区回退。
    }

    return Positioned(
      left: widget.horizontalMargin,
      right: widget.horizontalMargin,
      bottom: bottomPad,
      child: animatedContent,
    );
  }
}
