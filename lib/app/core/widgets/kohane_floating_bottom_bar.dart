import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'kohane_cover_flight.dart';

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
/// - 1 个 Tab 时只显示中央圆盘（不渲染胶囊与图标），
///   可长按拖动位置，靠近屏幕边缘自动磁力吸边
/// - 2 个 Tab 时胶囊自动收缩为内容宽度
/// - 圆盘垂直位置由唯一参数 [centerOffset] 控制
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

  /// 中央组件相对导航条顶部的垂直偏移，默认 -4.0
  ///
  /// 负值向上凸出导航条（默认突出 4），
  /// 正值向下压进导航条。
  ///
  /// 这是圆盘垂直位置的唯一参数：
  /// 多 Tab 时决定圆盘相对导航条的位置；
  /// 单 Tab（纯圆盘模式）且未拖动过时决定默认位置。
  final double centerOffset;

  /// 圆盘中心坐标（逻辑像素，相对导航条区域左上角）。
  ///
  /// 只在 [items] 只有 1 项（纯圆盘模式）时使用；
  /// null 表示未自定义（使用默认位置）。
  /// 长按拖动、吸边后通过 [onDiscPositionChanged] 回传并持久化。
  final Offset? discPosition;

  /// 是否允许长按拖动圆盘。
  ///
  /// 纯圆盘模式下由调用方开启。
  final bool discDraggable;

  /// 吸边时的露出比例，默认 0.5（圆盘露出一半）。
  ///
  /// 取值 0.1 ~ 0.9：越大露出越多，越小藏的越多。
  final double discEdgeRatio;

  /// 圆盘拖动结束（吸边完成后）的回调，由调用方持久化。
  final ValueChanged<Offset>? onDiscPositionChanged;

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

  /// 💡 胶囊外侧阴影（画在 ClipRRect 外，不被毛玻璃裁切）
  final List<BoxShadow> boxShadows;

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
    this.centerOffset = -4.0,
    this.centerSize = 70.0,
    this.discPosition,
    this.discDraggable = false,
    this.discEdgeRatio = 0.5,
    this.onDiscPositionChanged,
    this.centerSpacing = 58.0,
    this.margin = const EdgeInsets.only(left: 16, right: 16, bottom: 12),
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
    this.blurSigmaX = 12.0,
    this.blurSigmaY = 12.0,
    this.backgroundColor = const Color(
      0xA6FFFFFF,
    ), // Colors.white.withOpacity(0.65)
    this.borderColor = const Color(0xCCFFFFFF), // Colors.white.withOpacity(0.8)
    this.boxShadows = const [
      BoxShadow(
        color: Color(0x1A000000), // 约 10% 黑
        blurRadius: 12,
        offset: Offset(0, 4),
      ),
      BoxShadow(
        color: Color(0x0D000000), // 约 5% 黑，更柔的扩散
        blurRadius: 20,
        offset: Offset(0, 2),
      ),
    ],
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
  }) : assert(items.length >= 1, 'items 必须至少包含 1 项');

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

  /// 圆盘拖拽中的实时位置（null = 未在拖拽）。
  Offset? _dragDiscPosition;

  /// 拖拽起点：手指位置与圆盘中心的差值，
  /// 保证拖动手感是「抓住圆盘」而不是圆盘瞬移到手指。
  Offset _discGrabDelta = Offset.zero;

  /// Stack 的测量 Key：
  /// 把手指的全局坐标转换成导航条区域内的局部坐标，
  /// 同时提供区域宽高用于吸边计算。
  final GlobalKey _stackKey = GlobalKey();

  // ============================================================
  // 手动指针手势状态
  //
  // 不用 GestureDetector（手势竞技场会被页面滚动等
  // 其他识别器抢赢，导致点击/长按概率性失效），
  // 改用 Listener 手动处理指针事件：
  // 短点未移动 = 点击；按住不动超时 = 抓住圆盘；
  // 移动超过阈值 = 拖拽；松手 = 吸边。
  // ============================================================

  /// 当前按下的指针 id（只处理第一根手指）。
  int? _activePointer;

  /// 按下时的全局坐标（用于区分点击 / 拖拽）。
  Offset? _downGlobal;

  /// 长按计时器：到点未移动则直接进入拖拽。
  Timer? _longPressTimer;

  /// 是否已进入拖拽状态。
  bool _discDragging = false;

  /// 手动识别的长按延迟（与系统长按一致）。
  static const Duration _kLongPressDelay = Duration(milliseconds: 500);

  /// 点击/拖拽的位移阈值：
  /// 比系统 touchSlop 宽松，抗手指抖动。
  static const double _kTapSlop = 20.0;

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

    // 冷启动若持久化位置已在左下/右下角，首帧后抬高并写回。
    _scheduleCornerLiftIfNeeded(widget.discPosition);
  }

  @override
  void didUpdateWidget(covariant KohaneFloatingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 外部持久化位置变化（例如恢复默认设置）后，
    // 丢弃拖拽缓存，避免旧位置遮挡新位置；
    // 同时作废稳定矩形，避免飞行动画仍用旧坐标。
    // 若旧数据已落在左下/右下角，按吸边规则抬高并写回，避免无法再拖。
    if (oldWidget.discPosition != widget.discPosition) {
      _dragDiscPosition = null;
      KohaneDiscCoverSlot.invalidateStableRect();
      _scheduleCornerLiftIfNeeded(widget.discPosition);
    }

    // 吸边露出比例变化后，对已处于吸边状态的圆盘重新吸附：
    // 配置页修改比例时实时生效，不需要重新拖动。
    if (oldWidget.discEdgeRatio != widget.discEdgeRatio &&
        widget.discPosition != null) {
      final box = _stackRenderBox();

      if (box != null && _isNearEdge(widget.discPosition!, box.size)) {
        final reSnapped = _magnetSnap(widget.discPosition!, box.size);

        if (reSnapped != widget.discPosition) {
          // didUpdateWidget 处于构建周期，
          // 不能在这里同步修改 Provider（Riverpod 会抛异常并打断构建），
          // 延迟到当前帧构建完成后再回调。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.onDiscPositionChanged?.call(reSnapped);
            }
          });
        }
      }
    }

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
    _longPressTimer?.cancel();

    _squeezeController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(widget.height / 2);

    final int itemCount = widget.items.length;

    // 只有 1 个 Tab：不渲染胶囊与图标，只保留中央圆盘。
    final bool discOnly = itemCount == 1;

    // 只有 2 个 Tab 时常态即为内容宽度（不占满整行）。
    // 多 Tab 常态占满可用宽；圆盘收起（barCollapse→1）时胶囊宽度
    // 收到「无盘内容宽」，与图标靠拢同步，整条导航条变窄。
    final bool shrink = itemCount == 2;

    final double peakIndicatorWidth =
        widget.indicatorMaxWidth * (1 + widget.indicatorStretchWidthFactor);
    final double contentSideInset = math.max(
      0.0,
      (peakIndicatorWidth - 28.0) / 2,
    );
    const double contentGap = 28.0;
    const double iconExtent = 28.0;

    // 纯圆盘模式下，导航条区域变为底部全宽透明区域：
    // 高度 = 导航条高度 + 圆盘直径，外边距清零，区域底边与屏幕底边对齐。
    //
    // 这样圆盘吸边后仍完整落在命中区域内
    // （Clip.none 只能让超出部分「被看见」，不能被点击），
    // 吸边露出比例相对屏幕边缘精确生效；
    // 区域里圆盘之外的部分不响应命中，页面内容仍可正常点击滑动。
    final EdgeInsetsGeometry effectiveMargin = discOnly
        ? EdgeInsets.zero
        : widget.margin;

    final double effectiveHeight = discOnly
        ? widget.height + widget.centerSize
        : widget.height;

    // 无盘时的内容宽度（图标均分靠拢后的胶囊宽）。
    final double collapsedContentWidth =
        widget.padding.horizontal +
        contentSideInset * 2 +
        itemCount * iconExtent +
        math.max(0, itemCount - 1) * contentGap;

    // 有盘时的内容宽度（2 Tab 常态用；多 Tab 常态用满宽，不走此值）。
    final double expandedContentWidth =
        widget.padding.horizontal +
        contentSideInset * 2 +
        itemCount * iconExtent +
        widget.centerSize +
        itemCount * contentGap;

    // 导航条内容（胶囊 + 中央组件）。
    // 胶囊宽度随 barCollapse：圆盘消失后整条变窄，图标靠拢不再留两侧空档。
    final Widget navStack = ValueListenableBuilder<double>(
      valueListenable: KohaneDiscCoverSlot.barCollapse,
      builder: (context, collapse, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final double maxW = constraints.maxWidth;
            // 飞回转场瞬间约束/插值可能非有限，避免 Stack 子项 width/height 为 NaN。
            if (!maxW.isFinite || maxW <= 0) {
              return const SizedBox.shrink();
            }
            final double safeCollapse =
                collapse.isFinite ? collapse : 0.0;

            // collapse=0：2 Tab 用有盘内容宽，多 Tab 用满宽
            // collapse=1：一律收到无盘内容宽
            // collapse<0：过冲，略宽于常态
            final double widthAt0 = shrink
                ? expandedContentWidth.clamp(0.0, maxW)
                : maxW;
            final double widthAt1 = collapsedContentWidth.clamp(0.0, maxW);

            // collapse 1→0：宽度从收拢到常态；collapse < 0：轻微过冲再回弹。
            final double capsuleWidth;
            if (safeCollapse <= 0) {
              final double overshoot =
                  (widget.centerSize * (0.0 - safeCollapse)).clamp(
                    0.0,
                    widget.centerSize * 0.2,
                  );
              capsuleWidth = widthAt0 + overshoot;
            } else {
              final double t = safeCollapse.clamp(0.0, 1.0);
              capsuleWidth = lerpDouble(widthAt0, widthAt1, t) ?? widthAt0;
            }
            if (!capsuleWidth.isFinite || capsuleWidth <= 0) {
              return const SizedBox.shrink();
            }

            return Stack(
              key: _stackKey,
              clipBehavior: Clip.none, // 允许顶层中央组件与过冲宽度超出边界
              alignment: Alignment.center,
              children: [
                // 1. 底层胶囊导航栏
                //
                // 1 个 Tab：不渲染（只剩圆盘）；
                // 其余：居中，宽度随 barCollapse 在「满宽/有盘内容宽」
                // 与「无盘内容宽」之间插值。
                if (!discOnly)
                  Align(
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: capsuleWidth,
                      height: widget.height,
                      child: _buildCapsule(borderRadius),
                    ),
                  ),

                // 2. 顶层中央组件
                //
                // 纯圆盘模式：自由位置、可长按拖动；
                // 其他模式：固定在导航条上（显隐走 discCoverVisible）。
                if (discOnly) _buildFreeDisc() else _buildCenterDisc(),
              ],
            );
          },
        );
      },
    );

    return Material(
      type: MaterialType.transparency,
      color: Colors.transparent,
      child: Padding(
        padding: effectiveMargin,
        child: AnimatedBuilder(
          animation: _barScaleAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _barScaleAnimation.value,
              child: SizedBox(
                height: effectiveHeight,
                // 强制占满可用宽度：
                // 纯圆盘模式下 Stack 不会再收缩成圆盘宽度，
                // 吸边与默认居中都依赖正确的区域宽度。
                width: double.infinity,
                child: navStack,
              ),
            );
          },
        ),
      ),
    );
  }

  /// 底层胶囊（毛玻璃背景 + 导航项）。
  Widget _buildCapsule(BorderRadius borderRadius) {
    // 💡 阴影放在 ClipRRect 外侧，避免被裁切；边框仍在毛玻璃容器上
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: widget.boxShadows,
      ),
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
              border: Border.all(color: widget.borderColor, width: 1.0),
            ),
            // 方案二（expandAndSqueeze）：滑动指示器布局。
            // 其他动画类型保持旧的逐 Item 布局。
            child: widget.animType == NavItemAnimType.expandAndSqueeze
                ? _buildSlidingNavItems(shrink: widget.items.length == 2)
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: _buildNavItems(),
                  ),
          ),
        ),
      ),
    );
  }

  /// 固定在导航条上的中央组件（多 Tab 模式）。
  ///
  /// 垂直位置由 [KohaneFloatingBottomBar.centerOffset] 决定。
  /// 不在此处做 scale：artworkKey 的全局矩形供飞回采样，
  /// 缩放会把 stableRect/globalRect 打成 0 导致封面飞出屏幕。
  /// 圆盘显隐只走 discCoverVisible（Opacity），槽位收起走 barCollapse。
  Widget _buildCenterDisc() {
    return Positioned(top: widget.centerOffset, child: _discContent());
  }

  /// 纯圆盘模式（1 个 Tab）下的自由圆盘。
  ///
  /// 位置优先级：
  /// 拖拽中的实时位置 > [KohaneFloatingBottomBar.discPosition] > 默认位置。
  ///
  /// 坐标全部是导航条区域内的局部坐标（左上角为原点）。
  ///
  /// 注意 1：不能用 Positioned（Positioned 必须是 Stack 的直接子节点），
  /// 这里用 Transform.translate 从 Stack 的居中位置
  /// 平移到目标局部坐标。
  ///
  /// 注意 2：不用 LayoutBuilder 取区域尺寸——
  /// 它的 builder 闭包每次父级重建都会换新身份，
  /// 导致 LayoutBuilder 周期性重建子树，
  /// 命中测试在重建窗口期经过时会概率性落空。
  /// 纯圆盘模式下区域尺寸是已知常量：
  /// 高 = 导航条高度 + 圆盘直径（effectiveHeight），
  /// 宽 = 屏幕宽（纯圆盘模式外边距为零，占满整行）。
  Widget _buildFreeDisc() {
    final screen = MediaQuery.of(context).size;
    final region = Size(screen.width, widget.height + widget.centerSize);

    final current =
        _dragDiscPosition ??
        widget.discPosition ??
        _defaultDiscPosition(region);

    return Transform.translate(
      offset: Offset(
        current.dx - region.width / 2,
        current.dy - region.height / 2,
      ),
      child: _wrapDiscDrag(child: _discContent()),
    );
  }

  /// 圆盘内容（默认唱片，也可完全自定义）。
  ///
  /// Key 挂在整颗圆盘外层（无 RotationTransition / 点击缩放），
  /// 供封面飞行动画读取稳定的全局矩形，避免旋转相位导致坐标漂移。
  ///
  /// discCoverVisible：圆盘 ↔ 播放页飞行期间临时隐藏，
  /// 避免与 Overlay 飞行层叠导致闪白。
  Widget _discContent() {
    return KeyedSubtree(
      key: KohaneDiscCoverSlot.artworkKey,
      child: ValueListenableBuilder<bool>(
        valueListenable: KohaneDiscCoverSlot.discCoverVisible,
        builder: (context, visible, child) {
          return Opacity(
            opacity: visible ? 1 : 0,
            child: IgnorePointer(ignoring: !visible, child: child),
          );
        },
        child:
            widget.customCenterWidget ??
            RotatingAlbumDisk(
              size: widget.centerSize,
              isPlaying: widget.isPlaying,
              progress: widget.progress,
              progressColor:
                  widget.progressColor ?? Colors.black.withOpacity(0.6),
              progressBackgroundColor:
                  widget.progressBackgroundColor ?? Colors.black12,
              artwork: widget.centerArtwork,
              // 纯圆盘模式下点击由外层的 Listener 手动识别，
              // 不再透传给唱片自带的点击，避免一次点按触发两次。
              onTap: widget.discDraggable ? null : widget.onCenterTap,
            ),
      ),
    );
  }

  /// 给圆盘包上指针手势层（纯圆盘模式 + 调用方允许时生效）。
  ///
  /// 使用 Listener 手动识别，不走 GestureDetector 的手势竞技：
  /// 页面滚动等识别器在竞技场里抢先声称手势时，
  /// 圆盘的点击/长按会概率性失效，而 Listener 的指针回调
  /// 只要命中测试经过就会收到，不受竞技场影响。
  ///
  /// 识别规则：
  /// - 按下后未移动（小于 [_kTapSlop]）且未超时即抬起 = 点击
  /// - 按下按住超过 [_kLongPressDelay] 未移动 = 抓住圆盘进入拖拽
  /// - 移动超过 [_kTapSlop] = 拖拽（抓住圆盘跟手移动）
  /// - 拖拽松手 = 磁力吸边
  ///
  /// 命中区域比圆盘大一圈（圆盘直径 + 26），降低点按落空率。
  Widget _wrapDiscDrag({required Widget child}) {
    if (!widget.discDraggable) {
      return child;
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDiscPointerDown,
      onPointerMove: _onDiscPointerMove,
      onPointerUp: _onDiscPointerUp,
      onPointerCancel: _onDiscPointerCancel,
      child: SizedBox(
        width: widget.centerSize + 26,
        height: widget.centerSize + 26,
        child: Center(child: child),
      ),
    );
  }

  /// 指针按下：记录起点，启动长按计时。
  void _onDiscPointerDown(PointerDownEvent event) {
    if (_activePointer != null) {
      return;
    }

    _activePointer = event.pointer;
    _downGlobal = event.position;
    _discDragging = false;

    _longPressTimer = Timer(_kLongPressDelay, () {
      final down = _downGlobal;
      if (_activePointer == null || down == null) {
        return;
      }

      // 长按超时未移动：直接进入拖拽（抓住圆盘）。
      _beginDiscDrag(down);
    });
  }

  /// 指针移动：超过阈值开始拖拽，拖拽中跟手移动圆盘。
  void _onDiscPointerMove(PointerMoveEvent event) {
    // 先取到局部变量再做判空：
    // 非 final 字段不会被类型提升，直接使用会编译不过。
    final down = _downGlobal;

    if (event.pointer != _activePointer || down == null) {
      return;
    }

    final distance = (event.position - down).distance;

    if (!_discDragging && distance > _kTapSlop) {
      _beginDiscDrag(event.position);
    }

    if (_discDragging) {
      final box = _stackRenderBox();
      if (box == null) {
        return;
      }

      setState(() {
        _dragDiscPosition = box.globalToLocal(event.position) + _discGrabDelta;
      });
    }
  }

  /// 指针抬起：未拖拽 = 点击；拖拽中 = 吸边。
  void _onDiscPointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }

    final wasDragging = _discDragging;

    _longPressTimer?.cancel();
    _longPressTimer = null;
    _activePointer = null;
    _downGlobal = null;
    _discDragging = false;

    if (wasDragging) {
      _snapDiscToEdge();
    } else {
      // 未移动且未触发长按：视为点击，打开播放页。
      widget.onCenterTap?.call();
    }
  }

  /// 指针取消（如来电打断）：清理状态。
  void _onDiscPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }

    _longPressTimer?.cancel();
    _longPressTimer = null;
    _activePointer = null;
    _downGlobal = null;
    _discDragging = false;
  }

  /// 进入拖拽：以当前圆盘位置为基准，记录手指与圆盘中心的差值。
  void _beginDiscDrag(Offset fingerGlobal) {
    final box = _stackRenderBox();
    if (box == null) {
      return;
    }

    final current =
        _dragDiscPosition ??
        widget.discPosition ??
        _defaultDiscPosition(box.size);

    _discGrabDelta = current - box.globalToLocal(fingerGlobal);
    _discDragging = true;
    _longPressTimer?.cancel();

    setState(() {
      _dragDiscPosition = current;
    });
  }

  /// 松手磁力吸边：
  ///
  /// 圆盘中心距区域左 / 右 / 下边缘小于阈值时吸附到该边缘。
  /// 纯圆盘模式下区域底边与屏幕底边对齐（外边距清零），
  /// 因此吸边位置 = 屏幕边缘，露出比例
  /// 由 [KohaneFloatingBottomBar.discEdgeRatio] 精确决定
  /// （0.5 = 圆心正好在屏幕边缘，露出一半）。
  ///
  /// 顶部不吸边，只限制圆盘不被完全拖出屏幕。
  void _snapDiscToEdge() {
    final box = _stackRenderBox();
    final position = _dragDiscPosition;

    if (box == null || position == null) {
      return;
    }

    final region = box.size;

    final snapped = _magnetSnap(position, region);

    setState(() {
      _dragDiscPosition = snapped;
    });

    // 位置已变：立刻作废旧稳定矩形，避免进入详情时
    // 封面仍从拖动前的坐标起飞。
    KohaneDiscCoverSlot.invalidateStableRect();

    widget.onDiscPositionChanged?.call(snapped);
  }

  /// 圆盘中心是否靠近区域左 / 右 / 下边缘（吸边阈值内）。
  bool _isNearEdge(Offset position, Size region) {
    const double snapThreshold = 48.0;

    return position.dx < snapThreshold ||
        position.dx > region.width - snapThreshold ||
        position.dy > region.height - snapThreshold;
  }

  /// 持久化位置若已在左下/右下角，按 [_magnetSnap] 抬高后写回。
  ///
  /// 在构建周期外回调，避免同步改 Provider。
  void _scheduleCornerLiftIfNeeded(Offset? position) {
    if (position == null) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      final box = _stackRenderBox();
      if (box == null) {
        return;
      }

      final lifted = _magnetSnap(position, box.size);
      if (lifted != position) {
        setState(() {
          _dragDiscPosition = lifted;
        });
        KohaneDiscCoverSlot.invalidateStableRect();
        widget.onDiscPositionChanged?.call(lifted);
      }
    });
  }

  /// 磁力吸附计算：
  ///
  /// 圆盘中心距区域左 / 右 / 下边缘小于阈值时吸附到该边缘，
  /// 露出比例由 [KohaneFloatingBottomBar.discEdgeRatio] 决定
  /// （0.5 = 圆心正好在边缘，露出一半）。
  ///
  /// 顶部不吸边，只限制圆盘不被完全拖出屏幕。
  ///
  /// 左下 / 右下角不允许吸附：左右贴边时若同时落入下边吸区，
  /// 只保留左右吸边，竖直方向抬到吸区外一点，避免圆心落在角上后
  /// 可点区域过小导致无法再次拖动。其它位置吸边逻辑不变。
  Offset _magnetSnap(Offset position, Size region) {
    const double snapThreshold = 48.0;

    // 露出比例 → 吸边后圆心距边缘的距离：
    // 0.5 = 圆心在边缘上（露一半），
    // 比例越大圆心越靠区域内，露出越多。
    final double edgeOffset = (widget.discEdgeRatio - 0.5) * widget.centerSize;

    double x = position.dx;
    double y = position.dy;

    var snappedHorizontal = false;

    if (x < snapThreshold) {
      x = edgeOffset;
      snappedHorizontal = true;
    } else if (x > region.width - snapThreshold) {
      x = region.width - edgeOffset;
      snappedHorizontal = true;
    }

    if (y > region.height - snapThreshold) {
      if (snappedHorizontal) {
        // 已贴左/右边：禁止落到左下/右下角，竖直抬到下边吸区外。
        y = region.height - snapThreshold;
      } else {
        y = region.height - edgeOffset;
      }
    }

    // 顶部不吸边：只保证圆盘大部分留在屏幕内。
    y = y.clamp(widget.centerSize * 0.25, region.height);

    return Offset(x, y);
  }

  /// 圆盘默认位置（导航条区域局部坐标）：
  /// 水平居中；垂直在区域底部（区域底部 = 屏幕底边 =
  /// 多 Tab 模式下导航条胶囊的下方），
  /// 与多 Tab 模式的视觉位置一致。
  Offset _defaultDiscPosition(Size region) {
    final double centerX = region.width / 2;

    // 区域底部往上回退一个导航条高度 = 原胶囊位置，
    // 再套用 centerOffset 与半径。
    final double centerY =
        region.height -
        widget.height +
        widget.centerOffset +
        widget.centerSize / 2;

    return Offset(centerX, centerY);
  }

  /// Stack 的 RenderBox（未布局完成时返回 null）。
  RenderBox? _stackRenderBox() {
    final renderObject = _stackKey.currentContext?.findRenderObject();

    if (renderObject is! RenderBox || !renderObject.attached) {
      return null;
    }

    return renderObject;
  }

  /// 方案二：滑动 + 挤压联动的导航布局。
  ///
  /// 结构为两层 Stack：
  /// - 底层：等宽的图标 Row（透明背景，负责点击与图标着色）
  /// - 顶层：一个“呼吸”的选中胶囊指示器，通过位置插值
  ///   从旧 Tab 平滑滑动到新 Tab。
  ///
  /// 间距策略（与圆盘视觉对齐）：
  /// 把「N 个 Tab + 中央圆盘」看作 N+1 个等分槽位，
  /// 圆盘独占中间一格，左右 Tab 对称落在剩余槽位中心。
  /// 这样「首页↔歌单」与「歌单↔圆盘」的中心间距一致，右侧同理。
  /// 若单槽宽度略小于圆盘直径，圆盘可轻微溢出槽位，
  /// 外层 Tab 仍保持等分，相当于首页略向左、设置略向右让出空间。
  ///
  /// 边缘保护（图标始终在背景中心）：
  /// 指示器以 Tab 中心为锚点向两侧对称膨胀，
  /// 若第 1 / 最后 1 个 Tab 贴边布局，呼吸拉宽后指示器会画出导航栏。
  /// 这里按指示器峰值宽度反推左右安全内距 sideInset，
  /// 整排 Tab（含 gap 计算）在扣除内距后的可用宽度里布局，
  /// 保证任意时刻指示器边缘都不越界，且图标永远居中于背景。
  ///
  /// [shrink] 为 true（只有 2 个 Tab）时使用固定间距，
  /// 胶囊宽度由内容决定（与 build 里的宽度公式一致）。
  Widget _buildSlidingNavItems({required bool shrink}) {
    final totalItems = widget.items.length;
    final halfLength = (totalItems / 2).ceil();

    // 监听圆盘↔详情过渡时的底栏挤压进度。
    return ValueListenableBuilder<double>(
      valueListenable: KohaneDiscCoverSlot.barCollapse,
      builder: (context, collapse, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            // ---------------------------------------------------------
            // 等距布局（按「元素边缘间距」而非等分槽）：
            //
            // 目标：以下 4 段空白等宽
            //   1↔2、2↔圆盘左缘、圆盘右缘↔3、3↔4
            //
            // collapse=0：圆盘占位 = centerSize
            // collapse=1：圆盘占位 = 0，四钮均分
            // collapse<0：过冲外扩（圆盘占位 > centerSize），四钮超出常态再弹回
            //
            // 空间不够时 gap 变小，1/4 自然更靠左右边缘，让出中间。
            // ---------------------------------------------------------
            const double iconExtent = 28.0;
            final double discExtent = widget.centerSize;

            // 允许 collapse 略小于 0（过冲），圆盘槽被拉得更宽。
            final double discSlotWidth = (discExtent * (1.0 - collapse)).clamp(
              0.0,
              discExtent * 1.55,
            );

            final bool hasDiscSlot = discSlotWidth > 0.5;
            final int gapCount = hasDiscSlot ? totalItems : totalItems - 1;

            // 指示器峰值宽度（呼吸拉到最宽时）。
            // 用配置上限估算，不依赖 gap（gap 本身依赖内距，避免循环计算）。
            final double peakIndicatorWidth =
                widget.indicatorMaxWidth *
                (1 + widget.indicatorStretchWidthFactor);

            // 左右安全内距：让第 1 / 最后 1 个 Tab 的中心点到边缘
            // 至少能容纳半个峰值宽度的指示器。
            //
            // (峰值宽度 - 图标宽度) / 2 即中心点需要内移的距离；
            // 不为负时取 0（指示器比图标窄时无需内距）。
            final double sideInset = math.max(
              0.0,
              (peakIndicatorWidth - iconExtent) / 2,
            );

            // 扣除两侧内距后的实际可用布局宽度。
            final double availableWidth = math.max(
              0.0,
              constraints.maxWidth - sideInset * 2,
            );

            // 收缩模式：固定间距，胶囊宽度由内容决定
            // （宽度公式与 build 中的 shrinkWidth 保持一致）。
            // 非收缩：空间不足时 gap 可为 0，1/4 贴内距边，把空间让给圆盘两侧。
            final double gap = shrink
                ? 28.0
                : gapCount > 0
                ? math.max(
                    0.0,
                    (availableWidth - totalItems * iconExtent - discSlotWidth) /
                        gapCount,
                  )
                : 0.0;

            // 各 Tab 左边缘：icon0, G, icon1, G, [disc, G], icon2, G, icon3
            // 整体从 sideInset 起步，而非贴导航栏边缘。
            final List<double> tabLefts = List<double>.filled(totalItems, 0);
            {
              double x = sideInset;
              for (int i = 0; i < totalItems; i++) {
                if (i == halfLength && hasDiscSlot) {
                  x += discSlotWidth + gap;
                }
                tabLefts[i] = x;
                x += iconExtent + gap;
              }
            }

            double centerOf(int index) => tabLefts[index] + iconExtent / 2;

            final activeBg =
                widget.activeBackgroundColor ?? Colors.white.withOpacity(0.85);
            final activeColor = widget.activeColor ?? const Color(0xFF4A6572);
            final inactiveColor = widget.inactiveColor ?? Colors.black45;

            return AnimatedBuilder(
              animation: _slideController,
              builder: (context, child) {
                final t = _slideAnimation.value;
                final stretch = _itemExpandAnimation.value;

                final indicatorCenterX = lerpDouble(
                  centerOf(_previousIndex),
                  centerOf(widget.selectedIndex),
                  t,
                )!;

                final indicatorWidth = math.min(
                  widget.indicatorMaxWidth *
                      (1 + widget.indicatorStretchWidthFactor * stretch),
                  iconExtent + math.max(gap, 0) - 4.0,
                );
                final indicatorHeight =
                    48.0 + widget.indicatorExpandExtent * stretch;

                // 指示器以 Tab 中心为锚点对称膨胀。
                // 由于 Tab 已内移 sideInset（>= 半个峰值宽度 - 半个图标宽度），
                // 任意 stretch 下指示器边缘都不会超出导航栏，
                // 且图标始终位于背景正中心。
                final indicatorLeft = indicatorCenterX - indicatorWidth / 2;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: indicatorLeft,
                      top: (constraints.maxHeight - indicatorHeight) / 2,
                      child: Container(
                        width: indicatorWidth,
                        height: indicatorHeight,
                        decoration: BoxDecoration(
                          color: activeBg,
                          borderRadius: BorderRadius.circular(
                            indicatorHeight / 2,
                          ),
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
                    // 绝对定位各 Tab，保证 1-2 / 2-盘 / 盘-3 / 3-4 等距。
                    for (int i = 0; i < totalItems; i++)
                      Positioned(
                        left: tabLefts[i],
                        width: iconExtent,
                        top: 0,
                        bottom: 0,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onTap(i),
                          child: Center(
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
                );
              },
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
  final List<BoxShadow> ringShadows;

  /// 按下时整盘放大的比例，默认 1.08（松开自动带回弹缩回）
  final double pressScale;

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
// 因为状态类中同时存在旋转、点击放大、封面落地弹跳多个 AnimationController。
class _RotatingAlbumDiskState extends State<RotatingAlbumDisk>
    with TickerProviderStateMixin {
  /// 旋转控制器
  late AnimationController _controller;

  /// 点击放大控制器（按下放大、松开回弹）
  late AnimationController _tapController;
  late Animation<double> _tapScaleAnimation;

  /// 封面飞入落地时的弹跳缩放：快速变大，再稍慢复位。
  late AnimationController _arriveController;
  late Animation<double> _arriveScaleAnimation;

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

    // 落地弹跳：约 120ms 快速放大到 1.18，再约 320ms 缓回 1.0。
    _arriveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
    _arriveScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.18,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 27,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.18,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 73,
      ),
    ]).animate(_arriveController);

    // 监听封面飞行接触圆盘事件。
    KohaneDiscCoverSlot.addCoverArrivedListener(_onCoverArrived);

    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  /// 封面飞到圆盘：播放弹跳缩放（进行中则从头再播一次）。
  void _onCoverArrived() {
    if (!mounted) {
      return;
    }
    _arriveController.forward(from: 0);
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
    KohaneDiscCoverSlot.removeCoverArrivedListener(_onCoverArrived);
    _controller.dispose();
    _tapController.dispose();
    _arriveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final innerDiskSize = widget.size - (widget.strokeWidth * 2) - 2;

    // 中心黑盘与透明孔的尺寸（按封面直径比例换算）
    final hubSize = innerDiskSize * widget.centerHubRatio;
    final hubHoleSize = hubSize * widget.centerHoleRatio;

    return GestureDetector(
      onTap: widget.onTap,
      // 按下放大、松开回弹，确认“按到了”
      onTapDown: (_) => _tapController.forward(),
      onTapUp: (_) => _tapController.reverse(),
      onTapCancel: () => _tapController.reverse(),
      behavior: HitTestBehavior.opaque,
      // 点击放大 × 落地弹跳：叠加作用于整盘
      child: AnimatedBuilder(
        animation: Listenable.merge([_tapController, _arriveController]),
        builder: (context, child) {
          final scale = _tapScaleAnimation.value * _arriveScaleAnimation.value;
          return Transform.scale(scale: scale, child: child);
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 0. 沿进度圆环线的投影（ringShadows）
            //
            // 自绘与进度环同半径的描边圆 + MaskFilter 高斯模糊，
            // 阴影只附着圆环线本身，而不是整个圆盘轮廓。
            CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _RingStrokeShadowPainter(
                strokeWidth: widget.strokeWidth,
                shadows: widget.ringShadows,
              ),
            ),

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
            //
            // 注意：封面与黑胶底面（black87）在正中心被一起挖出“真透明”孔
            // （与 3 的中心黑盘同心），孔内透出的是唱片背后的页面背景。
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

            // 3. 光碟中心：大面积实心黑盘 + 全透明中心孔
            //
            // 黑盘用 even-odd 路径绘制（实心圆盘挖孔），
            // 孔与 2 中封面打穿的孔同心，透出唱片背后的背景；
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

/// 沿圆环线的投影绘制器：
/// 按进度环的半径画描边圆，并用 MaskFilter 做高斯模糊，
/// 阴影只附着圆环线本身，而非整个圆盘轮廓。
class _RingStrokeShadowPainter extends CustomPainter {
  /// 进度环线宽（描边基准宽度）
  final double strokeWidth;

  /// 多层阴影配置
  final List<BoxShadow> shadows;

  _RingStrokeShadowPainter({required this.strokeWidth, required this.shadows});

  @override
  void paint(Canvas canvas, Size size) {
    // 与 CircularProgressIndicator 的圆心路径半径保持一致：
    // 描边中心线半径 = 外半径 - 线宽 / 2
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - strokeWidth / 2;

    for (final shadow in shadows) {
      final paint = Paint()
        ..color = shadow.color
        ..style = PaintingStyle.stroke
        // spreadRadius 换算为描边加粗
        ..strokeWidth = strokeWidth + shadow.spreadRadius * 2
        // blurRadius 近似换算为高斯 sigma（半径减半）
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          shadow.blurRadius * 0.5,
        );
      canvas.drawCircle(center + shadow.offset, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingStrokeShadowPainter oldPainter) {
    return oldPainter.strokeWidth != strokeWidth ||
        oldPainter.shadows != shadows;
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
