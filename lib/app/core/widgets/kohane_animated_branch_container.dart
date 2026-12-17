import 'package:flutter/material.dart';

import 'kohane_edge_sidebar.dart';

/// 底部导航分支切换容器。
///
/// 替换 StatefulShellRoute.indexedStack 默认的无动画 IndexedStack，
/// 为 Tab 切换提供「左右滑动」过渡动画。
///
/// 实现思路（与 PageView 一致）：
///
/// 所有分支页面按索引顺序排在一条"传送带"上：
///
///     Tab 1    Tab 2    Tab 3    Tab 4
///     | 0 |    | 1 |    | 2 |    | 3 |   ← 位置 = 索引 × 屏宽
///
/// 动画驱动的是传送带的"当前位置"（0.0 ~ 3.0 连续变化）：
///
/// - 向右切换 Tab（索引变大）：传送带向左滑，新页面从右侧进入。
/// - 向左切换 Tab（索引变小）：传送带向右滑，新页面从左侧进入。
/// - 跳格切换（如 1 → 4）：传送带连续滑过中间的 Tab，
///   方向始终一致，不会出现页面叠在一起的情况。
///
/// 所有分支 Navigator 始终保留在组件树中：
/// - 页面状态（滚动位置、输入内容等）在切换后不会丢失。
/// - 不可见的分支通过 IgnorePointer 屏蔽触摸、
///   通过 TickerMode 暂停其内部动画，避免离屏页面继续消耗资源。
///
/// 可选：[swipeEnabled] 时支持在页面上横向滑动切换相邻分支
/// （主轴判定避免与纵向滚动冲突；灵敏度由 [swipeSensitivity] 控制）。
class KohaneAnimatedBranchContainer extends StatefulWidget {
  const KohaneAnimatedBranchContainer({
    super.key,
    required this.currentIndex,
    required this.children,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
    this.swipeEnabled = false,
    this.swipeSensitivity = 0.5,
    this.onSwipeAdjacent,
  });

  /// 当前显示的分支索引。
  final int currentIndex;

  /// 分支 Navigator 列表，与路由里的 branches 一一对应。
  final List<Widget> children;

  /// 切换动画总时长。
  ///
  /// 默认值与底栏指示器的 slideAnimationDuration 保持一致。
  final Duration duration;

  /// 切换动画曲线。
  ///
  /// 默认值与底栏指示器的 slideCurve 保持一致。
  final Curve curve;

  /// 是否允许在页面上横向滑动切换相邻分支。
  final bool swipeEnabled;

  /// 滑动灵敏度 0.0 ~ 1.0（越大越容易触发）。
  ///
  /// 映射为拖动距离阈值：1.0 → 约 40px，0.0 → 约 160px。
  final double swipeSensitivity;

  /// 横向滑动切换回调：
  /// `direction` 为 -1（上一页，向右滑）或 +1（下一页，向左滑）。
  final ValueChanged<int>? onSwipeAdjacent;

  @override
  State<KohaneAnimatedBranchContainer> createState() =>
      _KohaneAnimatedBranchContainerState();
}

