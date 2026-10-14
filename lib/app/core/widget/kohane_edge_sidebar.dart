import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 边缘手势侧边栏。
///
/// 包裹「底部导航栏顶级页面」的 Scaffold 使用：
///
/// - 从屏幕左边缘向右滑动 → 左侧滑出侧边栏，当前页面被推向右；
/// - 从屏幕右边缘向左滑动 → 同样从左侧滑出侧边栏；
/// - 纯圆盘模式（底部导航只配置 1 个页面）下，
///   页面任意位置右滑也可拖出侧边栏
///   （见 [KohaneEdgeSidebar.pageSwipeEnabled]）；
/// - 侧边栏打开后，在侧边栏面板或右侧页面区域向左滑动 → 收起侧边栏；
/// - 手指从侧边栏滑入右侧页面区域不影响关闭过程（指针跟踪不跨区域失效）；
/// - 侧边栏打开后，右侧页面被遮罩挡住，无法点击/滑动（但可拖动关闭）；
/// - 侧边栏打开后，点击底部导航条任意按钮 → 收起侧边栏（复位）；
/// - 返回事件（系统边缘滑动产生的返回、实体返回键）不再退出 App：
///   侧边栏关闭时 → 打开侧边栏；侧边栏打开时 → 收起侧边栏；
/// - 退出 App 走侧边栏列表里的「退出应用」入口；
/// - 侧边栏「页面」列表固定展示全部四个顶级页面
///   （与底部导航配置无关），点击切换到对应分支。
///
/// 手势实现说明：
/// 全部使用 Listener 手动识别指针事件，不走 GestureDetector 的
/// 手势竞技场——页面滚动等识别器在竞技场里抢先声称手势时，
/// GestureDetector 的拖动会概率性失效，而 Listener 的指针回调
/// 只要命中测试经过就会收到，不受竞技场影响。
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
  /// 参数为固定分支下标（0 首页 / 1 歌单 / 2 乐库 / 3 我的），
  /// 由底部导航 Shell 注入，未注入时列表项点击只收起侧边栏。
  static void Function(int index)? onSelectPage;

  /// 侧边栏「页面」列表项：
  /// 固定展示全部页面（与底部导航配置无关），
  /// 顺序与底部分支顺序一致。
  static List<(IconData, String)> pageItems = const [
    (Icons.home_outlined, '首页'),
    (Icons.queue_music_outlined, '歌单'),
    (Icons.library_music_outlined, '乐库'),
    (Icons.person_outline_rounded, '我的'),
  ];

  /// 是否启用「页面任意位置右滑打开侧边栏」。
  ///
  /// 仅纯圆盘模式（底部导航只配置 1 个页面）下开启——
  /// 此时没有 Tab 可点，侧边栏是唯一页面切换入口；
  /// 配置 2 / 4 个页面时保持关闭，页面内部横向手势
  /// （金刚区横滚等）完整保留，只有 24dp 边缘条可触发。
  ///
  /// 由底部导航视图按当前配置设置。
  static bool pageSwipeEnabled = false;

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

/// 手势起点所在的区域。
enum _SidebarRegion { leftStrip, rightStrip, page, panel, barrier }

/// 手势意图。
enum _SidebarGestureMode { none, opening, closing }

