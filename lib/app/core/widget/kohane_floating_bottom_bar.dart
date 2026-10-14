import 'dart:math' as math;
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

  /// 指示器滑动动画时长（从旧 Tab 滑到新 Tab 的总时长），默认 320ms
  final Duration slideAnimationDuration;

  /// 指示器滑动曲线，默认 Curves.easeOutCubic（先快后刹车）
  final Curve slideCurve;

  /// 选中指示器的最大宽度（也是基础宽度，呼吸时按 [indicatorStretchWidthFactor] 膨胀），默认 56.0。
  ///
  /// 实际宽度会自动限制在 Tab 等分宽度内并留 8px 安全边距，
  /// 避免指示器与中央唱片或其他 Tab 相碰。
  final double indicatorMaxWidth;

  /// 呼吸期间指示器横向加宽的比例，默认 0.15（即最多拉宽 15%）
  final double indicatorStretchWidthFactor;

  /// 呼吸时指示器纵向鼓出的高度，默认 16.0（基础高度 48 + 16 = 峰值 64）
  final double indicatorExpandExtent;

  /// 选中图标随呼吸放大的增量，默认 6.0（基础 24 + 6 = 峰值 30）
  final double iconExpandSize;

  /// 中央唱片：时钟秒针颜色（透传给 RotatingAlbumDisk.handColor）
  final Color? secondHandColor;

  /// 中央唱片：秒针已走过扇形区域的高透明度颜色
  /// （透传给 RotatingAlbumDisk.sweepColor）
  final Color? sweepColor;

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
    this.slideAnimationDuration = const Duration(milliseconds: 320),
    this.slideCurve = Curves.easeOutCubic,
    this.indicatorMaxWidth = 56.0,
    this.indicatorStretchWidthFactor = 0.15,
    this.indicatorExpandExtent = 16.0,
    this.iconExpandSize = 6.0,
    this.secondHandColor,
    this.sweepColor,
  }) : assert(items.length >= 2, 'items 必须至少包含 2 项');

  @override
  State<KohaneFloatingBottomBar> createState() =>
      _CustomFloatingBottomBarState();
}

