import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/shell/presentation/providers/nav_config_provider.dart';

/// 底部导航遮挡高度计算工具。
///
/// 用于页面列表 / 弹窗底部留白，避免被浮动导航条或纯圆盘挡住。
///
/// ## 多 Tab（≥2）
/// 返回 `导航条高度 + 底边距 + [extraGap]`。
///
/// ## 纯圆盘（1 个页面）
/// 按圆盘中心在导航区域内的位置，计算从屏幕底边向上
/// 被圆盘实际占据的高度，再加 [extraGap]：
/// - **下贴边**：露出高度 ≈ `centerSize * edgeRatio`
/// - **左右贴边且偏下**：按圆盘与屏幕底部的垂直交集
/// - **不贴边（默认位）**：等价于胶囊位上的圆盘垂直占用
/// - **圆盘整体偏上、底边空闲**：仅 [extraGap]
class KohaneBottomInset {
  KohaneBottomInset._();

  /// 吸边判定阈值（与 [KohaneFloatingBottomBar] 内一致）。
  static const double snapThreshold = 48.0;

  /// 遮挡高度之外的额外间距（内容与导航/圆盘之间的呼吸距离）。
  static const double extraGap = 16.0;

  /// 纯数字计算（便于单测 / 无 BuildContext 场景）。
  static double resolve({
    required int navItemCount,
    required double barHeight,
    required double barMarginB,
    required double discSize,
    required double discCenterOffset,
    required double discEdgeRatio,
    required Offset? discPosition,
    required double regionWidth,
  }) {
    // 多 Tab：导航条高度 + 底边距 + 额外间距。
    if (navItemCount != 1) {
      return barHeight + barMarginB + extraGap;
    }

    // 纯圆盘：区域底边对齐屏幕底，高度 = 导航条高度 + 圆盘直径，
    // 外边距为 0（与 KohaneFloatingBottomBar 一致）。
    final double regionHeight = barHeight + discSize;
    final Offset center =
        discPosition ??
        _defaultDiscCenter(
          regionHeight: regionHeight,
          regionWidth: regionWidth,
          barHeight: barHeight,
          discSize: discSize,
          discCenterOffset: discCenterOffset,
        );

    final occupied = _discOccupiedFromBottom(
      center: center,
      discSize: discSize,
      regionHeight: regionHeight,
      regionWidth: regionWidth,
      discEdgeRatio: discEdgeRatio,
    );

    return occupied + extraGap;
  }

  /// 从已读取的配置值计算（Provider / Widget 共用，避免 Ref 与 WidgetRef 类型冲突）。
  static double fromWatched({
    required List<String>? navConfig,
    required double? barHeight,
    required double? barMarginB,
    required double? discSize,
    required double? discCenterOffset,
    required double? discEdgeRatio,
    required Offset? discPosition,
    required double regionWidth,
  }) {
    return resolve(
      navItemCount:
          navConfig?.length ?? BottomNavConfigNotifier.defaultConfig.length,
      barHeight: barHeight ?? BottomNavBarHeightNotifier.defaultValue,
      barMarginB: barMarginB ?? BottomNavBarMarginBNotifier.defaultValue,
      discSize: discSize ?? BottomNavDiscSizeNotifier.defaultSize,
      discCenterOffset:
          discCenterOffset ?? BottomNavDiscCenterOffsetNotifier.defaultOffset,
      discEdgeRatio: discEdgeRatio ?? BottomNavDiscEdgeRatioNotifier.defaultRatio,
      discPosition: discPosition,
      regionWidth: regionWidth,
    );
  }

  /// Consumer / ConsumerStatefulWidget 侧：watch 配置并计算。
  static double of(WidgetRef ref, {required double regionWidth}) {
    return fromWatched(
      navConfig: ref.watch(bottomNavConfigProvider).value,
      barHeight: ref.watch(bottomNavBarHeightProvider).value,
      barMarginB: ref.watch(bottomNavBarMarginBProvider).value,
      discSize: ref.watch(bottomNavDiscSizeProvider).value,
      discCenterOffset: ref.watch(bottomNavDiscCenterOffsetProvider).value,
      discEdgeRatio: ref.watch(bottomNavDiscEdgeRatioProvider).value,
      discPosition: ref.watch(bottomNavDiscPositionProvider).value,
      regionWidth: regionWidth,
    );
  }

  /// 便捷：用 [BuildContext] 取屏幕宽度。
  static double ofContext(WidgetRef ref, BuildContext context) {
    return of(ref, regionWidth: MediaQuery.sizeOf(context).width);
  }