class _KohaneAnimatedBranchContainerState
    extends State<KohaneAnimatedBranchContainer>
    with TickerProviderStateMixin {
  /// 切换动画控制器。
  late final AnimationController _controller;

  /// 应用曲线后的动画值。
  late final CurvedAnimation _curved;

  /// 传送带的当前位置（连续值，单位：屏宽）。
  ///
  /// - 位置 0.0：显示 Tab 1
  /// - 位置 1.0：显示 Tab 2
  /// - 以此类推
  ///
  /// 分支 i 的偏移 = i - 位置。
  late Animation<double> _position;

  /// 上一次动画的目标分支索引。
  ///
  /// 用于判断 currentIndex 是否真的发生了变化，
  /// 避免父组件 rebuild 时重复触发动画。
  late int _targetIndex;

  // ---- 横向滑动切换手势 ----

  int? _pointer;
  double _startX = 0;
  double _startY = 0;
  bool _armed = false;
  static const double _axisRatio = 1.5;
  static const double _armDistance = 12.0;

  @override
  void initState() {
    super.initState();
    _targetIndex = widget.currentIndex;
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _curved = CurvedAnimation(parent: _controller, curve: widget.curve);
    // 初始位置直接停在当前分支上，首个页面不做入场动画。
    _position = AlwaysStoppedAnimation<double>(widget.currentIndex.toDouble());
  }

  @override
  void didUpdateWidget(covariant KohaneAnimatedBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 动画时长配置变化时同步给控制器。
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }

    // 当前分支发生变化时，重新规划传送带的滑动路线。
    if (widget.currentIndex != _targetIndex) {
      // 起点取"当前动画实际滑到的位置"：
      //
      // 快速连续点击 Tab 时，上一段动画可能还没播完，
      // 从实际位置接着滑向新目标，页面不会出现跳变。
      final double from = _position.value;
      _targetIndex = widget.currentIndex;

      _position = Tween<double>(
        begin: from,
        end: _targetIndex.toDouble(),
      ).animate(_curved);
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 灵敏度 → 触发切换所需的最小横向拖动距离（逻辑像素）。
  double get _distanceThreshold {
    final s = widget.swipeSensitivity.clamp(0.0, 1.0);
    // 灵敏度高 → 阈值低（更容易切）
    return 160.0 - s * 120.0; // 160 ~ 40
  }

  void _onPointerDown(PointerDownEvent e) {
    if (!widget.swipeEnabled || widget.onSwipeAdjacent == null) return;
    if (_pointer != null) return;
    // 💡 落在首页轮播 / 金刚区等排除区内：不抢横向手势，避免松手后切 Tab
    if (KohaneEdgeSidebar.isInPageSwipeExclusion(e.position)) return;
    _pointer = e.pointer;
    _startX = e.position.dx;
    _startY = e.position.dy;
    _armed = false;
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final dx = e.position.dx - _startX;
    final dy = e.position.dy - _startY;
    if (_armed) return;
    // 先达到最小位移，再判定主轴为横向。
    if (dx.abs() < _armDistance && dy.abs() < _armDistance) return;
    if (dx.abs() >= dy.abs() * _axisRatio) {
      _armed = true;
    } else {
      // 纵向为主：放弃本次，避免抢列表滚动。
      _pointer = null;
      _armed = false;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final dx = e.position.dx - _startX;
    final wasArmed = _armed;
    _pointer = null;
    _armed = false;
    if (!wasArmed || widget.onSwipeAdjacent == null) return;

    // 估算速度：用总位移 / 粗略时长不可靠，这里主要用距离；
    // 大位移或明显横向甩动即切换。
    final distanceOk = dx.abs() >= _distanceThreshold;
    // 快速短滑：位移达到阈值一半且方向明确
    final quickOk = dx.abs() >= _distanceThreshold * 0.45 &&
        dx.abs() >= _armDistance * 2;

    if (!distanceOk && !quickOk) return;

    // 向左滑（dx < 0）→ 下一页 (+1)；向右滑 → 上一页 (-1)
    final direction = dx < 0 ? 1 : -1;
    widget.onSwipeAdjacent!(direction);
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _armed = false;
  }

  @override
  Widget build(BuildContext context) {
    final stack = AnimatedBuilder(
      animation: _position,
      builder: (context, child) {
        final double position = _position.value;

        return Stack(
          fit: StackFit.expand,
          children: [
            for (int index = 0; index < widget.children.length; index++)
              _buildBranch(index, position),
          ],
        );
      },
    );

    if (!widget.swipeEnabled || widget.onSwipeAdjacent == null) {
      return stack;
    }

    // Listener 不参与手势竞技，纵向滚动仍由子列表处理；
    // 仅在主轴判定为横向后才在抬手时切换页面。
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: stack,
    );
  }

  /// 构建单个分支页面。
  ///
  /// 分支 i 的位置偏移 = (i - 传送带位置) × 屏宽，
  /// 也就是说所有分支作为一个整体一起平移。
  Widget _buildBranch(int index, double position) {
    // 该分支与当前视口的距离（单位：屏宽）。
    //
    // 0   ：正好铺满屏幕
    // 0.5 ：露出一半（切换动画进行中）
    // >= 1：完全在屏幕外
    final double distance = (index - position).abs();

    // 滑入/滑出时按"自身宽度比例"平移。
    final Offset offset = Offset(index - position, 0.0);

    return SlideTransition(
      position: AlwaysStoppedAnimation(offset),
      child: _buildBranchWrapper(index, distance, widget.children[index]),
    );
  }

  /// 分支页面的基础包装。
  Widget _buildBranchWrapper(
    int index,
    double distance,
    Widget branchNavigator,
  ) {
    // - IgnorePointer：基本离开屏幕的分支屏蔽触摸事件。
    //   切换动画进行中，只有最贴近屏幕中心的分支响应手势。
    //
    // - TickerMode 策略（兼顾首页入场抖动与侧边栏收起）：
    //   1. 目标分支：仅在几乎落位（distance ≤ 0.03）后开启，
    //      避免首页轮播/规则条在入场中途解冻续播造成「左右左」抖动；
    //   2. 正在离开的分支：在仍靠近屏幕（distance ≤ 1）时保持开启，
    //      让侧边栏 reverse 等离场动画能播完，不被中途冻住。
    //
    // 分支本身始终保留在组件树中，状态（滚动位置等）不会丢失。
    final bool nearScreen = distance <= 0.5;
    final bool isTarget = index == _targetIndex;
    final bool settled = isTarget && distance <= 0.03;
    final bool leaving = !isTarget && distance <= 1.0;
    final bool tickersOn = settled || leaving;

    return IgnorePointer(
      ignoring: !nearScreen,
      child: TickerMode(enabled: tickersOn, child: branchNavigator),
    );
  }
}