// 注意：这里使用 TickerProviderStateMixin（而不是 SingleTickerProviderStateMixin），
// 因为状态类中同时存在 _squeezeController 与 _slideController 两个 AnimationController。
class _CustomFloatingBottomBarState extends State<KohaneFloatingBottomBar>
    with TickerProviderStateMixin {
  late AnimationController _squeezeController;
  late AnimationController _slideController;
  late Animation<double> _barScaleAnimation;
  late Animation<double> _itemExpandAnimation;
  late Animation<double> _slideAnimation;

  /// 滑动起始索引（用于位置插值）。
  ///
  /// 每次 selectedIndex 变化时先记录旧值，
  /// 指示器从旧位置插值到新位置。
  int _previousIndex = 0;

  @override
  void initState() {
    super.initState();
    _previousIndex = widget.selectedIndex;

    _squeezeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    // 指示器滑动控制器：
    // 与挤压共用时长，保证“一边滑动一边呼吸”的节奏一致。
    _slideController = AnimationController(
      vsync: this,
      duration: widget.slideAnimationDuration,
    );

    // 位置进度：0.0 = 旧 Tab，1.0 = 新 Tab。
    // 默认 easeOutCubic 提供“先快后刹”的滑动手感。
    _slideAnimation = CurveTween(
      curve: widget.slideCurve,
    ).animate(_slideController);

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
    ]).animate(_slideController);
  }

  @override
  void didUpdateWidget(covariant KohaneFloatingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 调用方热更新参数时同步到控制器 / 曲线
    if (oldWidget.slideAnimationDuration != widget.slideAnimationDuration) {
      _slideController.duration = widget.slideAnimationDuration;
    }
    if (oldWidget.slideCurve != widget.slideCurve) {
      _slideAnimation = CurveTween(
        curve: widget.slideCurve,
      ).animate(_slideController);
    }

    if (oldWidget.selectedIndex != widget.selectedIndex) {
      // 记录滑动起点，并同时启动：
      // 1. 导航条整体挤压反馈（_squeezeController）
      // 2. 指示器滑动 + 呼吸（_slideController）
      //
      // 起点下标按新列表长度收敛：
      // 可见 Tab 数量减少时（例如导航配置从 4 个改为 2 个），
      // 旧下标可能超出新列表范围。
      _previousIndex = oldWidget.selectedIndex
          .clamp(0, widget.items.length - 1)
          .toInt();
      _squeezeController.forward(from: 0.0);
      _slideController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _squeezeController.dispose();
    _slideController.dispose();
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
                            // 方案二（expandAndSqueeze）：滑动指示器布局。
                            // 其他动画类型保持旧的逐 Item 布局。
                            child:
                                widget.animType ==
                                    NavItemAnimType.expandAndSqueeze
                                ? _buildSlidingNavItems()
                                : Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceAround,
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
                                widget.progressBackgroundColor ??
                                Colors.black12,
                            artwork: widget.centerArtwork,
                            onTap: widget.onCenterTap,
                            handColor: widget.secondHandColor,
                            sweepColor: widget.sweepColor,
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

  /// 方案二：滑动 + 挤压联动的导航布局。
  ///
  /// 结构为两层 Stack：
  /// - 底层：等宽的图标 Row（透明背景，负责点击与图标着色）
  /// - 顶层：一个“呼吸”的选中胶囊指示器，通过位置插值
  ///   从旧 Tab 平滑滑动到新 Tab。
  ///
  /// 图标与指示器宽度都按等分宽度计算，
  /// 因此指示器中心始终与对应 Tab 的图标中心对齐。
  Widget _buildSlidingNavItems() {
    final totalItems = widget.items.length;
    final halfLength = (totalItems / 2).ceil();

    return LayoutBuilder(
      builder: (context, constraints) {
        // 计算每个 Tab 的等分宽度：
        // 总宽度减去中央唱片占位（centerSpacing）后平均分配。
        final itemWidth =
            (constraints.maxWidth - widget.centerSpacing) / totalItems;

        // 第 i 个 Tab 的左边缘坐标。
        //
        // 中央占位插在 index == halfLength 的位置，
        // 因此右半部分的 Tab 需要额外偏移 centerSpacing。
        double leftOf(int index) {
          return index * itemWidth +
              (index >= halfLength ? widget.centerSpacing : 0.0);
        }

        // 第 i 个 Tab 的图标中心 X 坐标。
        //
        // 指示器以图标中心为锚点做对称呼吸，
        // 保证膨胀时不会单边冲向中央唱片。
        double centerOf(int index) {
          return leftOf(index) + itemWidth / 2;
        }

        final activeBg =
            widget.activeBackgroundColor ?? Colors.white.withOpacity(0.85);
        final activeColor = widget.activeColor ?? const Color(0xFF4A6572);
        final inactiveColor = widget.inactiveColor ?? Colors.black45;

        return AnimatedBuilder(
          animation: _slideController,
          builder: (context, child) {
            // 位置插值进度：0.0 = 旧 Tab，1.0 = 新 Tab。
            final t = _slideAnimation.value;
            // 呼吸（挤压）因子：0.0 -> 1.0 -> 0.0。
            final stretch = _itemExpandAnimation.value;

            // 指示器中心点：旧 Tab 图标中心 -> 新 Tab 图标中心。
            final indicatorCenterX = lerpDouble(
              centerOf(_previousIndex),
              centerOf(widget.selectedIndex),
              t,
            )!;

            // 呼吸期间指示器以中心为锚点对称加宽，
            // 模拟“甩过去时拉长”，同时不会偏向任何一侧。
            //
            // 宽度上限 = Tab 等分宽度 - 8px 安全边距，
            // 保证指示器与中央唱片之间始终留有间隙。
            final indicatorWidth = math.min(
              widget.indicatorMaxWidth *
                  (1 + widget.indicatorStretchWidthFactor * stretch),
              itemWidth - 8.0,
            );
            final indicatorHeight =
                48.0 + widget.indicatorExpandExtent * stretch;

            // 以中心锚点换算出左边缘坐标。
            final indicatorLeft = indicatorCenterX - indicatorWidth / 2;

            return Stack(
              children: [
                // ------- 顶层：滑动 + 呼吸的选中指示器 -------
                Positioned(
                  left: indicatorLeft,
                  top: (constraints.maxHeight - indicatorHeight) / 2,
                  child: Container(
                    width: indicatorWidth,
                    height: indicatorHeight,
                    decoration: BoxDecoration(
                      color: activeBg,
                      borderRadius: BorderRadius.circular(indicatorHeight / 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.12 * stretch),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                ),

                // ------- 底层：等宽图标 Row（点击 + 着色） -------
                Row(
                  children: [
                    for (int i = 0; i < totalItems; i++) ...[
                      // 中央唱片占位。
                      if (i == halfLength)
                        SizedBox(width: widget.centerSpacing),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onTap(i),
                          child: SizedBox(
                            height: constraints.maxHeight,
                            child: Icon(
                              (i == widget.selectedIndex &&
                                      widget.items[i].activeIcon != null)
                                  ? widget.items[i].activeIcon!
                                  : widget.items[i].icon,
                              size:
                                  24 +
                                  (i == widget.selectedIndex
                                      ? widget.iconExpandSize * stretch
                                      : 0.0),
                              color: i == widget.selectedIndex
                                  ? activeColor
                                  : inactiveColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        );
      },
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

  /// 光碟中心黑色圆盘的直径占封面直径的比例，默认 0.30
  final double centerHubRatio;

  /// 中心透明孔的直径占黑盘直径的比例，默认 0.24
  ///
  /// 孔为全透明，透出封面图背后的背景。
  final double centerHoleRatio;

  /// 中心黑盘颜色，默认纯黑
  final Color hubColor;

  /// 中心黑盘外层的多层投影，营造 CD 轮毂的立体悬浮感
  final List<BoxShadow> hubShadows;

  /// 进度圆环外层的多层投影，营造唱片悬浮于导航条之上的立体感
  ///
  /// 注意：进度显示已改为时钟秒针（见 [handColor] / [sweepColor]），
  /// 该参数仅为兼容保留，当前不影响渲染。
  final List<BoxShadow> ringShadows;

  /// 按下时整盘放大的比例，默认 1.08（松开自动带回弹缩回）
  final double pressScale;

  /// 时钟秒针颜色，默认回退到 [progressColor]
  final Color? handColor;

  /// 秒针已走过扇形区域的高透明度颜色，
  /// 默认回退到 progressColor.withOpacity(0.12)
  final Color? sweepColor;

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
    this.centerHubRatio = 0.30,
    this.centerHoleRatio = 0.24,
    this.hubColor = Colors.black,
    this.hubShadows = const [
      // 第一层：紧贴边缘的锐利投影，勾勒轮廓
      BoxShadow(color: Color(0x80000000), blurRadius: 4, spreadRadius: -1),
      // 第二层：中距离过渡投影
      BoxShadow(color: Color(0x59000000), blurRadius: 10),
      // 第三层：大范围环境投影，营造悬浮感
      BoxShadow(color: Color(0x26000000), blurRadius: 18, spreadRadius: 3),
    ],
    this.pressScale = 1.08,
    this.handColor,
    this.sweepColor,
    this.ringShadows = const [
      // 第一层：紧贴盘缘的锐利投影，勾勒轮廓
      BoxShadow(color: Color(0x66000000), blurRadius: 6, spreadRadius: -1),
      // 第二层：中距离过渡投影
      BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 3)),
      // 第三层：大范围环境投影，营造悬浮感
      BoxShadow(
        color: Color(0x1F000000),
        blurRadius: 24,
        spreadRadius: 2,
        offset: Offset(0, 6),
      ),
    ],
  });

  @override
  State<RotatingAlbumDisk> createState() => _RotatingAlbumDiskState();
}

// 注意：这里使用 TickerProviderStateMixin（而不是 SingleTickerProviderStateMixin），
// 因为状态类中同时存在旋转控制器（_controller）与点击放大控制器（_tapController）。
class _RotatingAlbumDiskState extends State<RotatingAlbumDisk>
    with TickerProviderStateMixin {
  /// 旋转控制器
  late AnimationController _controller;

  /// 点击放大控制器（按下放大、松开回弹）
  late AnimationController _tapController;
  late Animation<double> _tapScaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.rotationDuration,
    );

    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _tapScaleAnimation = Tween<double>(begin: 1.0, end: widget.pressScale)
        .animate(
          CurvedAnimation(
            parent: _tapController,
            curve: Curves.easeOutCubic,
            // 松手回弹时带回跳，模拟“按下去弹回来”的手感
            reverseCurve: Curves.easeOutBack,
          ),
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

    // 调用方热更新参数时同步点击放大幅度
    if (widget.pressScale != oldWidget.pressScale) {
      _tapScaleAnimation = Tween<double>(begin: 1.0, end: widget.pressScale)
          .animate(
            CurvedAnimation(
              parent: _tapController,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeOutBack,
            ),
          );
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
    _tapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final innerDiskSize = widget.size - (widget.strokeWidth * 2) - 2;

    // 中心黑盘与透明孔的尺寸（按封面直径比例换算）
    final hubSize = innerDiskSize * widget.centerHubRatio;
    final hubHoleSize = hubSize * widget.centerHoleRatio;

    // 秒针与扇形区域颜色（可从外部传入，未传时使用回退值）
    final handColor = widget.handColor ?? widget.progressColor;
    final sweepColor =
        widget.sweepColor ?? widget.progressColor.withOpacity(0.12);

    return GestureDetector(
      onTap: widget.onTap,
      // 按下放大、松开回弹，确认“按到了”
      onTapDown: (_) => _tapController.forward(),
      onTapUp: (_) => _tapController.reverse(),
      onTapCancel: () => _tapController.reverse(),
      behavior: HitTestBehavior.opaque,
      // 点击放大动画：作用于整盘（秒针进度 + 封面 + 中心黑盘）
      child: AnimatedBuilder(
        animation: _tapController,
        builder: (context, child) {
          return Transform.scale(scale: _tapScaleAnimation.value, child: child);
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            // （原圆环进度与圆环线阴影已移除，由时钟秒针效果替代，
            //   ringShadows / progressColor / progressBackgroundColor
            //   参数保留以兼容旧调用。）

            // 1. 旋转唱片封面
            //
            // 注意：封面与黑胶底面（black87）在正中心被一起挖出“真透明”孔
            // （与 2 的中心黑盘同心），孔内透出的是唱片背后的页面背景。
            //
            // ClipPath 必须包在 Container 外层：
            // 若只裁剪封面（子 Widget），孔内会露出容器自己的 black87 底色，
            // 而不是页面背景。
            RotationTransition(
              turns: _controller,
              child: ClipPath(
                clipper: _CenterHoleClipper(holeDiameter: hubHoleSize),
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
            ),

            // 2. 时钟秒针式进度：秒针 + 已走过的高透明扇形区域
            //
            // 秒针从 12 点方向随播放进度顺时针旋转；
            // 扇形区域覆盖在封面之上，中心黑盘之下。
            CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _SecondHandPainter(
                progress: widget.progress,
                handColor: handColor,
                sweepColor: sweepColor,
                handWidth: widget.strokeWidth,
              ),
            ),

            // 3. 光碟中心：大面积实心黑盘 + 全透明中心孔
            //
            // 黑盘用 even-odd 路径绘制（实心圆盘挖孔），
            // 孔与 1 中封面打穿的孔同心，透出唱片背后的背景；
            // 黑盘外层叠多层投影（hubShadows），营造 CD 轮毂的立体悬浮感。
            Container(
              width: hubSize,
              height: hubSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: widget.hubShadows,
              ),
              child: CustomPaint(
                painter: _CenterHubRingPainter(
                  color: widget.hubColor,
                  holeDiameter: hubHoleSize,
                ),
              ),
            ),
          ],
        ),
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

/// 时钟秒针式进度绘制器：
/// 秒针从 12 点方向随进度顺时针旋转，
/// 已走过的扇形区域用高透明度颜色填充。
class _SecondHandPainter extends CustomPainter {
  /// 当前进度 (0.0 ~ 1.0)
  final double progress;

  /// 秒针颜色
  final Color handColor;

  /// 已走过扇形区域的高透明度颜色
  final Color sweepColor;

  /// 秒针线宽
  final double handWidth;

  _SecondHandPainter({
    required this.progress,
    required this.handColor,
    required this.sweepColor,
    required this.handWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - handWidth;

    // 12 点方向为起始角（画布坐标中 -90° 指向正上方）
    final startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);

    // 1. 已走过的扇形区域（高透明度）
    if (sweepAngle > 0) {
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: radius),
          startAngle,
          sweepAngle,
          false,
        )
        ..close();
      canvas.drawPath(path, Paint()..color = sweepColor);
    }

    // 2. 秒针
    final handAngle = startAngle + sweepAngle;
    final handPaint = Paint()
      ..color = handColor
      ..strokeWidth = handWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      center,
      center + Offset(math.cos(handAngle), math.sin(handAngle)) * radius,
      handPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _SecondHandPainter oldPainter) {
    return oldPainter.progress != progress ||
        oldPainter.handColor != handColor ||
        oldPainter.sweepColor != sweepColor ||
        oldPainter.handWidth != handWidth;
  }
}

/// 封面中心打孔裁剪器：
/// 以 even-odd 规则在封面正中心挖出“真透明”圆孔，
/// 孔内透出的是封面图背后的背景，而不是封面图本身。
class _CenterHoleClipper extends CustomClipper<Path> {
  /// 孔的直径
  final double holeDiameter;

  const _CenterHoleClipper({required this.holeDiameter});

  @override
  Path getClip(Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    return Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: holeDiameter / 2))
      ..fillType = PathFillType.evenOdd;
  }

  @override
  bool shouldReclip(covariant _CenterHoleClipper oldClipper) {
    return oldClipper.holeDiameter != holeDiameter;
  }
}

/// 中心黑盘绘制器：
/// 以 even-odd 规则绘制“实心圆盘 + 中心透明孔”，
/// 孔内透出封面图背后的背景，而不是黑盘本身。
class _CenterHubRingPainter extends CustomPainter {
  /// 黑盘填充色
  final Color color;

  /// 中心透明孔的直径
  final double holeDiameter;

  _CenterHubRingPainter({required this.color, required this.holeDiameter});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = Path()
      ..addOval(Rect.fromCircle(center: center, radius: size.width / 2))
      ..addOval(Rect.fromCircle(center: center, radius: holeDiameter / 2))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CenterHubRingPainter oldPainter) {
    return oldPainter.color != color || oldPainter.holeDiameter != holeDiameter;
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
  /// 现升级为：指示器滑动 + 呼吸挤压联动。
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
      // 注意：expandAndSqueeze 已由父组件的滑动指示器布局接管，
      // 此分支仅在单独使用 CoolAnimatedNavItem 时生效。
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
