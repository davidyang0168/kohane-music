import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widget/kohane_cover_flight.dart';
import '../../core/widget/kohane_edge_sidebar.dart';
import '../../core/widget/kohane_floating_bottom_bar.dart';
import '../player/player_provider.dart';
import '../songs/data/models/song_model.dart';
import '../songs/presentation/providers/song_list_provider.dart';
import 'nav_config_provider.dart';

/// 页面底部的导航栏
class MusicBottomNavigationBarPage extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MusicBottomNavigationBarPage({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<MusicBottomNavigationBarPage> createState() =>
      _MusicBottomNavigationBarPageState();
}

class _MusicBottomNavigationBarPageState
    extends ConsumerState<MusicBottomNavigationBarPage> {
  @override
  void initState() {
    super.initState();

    // 每帧采样中央圆盘位置，维护稳定矩形缓存，
    // 供封面飞行动画作为终点使用。
    //
    // 单次读取可能命中底部栏弹性入场动画的中途位置，
    // 稳定值只在圆盘静止时才更新。
    //
    // 成本极低：每帧一次 findRenderObject + 矩形比较。
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      KohaneDiscCoverSlot.sample();
    });

    // 注入侧边栏「页面」列表的分支切换回调。
    KohaneEdgeSidebar.onSelectPage = _onPageSelect;
  }

  @override
  void dispose() {
    // 侧边栏是静态回调，Shell 销毁时清掉，
    // 避免持有已销毁的导航对象。
    KohaneEdgeSidebar.onSelectPage = null;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 注意：
    // 播放器进度、歌曲列表、导航配置等变化频繁的 Provider
    // 都放在 [_BottomNavigationBarView] 里监听，
    // 本 Widget 不 watch 任何 Provider。
    //
    // 这样这些数据变化只会重建底部导航条自身，
    // 不会重建 body 里的分支切换容器
    // （KohaneAnimatedBranchContainer 内部有滚动驱动的动画，
    // 重建它可能触发边界异常）。
    return Scaffold(
      extendBody: true,
      body: widget.navigationShell,
      bottomNavigationBar: _BottomNavigationBarView(
        navigationShell: widget.navigationShell,
      ),
    );
  }

  /// 侧边栏「页面」列表选中：
  /// 复位侧边栏并切换分支路由。
  ///
  /// [index] 是固定分支下标（侧边栏展示全部页面，
  /// 顺序与 kBottomNavBranchOrder 一致）。
  void _onPageSelect(int index) {
    KohaneEdgeSidebar.requestReset();

    if (index < 0 || index >= kBottomNavBranchOrder.length) {
      return;
    }

    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }
}

/// 底部导航条视图。
///
/// 单独监听播放器状态、歌曲列表和导航配置：
/// 这些数据每一帧/每次保存都会变化，
/// 放在独立 Widget 里可以让变化只重建导航条自身，
/// 不影响上层 Scaffold 与分支切换容器。
class _BottomNavigationBarView extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const _BottomNavigationBarView({required this.navigationShell});

  @override
  ConsumerState<_BottomNavigationBarView> createState() =>
      _BottomNavigationBarViewState();
}