class _KohaneEdgeSidebarState extends State<KohaneEdgeSidebar>
    with SingleTickerProviderStateMixin {
  /// 边缘手势条宽度：
  /// 只有落在这条窄带内的指针才会触发本组件的手势。
  static const double _kEdgeWidth = 24.0;

  /// 判定「边缘手势」成立的最小位移，
  /// 防止轻微抖动误触发。
  static const double _kArmDistance = 16.0;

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
  // 手势会话状态（Listener 手动识别）
  // ============================================================

  /// 当前按下的指针 id（只处理第一根手指）。
  int? _activePointer;

  /// 手势起点区域（左边缘条 / 右边缘条 / 侧边栏面板）。
  _SidebarRegion? _activeRegion;

  /// 按下时的全局 X 坐标（位移以它为基准）。
  double _startX = 0;

  /// 当前手势意图。
  _SidebarGestureMode _mode = _SidebarGestureMode.none;

  /// 最近一次移动的位置与时间戳（用于松手时的速度估计）。
  Offset _lastMoveGlobal = Offset.zero;
  Duration _lastMoveTimeStamp = Duration.zero;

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
  // 手势：按下
  // ============================================================

  void _onRegionPointerDown(PointerDownEvent event, _SidebarRegion region) {
    if (_activePointer != null) {
      return;
    }

    _activePointer = event.pointer;
    _activeRegion = region;
    _startX = event.position.dx;
    _mode = _SidebarGestureMode.none;
    _lastMoveGlobal = event.position;
    _lastMoveTimeStamp = event.timeStamp;
  }

  // ============================================================
  // 手势：移动
  // ============================================================

  void _onRegionPointerMove(PointerMoveEvent event) {
    // 先取到局部变量再做判空：
    // 非 final 字段不会被类型提升。
    final region = _activeRegion;

    if (event.pointer != _activePointer || region == null) {
      return;
    }

    final dx = event.position.dx - _startX;

    // 判定阶段：累计位移未超过阈值不动画面板。
    if (_mode == _SidebarGestureMode.none) {
      if (dx.abs() < _kArmDistance) {
        return;
      }

      if (!_decideMode(dx, region)) {
        // 方向与区域不符，放弃本次手势。
        _resetGesture();
        return;
      }
    }

    // 跟手：把手势意图换算成展开进度。
    final screenWidth = MediaQuery.of(context).size.width;
    final width = _sidebarWidth(screenWidth);

    final double progress;
    if (_mode == _SidebarGestureMode.opening) {
      // 打开：左边缘右滑 / 右边缘左滑。
      progress = _activeRegion == _SidebarRegion.rightStrip
          ? -dx / width
          : dx / width;
    } else {
      // 收起：向左拖减小进度。
      progress = 1.0 + dx / width;
    }

    _controller.value = progress.clamp(0.0, 1.0);

    _lastMoveGlobal = event.position;
    _lastMoveTimeStamp = event.timeStamp;
  }

  /// 根据起点区域与位移方向判定手势意图。
  ///
  /// 返回 false 表示方向与区域不符，本次手势作废。
  bool _decideMode(double dx, _SidebarRegion region) {
    switch (region) {
      case _SidebarRegion.leftStrip:
        if (dx > 0 && !_isOpen) {
          _mode = _SidebarGestureMode.opening;
        } else if (dx < 0 && _isOpen) {
          _mode = _SidebarGestureMode.closing;
        } else {
          return false;
        }

      case _SidebarRegion.rightStrip:
        // 右边缘向左滑：
        // 侧边栏关闭时 = 打开；打开时 = 关闭。
        if (dx < 0) {
          _mode = _isOpen
              ? _SidebarGestureMode.closing
              : _SidebarGestureMode.opening;
        } else {
          return false;
        }

      case _SidebarRegion.page:
        // 页面任意位置右滑 = 打开侧边栏。
        //
        // 仅纯圆盘模式（[KohaneEdgeSidebar.pageSwipeEnabled]）生效：
        // 此时没有 Tab 可点，侧边栏是唯一页面切换入口；
        // 且拖动过程中页面本就被侧边栏推开、内容被遮住，
        // 打开后页面又被遮罩禁用，因此右滑直接接管，
        // 不做内容手势区分。
        //
        // 配置 2 / 4 个页面时该开关关闭，
        // 这里直接作废手势，页面内部横向滚动不受影响。
        if (KohaneEdgeSidebar.pageSwipeEnabled && dx > 0 && !_isOpen) {
          _mode = _SidebarGestureMode.opening;
        } else {
          return false;
        }

      case _SidebarRegion.panel:
      case _SidebarRegion.barrier:
        // 面板与遮罩只负责「打开状态向左拖收起」。
        if (dx < 0 && _isOpen) {
          _mode = _SidebarGestureMode.closing;
        } else {
          return false;
        }
    }

    return true;
  }

  // ============================================================
  // 手势：抬起 / 取消
  // ============================================================

  void _onRegionPointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }

    final mode = _mode;

    // 用最后一段移动估算甩动速度。
    double velocity = 0;
    final dt = (event.timeStamp - _lastMoveTimeStamp).inMicroseconds / 1e6;
    if (dt > 0) {
      velocity = (event.position.dx - _lastMoveGlobal.dx) / dt;
    }

    _resetGesture();

    if (mode == _SidebarGestureMode.none) {
      return;
    }

    _settle(velocity);
  }

  void _onRegionPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }

    final mode = _mode;

    _resetGesture();

    if (mode != _SidebarGestureMode.none) {
      // 取消时回到最近的稳定状态。
      _settle(0);
    }
  }

  void _resetGesture() {
    _activePointer = null;
    _activeRegion = null;
    _mode = _SidebarGestureMode.none;
  }

  /// 松手/取消后的归位：
  /// 快速滑动按速度方向决定，否则按当前进度过半与否决定。
  void _settle(double velocity) {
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
              //
              // 整个页面都是「右滑打开侧边栏」的触发区：
              // 关闭状态下从页面任意位置向右拖都会跟手拖出侧边栏。
              // ----------------------------------------------------
              Transform.translate(
                offset: Offset(progress * sidebarWidth, 0),
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) =>
                      _onRegionPointerDown(event, _SidebarRegion.page),
                  onPointerMove: _onRegionPointerMove,
                  onPointerUp: _onRegionPointerUp,
                  onPointerCancel: _onRegionPointerCancel,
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
              ),

              // ----------------------------------------------------
              // 遮罩：
              // 侧边栏打开期间挡住右侧页面，禁止点击；
              // 同时支持从这里向左拖动收起侧边栏
              // （与侧边栏面板同一套手势，指针跟踪跨区域不中断）。
              // ----------------------------------------------------
              if (progress > 0)
                Positioned(
                  left: progress * sidebarWidth,
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) =>
                        _onRegionPointerDown(event, _SidebarRegion.barrier),
                    onPointerMove: _onRegionPointerMove,
                    onPointerUp: _onRegionPointerUp,
                    onPointerCancel: _onRegionPointerCancel,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),

              // ----------------------------------------------------
              // 边缘手势条：
              // 覆盖屏幕左右边缘的窄带，
              // 只接管落在这里的指针。
              // ----------------------------------------------------
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _kEdgeWidth,
                child: _buildEdgeStrip(_SidebarRegion.leftStrip),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: _kEdgeWidth,
                child: _buildEdgeStrip(_SidebarRegion.rightStrip),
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
  /// 关闭状态下侧边栏位于屏幕外，收不到这里的指针。
  Widget _buildSidebar() {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) =>
          _onRegionPointerDown(event, _SidebarRegion.panel),
      onPointerMove: _onRegionPointerMove,
      onPointerUp: _onRegionPointerUp,
      onPointerCancel: _onRegionPointerCancel,
      child: Container(
        color: const Color(0xFFF7F9FC),
        child: widget.sidebarContent ?? _buildDefaultSidebarContent(),
      ),
    );
  }

  /// 单侧边缘手势条。
  ///
  /// 使用 Listener（而非 GestureDetector）：
  /// 点击事件不受影响（Listener 不参与手势竞技），
  /// 指针移动也不会被页面里的滚动等识别器抢走。
  Widget _buildEdgeStrip(_SidebarRegion region) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => _onRegionPointerDown(event, region),
      onPointerMove: _onRegionPointerMove,
      onPointerUp: _onRegionPointerUp,
      onPointerCancel: _onRegionPointerCancel,
      child: const SizedBox.expand(),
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
}
