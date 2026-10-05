import 'dart:ui';

import 'package:flutter/material.dart';

/// 底部导航项配置模型
class FloatingBottomNavItem {
  /// 默认图标
  final IconData icon;

  /// 选中状态下的图标（可选，若未指定则使用 [icon]）
  final IconData? activeIcon;

  /// 描述标签（用于 Semantic / Tooltip 等提示）
  final String? label;

  const FloatingBottomNavItem({
    required this.icon,
    this.activeIcon,
    this.label,
  });
}

/// 生产级通用悬浮毛玻璃胶囊导航栏
/// 注意：
///     1. 使用时，子页面的 saveArea:bottom 设置为false
///     2. 包裹这个组件的页面 Scaffold：extendBody 设置为true,
/// 
/// 支持：
/// - 自定义毛玻璃模糊度、颜色及圆角
/// - 动态配置多个底部 Tab 导航项
/// - 顶部凸起中央组件（默认内置通用唱片/音乐播放态动画）
/// - 挤压/点击弹性交互动画
class KohaneFloatingBottomBar extends StatefulWidget {
  /// 当前选中索引
  final int selectedIndex;

  /// 导航项配置列表
  final List<FloatingBottomNavItem> items;

  /// Tab 切换回调
  final ValueChanged<int> onTap;

  /// 中央唱片组件：是否正在播放
  final bool isPlaying;

  /// 中央唱片组件：当前播放进度 (0.0 ~ 1.0)
  final double progress;

  /// 中央唱片组件：进度条已播放部分颜色，默认 Colors.black.withOpacity(0.6)
  final Color? progressColor;

  /// 中央唱片组件：进度条未播放底色，默认 Colors.black12
  final Color? progressBackgroundColor;

  /// 中央唱片组件：点击回调
  final VoidCallback? onCenterTap;

  /// 中央唱片组件：封面 Widget (若为 null，则显示默认占位图标)
  final Widget? centerArtwork;

  /// 是否完全自定义中央凸起组件。若指定此参数，将忽略 [isPlaying]、[progress]、[centerArtwork] 等默认唱片参数。
  final Widget? customCenterWidget;

  /// 导航栏高度，默认 64.0
  final double height;

  /// 中央组件突出顶部的偏移距离，默认 -14.0
  final double centerTopOffset;

  /// 中央组件尺寸，默认 70.0
  final double centerSize;

  /// 中央占位宽度（用于分隔左右两边的 NavItem），默认 58.0
  final double centerSpacing;

  /// 底部导航栏的外边距
  final EdgeInsetsGeometry margin;

  /// 导航栏内边距
  final EdgeInsetsGeometry padding;

  /// 背景毛玻璃 Blur Sigma X
  final double blurSigmaX;

  /// 背景毛玻璃 Blur Sigma Y
  final double blurSigmaY;

  /// 胶囊背景颜色
  final Color backgroundColor;

  /// 胶囊边框颜色
  final Color borderColor;

  /// 选中图标颜色
  final Color? activeColor;

  /// 未选中图标颜色
  final Color? inactiveColor;

  /// 选中图标背景块颜色
  final Color? activeBackgroundColor;

  /// 导航项动画类型
  final NavItemAnimType animType;

  const KohaneFloatingBottomBar({
    super.key,
    required this.selectedIndex,
    required this.items,
    required this.onTap,
    this.isPlaying = false,
    this.progress = 0.0,
    this.progressColor,
    this.progressBackgroundColor,
    this.onCenterTap,
    this.centerArtwork,
    this.customCenterWidget,
    this.height = 64.0,
    this.centerTopOffset = -14.0,
    this.centerSize = 70.0,
    this.centerSpacing = 58.0,
    this.margin = const EdgeInsets.only(left: 16, right: 16, bottom: 12),
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
    this.blurSigmaX = 12.0,
    this.blurSigmaY = 12.0,
    this.backgroundColor = const Color(
      0xA6FFFFFF,
    ), // Colors.white.withOpacity(0.65)
    this.borderColor = const Color(0xCCFFFFFF), // Colors.white.withOpacity(0.8)
    this.activeColor = const Color(0xFF4A6572),
    this.inactiveColor = Colors.black45,
    this.activeBackgroundColor,
    this.animType = NavItemAnimType.expandAndSqueeze,
  }) : assert(items.length >= 2, 'items 必须至少包含 2 项');

