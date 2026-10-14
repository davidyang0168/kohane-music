import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 边缘手势侧边栏。
///
/// 包裹「底部导航栏顶级页面」的 Scaffold 使用：
///
/// - 从屏幕左边缘向右滑动 → 左侧滑出侧边栏，当前页面被推向右；
/// - 从屏幕右边缘向左滑动 → 同样从左侧滑出侧边栏；
/// - 侧边栏打开后，在侧边栏区域内向左滑动 → 收起侧边栏；
/// - 侧边栏打开后，点击底部导航条任意按钮 → 收起侧边栏（复位）；
/// - 侧边栏打开后，右侧页面被遮罩挡住，无法点击/滑动；
/// - 返回事件（系统边缘滑动产生的返回、实体返回键）不再退出 App：
///   侧边栏关闭时 → 打开侧边栏；侧边栏打开时 → 收起侧边栏；
/// - 退出 App 走侧边栏列表里的「退出应用」入口；
/// - 侧边栏「页面」列表点击后通过 [onSelectPage] 切换分支，
///   回调由底部导航 Shell 注入。
///
/// 说明：
/// 全面屏手势导航下，系统边缘滑动会被系统消费为「返回」，
/// 事件以返回的形式交给 App，App 收不到连续的触摸流，
/// 因此打开动作是收到返回事件后播放动画，而不是跟随手指。
///
/// 子页面（分支内 push 的页面）不使用本组件，
/// 返回行为不受影响。
class KohaneEdgeSidebar extends StatefulWidget {
  /// 被包裹的页面（通常是顶级页面的 Scaffold）。
  final Widget child;

  /// 侧边栏内容。
  ///
  /// 为空时使用默认内容（「页面」列表 + 退出应用入口），
  /// 后续功能补在这里或直接传入。
  final Widget? sidebarContent;

  /// 侧边栏宽度占屏幕宽度的比例。
  final double sidebarWidthFactor;

  const KohaneEdgeSidebar({
    super.key,
    required this.child,
    this.sidebarContent,
    this.sidebarWidthFactor = 0.75,
  });

  /// 侧边栏「页面」列表的切换回调。
  ///
  /// 参数为 [pageItems] 里的下标，
  /// 由底部导航 Shell 注入，未注入时列表项点击只收起侧边栏。
  static void Function(int index)? onSelectPage;

  /// 侧边栏「页面」列表项：
  /// 与底部导航可见配置保持一致（顺序、数量都一致），
  /// 由底部导航 Shell 在配置变化时注入。
  static List<(IconData, String)> pageItems = const [
    (Icons.home_outlined, '首页'),
    (Icons.queue_music_outlined, '歌单'),
    (Icons.library_music_outlined, '乐库'),
    (Icons.person_outline_rounded, '我的'),
  ];

  /// 请求所有已打开的侧边栏复位（收起）。
  ///
  /// 由底部导航条的 Tab 点击调用。
  static void requestReset() {
    for (final state in _KohaneEdgeSidebarState._mountedStates.toList()) {
      if (state._controller.value > 0) {
        state._controller.reverse();
      }
    }
  }

  @override
  State<KohaneEdgeSidebar> createState() => _KohaneEdgeSidebarState();
}

/// 屏幕左右边缘标识。
enum _SidebarEdge { left, right }

/// 单次拖拽会话的意图：
///
/// - [opening]：关闭状态下从边缘拖出侧边栏；
/// - [closing]：打开状态下向左拖，收起侧边栏。
enum _DragIntent { none, opening, closing }

