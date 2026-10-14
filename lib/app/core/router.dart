import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:kohane/app/features/favorite/presentation/favorite_page.dart';
import 'package:kohane/app/features/home/system_playlist_page.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import 'package:kohane/app/features/player/pages/player_main_page.dart';
import 'package:kohane/app/features/songs/data/models/song_model.dart';
import 'package:kohane/app/features/songs/presentation/pages/song_list_page.dart';
import 'package:kohane/app/features/songs/presentation/widgets/song_list_screen.dart';

import '../features/bottom_navigation_bar/page.dart';
import '../features/playlist/playlist_detail_page.dart';
import '../features/playlist/playlist_screen.dart';
import '../features/setting/about_page.dart';
import '../features/setting/lyrics/lyric_settings_page.dart';
import '../features/setting/music_library_management/repair_index_page.dart';
import '../features/setting/music_library_management/scan_directories_page.dart';
import '../features/setting/page.dart';
import '../features/setting/statistics/statistics_page.dart';
import '../features/setting/sync/sync_settings_page.dart';
import 'widget/kohane_animated_branch_container.dart';

// ============================================================
// 路由定义列表
// ============================================================

List<RouteBase> _routes = [
  // ============================================================
  // 带有底部导航栏的路由
  // ============================================================
  //
  // 使用 StatefulShellRoute + 自定义 navigatorContainerBuilder，
  // 四个分支页面切换时带有左右滑动过渡动画，
  // 同时保留各分支的导航状态。
  StatefulShellRoute(
    builder: (context, state, navigationShell) {
      return MusicBottomNavigationBarPage(navigationShell: navigationShell);
    },
    navigatorContainerBuilder: (context, navigationShell, children) {
      return KohaneAnimatedBranchContainer(
        currentIndex: navigationShell.currentIndex,
        children: children,
      );
    },
    branches: _branchesRoutes,
  ),

  // ============================================================
  // 播放页主页
  //
  // 方案 B：自下而上轻微滑入 + 淡入；返回时反向下滑淡出。
  // 仅使用路由页过渡，不使用 Overlay 封面飞行，
  // 避免返回时飞行层残留/循环导致无法点击。
  // ============================================================
  GoRoute(
    path: '/player',
    pageBuilder: (context, state) {
      return CustomTransitionPage<void>(
        key: state.pageKey,
        child: const PlayerMainPage(),
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        barrierColor: Colors.black,
        opaque: true,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              // 自下而上约 12% 屏高，手感接近面板升起，又不至于拖沓。
              position: Tween<Offset>(
                begin: const Offset(0, 0.12),
                end: Offset.zero,
              ).animate(curved),
              child: ColoredBox(color: Colors.black, child: child),
            ),
          );
        },
      );
    },
  ),
];

// ============================================================
// 带有底部导航栏的路由
// ============================================================

List<StatefulShellBranch> _branchesRoutes = [
  // ============================================================
  // 首页 Branch
  // ============================================================
  //
  // /home
  // /home/system_playlist
  // /home/favorite
  //
  // 这三个页面都属于首页 Branch，
  // 因此都会保留底部导航栏。
  //
  // ============================================================
  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(
        path: '/home',
        builder: (context, state) => const SystemPlaylistPage(),
        routes: [
          // ======================================================
          // 系统歌单详情
          // ======================================================
          GoRoute(
            path: 'system_playlist',
            builder: (context, state) {
              final extra = state.extra;

              if (extra is! Map<String, dynamic>) {
                return const Scaffold(body: Center(child: Text('系统歌单参数错误')));
              }

              final title = extra['title'];
              final description = extra['description'];
              final songList = extra['songList'];
              final sourceType = extra['sourceType'];
              final sourceName = extra['sourceName'];
              final headerIcon = extra['headerIcon'];
              if (title is! String ||
                  description is! String ||
                  songList is! List<SongModel> ||
                  sourceType is! SongSourceType ||
                  sourceName is! String ||
                  headerIcon is! IconData) {
                return const Scaffold(body: Center(child: Text('系统歌单参数错误')));
              }

              return SongListScreen(
                title: title,
                description: description,
                songList: songList,
                source: SongSource(type: sourceType, name: sourceName),
                showBackButton: true,
                headerIcon: headerIcon,
              );
            },
          ),

          // ======================================================
          // 我的收藏
          // ======================================================
          GoRoute(
            path: 'favorite',
            builder: (context, state) => const FavoritePage(),
          ),
        ],
      ),
    ],
  ),

  // ============================================================
  // 歌单 Branch
  // ============================================================
  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(
        path: '/playlist',
        builder: (context, state) => PlaylistScreen(),
        routes: [
          GoRoute(
            path: 'detail/:id',
            builder: (context, state) {
              final playlistId = state.pathParameters['id']!;

              return PlaylistDetailPage(playlistId: playlistId);
            },
          ),
        ],
      ),
    ],
  ),

  // ============================================================
  // 歌曲 Branch
  // ============================================================
  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(path: '/song_list', builder: (context, state) => SongListPage()),
    ],
  ),

  // ============================================================
  // 设置 Branch
  // ============================================================
  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(
        path: '/setting',
        builder: (context, state) => SettingPage(),
        routes: [
          // 数据统计
          GoRoute(
            path: 'statistics',
            builder: (context, state) => const StatisticsPage(),
          ),
          // 扫描音乐
          GoRoute(
            path: 'scan_directories',
            builder: (context, state) => const ScanDirectoriesPage(),
          ),
          // 修复索引
          GoRoute(
            path: 'repair_index',
            builder: (context, state) => const RepairIndexPage(),
          ),
          //歌词设置
          GoRoute(
            path: 'lyrics',
            builder: (context, state) => const LyricSettingsPage(),
          ),
          // 同步设置
          GoRoute(
            path: 'sync',
            builder: (context, state) => const SyncSettingsPage(),
          ),
          // 关于
          GoRoute(
            path: 'about',
            builder: (context, state) => const AboutPage(),
          ),
        ],
      ),
    ],
  ),
];

// ============================================================
// 全局路由配置
// ============================================================

class AppRouter {
  AppRouter._();

  static final GoRouter router = GoRouter(
    // 初始加载页面
    initialLocation: '/home',

    // 路由重定向守卫
    redirect: (BuildContext context, GoRouterState state) => null,

    // 全局 404 错误处理页面
    errorBuilder: (context, state) {
      return Scaffold(body: Center(child: Text('页面未找到: ${state.error}')));
    },

    routes: _routes,
  );
}
