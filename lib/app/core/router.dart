import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kohane/app/core/widgets/kohane_edge_sidebar.dart';
import 'package:kohane/app/features/shell/presentation/providers/nav_config_provider.dart';
import 'package:kohane/app/features/settings/navigation_bar/presentation/pages/nav_bar_settings_page.dart';
import 'package:kohane/app/features/favorites/presentation/pages/favorite_page.dart';
import 'package:kohane/app/features/home/presentation/pages/home_page.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import 'package:kohane/app/features/player/presentation/pages/player_main_page.dart';
import 'package:kohane/app/features/songs/data/models/song_model.dart';
import 'package:kohane/app/features/songs/presentation/pages/song_list_page.dart';
import 'package:kohane/app/features/songs/presentation/pages/library_browse_page.dart';
import 'package:kohane/app/features/songs/presentation/widgets/song_list_screen.dart';
import 'package:kohane/app/features/songs/data/models/library_group.dart';

import '../features/shell/presentation/pages/shell_page.dart';
import '../features/playlists/presentation/pages/playlist_detail_page.dart';
import '../features/playlists/presentation/pages/playlist_page.dart';
import '../features/settings/presentation/pages/about_page.dart';
import '../features/settings/presentation/pages/permissions_page.dart';
import '../features/settings/lyrics/presentation/pages/lyric_settings_page.dart';
import '../features/settings/library/presentation/pages/external_media_settings_page.dart';
import '../features/settings/library/presentation/pages/media_source_edit_page.dart';
import '../features/settings/library/presentation/pages/media_sources_page.dart';
import '../features/settings/library/presentation/pages/repair_index_page.dart';
import '../features/settings/library/presentation/pages/local_music_settings_page.dart';
import '../features/settings/library/presentation/pages/remote_cache_settings_page.dart';
import '../features/cache/presentation/pages/cache_manager_page.dart';
import '../features/settings/library/presentation/pages/scan_directories_page.dart';
import '../features/settings/library/data/models/media_source_model.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import '../features/settings/statistics/presentation/pages/statistics_page.dart';
import '../features/settings/sync/presentation/pages/sync_settings_page.dart';
import 'widgets/kohane_animated_branch_container.dart';
import '../core/theme/app_colors.dart';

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
      return ShellPage(navigationShell: navigationShell);
    },
    navigatorContainerBuilder: (context, navigationShell, children) {
      // 切换时长与底栏指示器共用 bottom_nav_slide_duration_ms；
      // 横向滑动切换由 page_swipe_to_switch / page_swipe_sensitivity 控制。
      // 仅顶级页（/home、/playlists、/song_list、/settings）允许滑动；
      // 子页需监听路由变化，故用 routeInformationProvider 驱动重建。
      return Consumer(
        builder: (context, ref, _) {
          final ms =
              ref.watch(bottomNavSlideDurationMsProvider).value ??
              BottomNavSlideDurationMsNotifier.defaultValue;
          final swipeSettingOn =
              ref.watch(pageSwipeToSwitchProvider).value ??
              PageSwipeToSwitchNotifier.defaultValue;
          final sensitivity =
              ref.watch(pageSwipeSensitivityProvider).value ??
              PageSwipeSensitivityNotifier.defaultValue;
          final router = GoRouter.of(context);

          return ListenableBuilder(
            listenable: router.routeInformationProvider,
            builder: (context, _) {
              final path = router.routeInformationProvider.value.uri.path;
              final atTopLevel = _isTopLevelBranchPath(path);
              return KohaneAnimatedBranchContainer(
                currentIndex: navigationShell.currentIndex,
                duration: Duration(milliseconds: ms.round()),
                swipeEnabled: swipeSettingOn && atTopLevel,
                swipeSensitivity: sensitivity,
                onSwipeAdjacent: (direction) {
                  // 二次校验：子页过程中不切换。
                  final nowPath =
                      router.routeInformationProvider.value.uri.path;
                  if (!_isTopLevelBranchPath(nowPath)) return;

                  final currentBranch = navigationShell.currentIndex;
                  final nextBranch = currentBranch + direction;
                  if (nextBranch < 0 ||
                      nextBranch >= kBottomNavBranchOrder.length) {
                    return;
                  }
                  KohaneEdgeSidebar.requestReset();
                  navigationShell.goBranch(nextBranch);
                },
                children: children,
              );
            },
          );
        },
      );
    },
    branches: _branchesRoutes,
  ),

  // ============================================================
  // 播放页主页
  //
  // opaque:false 让底层首页在过渡中透出；
  // 页面透明度由 KohaneDiscCoverSlot.playerPageOpacity 与飞行同步驱动，
  // 路由层不做额外淡入，避免与联动动画抢时序。
  // ============================================================
  GoRoute(
    path: '/cache_manager',
    builder: (context, state) {
      final raw = state.uri.queryParameters['path'] ?? '';
      final relative = raw.isEmpty ? '' : Uri.decodeQueryComponent(raw);
      final kindRaw = state.uri.queryParameters['kind'];
      CacheRootKind? kind;
      if (kindRaw == 'audio') kind = CacheRootKind.audio;
      if (kindRaw == 'covers') kind = CacheRootKind.covers;
      return CacheManagerPage(kind: kind, relativePath: relative);
    },
  ),
  GoRoute(
    path: '/player',
    pageBuilder: (context, state) {
      return CustomTransitionPage<void>(
        key: state.pageKey,
        child: const PlayerMainPage(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        barrierColor: Colors.transparent,
        opaque: false,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return child;
        },
      );
    },
  ),
];

