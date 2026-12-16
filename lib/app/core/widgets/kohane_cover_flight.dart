// lib/app/core/widgets/kohane_cover_flight.dart

import 'dart:io';
import 'dart:math' as math;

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

  /// 矩形四边与宽高均有限且宽高为正，才可安全用于 Overlay Positioned。
  ///
  /// 从播放列表/歌词页返回时，封面 Key 可能尚未布局或已卸载，
  /// `localToGlobal & size` 会得到含 NaN 的 Rect，进而触发
  /// `Stack height isNaN` 断言。
  static bool _isFiniteRect(Rect r) {
    return r.left.isFinite &&
        r.top.isFinite &&
        r.right.isFinite &&
        r.bottom.isFinite &&
        r.width.isFinite &&
        r.height.isFinite &&
        r.width > 0 &&
        r.height > 0;
  }

  /// 插值后仍保证可用于 Positioned 的矩形；失败返回 null。
  static Rect? _safeLerpRect(Rect a, Rect b, double t) {
    if (!_isFiniteRect(a) || !_isFiniteRect(b) || !t.isFinite) {
      return null;
    }
    final rect = Rect.lerp(a, b, t.clamp(0.0, 1.0));
    if (rect == null || !_isFiniteRect(rect)) {
      return null;
    }
    return rect;
  }

  /// 全局飞行互斥锁：同一时刻只允许一次 Overlay 飞行，
  /// 避免返回时重复起飞导致图片循环飞、页面无法点击。
  static bool _busy = false;

  /// 当前是否有封面飞行在进行。
  static bool get isBusy => _busy;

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
    /// 接近终点时飞行层是否整体渐隐。
    bool fadeOutNearEnd = false,
    /// 渐隐起始进度（曲线变换后的 t，0~1），默认 0.62。
    double fadeOutStart = 0.62,
    /// 进入渐隐区间时回调一次（用于提前显示播放页封面做交叉溶解）。
    VoidCallback? onFadeOutStarted,
    /// 是否在飞行过程中逐步加上与播放页一致的上下边缘羽化
    /// （圆盘→详情：羽化加强；详情→圆盘：羽化减弱）。
    bool edgeFade = false,
    /// true = 从强羽化到无羽化（详情→圆盘）；false = 从无到强（圆盘→详情）。
    bool edgeFadeReverse = false,
  }) {
    final overlay = Overlay.maybeOf(context);

    if (overlay == null) {
      onCompleted?.call();
      return;
    }

    // 已有飞行在进行：直接跳过，不排队、不叠加。
    if (_busy) {
      _log('skip fly: another flight in progress');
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

    _busy = true;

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

    void finish() {
      if (entry.mounted) {
        entry.remove();
      }
      controller.dispose();
      _busy = false;
      onCompleted?.call();
    }

    entry = OverlayEntry(
      builder: (overlayContext) {
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // 起点与终点在起飞前已确定，
            // 飞行途中不再重新解析任何坐标。
            final t = curve.transform(controller.value);

            final rect = _safeLerpRect(fromRect, toRect, t);
            if (rect == null) {
              return const SizedBox.shrink();
            }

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

            // 上下边缘羽化强度（与 MusicPlayerPage 封面 ShaderMask 同思路）。
            final double fadeStrength;
            if (!edgeFade) {
              fadeStrength = 0.0;
            } else if (edgeFadeReverse) {
              fadeStrength = 1.0 - t;
            } else {
              fadeStrength = t;
            }

            Widget content = SizedBox.expand(child: child);

            if (fadeStrength > 0.001) {
              // 与播放页一致的目标 stops：0.0, 0.35, 0.55, 1.0
              final topOpaque = 0.02 + (0.35 - 0.02) * fadeStrength;
              final bottomOpaque = 0.98 - (0.98 - 0.55) * fadeStrength;

              content = ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0.0, topOpaque, bottomOpaque, 1.0],
                  ).createShader(bounds);
                },
                child: content,
              );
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
                    child: content,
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

      if (fadeOutNearEnd && !fadeOutStarted && t >= fadeOutStart) {
        fadeOutStarted = true;
        onFadeOutStarted?.call();
      }
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (notifyDiscOnArrival && !arrivalNotified) {
          arrivalNotified = true;
          KohaneDiscCoverSlot.notifyCoverArrived();
        }
        if (fadeOutNearEnd && !fadeOutStarted) {
          fadeOutStarted = true;
          onFadeOutStarted?.call();
        }
        finish();
      }
    });

    controller.forward();
  }

  /// 圆盘 → 详情：封面飞行 + 上下羽化 + 底栏四钮靠拢 + 详情页淡入。
  ///
  /// 曲线非匀速：位移 easeInOutCubic，页面 opacity easeOutCubic，
  /// 底栏挤压 easeInOutCubic。到位瞬间详情 opacity=1、封面接上。
  static void runDiscToPlayer({
    required BuildContext context,
    required Rect fromRect,
    required Rect toRect,
    required Widget child,
    Duration duration = const Duration(milliseconds: 520),
    VoidCallback? onCompleted,
  }) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null || _busy) {
      onCompleted?.call();
      return;
    }

    if (!_isFiniteRect(fromRect) || !_isFiniteRect(toRect)) {
      _log('runDiscToPlayer skip: non-finite rect from=$fromRect to=$toRect');
      onCompleted?.call();
      return;
    }

    final screenRect = Offset.zero & MediaQuery.of(context).size;
    if (toRect.width < 8 ||
        toRect.height < 8 ||
        !toRect.overlaps(screenRect.inflate(100))) {
      onCompleted?.call();
      return;
    }

    _busy = true;
    KohaneDiscCoverSlot.discCoverVisible.value = false;
    KohaneDiscCoverSlot.playerCoverVisible.value = false;
    KohaneDiscCoverSlot.playerPageOpacity.value = 0;
    KohaneDiscCoverSlot.barCollapse.value = 0;

    final controller = AnimationController(vsync: const _SimpleVsync(), duration: duration);
    final moveT = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);
    final pageT = CurvedAnimation(parent: controller, curve: Curves.easeOutCubic);
    final barT = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);

    final sourceRadius = BorderRadius.circular(999);
    final targetRadius = BorderRadius.zero;

    late final OverlayEntry entry;

    void finish() {
      if (entry.mounted) {
        entry.remove();
      }
      controller.dispose();
      KohaneDiscCoverSlot.playerPageOpacity.value = 1;
      KohaneDiscCoverSlot.barCollapse.value = 1;
      KohaneDiscCoverSlot.playerCoverVisible.value = true;
      // 停留在详情时圆盘保持隐藏；底栏保持挤压态。
      KohaneDiscCoverSlot.discCoverVisible.value = false;
      _busy = false;
      onCompleted?.call();
    }

    entry = OverlayEntry(
      builder: (ctx) {
        return AnimatedBuilder(
          animation: controller,
          builder: (_, __) {
            final t = moveT.value;
            final rect = _safeLerpRect(fromRect, toRect, t);
            if (rect == null) {
              return const SizedBox.shrink();
            }
            final radius = BorderRadius.lerp(sourceRadius, targetRadius, t)!;
            final fadeStrength = t;
            final topOpaque = 0.02 + (0.35 - 0.02) * fadeStrength;
            final bottomOpaque = 0.98 - (0.98 - 0.55) * fadeStrength;

            Widget content = SizedBox.expand(child: child);
            if (fadeStrength > 0.001) {
              content = ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0.0, topOpaque, bottomOpaque, 1.0],
                  ).createShader(bounds);
                },
                child: content,
              );
            }

            // 末端与真实封面交叉：最后 18% 飞行层渐隐。
            double layerOpacity = 1.0;
            if (t > 0.82) {
              layerOpacity = (1.0 - (t - 0.82) / 0.18).clamp(0.0, 1.0);
            }

            return Positioned(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: IgnorePointer(
                child: Opacity(
                  opacity: layerOpacity,
                  child: ClipRRect(borderRadius: radius, child: content),
                ),
              ),
            );
          },
        );
      },
    );

    overlay.insert(entry);

    var coverRevealed = false;
    controller.addListener(() {
      final page = pageT.value;
      final bar = barT.value;
      KohaneDiscCoverSlot.playerPageOpacity.value =
          page.isFinite ? page.clamp(0.0, 1.0) : 0.0;
      KohaneDiscCoverSlot.barCollapse.value =
          bar.isFinite ? bar : 0.0;
      if (!coverRevealed && moveT.value >= 0.82) {
        coverRevealed = true;
        KohaneDiscCoverSlot.playerCoverVisible.value = true;
      }
      entry.markNeedsBuild();
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        finish();
      }
    });

    controller.forward();
  }

  /// 详情 → 圆盘：封面下移成圆 + 详情淡出 + 首页透出 + 底栏外扩。
  ///
  /// 时序（总时长默认 800ms）：
  /// - 详情页约 0～50% 快速淡出，避免挡住底栏；
  /// - 0.70～0.90：底栏宽度从收拢撑到常态（过程可见）；
  /// - 0.90～1.00：宽度弹性过冲再复原；
  /// - 封面位移贯穿全程，接近圆盘时再显示圆盘本体（无落地弹跳）。
  static void runPlayerToDisc({
    required BuildContext context,
    required Rect fromRect,
    required Rect toRect,
    required Widget child,
    Duration duration = const Duration(milliseconds: 800),
    VoidCallback? onCompleted,
  }) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null || _busy) {
      onCompleted?.call();
      return;
    }

    // 播放列表/歌词页返回时封面矩形可能含 NaN，必须拦截。
    if (!_isFiniteRect(fromRect) || !_isFiniteRect(toRect)) {
      _log('runPlayerToDisc skip: non-finite rect from=$fromRect to=$toRect');
      onCompleted?.call();
      return;
    }

    final screenRect = Offset.zero & MediaQuery.of(context).size;
    if (toRect.width < 8 ||
        toRect.height < 8 ||
        !toRect.overlaps(screenRect.inflate(100))) {
      onCompleted?.call();
      return;
    }

    _busy = true;
    KohaneDiscCoverSlot.isClosingToDisc = true;
    KohaneDiscCoverSlot.playerCoverVisible.value = false;
    KohaneDiscCoverSlot.discCoverVisible.value = false;
    KohaneDiscCoverSlot.playerPageOpacity.value = 1;
    // 进入详情时底栏已是挤压态。
    KohaneDiscCoverSlot.barCollapse.value = 1;

    final controller = AnimationController(
      vsync: const _SimpleVsync(),
      duration: duration,
    );
    final moveT = CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOutCubic,
    );

    final sourceRadius = BorderRadius.zero;
    final targetRadius = BorderRadius.circular(999);

    late final OverlayEntry entry;
    var arrivalNotified = false;

    void finish() {
      if (entry.mounted) {
        entry.remove();
      }
      controller.dispose();
      KohaneDiscCoverSlot.playerPageOpacity.value = 0;
      KohaneDiscCoverSlot.barCollapse.value = 0;
      KohaneDiscCoverSlot.playerCoverVisible.value = true;
      KohaneDiscCoverSlot.discCoverVisible.value = true;
      _busy = false;
      onCompleted?.call();
    }

    entry = OverlayEntry(
      builder: (ctx) {
        return AnimatedBuilder(
          animation: controller,
          builder: (_, __) {
            final t = moveT.value;
            final rect = _safeLerpRect(fromRect, toRect, t);
            if (rect == null) {
              return const SizedBox.shrink();
            }
            final radius = BorderRadius.lerp(sourceRadius, targetRadius, t)!;
            // 羽化从强到弱。
            final fadeStrength = 1.0 - t;
            final topOpaque = 0.02 + (0.35 - 0.02) * fadeStrength;
            final bottomOpaque = 0.98 - (0.98 - 0.55) * fadeStrength;

            Widget content = SizedBox.expand(child: child);
            if (fadeStrength > 0.001) {
              content = ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0.0, topOpaque, bottomOpaque, 1.0],
                  ).createShader(bounds);
                },
                child: content,
              );
            }

            return Positioned(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: IgnorePointer(
                child: ClipRRect(borderRadius: radius, child: content),
              ),
            );
          },
        );
      },
    );

    overlay.insert(entry);

    controller.addListener(() {
      final raw = controller.value;

      // 详情页在前 50% 内快速淡出（easeOut），之后保持全透明，
      // 避免挡住「圆盘接触导航条 → 底栏外扩」这段。
      final double pageFade = Curves.easeOutCubic.transform(
        (raw / 0.50).clamp(0.0, 1.0),
      );
      KohaneDiscCoverSlot.playerPageOpacity.value = 1.0 - pageFade;

      // 圆盘接近导航条后：
      // 1) 0.70～0.92：导航条宽度从收拢 → 常态（easeOutCubic）
      // 2) 0.92～1.00：轻微弹性过冲再回弹（collapse 约 -0.12）
      if (raw < 0.70) {
        KohaneDiscCoverSlot.barCollapse.value = 1.0;
      } else if (raw < 0.92) {
        final t = Curves.easeOutCubic.transform((raw - 0.70) / 0.22);
        KohaneDiscCoverSlot.barCollapse.value = 1.0 - t;
      } else {
        final s = (raw - 0.92) / 0.08;
        KohaneDiscCoverSlot.barCollapse.value =
            -0.12 * math.sin(s * math.pi);
      }

      // 接近终点时显示圆盘，但不做落地弹跳（放大再缩小）。
      // 列表封面飞入圆盘仍走 notifyCoverArrived，不受影响。
      if (!arrivalNotified && raw >= 0.88) {
        arrivalNotified = true;
        KohaneDiscCoverSlot.discCoverVisible.value = true;
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
      }

      entry.markNeedsBuild();
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (!arrivalNotified) {
          KohaneDiscCoverSlot.discCoverVisible.value = true;
          KohaneDiscCoverSlot.unfreezeDiscArtwork();
        }
        finish();
      }
    });

    controller.forward();
  }

  /// 从任意起点飞到中央圆盘。
  ///
  /// 适用于歌曲列表、轮播播放按钮、今日雷达等：
  /// 点击后用 [coverPath] 对应封面从 [fromRect] 飞到圆盘。
  ///
  /// [coverPath] 为空或文件不存在时，使用黑色占位飞行，
  /// 保证始终对应列表第一首歌（不跳过、不换成其它有封面的歌）。
  ///
  /// 起飞瞬间会冻结圆盘封面为起飞前的旧图；
  /// 飞行接触圆盘时再解除冻结，圆盘才切到新曲封面。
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

    // 调用方应在 play() 之前已 freezeDiscArtwork；
    // 若未冻结则此处兜底冻结，避免圆盘提前换图。
    if (!KohaneDiscCoverSlot.artworkFrozen.value) {
      KohaneDiscCoverSlot.freezeDiscArtwork(
        KohaneDiscCoverSlot.lastDisplayedCoverPath,
      );
    }

    void doFly(Rect toRect) {
      if (!context.mounted) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      fly(
        context: context,
        fromRect: fromRect,
        toRect: toRect,
        fromBorderRadius: fromBorderRadius ?? BorderRadius.circular(12),
        child: flightChild,
        // 接触圆盘时 notifyCoverArrived → unfreeze + 弹跳。
        notifyDiscOnArrival: true,
        onCompleted: () {
          // 兜底：若未触发 arrival 通知（例如被取消），也要解冻。
          KohaneDiscCoverSlot.unfreezeDiscArtwork();
        },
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
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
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
      } else {
        // 超时仍无终点：放弃飞行，解除冻结让圆盘直接显示新曲。
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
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

  /// 列表/卡片封面飞向圆盘期间，是否冻结圆盘封面不跟随当前曲切换。
  ///
  /// true：底栏继续显示 [frozenCoverPath]（起飞瞬间的旧封面），
  /// 直到飞行接触圆盘后由 [unfreezeDiscArtwork] 解除。
  /// false：底栏正常跟随当前播放曲封面。
  static final ValueNotifier<bool> artworkFrozen = ValueNotifier<bool>(false);

  /// 冻结期间圆盘应显示的封面路径（可为 null 表示无封面占位）。
  static String? frozenCoverPath;

  /// 底栏最近一次实际渲染的封面路径（非冻结时由底栏写入）。
  ///
  /// [flyToDisc] 起飞时用它锁定旧封面，避免 play() 已切歌后读不到旧图。
  static String? lastDisplayedCoverPath;

  /// 冻结圆盘封面为指定路径，飞行期间不随当前曲更新。
  static void freezeDiscArtwork(String? path) {
    frozenCoverPath = path;
    artworkFrozen.value = true;
  }

  /// 解除封面冻结，底栏立刻切到当前播放曲封面。
  static void unfreezeDiscArtwork() {
    if (!artworkFrozen.value) {
      return;
    }
    artworkFrozen.value = false;
    frozenCoverPath = null;
  }

  /// 播放页请求关闭（系统返回 / 侧滑）时回调。
  /// 由 MusicPlayerPage 注册，执行封面飞回动画（不在此直接 pop）。
  static VoidCallback? onPlayerCloseRequested;

  /// 飞回圆盘动画结束后回调。
  /// 由 PlayerMainPage 注册：打开 canPop 并真正 pop 一次，
  /// 避免 canPop:false 时 maybePop 再次触发 onPopInvoked 导致循环飞。
  static VoidCallback? onPlayerCloseFlightCompleted;

  /// 正在从详情飞回圆盘并准备关闭（动画中或等待 pop）。
  /// PopScope 在此期间不再次启动关闭流程。
  static bool isClosingToDisc = false;

  /// 底栏挤压进度：0 = 有圆盘槽（四钮+圆盘），1 = 圆盘离开后四钮均分。
  static final ValueNotifier<double> barCollapse = ValueNotifier<double>(0);

  /// 播放详情页整体透明度：进入 0→1，退出 1→0（与飞行同步）。
  static final ValueNotifier<double> playerPageOpacity = ValueNotifier<double>(
    1,
  );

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
    if (!renderObject.hasSize) {
      return null;
    }
    final size = renderObject.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return null;
    }
    final offset = renderObject.localToGlobal(Offset.zero);
    if (!offset.dx.isFinite || !offset.dy.isFinite) {
      return null;
    }
    return offset & size;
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
  ///
  /// 同时解除封面冻结，让底栏立刻切到当前播放曲封面，
  /// 与飞行层落地对齐。
  static void notifyCoverArrived() {
    unfreezeDiscArtwork();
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

  /// 主动清空稳定矩形缓存。
  ///
  /// 纯圆盘模式下拖动/吸边结束后应立即调用，
  /// 避免飞行仍使用拖动前的旧坐标作为起点。
  static void invalidateStableRect() {
    _stableRect = null;
    _lastSample = null;
    _stableCount = 0;
  }

  /// 每帧采样一次圆盘位置，维护稳定矩形缓存。
  ///
  /// 底部栏的弹性入场动画期间，
  /// 圆盘位置每帧都在变，这些中间值全部不会被采纳；
  /// 只有动画结束、位置静止后，
  /// 连续 [_stableFrames] 帧不变的矩形才会成为新的稳定值。
  ///
  /// 若当前读数与已缓存的稳定矩形明显偏离（例如用户拖动了圆盘），
  /// 立即作废旧稳定值，调用方会回退到 [globalRect]，
  /// 避免「飞出点」停在拖动前的旧位置。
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

    // 当前位置已明显离开旧稳定点：立刻作废，防止飞行用旧坐标。
    if (_stableRect != null &&
        ((_stableRect!.center - rect.center).distance > _stableTolerance ||
            (_stableRect!.width - rect.width).abs() > _stableTolerance)) {
      _stableRect = null;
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