class _BottomNavigationBarViewState
    extends ConsumerState<_BottomNavigationBarView> {
  @override
  Widget build(BuildContext context) {
    // 1. 监听播放器当前状态与歌曲列表
    final playerState = ref.watch(playerControllerProvider);
    final songsAsync = ref.watch(songsProvider);

    // 2. 底部导航配置：分支 id 列表（数量 1、2 或 4，顺序即显示顺序）。
    //
    // 配置读取完成前先用默认配置，避免首帧闪烁。
    final navConfigAsync = ref.watch(bottomNavConfigProvider);
    final navConfig =
        navConfigAsync.value ?? BottomNavConfigNotifier.defaultConfig;

    // 纯圆盘模式（只配置 1 个页面）下，
    // 启用「页面任意位置右滑打开侧边栏」。
    KohaneEdgeSidebar.pageSwipeEnabled = navConfig.length == 1;

    // 3. 圆盘位置 / 吸边 / 尺寸 / 垂直偏移。
    final discPosition = ref.watch(bottomNavDiscPositionProvider).value;
    final discEdgeRatio =
        ref.watch(bottomNavDiscEdgeRatioProvider).value ??
        BottomNavDiscEdgeRatioNotifier.defaultRatio;
    final discSize =
        ref.watch(bottomNavDiscSizeProvider).value ??
        BottomNavDiscSizeNotifier.defaultSize;
    final discCenterOffset =
        ref.watch(bottomNavDiscCenterOffsetProvider).value ??
        BottomNavDiscCenterOffsetNotifier.defaultOffset;
    final barHeight =
        ref.watch(bottomNavBarHeightProvider).value ??
        BottomNavBarHeightNotifier.defaultValue;
    final barBlur =
        ref.watch(bottomNavBarBlurProvider).value ??
        BottomNavBarBlurNotifier.defaultValue;
    final barMarginH =
        ref.watch(bottomNavBarMarginHProvider).value ??
        BottomNavBarMarginHNotifier.defaultValue;
    final barMarginB =
        ref.watch(bottomNavBarMarginBProvider).value ??
        BottomNavBarMarginBNotifier.defaultValue;
    final indicatorMaxWidth =
        ref.watch(bottomNavIndicatorMaxWidthProvider).value ??
        BottomNavIndicatorMaxWidthNotifier.defaultValue;
    final indicatorExpand =
        ref.watch(bottomNavIndicatorExpandProvider).value ??
        BottomNavIndicatorExpandNotifier.defaultValue;
    final iconExpand =
        ref.watch(bottomNavIconExpandProvider).value ??
        BottomNavIconExpandNotifier.defaultValue;
    final slideDurationMs =
        ref.watch(bottomNavSlideDurationMsProvider).value ??
        BottomNavSlideDurationMsNotifier.defaultValue;

    // 获取正在播放状态
    final isPlaying = playerState?.isPlaying ?? false;

    // 获取当前播放的歌曲模型
    final currentSongId = playerState?.currentSongId;
    SongModel? currentSong;

    songsAsync.whenData((songList) {
      if (currentSongId != null) {
        try {
          currentSong = songList.firstWhere(
            (element) => element.id == currentSongId,
          );
        } catch (_) {
          currentSong = null;
        }
      }
    });

    // 计算播放进度 (0.0 ~ 1.0)
    double progress = 0.0;
    if (playerState != null && currentSong != null) {
      // duration 字段在 SongModel 中为以毫秒为单位的字符串
      final totalDurationMs = double.tryParse(currentSong!.duration) ?? 0.0;
      if (totalDurationMs > 0) {
        progress = (playerState.positionMs / totalDurationMs).clamp(0.0, 1.0);
      }
    }

    // 可见的导航项。
    final navItems = [
      for (final id in navConfig)
        FloatingBottomNavItem(
          icon: kBottomNavBranchMeta[id]!.icon,
          activeIcon: kBottomNavBranchMeta[id]!.activeIcon,
          label: kBottomNavBranchMeta[id]!.label,
        ),
    ];

    // 当前分支 id → 在可见配置里的下标。
    //
    // 当前分支被配置隐藏时（例如站在「乐库」时把它从导航里移除），
    // 下标为 -1，这里收敛到 0：
    // 底部栏要求 selectedIndex 必须是有效下标。
    final currentBranchId =
        kBottomNavBranchOrder[widget.navigationShell.currentIndex];
    final selectedIndexRaw = navConfig.indexOf(currentBranchId);
    final selectedIndex = selectedIndexRaw < 0 ? 0 : selectedIndexRaw;

    // 当前歌曲的调色板。
    //
    // 没有歌曲时使用默认颜色。
    final palette = currentSong?.palette;

    // 监听封面冻结：列表封面飞向圆盘期间保持旧图，
    // 接触圆盘后再切到当前曲，避免圆盘提前换图。
    return ValueListenableBuilder<bool>(
      valueListenable: KohaneDiscCoverSlot.artworkFrozen,
      builder: (context, frozen, _) {
        return KohaneFloatingBottomBar(
          backgroundColor: Colors.white.withValues(alpha: 0.5),

          // 当前选中的 Tab。
          selectedIndex: selectedIndex,

          // Tab 列表（按配置动态生成）。
          items: navItems,

          // 当前播放状态。
          isPlaying: isPlaying,

          // 当前播放进度。
          progress: progress,

          // ============================================================
          // 当前歌曲调色板
          // ============================================================

          /// 选中 Tab 的图标颜色。
          ///
          /// 当前歌曲有封面：
          ///     使用歌曲 primary
          ///
          /// 没有歌曲：
          ///     使用默认蓝色
          activeColor: palette?.primary ?? const Color(0xFF1E88E5),

          /// 未选中 Tab 的颜色。
          ///
          /// 这里暂时不跟随歌曲变化。
          inactiveColor: Colors.grey,

          /// 选中 Tab 的背景颜色。
          ///
          /// primary 本身可能颜色比较重，
          /// 所以降低透明度。
          activeBackgroundColor: (palette?.primary ?? const Color(0xFF1E88E5))
              .withValues(alpha: 0.15),

          // 中央唱片封面：冻结时用起飞前旧图，否则跟当前曲。
          centerArtwork: _buildCenterArtwork(currentSong, frozen: frozen),

          // 纯圆盘模式（1 个页面）：圆盘可长按拖动、吸边。
          discDraggable: navConfig.length == 1,
          discPosition: discPosition,
          discEdgeRatio: discEdgeRatio,
          centerSize: discSize,
          centerOffset: discCenterOffset,
          height: barHeight,
          blurSigmaX: barBlur,
          blurSigmaY: barBlur,
          margin: EdgeInsets.only(
            left: barMarginH,
            right: barMarginH,
            bottom: barMarginB,
          ),
          onDiscPositionChanged: (position) {
            ref.read(bottomNavDiscPositionProvider.notifier).save(position);
          },

          /// 播放进度颜色。
          ///
          /// 与当前歌曲主色保持一致。
          progressColor: palette?.primary ?? const Color(0xFF1E88E5),

          // Tab 动画。
          animType: NavItemAnimType.expandAndSqueeze,

          // Tab 点击事件。
          onTap: _onTap,

          // 中央唱片点击事件。
          onCenterTap: _onCenterTap,

          borderColor: Colors.black.withValues(alpha: 0.08),

          // ============================================================
          // 指示器过渡动画参数（可由设置页配置）
          // ============================================================

          slideAnimationDuration: Duration(
            milliseconds: slideDurationMs.round(),
          ),
          slideCurve: Curves.easeOutBack,
          indicatorMaxWidth: indicatorMaxWidth,
          indicatorStretchWidthFactor: 0.15,
          indicatorExpandExtent: indicatorExpand,
          iconExpandSize: iconExpand,
        );
      },
    );
  }

  /// 切换分支路由。
  ///
  /// [index] 是可见导航项里的下标，
  /// 先转换成固定分支下标再跳转。
  void _onTap(int index) {
    // 点击底部导航条任意按钮时，
    // 把四个顶级页面上可能打开的侧边栏全部复位。
    KohaneEdgeSidebar.requestReset();

    final branchIndex = _branchIndexOfVisible(index);

    if (branchIndex < 0) {
      return;
    }

    widget.navigationShell.goBranch(
      branchIndex,
      // 如果再次点击当前已选中的 Tab，支持回到该分支的顶层路由
      initialLocation: branchIndex == widget.navigationShell.currentIndex,
    );
  }

  /// 把「可见配置里的下标」转换为「固定分支下标」。
  ///
  /// 配置读取失败或下标越界时返回 -1，调用方直接放弃本次跳转。
  int _branchIndexOfVisible(int visibleIndex) {
    final config =
        ref.read(bottomNavConfigProvider).value ??
        BottomNavConfigNotifier.defaultConfig;

    if (visibleIndex < 0 || visibleIndex >= config.length) {
      return -1;
    }

    return kBottomNavBranchOrder.indexOf(config[visibleIndex]);
  }

  /// 中央唱片点击：圆盘飞入详情（羽化）+ 四钮靠拢 + 详情淡入（首页透出）。
  void _onCenterTap() {
    if (KohaneCoverFlight.isBusy || KohaneDiscCoverSlot.isClosingToDisc) {
      return;
    }

    // 优先稳定矩形；若当前实时位置已明显偏离（纯圆盘拖动后
    // 稳定值尚未重新积累），则改用实时 globalRect，
    // 保证起飞点始终贴在圆盘上。
    final stable = KohaneDiscCoverSlot.stableRect;
    final global = KohaneDiscCoverSlot.globalRect;
    final Rect? fromRect;
    if (stable != null &&
        global != null &&
        (stable.center - global.center).distance > 2.0) {
      fromRect = global;
    } else {
      fromRect = stable ?? global;
    }

    final playerState = ref.read(playerControllerProvider);
    final currentSongId = playerState?.currentSongId;
    SongModel? currentSong;
    final songsAsync = ref.read(songsProvider);
    songsAsync.whenData((songList) {
      if (currentSongId != null) {
        try {
          currentSong = songList.firstWhere((e) => e.id == currentSongId);
        } catch (_) {
          currentSong = null;
        }
      }
    });

    final coverPath =
        currentSong?.coverThumbnailPath ?? currentSong?.coverOriginalPath;

    // 详情页初始透明，由联动动画把 opacity 拉到 1。
    KohaneDiscCoverSlot.playerPageOpacity.value = 0;
    KohaneDiscCoverSlot.playerCoverVisible.value = false;
    if (fromRect != null) {
      KohaneDiscCoverSlot.discCoverVisible.value = false;
    }

    context.push('/player');

    if (fromRect == null) {
      KohaneDiscCoverSlot.playerPageOpacity.value = 1;
      KohaneDiscCoverSlot.playerCoverVisible.value = true;
      KohaneDiscCoverSlot.discCoverVisible.value = true;
      KohaneDiscCoverSlot.barCollapse.value = 0;
      return;
    }

    // 闭包内类型提升失效，先收成非空局部变量。
    final Rect flightFrom = fromRect;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        KohaneDiscCoverSlot.playerPageOpacity.value = 1;
        KohaneDiscCoverSlot.playerCoverVisible.value = true;
        KohaneDiscCoverSlot.discCoverVisible.value = true;
        return;
      }

      final toRect =
          KohaneDiscCoverSlot.playerCoverRect ??
          KohaneDiscCoverSlot.estimatePlayerCoverRect(context);

      final Widget flightChild;
      if (coverPath != null &&
          coverPath.isNotEmpty &&
          File(coverPath).existsSync()) {
        flightChild = Image.file(
          File(coverPath),
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      } else {
        flightChild = const ColoredBox(color: Colors.black);
      }

      KohaneCoverFlight.runDiscToPlayer(
        context: context,
        fromRect: flightFrom,
        toRect: toRect,
        child: flightChild,
      );
    });
  }

  /// 中央唱片封面：音频封面 Widget。
  ///
  /// [frozen] 为 true 时使用起飞前锁定的 [KohaneDiscCoverSlot.frozenCoverPath]，
  /// 否则跟随当前曲，并写入 [KohaneDiscCoverSlot.lastDisplayedCoverPath]
  /// 供下次 flyToDisc 冻结旧图。
  Widget? _buildCenterArtwork(SongModel? song, {required bool frozen}) {
    final String? coverPath;
    if (frozen) {
      coverPath = KohaneDiscCoverSlot.frozenCoverPath;
    } else {
      coverPath = song?.coverThumbnailPath ?? song?.coverOriginalPath;
      // 仅在非冻结时更新「上次显示路径」，供下次起飞锁定。
      KohaneDiscCoverSlot.lastDisplayedCoverPath =
          (coverPath != null && coverPath.isNotEmpty) ? coverPath : null;
    }

    if (coverPath == null || coverPath.isEmpty) {
      return null;
    }

    final coverFile = File(coverPath);
    if (!coverFile.existsSync()) {
      return null;
    }

    // Key 已挂在底部栏中央圆盘外层（无 Transform），此处不再挂 Key。
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        image: DecorationImage(image: FileImage(coverFile), fit: BoxFit.cover),
      ),
    );
  }
}