// ============================================================
// 带有底部导航栏的路由
// ============================================================

/// 是否处于某个分支的顶级页（非子路由）。
///
/// 仅这些路径允许横向滑动切换分支：
/// `/home`、`/playlists`、`/song_list`、`/settings`。
bool _isTopLevelBranchPath(String path) {
  const tops = {'/home', '/playlists', '/song_list', '/settings'};
  return tops.contains(path);
}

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
        builder: (context, state) => const HomePage(),
        routes: [
          // ======================================================
          // 系统歌单详情
          // ======================================================
          GoRoute(
            path: 'system_playlist',
            builder: (context, state) {
              final extra = state.extra;

              if (extra is! Map<String, dynamic>) {
                return Scaffold(
                  backgroundColor: context.appColors.scaffoldBg,
                  body: Center(
                    child: Text(
                      '系统歌单参数错误',
                      style: TextStyle(color: context.appColors.primaryText),
                    ),
                  ),
                );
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
                return Scaffold(
                  backgroundColor: context.appColors.scaffoldBg,
                  body: Center(
                    child: Text(
                      '系统歌单参数错误',
                      style: TextStyle(color: context.appColors.primaryText),
                    ),
                  ),
                );
              }

              // ValueKey：同一 path 切换「最近播放 / 最近添加」时强制新 State，
              // 避免 ScrollController 残留 offset。
              return SongListScreen(
                key: ValueKey('system_playlist_${sourceType.name}_$title'),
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
            path: 'favorites',
            builder: (context, state) => const FavoritePage(),
          ),

          // ======================================================
          // 文件夹 / 专辑 / 歌手浏览
          // ======================================================
          GoRoute(
            path: 'folders',
            builder: (context, state) =>
                const LibraryBrowsePage(kind: LibraryBrowseKind.folder),
          ),
          GoRoute(
            path: 'albums',
            builder: (context, state) =>
                const LibraryBrowsePage(kind: LibraryBrowseKind.album),
          ),
          GoRoute(
            path: 'artists',
            builder: (context, state) =>
                const LibraryBrowsePage(kind: LibraryBrowseKind.artist),
          ),

          // ======================================================
          // 分组详情（歌曲列表）
          // ======================================================
          GoRoute(
            path: 'library_group',
            builder: (context, state) {
              final extra = state.extra;

              if (extra is! Map<String, dynamic>) {
                return Scaffold(
                  backgroundColor: context.appColors.scaffoldBg,
                  body: Center(
                    child: Text(
                      '分组参数错误',
                      style: TextStyle(color: context.appColors.primaryText),
                    ),
                  ),
                );
              }

              final title = extra['title'];
              final description = extra['description'];
              final songList = extra['songList'];
              final sourceType = extra['sourceType'];
              final sourceId = extra['sourceId'];
              final sourceName = extra['sourceName'];
              final headerIcon = extra['headerIcon'];

              if (title is! String ||
                  description is! String ||
                  songList is! List<SongModel> ||
                  sourceType is! SongSourceType ||
                  sourceId is! String ||
                  sourceName is! String ||
                  headerIcon is! IconData) {
                return Scaffold(
                  backgroundColor: context.appColors.scaffoldBg,
                  body: Center(
                    child: Text(
                      '分组参数错误',
                      style: TextStyle(color: context.appColors.primaryText),
                    ),
                  ),
                );
              }

              return SongListScreen(
                title: title,
                description: description,
                songList: songList,
                source: SongSource(
                  type: sourceType,
                  id: sourceId,
                  name: sourceName,
                ),
                showBackButton: true,
                headerIcon: headerIcon,
              );
            },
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
        path: '/playlists',
        builder: (context, state) => PlaylistPage(),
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
        path: '/settings',
        builder: (context, state) => SettingsPage(),
        routes: [
          // 数据统计
          GoRoute(
            path: 'statistics',
            builder: (context, state) => const StatisticsPage(),
          ),
          // 本地音乐（扫描 / 外置歌词封面 / 修复索引 / 重建封面）
          GoRoute(
            path: 'local_music',
            builder: (context, state) => const LocalMusicSettingsPage(),
            routes: [
              GoRoute(
                path: 'scan_directories',
                builder: (context, state) => const ScanDirectoriesPage(),
              ),
              GoRoute(
                path: 'external_media',
                builder: (context, state) => const ExternalMediaSettingsPage(),
              ),
              GoRoute(
                path: 'repair_index',
                builder: (context, state) => const RepairIndexPage(),
              ),
            ],
          ),
          GoRoute(
            path: 'remote_cache',
            builder: (context, state) => const RemoteCacheSettingsPage(),
          ),
          // 媒体库服务器（OpenList 等）
          GoRoute(
            path: 'media_sources',
            builder: (context, state) => const MediaSourcesPage(),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) {
                  final existing = state.extra is MediaSourceModel
                      ? state.extra as MediaSourceModel
                      : null;
                  return MediaSourceEditPage(existing: existing);
                },
              ),
            ],
          ),
          //歌词设置
          GoRoute(
            path: 'lyrics',
            builder: (context, state) => const LyricSettingsPage(),
          ),
          // 导航栏配置
          GoRoute(
            path: 'nav_bar',
            builder: (context, state) => const NavBarSettingsPage(),
          ),
          // 权限管理
          GoRoute(
            path: 'permissions',
            builder: (context, state) => const PermissionsPage(),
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
          // 我的歌单（从「设置」入口进入，返回仍在设置分支）
          GoRoute(
            path: 'playlists',
            builder: (context, state) =>
                const PlaylistPage(showBackButton: true),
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
    ],
  ),
];

// ============================================================
// 全局路由配置
// ============================================================

class AppRouter {
  AppRouter._();

  /// 上一次完成定位的路由：
  /// 用于区分「App 启动的首次定位」与「运行期间的正常导航」。
  ///
  /// 首次 redirect 执行前该值为 null。
  static String? _lastRedirectLocation;

  /// 根导航 Key：无 BuildContext 时（如播放器）可用于 Toast。
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    // 初始加载页面
    initialLocation: '/home',

    // 路由重定向守卫
    //
    // 仅对「App 启动进入默认路由」生效：
    // 底部导航配置里不包含「首页」时，默认进入第一个配置的页面。
    //
    // 应用运行期间的正常导航（例如侧边栏点「首页」）
    // 不受此规则影响——侧边栏展示全部页面，
    // 用户显式跳转到被导航配置隐藏的页面是合法操作。
    redirect: (BuildContext context, GoRouterState state) async {
      final config = await ProviderScope.containerOf(
        context,
        listen: false,
      ).read(bottomNavConfigProvider.future);

      // 是否为启动后的首次定位。
      final isInitial = _lastRedirectLocation == null;
      _lastRedirectLocation = state.matchedLocation;

      if (isInitial &&
          state.matchedLocation == '/home' &&
          !config.contains('home')) {
        return '/${config.first}';
      }

      return null;
    },

    // 全局 404 错误处理页面
    errorBuilder: (context, state) {
      return Scaffold(
        backgroundColor: context.appColors.scaffoldBg,
        body: Center(
          child: Text(
            '页面未找到: ${state.error}',
            style: TextStyle(color: context.appColors.primaryText),
          ),
        ),
      );
    },

    routes: _routes,
  );
}
