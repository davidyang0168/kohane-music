// lib/app/core/widget/kohane_cover_flight.dart

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart'
    show Ticker, TickerCallback, TickerProvider;

/// 封面飞行动画。
///
/// 与 Hero 不同，本组件不依赖 Navigator 与路由转场，
/// 可以在任意两个已渲染的控件之间做"共享元素"式飞行动画，
/// 因此适用于：
///
/// 1. 跨 Navigator 的转场（如分支页面 -> 底部导航中央圆盘）；
/// 2. 没有路由跳转的转场（如点击播放按钮后封面飞到圆盘）。
///
/// 使用约定：
/// - 起点 [fromRect] 与终点 [toRect] 必须在调用本方法前一次性确定；
/// - 终点建议使用 [KohaneDiscCoverSlot.stableRect]
///   （圆盘静止时持续测定的稳定位置），
///   而不是点击瞬间的实时读数——底部栏可能带有弹性入场动画，
///   瞬时值是动画中途的偏移位置；
/// - 本方法会在起飞前对终点做一次合理性校验，
///   不合格直接跳过飞行并输出日志，不会带着错误目标起飞；
/// - 飞行途中不会再重新解析任何坐标，
///   轨迹是完全确定的起点->终点插值。
class KohaneCoverFlight {
  KohaneCoverFlight._();

  /// 调试开关。
  ///
  /// 开启后每次飞行会把起点/终点矩形输出到控制台，
  /// 被判定为"不合理"而取消的飞行也会输出。
  ///
  /// ⚠️ 定位完成后请置回 false，避免生产环境刷日志。
  static bool debugEnabled = false;

  static void _log(String message) {
    if (debugEnabled) {
      debugPrint('[KohaneCoverFlight] $message');
    }
  }