class _KohaneEdgeSidebarState extends State<KohaneEdgeSidebar>
    with SingleTickerProviderStateMixin {
  /// 边缘手势条宽度：
  /// 只有落在这条窄带内的横向滑动才会被本组件接管。
  static const double _kEdgeWidth = 24.0;

  /// 判定「边缘手势」成立的最小累计位移，
  /// 防止轻微抖动误触发。
  static const double _kDragConfirmDistance = 16.0;

  /// 快速滑动的速度阈值（逻辑像素/秒），
  /// 超过时不再看进度，直接按滑动方向决定展开或收回。
  static const double _kFlingVelocity = 350.0;

  /// 所有已挂载的侧边栏状态，
  /// 供 [KohaneEdgeSidebar.requestReset] 统一复位。
  static final Set<_KohaneEdgeSidebarState> _mountedStates = {};

  /// 侧边栏展开/收起动画控制器。
  ///
  /// value 同时作为展开进度，
  /// 驱动页面右移距离与侧边栏左移距离。
  late final AnimationController _controller;

  // ============================================================
  // 单次拖拽会话的临时状态
  // ============================================================

  /// 本次拖拽起始的边缘。
  ///
  /// 从侧边栏面板发起的收起拖拽也复用这个字段，
  /// 此时固定为 [._SidebarEdge.left]（收起分支不使用边缘信息）。
  _SidebarEdge? _dragEdge;

  /// 本次拖拽的意图。
  _DragIntent _dragIntent = _DragIntent.none;

  /// 本次拖拽的累计横向位移。
  double _dragAccumDx = 0;

  /// 退出应用时临时放行 PopScope。
  ///
  /// 本组件的 PopScope 默认拦截返回事件（不退出 App），
  /// 点「退出应用」时把它临时设为 true，
  /// 让 SystemNavigator.pop 能真正退出。
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );

    _mountedStates.add(this);
  }

  @override
  void dispose() {
    _mountedStates.remove(this);

    _controller.dispose();
    super.dispose();
  }

  /// 侧边栏是否处于打开状态。
  ///
  /// 拖拽开始时用 value > 0.5 判断，
  /// 拖拽过程中以 [_dragIntent] 为准，
  /// 避免进度越过 0.5 后公式切换导致画面跳变。
  bool get _isOpen => _controller.value > 0.5;

  /// 侧边栏宽度。
  double _sidebarWidth(double screenWidth) =>
      screenWidth * widget.sidebarWidthFactor;

  // ============================================================
  // 返回事件：开关侧边栏，不再退出 App
  // ============================================================

  void _onPopInvoked(bool didPop, Object? result) {
    if (didPop) {
      return;
    }

    // 返回事件（系统边缘滑动产生的返回、实体返回键）：
    // 打开中的收起，关闭中的展开。
    _toggle();
  }

  void _toggle() {
    if (_controller.value > 0.5) {
      _controller.reverse();
    } else {
      _controller.forward();
    }
  }

  // ============================================================
  // 页面切换 / 退出应用
  // ============================================================

  /// 「页面」列表项点击：
  /// 收起侧边栏并切换到底部导航对应分支。
  void _selectPage(int index) {
    _controller.reverse();

    KohaneEdgeSidebar.onSelectPage?.call(index);
  }

  Future<void> _exitApp() async {
    // 先收起侧边栏，观感更自然。
    _controller.reverse();

    // 走系统返回退出：
    // 本组件的 PopScope 默认拦截返回事件，
    // 这里临时放行，让 SystemNavigator.pop 能真正退出。
    setState(() {
      _allowPop = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await SystemNavigator.pop();
    });
  }

  // ============================================================
  // 边缘拖拽
  // ============================================================

  void _onEdgeDragStart(DragStartDetails details, _SidebarEdge edge) {
    _dragEdge = edge;
    _dragIntent = _DragIntent.none;
    _dragAccumDx = 0;
  }

  void _onEdgeDragUpdate(DragUpdateDetails details) {
    if (_dragEdge == null) {
      return;
    }

    _dragAccumDx += details.delta.dx;

    // 判定阶段：累计位移未超过阈值时不做任何事。
    if (_dragIntent == _DragIntent.none) {
      if (_dragAccumDx.abs() < _kDragConfirmDistance) {
        return;
      }

      if (!_isOpen) {
        // 关闭状态：
        // 左边缘右滑 或 右边缘左滑 → 拖出侧边栏。
        final bool opening =
            (_dragEdge == _SidebarEdge.left && _dragAccumDx > 0) ||
            (_dragEdge == _SidebarEdge.right && _dragAccumDx < 0);

        if (opening) {
          _dragIntent = _DragIntent.opening;
        } else {
          // 方向与边缘不符，放弃本次手势。
          _dragEdge = null;
        }
      } else {
        // 打开状态：
        // 只有侧边栏区域内（左边缘条覆盖区域）向左滑
        // 才会收起侧边栏，
        // 其余边缘滑动不做任何处理。
        final bool closing = _dragEdge == _SidebarEdge.left && _dragAccumDx < 0;

        if (closing) {
          _dragIntent = _DragIntent.closing;
        } else {
          _dragEdge = null;
        }
      }
    }

    if (_dragIntent != _DragIntent.none) {
      final screenWidth = MediaQuery.of(context).size.width;
      final width = _sidebarWidth(screenWidth);

      final double progress;
      if (_dragIntent == _DragIntent.opening) {
        // 拖出：左边缘右滑 / 右边缘左滑。
        progress = _dragEdge == _SidebarEdge.left
            ? _dragAccumDx / width
            : -_dragAccumDx / width;
      } else {
        // 收起：向左拖减小进度。
        progress = 1.0 + _dragAccumDx / width;
      }

      _controller.value = progress.clamp(0.0, 1.0);
    }
  }

  void _onEdgeDragEnd(DragEndDetails details) {
    final edge = _dragEdge;
    _dragEdge = null;

    if (edge == null || _dragIntent == _DragIntent.none) {
      _dragIntent = _DragIntent.none;
      return;
    }
    _dragIntent = _DragIntent.none;

    final velocity = details.primaryVelocity ?? 0;

    final bool shouldOpen;
    if (velocity > _kFlingVelocity) {
      // 快速向右甩：展开。
      shouldOpen = true;
    } else if (velocity < -_kFlingVelocity) {
      // 快速向左甩：收起。
      shouldOpen = false;
    } else {
      // 慢速松手：按当前进度过半与否决定。
      shouldOpen = _controller.value > 0.5;
    }

    if (shouldOpen) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  void _onEdgeDragCancel() {
    _dragEdge = null;
    _dragIntent = _DragIntent.none;

    // 取消时回到最近的稳定状态。
    if (_controller.value > 0.5) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  /// 侧边栏面板上的横向拖拽：
  ///
  /// 只处理「打开状态向左拖收起」。
  /// 关闭状态下侧边栏位于屏幕外，收不到这里的拖拽。
  void _onSidebarDragStart(DragStartDetails details) {
    if (!_isOpen) {
      return;
    }

    // 收起分支不使用边缘信息，这里仅占位。
    _dragEdge = _SidebarEdge.left;
    _dragIntent = _DragIntent.closing;
    _dragAccumDx = 0;
  }

  // ============================================================
  // 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final sidebarWidth = _sidebarWidth(screenWidth);

    return PopScope(
      // 默认拦截返回事件：
      // 顶级页面上的返回不再退出 App，只负责开关侧边栏。
      // 点「退出应用」时 _allowPop 被临时置为 true。
      canPop: _allowPop,
      onPopInvokedWithResult: _onPopInvoked,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;

          return Stack(
            children: [
              // ----------------------------------------------------
              // 侧边栏（底层）：
              // 从左往右滑入。
              // ----------------------------------------------------
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: sidebarWidth,
                child: Transform.translate(
                  offset: Offset(-(1 - progress) * sidebarWidth, 0),
                  child: _buildSidebar(),
                ),
              ),

              // ----------------------------------------------------
              // 当前页面：
              // 被侧边栏推向右侧。
              // ----------------------------------------------------
              Transform.translate(
                offset: Offset(progress * sidebarWidth, 0),
                child: Container(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 16,
                        offset: const Offset(-4, 0),
                      ),
                    ],
                  ),
                  child: widget.child,
                ),
              ),

              // ----------------------------------------------------
              // 遮罩：
              // 侧边栏打开期间挡住右侧页面，
              // 禁止点击和滑动。
              // ----------------------------------------------------
              if (progress > 0)
                Positioned(
                  left: progress * sidebarWidth,
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    child: const SizedBox.expand(),
                  ),
                ),

              // ----------------------------------------------------
              // 边缘手势条：
              // 覆盖屏幕左右边缘的窄带，
              // 只接管落在这里的横向滑动。
              // ----------------------------------------------------
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _kEdgeWidth,
                child: _buildEdgeStrip(_SidebarEdge.left),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: _kEdgeWidth,
                child: _buildEdgeStrip(_SidebarEdge.right),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 侧边栏面板。
  ///
  /// 整个面板都可以向左拖收起；
  /// 内容为空时使用默认内容（「页面」列表 + 退出应用入口）。
  Widget _buildSidebar() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _onSidebarDragStart,
      onHorizontalDragUpdate: _onEdgeDragUpdate,
      onHorizontalDragEnd: _onEdgeDragEnd,
      onHorizontalDragCancel: _onEdgeDragCancel,
      child: Container(
        color: const Color(0xFFF7F9FC),
        child: widget.sidebarContent ?? _buildDefaultSidebarContent(),
      ),
    );
  }

  /// 默认侧边栏内容。
  ///
  /// 「页面」标题 + 四个顶级页面列表，
  /// 底部是退出应用入口。
  Widget _buildDefaultSidebarContent() {
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // ------------------------------------------------------
          // 页面
          // ------------------------------------------------------
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              '页面',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF636E72),
              ),
            ),
          ),

          for (var i = 0; i < KohaneEdgeSidebar.pageItems.length; i++)
            ListTile(
              leading: Icon(KohaneEdgeSidebar.pageItems[i].$1),
              title: Text(KohaneEdgeSidebar.pageItems[i].$2),
              onTap: () => _selectPage(i),
            ),

          const Divider(height: 24, indent: 16, endIndent: 16),

          // ------------------------------------------------------
          // 退出应用
          // ------------------------------------------------------
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('退出应用'),
            onTap: _exitApp,
          ),
        ],
      ),
    );
  }

  /// 单侧边缘手势条。
  ///
  /// 使用 translucent 行为：
  /// 点击事件透传给下层页面，
  /// 只有横向滑动会被本组件识别。
  Widget _buildEdgeStrip(_SidebarEdge edge) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (details) => _onEdgeDragStart(details, edge),
      onHorizontalDragUpdate: _onEdgeDragUpdate,
      onHorizontalDragEnd: _onEdgeDragEnd,
      onHorizontalDragCancel: _onEdgeDragCancel,
      child: const SizedBox.expand(),
    );
  }
}