  @override
  State<KohaneFloatingBottomBar> createState() =>
      _CustomFloatingBottomBarState();
}

class _CustomFloatingBottomBarState extends State<KohaneFloatingBottomBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _squeezeController;
  late Animation<double> _barScaleAnimation;
  late Animation<double> _itemExpandAnimation;

  @override
  void initState() {
    super.initState();
    _squeezeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _barScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.015,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.015,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 65,
      ),
    ]).animate(_squeezeController);

    _itemExpandAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInQuint)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 55,
      ),
    ]).animate(_squeezeController);
  }

  @override
  void didUpdateWidget(covariant KohaneFloatingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _squeezeController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _squeezeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(widget.height / 2);

    return Material(
        type: MaterialType.transparency,
      color: Colors.transparent,
      child: Padding(
        padding: widget.margin,
        child: AnimatedBuilder(
          animation: _barScaleAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _barScaleAnimation.value,
              child: SizedBox(
                height: widget.height,
                child: Stack(
                  clipBehavior: Clip.none, // 允许顶层中央组件超出顶部边界
                  alignment: Alignment.center,
                  children: [
                    // 1. 底层胶囊导航栏
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: borderRadius,
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: widget.blurSigmaX,
                            sigmaY: widget.blurSigmaY,
                          ),
                          child: Container(
                            padding: widget.padding,
                            decoration: BoxDecoration(
                              color: widget.backgroundColor,
                              borderRadius: borderRadius,
                              border: Border.all(
                                color: widget.borderColor,
                                width: 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: _buildNavItems(),
                            ),
                          ),
                        ),
                      ),
                    ),
      
                    // 2. 顶层中央凸起组件（默认唱片，也可完全自定义）
                    Positioned(
                      top: widget.centerTopOffset,
                      child:
                          widget.customCenterWidget ??
                          RotatingAlbumDisk(
                            size: widget.centerSize,
                            isPlaying: widget.isPlaying,
                            progress: widget.progress,
                            progressColor:
                                widget.progressColor ??
                                Colors.black.withOpacity(0.6),
                            progressBackgroundColor:
                                widget.progressBackgroundColor ?? Colors.black12,
                            artwork: widget.centerArtwork,
                            onTap: widget.onCenterTap,
                          ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 动态渲染导航项，并自动在中间注入唱片占位空间
  List<Widget> _buildNavItems() {
    final List<Widget> navList = [];
    final totalItems = widget.items.length;
    final halfLength = (totalItems / 2).ceil();

    for (int i = 0; i < totalItems; i++) {
      // 在正中间位置插入占位宽度
      if (i == halfLength) {
        navList.add(SizedBox(width: widget.centerSpacing));
      }

      final item = widget.items[i];
      final isSelected = widget.selectedIndex == i;
      final iconData = (isSelected && item.activeIcon != null)
          ? item.activeIcon!
          : item.icon;

      navList.add(
        CoolAnimatedNavItem(
          icon: iconData,
          isSelected: isSelected,
          animType: widget.animType,
          expandAnimation: _itemExpandAnimation,
          activeColor: widget.activeColor ?? const Color(0xFF4A6572),
          inactiveColor: widget.inactiveColor ?? Colors.black45,
          activeBackgroundColor: widget.activeBackgroundColor,
          onTap: () => widget.onTap(i),
        ),
      );
    }

    return navList;
  }
}

/// 生产级通用旋转唱片组件
///
/// 支持进度条展示、自动旋转、自定义封面 Widget 以及点击响应。
class RotatingAlbumDisk extends StatefulWidget {
  /// 唱片组件的总尺寸 (包含进度环)
  final double size;

  /// 是否正在播放 (控制唱片旋转动画)
  final bool isPlaying;

  /// 当前播放进度 (0.0 ~ 1.0)
  final double progress;

  /// 进度条颜色
  final Color progressColor;

  /// 进度条背景颜色
  final Color progressBackgroundColor;

  /// 进度条线宽
  final double strokeWidth;

  /// 唱片旋转一圈所需的时间，默认 12 秒
  final Duration rotationDuration;

  /// 自定义封面 Widget (如 Image、QueryArtworkWidget、FadeInImage 等)
  /// 如果为 null，将默认显示 [placeholder]
  final Widget? artwork;

  /// 占位 Widget，在 [artwork] 为 null 时显示
  final Widget? placeholder;

  /// 点击回调
  final VoidCallback? onTap;

  const RotatingAlbumDisk({
    super.key,
    this.size = 70.0,
    required this.isPlaying,
    required this.progress,
    this.progressColor = const Color(0x99000000),
    this.progressBackgroundColor = Colors.black12,
    this.strokeWidth = 2.5,
    this.rotationDuration = const Duration(seconds: 12),
    this.artwork,
    this.placeholder,
    this.onTap,
  });

  @override
  State<RotatingAlbumDisk> createState() => _RotatingAlbumDiskState();
}

class _RotatingAlbumDiskState extends State<RotatingAlbumDisk>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.rotationDuration,
    );

    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant RotatingAlbumDisk oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.rotationDuration != oldWidget.rotationDuration) {
      _controller.duration = widget.rotationDuration;
    }

    // 监听播放状态切换旋转/暂停
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _controller.repeat();
      } else {
        _controller.stop();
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
    final innerDiskSize = widget.size - (widget.strokeWidth * 2) - 2;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. 动态圆环进度条
          SizedBox(
            width: widget.size,
            height: widget.size,
            child: CircularProgressIndicator(
              value: widget.progress.clamp(0.0, 1.0),
              strokeWidth: widget.strokeWidth,
              color: widget.progressColor,
              backgroundColor: widget.progressBackgroundColor,
            ),
          ),

          // 2. 旋转唱片封面
          RotationTransition(
            turns: _controller,
            child: Container(
              width: innerDiskSize,
              height: innerDiskSize,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black87,
              ),
              child: ClipOval(
                child: widget.artwork ?? _buildDefaultPlaceholder(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 默认占位图
  Widget _buildDefaultPlaceholder() {
    return widget.placeholder ??
        Container(
          color: Colors.grey.shade800,
          child: const Icon(Icons.music_note_rounded, color: Colors.white70),
        );
  }
}

/// 动画效果类型
enum NavItemAnimType {
  /// 方案 1：弹性 Q 弹缩放 (Elastic Scale)
  scaleBounce,

  /// 方案 2：灵动微旋 + 缩放 (Rotate & Scale)
  rotateAndScale,

  /// 方案 3：呼吸发光脉冲 (Glow Pulse)
  glowPulse,

  /// 方案 4：撑开导航条的高度联动 (Expand & Squeeze)
  expandAndSqueeze,
}

/// 通用酷炫导航按钮组件
class CoolAnimatedNavItem extends StatefulWidget {
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  /// 动画类型
  final NavItemAnimType animType;

  /// 选中的图标颜色
  final Color activeColor;

  /// 未选中的图标颜色
  final Color inactiveColor;

  /// 选中时的背景颜色
  final Color? activeBackgroundColor;

  /// 默认尺寸
  final double size;

  /// 用于“撑开导航条”效果的动态 Height 动画值 (由父组件传入)
  final Animation<double>? expandAnimation;

  const CoolAnimatedNavItem({
    super.key,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    this.animType = NavItemAnimType.scaleBounce,
    this.activeColor = const Color(0xFF4A6572),
    this.inactiveColor = Colors.black45,
    this.activeBackgroundColor,
    this.size = 48.0,
    this.expandAnimation,
  });

  @override
  State<CoolAnimatedNavItem> createState() => _CoolAnimatedNavItemState();
}

class _CoolAnimatedNavItemState extends State<CoolAnimatedNavItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.22), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.22, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
  }

  @override
  void didUpdateWidget(covariant CoolAnimatedNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected &&
        !oldWidget.isSelected &&
        widget.animType != NavItemAnimType.expandAndSqueeze) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeBg =
        widget.activeBackgroundColor ?? Colors.white.withOpacity(0.85);

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Center(child: _buildAnimatedContent(activeBg)),
    );
  }

  Widget _buildAnimatedContent(Color activeBg) {
    switch (widget.animType) {
      // ----------------------------------------------------
      // 4. 撑开导航条的高度联动 (Expand & Squeeze)
      // ----------------------------------------------------
      case NavItemAnimType.expandAndSqueeze:
        if (widget.expandAnimation != null && widget.isSelected) {
          return AnimatedBuilder(
            animation: widget.expandAnimation!,
            builder: (context, child) {
              final currentHeight =
                  widget.size + (16.0 * widget.expandAnimation!.value);

              return Container(
                width: currentHeight,
                height: currentHeight,
                decoration: BoxDecoration(
                  color: activeBg,
                  borderRadius: BorderRadius.circular(currentHeight / 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(
                        0.12 * widget.expandAnimation!.value,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  widget.icon,
                  size: 24 + (6.0 * widget.expandAnimation!.value),
                  color: widget.activeColor,
                ),
              );
            },
          );
        }

        // 非选中状态或动画结束后的默认样式
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: widget.isSelected ? widget.size : widget.size - 6,
          height: widget.isSelected ? widget.size : widget.size - 6,
          decoration: BoxDecoration(
            color: widget.isSelected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(widget.size / 2),
          ),
          child: Icon(
            widget.icon,
            size: 24,
            color: widget.isSelected
                ? widget.activeColor
                : widget.inactiveColor,
          ),
        );

      case NavItemAnimType.scaleBounce:
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          width: widget.isSelected ? widget.size : widget.size - 6,
          height: widget.isSelected ? widget.size : widget.size - 6,
          decoration: BoxDecoration(
            color: widget.isSelected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(widget.size / 2),
            boxShadow: widget.isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Icon(
              widget.icon,
              size: 24,
              color: widget.isSelected
                  ? widget.activeColor
                  : widget.inactiveColor,
            ),
          ),
        );

      case NavItemAnimType.rotateAndScale:
        return AnimatedScale(
          scale: widget.isSelected ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutBack,
          child: AnimatedRotation(
            turns: widget.isSelected ? -0.04 : 0.0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: widget.size - 4,
              height: widget.size - 4,
              decoration: BoxDecoration(
                color: widget.isSelected ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(widget.size / 2),
              ),
              child: Icon(
                widget.icon,
                size: 24,
                color: widget.isSelected
                    ? widget.activeColor
                    : widget.inactiveColor,
              ),
            ),
          ),
        );

      case NavItemAnimType.glowPulse:
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          width: widget.size - 4,
          height: widget.size - 4,
          decoration: BoxDecoration(
            color: widget.isSelected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(widget.size / 2),
            boxShadow: widget.isSelected
                ? [
                    BoxShadow(
                      color: widget.activeColor.withOpacity(0.35),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : [],
          ),
          child: Icon(
            widget.icon,
            size: 24,
            color: widget.isSelected
                ? widget.activeColor
                : widget.inactiveColor,
          ),
        );
    }
  }
}