  /// 执行一次封面飞行。
  static void fly({
    required BuildContext context,
    required Rect fromRect,
    required Rect toRect,
    required Widget child,
    BorderRadius? fromBorderRadius,
    BorderRadius? toBorderRadius,
    Duration duration = const Duration(milliseconds: 450),
    Curve curve = Curves.easeOutCubic,
    VoidCallback? onCompleted,
    /// 接近终点时是否通知中央圆盘做落地弹跳。
    /// 飞向播放页时应为 false，避免离场时圆盘误弹跳。
    bool notifyDiscOnArrival = true,
    /// 接近终点时飞行层是否渐隐（圆盘→播放页时开启，
    /// 避免与详情页上下羽化封面硬切重叠）。
    bool fadeOutNearEnd = false,
    /// 渐隐起始进度（曲线变换后的 t，0~1），默认 0.62。
    double fadeOutStart = 0.62,
    /// 进入渐隐区间时回调一次（用于提前显示播放页封面做交叉溶解）。
    VoidCallback? onFadeOutStarted,
  }) {
    final overlay = Overlay.maybeOf(context);

    if (overlay == null) {
      onCompleted?.call();
      return;
    }

    // -------------------------------------------------------------
    // 起飞前一次性确定并校验终点。
    //
    // 校验规则：
    // 1. 终点矩形尺寸正常（非零，非重建中的过渡尺寸）；
    // 2. 终点在屏幕可见区域内（允许少量溢出）。
    //
    // 不合格说明读取坐标的时机不对，
    // 此时宁可放弃本次动画，
    // 也不能带着错误目标起飞。
    // -------------------------------------------------------------
    final screenRect = Offset.zero & MediaQuery.of(context).size;

    final isTargetValid =
        toRect.width >= 8 &&
        toRect.height >= 8 &&
        toRect.overlaps(screenRect.inflate(100));

    if (!isTargetValid) {
      _log('skip fly: invalid target=$toRect, from=$fromRect');

      onCompleted?.call();
      return;
    }

    // 圆角默认值：源一般为小圆角封面，终点为圆形圆盘。
    final sourceRadius = fromBorderRadius ?? BorderRadius.circular(12);
    final targetRadius = toBorderRadius ?? BorderRadius.circular(999);

    // 每次飞行创建一个独立的 TickerProvider，
    // 不需要侵入调用方的 State。
    final controller = AnimationController(
      vsync: const _SimpleVsync(),
      duration: duration,
    );

    late final OverlayEntry entry;

    entry = OverlayEntry(
      builder: (overlayContext) {
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // 起点与终点在起飞前已确定，
            // 飞行途中不再重新解析任何坐标。
            final t = curve.transform(controller.value);

            final rect = Rect.lerp(fromRect, toRect, t)!;

            final radius = BorderRadius.lerp(sourceRadius, targetRadius, t)!;

            // 接近终点渐隐：t 从 fadeOutStart → 1.0，透明度 1 → 0。
            double opacity = 1.0;
            if (fadeOutNearEnd && fadeOutStart < 1.0) {
              if (t <= fadeOutStart) {
                opacity = 1.0;
              } else {
                opacity = (1.0 - (t - fadeOutStart) / (1.0 - fadeOutStart))
                    .clamp(0.0, 1.0);
              }
            }

            return Positioned(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  child: ClipRRect(
                    borderRadius: radius,
                    child: SizedBox.expand(child: child),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    _log('fly start: from=$fromRect, to=$toRect');

    overlay.insert(entry);

    // 飞行接近终点（约接触圆盘）时通知中央圆盘做弹跳缩放，
    // 略早于 completed，让放大与落地叠在同一瞬间。
    var arrivalNotified = false;
    var fadeOutStarted = false;

    controller.addListener(() {
      final raw = controller.value;
      final t = curve.transform(raw);

      if (notifyDiscOnArrival && !arrivalNotified && raw >= 0.88) {
        arrivalNotified = true;
        KohaneDiscCoverSlot.notifyCoverArrived();
      }

      if (fadeOutNearEnd &&
          !fadeOutStarted &&
          t >= fadeOutStart) {
        fadeOutStarted = true;
        onFadeOutStarted?.call();
      }
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (notifyDiscOnArrival && !arrivalNotified) {
          arrivalNotified = true;
          KohaneDiscCoverSlot.notifyCoverArrived();
        }
        if (fadeOutNearEnd && !fadeOutStarted) {
          fadeOutStarted = true;
          onFadeOutStarted?.call();
        }
        entry.remove();
        controller.dispose();
        onCompleted?.call();
      }
    });

    controller.forward();
  }

  /// 从任意起点飞到中央圆盘。
  ///
  /// 适用于轮播播放按钮、今日雷达播放按钮等：
  /// 点击后用 [coverPath] 对应封面从 [fromRect] 飞到圆盘。
  ///
  /// [coverPath] 为空或文件不存在时，使用黑色占位飞行，
  /// 保证始终对应列表第一首歌（不跳过、不换成其它有封面的歌）。
  ///
  /// 终点优先使用 [KohaneDiscCoverSlot.stableRect]；
  /// 尚无稳定值时最多再等 [maxWaitFrames] 帧，
  /// 超时则回退到 [KohaneDiscCoverSlot.globalRect]。
  /// 圆盘不在屏幕上时静默跳过，不影响播放流程。
  static void flyToDisc({
    required BuildContext context,
    required Rect fromRect,
    String? coverPath,
    BorderRadius? fromBorderRadius,
    int maxWaitFrames = 8,
  }) {
    final path = coverPath;
    final hasCover =
        path != null && path.isNotEmpty && File(path).existsSync();

    final Widget flightChild = hasCover
        ? Image.file(
            File(path!),
            fit: BoxFit.cover,
            gaplessPlayback: true,
          )
        : const ColoredBox(color: Colors.black);

    void doFly(Rect toRect) {
      if (!context.mounted) {
        return;
      }

      fly(
        context: context,
        fromRect: fromRect,
        toRect: toRect,
        fromBorderRadius: fromBorderRadius ?? BorderRadius.circular(12),
        child: flightChild,
      );
    }

    final stable = KohaneDiscCoverSlot.stableRect;

    if (stable != null) {
      doFly(stable);
      return;
    }

    // 尚无稳定值（圆盘刚出现 / 刚换歌）：最多再等若干帧。
    var attempts = 0;

    void trySample() {
      if (!context.mounted) {
        return;
      }

      attempts++;

      final discRect =
          KohaneDiscCoverSlot.stableRect ?? KohaneDiscCoverSlot.globalRect;

      if (discRect != null &&
          (KohaneDiscCoverSlot.stableRect != null ||
              attempts >= maxWaitFrames)) {
        doFly(discRect);
        return;
      }

      if (attempts < maxWaitFrames) {
        WidgetsBinding.instance.addPostFrameCallback((_) => trySample());
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => trySample());
  }
}

/// 底部导航中央圆盘的注册槽位。
///
/// 底部导航在构建中央封面时把 [artworkKey] 挂到封面外层。
///
/// 终点坐标有两类读法：
///
/// - [globalRect]：实时原始读数。
///   底部栏对圆盘可能带有弹性入场动画，
///   动画期间读到的瞬时值是偏移位置，不可靠；
/// - [stableRect]：通过 [sample] 持续采样、
///   只有连续多帧位置不变才被采纳的稳定矩形，
///   即圆盘的真实落点。
///   飞行动画应始终使用它作为终点。
///
/// 使用方式：
/// 1. 底部导航（或任意常驻组件）通过
///    `SchedulerBinding.instance.addPersistentFrameCallback`
///    每帧调用 [sample]；
/// 2. 飞行发起方读取 [stableRect] 作为终点。
class KohaneDiscCoverSlot {
  KohaneDiscCoverSlot._();

  /// 判定两次采样"位置一致"的容差（逻辑像素）。
  static const double _stableTolerance = 2.0;

  /// 连续多少帧位置不变才采纳为稳定矩形。
  static const int _stableFrames = 4;

  /// 中央封面外层挂载的全局 Key。
  static final GlobalKey artworkKey = GlobalKey(
    debugLabel: 'kohane-disc-cover',
  );

  /// 播放详情页中间封面区域 Key，供圆盘 ↔ 播放页共享元素飞行读取终点/起点。
  static final GlobalKey playerCoverKey = GlobalKey(
    debugLabel: 'kohane-player-cover',
  );

  /// 播放页封面是否显示。
  ///
  /// 圆盘飞入播放页期间先隐藏，落地后显示，避免与飞行层叠闪白。
  /// 播放页返回圆盘时同样先隐藏再飞。
  static final ValueNotifier<bool> playerCoverVisible = ValueNotifier<bool>(
    true,
  );

  /// 底部圆盘封面是否显示（飞行离场/返场期间可临时隐藏）。
  static final ValueNotifier<bool> discCoverVisible = ValueNotifier<bool>(true);

  /// 播放页请求关闭（系统返回 / 侧滑）时回调。
  /// 由 MusicPlayerPage 注册，执行封面飞回后再 pop。
  static VoidCallback? onPlayerCloseRequested;

  /// 估算播放页中间封面的全局矩形（与 MusicPlayerPage 布局参数一致）。
  ///
  /// 用于 push 后首帧尚未完成布局时的飞行终点兜底。
  static Rect estimatePlayerCoverRect(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final topBarHeight = padding.top + 56.0;
    const bottomControlsHeight = 300.0;
    return Rect.fromLTRB(
      0,
      topBarHeight,
      size.width,
      size.height - bottomControlsHeight,
    );
  }

  /// 读取播放页封面当前全局矩形。
  static Rect? get playerCoverRect {
    final renderObject = playerCoverKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  /// 封面飞行接触圆盘时的监听列表。
  ///
  /// 由中央圆盘在 initState 注册、dispose 移除；
  /// [KohaneCoverFlight.fly] 接近终点时调用 [notifyCoverArrived]。
  static final List<VoidCallback> _arrivedListeners = [];

  /// 注册「封面飞到圆盘」回调。
  static void addCoverArrivedListener(VoidCallback listener) {
    _arrivedListeners.add(listener);
  }

  /// 取消注册「封面飞到圆盘」回调。
  static void removeCoverArrivedListener(VoidCallback listener) {
    _arrivedListeners.remove(listener);
  }

  /// 通知所有监听方：封面已接触圆盘。
  static void notifyCoverArrived() {
    // 拷贝后再回调，避免监听方在回调里增删列表导致并发修改。
    for (final listener in List<VoidCallback>.of(_arrivedListeners)) {
      listener();
    }
  }

  /// 上一帧采样到的矩形。
  static Rect? _lastSample;

  /// 连续与上一帧一致的次数。
  static int _stableCount = 0;

  /// 最近一次被采纳的稳定矩形（圆盘静止位置）。
  static Rect? _stableRect;

  /// 读取中央封面当前的全局矩形（实时原始值）。
  ///
  /// 圆盘尚未构建（如无正在播放歌曲）或不在屏幕上时返回 null。
  static Rect? get globalRect {
    final renderObject = artworkKey.currentContext?.findRenderObject();

    if (renderObject is! RenderBox || !renderObject.attached) {
      return null;
    }

    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  /// 圆盘静止时的稳定全局矩形。
  ///
  /// 还没有积累出稳定值（如刚启动、圆盘刚出现）时返回 null。
  static Rect? get stableRect => _stableRect;

  /// 每帧采样一次圆盘位置，维护稳定矩形缓存。
  ///
  /// 底部栏的弹性入场动画期间，
  /// 圆盘位置每帧都在变，这些中间值全部不会被采纳；
  /// 只有动画结束、位置静止后，
  /// 连续 [_stableFrames] 帧不变的矩形才会成为新的稳定值。
  ///
  /// 该方法非常轻量（一次 findRenderObject + 矩形比较），
  /// 适合挂在 persistentFrameCallback 中每帧调用。
  static void sample() {
    final rect = globalRect;

    if (rect == null) {
      _lastSample = null;
      _stableCount = 0;
      return;
    }

    final isSameAsLast =
        _lastSample != null &&
        (_lastSample!.center - rect.center).distance <= _stableTolerance &&
        (_lastSample!.width - rect.width).abs() <= _stableTolerance;

    if (isSameAsLast) {
      _stableCount++;

      if (_stableCount >= _stableFrames) {
        _stableRect = rect;
      }
    } else {
      _lastSample = rect;
      _stableCount = 1;
    }
  }
}

/// 仅用于驱动一次性飞行动画的 TickerProvider。
class _SimpleVsync implements TickerProvider {
  const _SimpleVsync();

  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}
