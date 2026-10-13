import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';

/// 封面飞行动画控制器（全局单例）。
///
/// 为什么不用 Riverpod Provider：
/// 注册锚点的 widget（如 SongTile）是纯 StatelessWidget，
/// 使用全局单例可以避免层层传递控制器。
///
/// 为什么不用 Hero：
/// 首页分支位于 StatefulShellBranch 的嵌套 Navigator 中，
/// 底部圆盘位于根 Navigator，Hero 无法跨 Navigator 配对；
/// 这里通过 Overlay 手动实现"封面从源位置飞到圆盘"。
final CoverFlightController coverFlightController = CoverFlightController();

class CoverFlightController {
  /// 锚点 ID -> 获取该锚点当前全局矩形区域
  final Map<String, Rect Function()> _anchorRectGetters = {};

  /// 根据歌曲 ID 解析封面缩略图字节
  Future<Uint8List?> Function(String songId)? coverResolver;

  _CoverFlightOverlayState? _overlayState;

  // ============================================================
  // 锚点注册
  // ============================================================

  void registerAnchor(String anchorId, Rect Function() rectGetter) {
    _anchorRectGetters[anchorId] = rectGetter;
  }

  void unregisterAnchor(String anchorId) {
    _anchorRectGetters.remove(anchorId);
  }

  // ============================================================
  // 动画层绑定
  // ============================================================

  void bindOverlay(_CoverFlightOverlayState state) {
    _overlayState = state;
  }

  void unbindOverlay(_CoverFlightOverlayState state) {
    if (_overlayState == state) {
      _overlayState = null;
    }
  }

  // ============================================================
  // 飞行入口
  // ============================================================

  /// 封面从 [fromAnchorId] 飞到导航栏圆盘（'disc' 锚点）。
  ///
  /// 任一条件不满足时静默跳过，不影响正常播放流程：
  /// - 动画层未挂载
  /// - 锚点不在屏幕上
  /// - 歌曲没有可用封面
  ///
  /// [fromBorderRadius] 用于飞行途中圆角插值：
  /// - 圆形按钮传矩形宽度一半（默认值）
  /// - 圆角方形封面传实际圆角（如 12）
  Future<void> flyToDisc({
    required String fromAnchorId,
    required String songId,
    double? fromBorderRadius,
  }) async {
    final overlay = _overlayState;
    final fromRect = _anchorRectGetters[fromAnchorId]?.call();
    final toRect = _anchorRectGetters['disc']?.call();

    if (overlay == null || fromRect == null || toRect == null) {
      return;
    }

    if (fromRect.isEmpty || toRect.isEmpty) {
      return;
    }

    final cover = await coverResolver?.call(songId);

    if (cover == null || cover.isEmpty) {
      return;
    }

    await overlay.startFlight(
      from: fromRect,
      to: toRect,
      cover: cover,
      fromBorderRadius: fromBorderRadius ?? fromRect.width / 2,
    );
  }
}

/// 飞行源/目的地锚点。
///
/// 包裹在参与飞行的 widget 外层，
/// 自动向控制器注册自己的全局矩形区域。
class FlightSourceAnchor extends StatefulWidget {
  final String anchorId;
  final Widget child;

  const FlightSourceAnchor({
    super.key,
    required this.anchorId,
    required this.child,
  });

  @override
  State<FlightSourceAnchor> createState() => _FlightSourceAnchorState();
}

class _FlightSourceAnchorState extends State<FlightSourceAnchor> {
  final GlobalKey _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    coverFlightController.registerAnchor(widget.anchorId, _rect);
  }

  @override
  void didUpdateWidget(covariant FlightSourceAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.anchorId != widget.anchorId) {
      coverFlightController.unregisterAnchor(oldWidget.anchorId);
      coverFlightController.registerAnchor(widget.anchorId, _rect);
    }
  }

  @override
  void dispose() {
    coverFlightController.unregisterAnchor(widget.anchorId);
    super.dispose();
  }

  Rect _rect() {
    final ctx = _key.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;

    if (box == null || !box.attached) {
      return Rect.zero;
    }

    final topLeft = box.localToGlobal(Offset.zero);

    return topLeft & box.size;
  }

  @override
  Widget build(BuildContext context) {
    // KeyedSubtree 保证 key 对应的布局就是 child 的布局
    return KeyedSubtree(key: _key, child: widget.child);
  }
}

/// 封面飞行动画层。
///
/// 放在底部导航栏页面的最上层（Stack 顶部），
/// 通过 [OverlayEntry] 把飞行中的封面画在所有页面之上。
///
/// 注意：本组件自身不绘制任何内容，
/// build 返回空占位即可。
class CoverFlightOverlay extends StatefulWidget {
  const CoverFlightOverlay({super.key});

  @override
  State<CoverFlightOverlay> createState() => _CoverFlightOverlayState();
}

class _CoverFlightOverlayState extends State<CoverFlightOverlay>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  OverlayEntry? _entry;

  Rect? _fromRect;
  Rect? _toRect;
  Uint8List? _cover;
  double _fromBorderRadius = 0;

  @override
  void initState() {
    super.initState();
    coverFlightController.bindOverlay(this);
  }

  @override
  void dispose() {
    coverFlightController.unbindOverlay(this);
    _entry?.remove();
    _controller?.dispose();
    super.dispose();
  }

  /// 执行一次封面飞行。
  ///
  /// 同一时间只处理一次飞行，避免快速连点叠加。
  Future<void> startFlight({
    required Rect from,
    required Rect to,
    required Uint8List cover,
    required double fromBorderRadius,
  }) async {
    if (_entry != null) {
      return;
    }

    _fromRect = from;
    _toRect = to;
    _cover = cover;
    _fromBorderRadius = fromBorderRadius;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    _entry = OverlayEntry(
      builder: (context) {
        final t = Curves.easeOutCubic.transform(_controller!.value);
        final rect = Rect.lerp(_fromRect, _toRect, t)!;

        // 圆角从源形状插值到圆形（圆盘目的地始终是圆形），
        // 飞行途中封面保持 cover 填充，矩形插值不会变形。
        final radius = lerpDouble(
          _fromBorderRadius,
          rect.width / 2,
          t,
        )!;

        return Positioned.fromRect(
          rect: rect,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Image.memory(
              _cover!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        );
      },
    );

    Overlay.of(context, rootOverlay: true).insert(_entry!);

    await _controller!.forward();

    _entry?.remove();
    _entry = null;

    _controller?.dispose();
    _controller = null;

    _fromRect = null;
    _toRect = null;
    _cover = null;
  }

  @override
  Widget build(BuildContext context) {
    // 本组件自身不绘制任何内容，
    // 飞行中的封面通过 OverlayEntry 绘制在根 Overlay 上。
    return const SizedBox.shrink();
  }
}