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
  // 定义底部导航项配置
  final List<FloatingBottomNavItem> _navItems = const [
    FloatingBottomNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: '首页',
    ),
    FloatingBottomNavItem(
      icon: Icons.queue_music_outlined,
      activeIcon: Icons.queue_music_rounded,
      label: '歌单',
    ),
    FloatingBottomNavItem(
      icon: Icons.library_music_outlined,
      activeIcon: Icons.library_music_rounded,
      label: '乐库',
    ),
    FloatingBottomNavItem(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: '我的',
    ),
  ];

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
    // 1. 监听播放器当前状态与歌曲列表
    final playerState = ref.watch(playerControllerProvider);
    final songsAsync = ref.watch(songsProvider);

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

    return Scaffold(
      extendBody: true,
      body: widget.navigationShell,
      bottomNavigationBar: _buildBottomNavigationBar(
        isPlaying: isPlaying,
        progress: progress,
        currentSong: currentSong,
      ),
    );
  }

  /// 底部导航条的具体实现
  Widget _buildBottomNavigationBar({
    required bool isPlaying,
    required double progress,
    required SongModel? currentSong,
  }) {
    // 当前歌曲的调色板。
    //
    // 没有歌曲时使用默认颜色。
    final palette = currentSong?.palette;

    return KohaneFloatingBottomBar(
      backgroundColor: Colors.white.withValues(alpha: 0.5),

      // 当前选中的 Tab。
      selectedIndex: widget.navigationShell.currentIndex,

      // Tab 列表。
      items: _navItems,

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

      // 中央唱片封面。
      centerArtwork: _buildCenterArtwork(currentSong),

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
      // 指示器过渡动画参数
      // ============================================================

      /// 指示器从旧 Tab 滑到新 Tab 的总时长。
      slideAnimationDuration: const Duration(milliseconds: 320),

      /// 滑动曲线的加减速手感。
      ///
      /// - Curves.easeOutCubic：先快后刹车（当前默认）
      /// - Curves.easeInOutCubic：匀速起步、平滑收尾
      /// - Curves.easeOutBack：到终点时轻微回弹过头
      /// - Curves.linear：匀速滑动
      slideCurve: Curves.easeOutBack,

      /// 选中指示器的基础宽度（也是最大宽度），
      /// 建议范围 44 ~ 64。
      indicatorMaxWidth: 56.0,

      /// 呼吸期间横向拉宽的比例，
      /// 建议范围 0.05 ~ 0.30。
      indicatorStretchWidthFactor: 0.15,

      /// 呼吸时纵向鼓出的高度，
      /// 建议范围 8 ~ 24。
      indicatorExpandExtent: 8,

      /// 选中图标放大的增量，
      /// 建议范围 2 ~ 10。
      iconExpandSize: 10.0,
    );
  }

  /// 切换分支路由
  void _onTap(int index) {
    // 点击底部导航条任意按钮时，
    // 把四个顶级页面上可能打开的侧边栏全部复位。
    KohaneEdgeSidebar.requestReset();

    widget.navigationShell.goBranch(
      index,
      // 如果再次点击当前已选中的 Tab，支持回到该分支的顶层路由
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  /// 侧边栏「页面」列表选中：
  /// 复位侧边栏并切换分支路由。
  ///
  /// 切换逻辑与 [_onTap] 保持一致。
  void _onPageSelect(int index) {
    KohaneEdgeSidebar.requestReset();

    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  /// 中央唱片点击：圆盘飞入详情（羽化）+ 四钮靠拢 + 详情淡入（首页透出）。
  void _onCenterTap() {
    if (KohaneCoverFlight.isBusy || KohaneDiscCoverSlot.isClosingToDisc) {
      return;
    }

    final fromRect =
        KohaneDiscCoverSlot.stableRect ?? KohaneDiscCoverSlot.globalRect;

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
        fromRect: fromRect,
        toRect: toRect,
        child: flightChild,
      );
    });
  }

  /// 中央唱片封面：音频封面 Widget
  Widget? _buildCenterArtwork(SongModel? song) {
    if (song == null) {
      return null;
    }

    // 优先读取缩略图封面，其次原始封面
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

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