  /// 默认圆盘中心（与浮动底栏 `_defaultDiscPosition` 一致）。
  static Offset _defaultDiscCenter({
    required double regionHeight,
    required double regionWidth,
    required double barHeight,
    required double discSize,
    required double discCenterOffset,
  }) {
    final centerX = regionWidth / 2;
    final centerY =
        regionHeight - barHeight + discCenterOffset + discSize / 2;
    return Offset(centerX, centerY);
  }

  /// 从屏幕底边向上，圆盘实际挡住的高度。
  ///
  /// 与 [KohaneFloatingBottomBar] 纯圆盘区域坐标一致：
  /// - 区域底边 = 屏幕底边，高度 = barHeight + discSize
  /// - [center] 为圆盘中心（区域局部坐标）
  ///
  /// 规则：
  /// - 圆盘抬离底部 → 0
  /// - 真正下贴边 → 露出高度（edgeRatio）
  /// - 左右贴边近底 → 只按露出高度（角上不挡中间内容）
  /// - 默认居中近底 → 从底边到圆盘顶，上限一个直径
  static double _discOccupiedFromBottom({
    required Offset center,
    required double discSize,
    required double regionHeight,
    required double regionWidth,
    required double discEdgeRatio,
  }) {
    final double r = discSize / 2;
    final double edgeOffset = (discEdgeRatio - 0.5) * discSize;

    // 仅当圆心贴近「吸边目标位置」才算下贴边（不要用 snapThreshold 误判默认位）。
    final double bottomSnapY = regionHeight - edgeOffset;
    final bool snapBottom = (center.dy - bottomSnapY).abs() < 3.0;

    final bool snapLeft =
        (center.dx - edgeOffset).abs() < 3.0 || center.dx <= r * 0.6;
    final bool snapRight =
        (center.dx - (regionWidth - edgeOffset)).abs() < 3.0 ||
        center.dx >= regionWidth - r * 0.6;

    final double discTop = center.dy - r;
    final double discBottom = center.dy + r;

    final double visTop = discTop.clamp(0.0, regionHeight);
    final double visBottom = discBottom.clamp(0.0, regionHeight);
    final double visibleHeight = (visBottom - visTop).clamp(0.0, discSize);

    if (visibleHeight <= 0) {
      return 0;
    }

    // 圆盘整体抬离底部带：底部空闲。
    final double bottomBand = discSize * 0.4;
    if (visBottom <= regionHeight - bottomBand) {
      return 0;
    }

    // 下贴边：露出高度。
    if (snapBottom) {
      return visibleHeight;
    }

    // 左右贴边：圆盘在角落，中间内容区几乎不挡，只留露出高度。
    if (snapLeft || snapRight) {
      return visibleHeight.clamp(0.0, discSize * discEdgeRatio.clamp(0.2, 0.8));
    }

    // 默认居中：从底边到圆盘顶，不超过直径。
    return (regionHeight - visTop).clamp(0.0, discSize);
  }
}

/// 响应式底部留白高度 Provider。
///
/// 依赖导航配置与圆盘相关设置；屏幕宽度在使用处传入，
/// 或通过 [kohaneBottomInsetProvider] 在有 [BuildContext] 时计算。
final kohaneBottomInsetProvider = Provider.family<double, double>((
  ref,
  regionWidth,
) {
  // Provider 侧是 Ref，不能传给 WidgetRef 参数，走 fromWatched。
  return KohaneBottomInset.fromWatched(
    navConfig: ref.watch(bottomNavConfigProvider).value,
    barHeight: ref.watch(bottomNavBarHeightProvider).value,
    barMarginB: ref.watch(bottomNavBarMarginBProvider).value,
    discSize: ref.watch(bottomNavDiscSizeProvider).value,
    discCenterOffset: ref.watch(bottomNavDiscCenterOffsetProvider).value,
    discEdgeRatio: ref.watch(bottomNavDiscEdgeRatioProvider).value,
    discPosition: ref.watch(bottomNavDiscPositionProvider).value,
    regionWidth: regionWidth,
  );
});

/// 底部留白占位 Widget（列表末尾常用）。
class KohaneBottomInsetSpace extends ConsumerWidget {
  const KohaneBottomInsetSpace({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inset = KohaneBottomInset.ofContext(ref, context);
    return SizedBox(height: inset);
  }
}

/// 底部留白 Sliver。
class KohaneBottomInsetSliver extends ConsumerWidget {
  const KohaneBottomInsetSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inset = KohaneBottomInset.ofContext(ref, context);
    return (inset <= 0)
        ? const SliverToBoxAdapter(child: SizedBox.shrink())
        : (SliverToBoxAdapter(child: SizedBox(height: inset)));
  }
}
