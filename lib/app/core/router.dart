import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:kohane/app/features/favorite/presentation/favorite_page.dart';
import 'package:kohane/app/features/home/system_playlist_page.dart';
import 'package:kohane/app/features/player/pages/player_main_page.dart';
import 'package:kohane/app/features/songs/presentation/pages/song_list_page.dart';

import '../features/bottom_navigation_bar/page.dart';
import '../features/playlist/playlist_detail_page.dart';
import '../features/playlist/playlist_screen.dart';
import '../features/setting/page.dart';

// 路由定义列表
List<RouteBase> _routes = [
  // 带有底部导航栏的路由配置
  StatefulShellRoute.indexedStack(
    builder: (context, state, navigationShell) {
      return MusicBottomNavigationBarPage(navigationShell: navigationShell);
    },
    branches: _branchesRoutes,
  ),

  // 播放页主页
  GoRoute(path: '/player', builder: (context, state) => PlayerMainPage()),

  // ============================================================
  // 我的收藏
  // ============================================================
  GoRoute(path: '/favorite', builder: (context, state) => const FavoritePage()),
];

// 带有底部导航栏的路由配置
List<StatefulShellBranch> _branchesRoutes = [
  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(path: '/home', builder: (context, state) => SystemPlaylistPage()),
    ],
  ),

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

  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(path: '/song_list', builder: (context, state) => SongListPage()),
    ],
  ),

  StatefulShellBranch(
    routes: <RouteBase>[
      GoRoute(path: '/setting', builder: (context, state) => SettingPage()),
    ],
  ),
];

/// 全局路由配置对象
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

    // 路由定义列表
    routes: _routes,
  );
}
