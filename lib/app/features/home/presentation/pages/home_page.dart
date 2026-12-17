import '../../../../core/widgets/kohane_loading.dart';
// lib/app/features/home/presentation/pages/home_page.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../core/widgets/kohane_cover_flight.dart';
import '../../../../core/widgets/kohane_edge_sidebar.dart';
import '../../../favorites/presentation/providers/favorite_provider.dart';
import '../../../player/data/models/play_mode.dart';
import '../../../songs/data/models/song_source.dart';
import '../../../player/presentation/providers/player_provider.dart';
import '../../../songs/data/models/song_model.dart';
import '../widgets/carousel_banner_card.dart';
import '../../data/repositories/home_repository.dart';
import '../../../../core/theme/app_colors.dart';

/// 今日雷达 Provider。
///
/// 只在进入首页时加载一次，
/// 不跟随播放统计实时刷新。
final _radarProvider = FutureProvider.autoDispose<List<HomeRadarItem>>((
  ref,
) async {
  final repository = HomeRepository();

  return repository.getTodayRadar();
});

/// 常听精选 Provider。
///
/// 监听 [playRecordVersionProvider]：
/// 播放器每成功记录一次有效播放，版本号 +1，
/// 这里自动重新加载，保证「常听精选」实时更新。
final _frequentlyListenedProvider =
    FutureProvider.autoDispose<List<HomeFavoriteItem>>((ref) async {
      // 监听有效播放记录版本号，
      // 每记录一次有效播放触发一次重新加载。
      ref.watch(playRecordVersionProvider);

      final repository = HomeRepository();

      return repository.getFrequentlyListened();
    });

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final HomeRepository _repository = HomeRepository();

  /// 常听精选各封面项的 context，
  /// 按歌曲 id 分别记录，
  /// 点击时用于计算飞行动画起点。
  final Map<String, BuildContext> _favoriteCoverContexts = {};

  /// 今日雷达播放按钮 Key，
  /// 用于封面飞行动画读取起点矩形。
  final GlobalKey _radarPlayButtonKey = GlobalKey(
    debugLabel: 'radar-play-button',
  );

  @override
  void initState() {
    super.initState();

    // 调试期间开启飞行日志，排查飞行位置问题，
    // 定位完成后删除此行。
    KohaneCoverFlight.debugEnabled = true;
  }

  @override
  void dispose() {
    _favoriteCoverContexts.clear();

    super.dispose();
  }

  /// 打开系统歌单详情页。
  ///
  /// 系统歌单详情属于首页 Branch，
  /// 因此通过 GoRouter 的子路由打开。
  Future<void> _openSystemPlaylist({
    required String title,
    required String description,
    required String rule,
    required SongSourceType sourceType,
    required IconData headerIcon,
  }) async {
    final count = await _repository.getRuleCount(rule);

    final List<SongModel> songs;

    switch (rule) {
      case 'smartRecommend':
        songs = await _repository.getSmartRecommend(count);
        break;

      case 'recentPlayed':
        songs = await _repository.getRecentPlayed(count);
        break;

      case 'recentAdded':
        songs = await _repository.getRecentAdded(count);
        break;

      case 'mostPlayed':
        songs = await _repository.getMostPlayed(count);
        break;

      case 'leastPlayed':
        songs = await _repository.getLeastPlayed(count);
        break;

      default:
        return;
    }

    if (!mounted) {
      return;
    }

    context.push(
      '/home/system_playlist',
      extra: {
        'title': title,
        'description': description,
        'songList': songs,
        'sourceType': sourceType,
        'sourceName': title,
        'headerIcon': headerIcon,
      },
    );
  }

  Future<void> _playSongs({
    required List<SongModel> songs,
    required SongSource source,
    required PlayMode mode,
  }) async {
    if (songs.isEmpty) {
      return;
    }

    await ref
        .read(playerControllerProvider.notifier)
        .playSystemPlaylist(
          songIds: songs.map((song) => song.id).toList(),
          index: 0,
          source: source,
          mode: mode,
        );
  }

  /// 常听精选点击：封面飞到中央圆盘，然后开始播放。
  Future<void> _onFavoriteItemTap(HomeFavoriteItem item) async {
    // 点击瞬间即可确定播放的是当前这首歌，
    // 因此飞行与播放同时进行，无需等待播放器状态。

    // play() 之前立刻冻结，避免底栏跟着 currentSong 提前换图。
    KohaneDiscCoverSlot.freezeDiscArtwork(
      KohaneDiscCoverSlot.lastDisplayedCoverPath,
    );

    // 在当前帧布局完成后再读取起点/终点矩形：
    //
    // 点击那一刻底部导航可能正处于自身入场动画或重建中，
    // 同步读取的坐标可能不是最终位置，
    // 因此把矩形计算推迟到下一帧。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final coverContext = _favoriteCoverContexts[item.song.id];

      if (coverContext == null) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final renderObject = coverContext.findRenderObject();

      if (renderObject is! RenderBox || !renderObject.attached) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final fromRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;

      _startCoverFlight(song: item.song, fromRect: fromRect);
    });

    await _playSongs(
      songs: [item.song],
      source: SongSource(type: SongSourceType.systemFavorite, name: '常听精选'),
      mode: PlayMode.singleLoop,
    );
  }

  /// 启动一次封面飞行。
  ///
  /// 起点 [fromRect] 由调用方在 postFrameCallback 中读取后传入；
  /// 终点由 [KohaneCoverFlight.flyToDisc] 用稳定矩形确定。
  /// 无封面时飞黑色占位，不跳过动画。
  void _startCoverFlight({required SongModel song, required Rect fromRect}) {
    final coverPath = song.coverThumbnailPath;

    KohaneCoverFlight.flyToDisc(
      context: context,
      fromRect: fromRect,
      coverPath: coverPath,
      fromBorderRadius: BorderRadius.circular(12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final favoriteCountAsync = ref.watch(favoriteCountProvider);
    final radarAsync = ref.watch(_radarProvider);
    final frequentlyListenedAsync = ref.watch(_frequentlyListenedProvider);

    // 播放统计版本号变化后，_frequentlyListenedProvider 会重新加载，
    // 此时它会短暂进入 loading 状态，
    // 但 Riverpod 会保留上一份数据（value 不为 null）。
    //
    // 这里只要已有数据，就继续展示旧内容：
    // 1. 刷新期间不出现整页 loading，避免白屏闪烁；
    // 2. SingleChildScrollView 不重建，滚动位置不丢失。
    final radarItems = radarAsync.value;
    final frequentlyListenedItems = frequentlyListenedAsync.value;

    final Widget body;

    if (radarItems != null && frequentlyListenedItems != null) {
      body = _buildHomeBody(
        radarItems: radarItems,
        frequentlyListenedItems: frequentlyListenedItems,
        favoriteCountAsync: favoriteCountAsync,
      );
    } else {
      body = radarAsync.when(
        loading: () => const Center(child: KohaneLoading.page()),
        error: (error, stackTrace) => Center(
          child: Text(
            '首页数据加载失败：$error',
            style: TextStyle(color: context.appColors.secondaryText),
          ),
        ),
        data: (radar) {
          // 雷达已就绪，等待常听精选首次加载。
          return frequentlyListenedAsync.when(
            loading: () => const Center(child: KohaneLoading.page()),
            error: (error, stackTrace) => Center(
              child: Text(
                '首页数据加载失败：$error',
                style: TextStyle(color: context.appColors.secondaryText),
              ),
            ),
            data: (frequentlyListened) {
              return _buildHomeBody(
                radarItems: radar,
                frequentlyListenedItems: frequentlyListened,
                favoriteCountAsync: favoriteCountAsync,
              );
            },
          );
        },
      );
    }

    // 用边缘手势侧边栏包裹：
    // 左右边缘滑动可拖出侧边栏，
    // 子页面（系统歌单详情等）没有此手势。
    return KohaneEdgeSidebar(
      child: Scaffold(
        backgroundColor: context.appColors.scaffoldBg,
        // 标题随内容滚动，不固定置顶。
        body: body,
      ),
    );
  }

  /// 首页内容主体。
  ///
  /// 从 build 中拆出来，
  /// 保证首次加载完成后刷新数据时 widget 类型不变，
  /// SingleChildScrollView 的滚动位置得以保留。
  Widget _buildHomeBody({
    required List<HomeRadarItem> radarItems,
    required List<HomeFavoriteItem> frequentlyListenedItems,
    required AsyncValue<int> favoriteCountAsync,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '系统歌单',
                style: TextStyle(
                  color: context.appColors.primaryText,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          // 1. 系统播放轮播区
          //
          // 排除区：轮播图自己横向翻页，
          // 这里的右滑不打开侧边栏。
          // 💡 再包一层：拦截横向滚动通知，避免松手后带动整页竖滑。
          const PageSwipeExcludeZone(
            id: 'home_carousel',
            child: _HorizontalScrollIsolate(
              child: CarouselBannerCard(),
            ),
          ),
          const SizedBox(height: 16),

          // 2. 快捷金刚区
          //
          // 排除区：金刚区横向滚动浏览，
          // 这里的右滑不打开侧边栏。
          PageSwipeExcludeZone(
            id: 'home_quick_access',
            child: _HorizontalScrollIsolate(
              child: _buildQuickAccessGrid(context),
            ),
          ),
          const SizedBox(height: 16),

          // 3. 我的收藏卡片
          _buildFavoritesCard(context, favoriteCountAsync),
          const SizedBox(height: 24),

          // 4. 今日雷达
          _buildRecommendationCard(context, radarItems),
          const SizedBox(height: 24),

          // 5. 常听精选
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '常听精选',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.appColors.primaryText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '听不够的单曲循环',
                style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
              ),
            ],
          ),
          const SizedBox(height: 14),

          _buildNewReleasesGrid(context, frequentlyListenedItems),

          const KohaneBottomInsetSpace(),
        ],
      ),
    );
  }

  /// 浅色渐变在暗色主题下压暗，避免卡片过亮。
  List<Color> _themeGradient(BuildContext context, List<Color> lightColors) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return lightColors;
    final blend = context.appColors.cardBg;
    return [
      for (final c in lightColors) Color.lerp(c, blend, 0.72)!,
    ];
  }

  /// 2. 金刚区。
  ///
  /// 包含：
  /// - 智能推荐（默认第一位）
  /// - 最近播放
  /// - 最近添加
  /// - 最多播放
  /// - 最少播放
  Widget _buildQuickAccessGrid(BuildContext context) {
    final items = [
      {
        'title': '智能推荐',
        'subtitle': '此刻听什么',
        'colors': [const Color(0xFFE0E7FF), const Color(0xFFC7D2FE)],
        'icon': Icons.auto_awesome,
        'rule': 'smartRecommend',
        'sourceType': SongSourceType.systemSmartRecommend,
      },
      {
        'title': '最近播放',
        'subtitle': '播放记录',
        'colors': [const Color(0xFFFFE4EC), const Color(0xFFFFC9D9)],
        'icon': Icons.history,
        'rule': 'recentPlayed',
        'sourceType': SongSourceType.systemRecentPlayed,
      },
      {
        'title': '最近添加',
        'subtitle': '最新入库',
        'colors': [const Color(0xFFE0F2FE), const Color(0xFFBAE6FD)],
        'icon': Icons.add_circle_outline,
        'rule': 'recentAdded',
        'sourceType': SongSourceType.systemRecentAdded,
      },
      {
        'title': '最多播放',
        'subtitle': '播放排行',
        'colors': [const Color(0xFFD1FAE5), const Color(0xFFA7F3D0)],
        'icon': Icons.bar_chart,
        'rule': 'mostPlayed',
        'sourceType': SongSourceType.systemMostPlayed,
      },
      {
        'title': '最少播放',
        'subtitle': '寻找冷门',
        'colors': [const Color(0xFFFEF3C7), const Color(0xFFFDE68A)],
        'icon': Icons.hourglass_empty_rounded,
        'rule': 'leastPlayed',
        'sourceType': SongSourceType.systemLeastPlayed,
      },
    ];

    // 💡 横向金刚区：Clamping 减少边缘回弹传导到外层竖滑
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      child: Row(
        children: items.map((item) {
          final title = item['title'] as String;
          final rule = item['rule'] as String;
          final sourceType = item['sourceType'] as SongSourceType;
          final rawColors = item['colors'] as List<Color>;
          final gradientColors = _themeGradient(context, rawColors);

          return Container(
            width: 110,
            margin: const EdgeInsets.only(right: 10),
            child: _buildSmallCard(
              title: title,
              subtitle: item['subtitle'] as String,
              gradientColors: gradientColors,
              icon: item['icon'] as IconData,
              onTap: () {
                _openSystemPlaylist(
                  title: title,
                  description: item['subtitle'] as String,
                  rule: rule,
                  sourceType: sourceType,
                  headerIcon: item['icon'] as IconData,
                );
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSmallCard({
    required String title,
    required String subtitle,
    required List<Color> gradientColors,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 90,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: context.appColors.primaryText,
                  ),
                ),
                Icon(icon, size: 16, color: context.appColors.secondaryText),
              ],
            ),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: context.appColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }

  /// 3. 我的收藏卡片。
  Widget _buildFavoritesCard(
    BuildContext context,
    AsyncValue<int> favoriteCountAsync,
  ) {
    final subtitle = favoriteCountAsync.when(
      loading: () => '正在加载收藏数量...',
      error: (_, __) => '收藏数量获取失败',
      data: (count) => '$count 首红心标记歌曲',
    );

    return GestureDetector(
      onTap: () {
        context.push('/home/favorites');
      },
      child: Container(
        width: double.infinity,
        height: 95,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: _themeGradient(context, const [Color(0xFFFFE4E6), Color(0xFFFECDD3)]),
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '我的收藏',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: context.appColors.primaryText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: context.appColors.secondaryText),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.appColors.cardBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.favorite,
                color: Color(0xFFFF5252),
                size: 22,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 4. 今日雷达。
  Widget _buildRecommendationCard(
    BuildContext context,
    List<HomeRadarItem> items,
  ) {
    return GestureDetector(
      onTap: items.isEmpty
          ? null
          : () {
              context.push(
                '/home/system_playlist',
                extra: {
                  'title': '今日雷达',
                  'description': '唤醒灵感的声音',
                  'songList': items.map((item) => item.song).toList(),
                  'sourceType': SongSourceType.systemRadar,
                  'sourceName': '今日雷达',
                  'headerIcon': Icons.radar,
                },
              );
            },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: _themeGradient(context, const [Color(0xFFCFFAFE), Color(0xFF67E8F9)]),
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D67E8F9),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '今日雷达',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: context.appColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '唤醒灵感的声音',
                      style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
                    ),
                  ],
                ),
                Consumer(
                  builder: (context, ref, child) {
                    final playerState = ref.watch(playerControllerProvider);

                    final isRadarSource =
                        playerState?.source.type == SongSourceType.systemRadar;

                    final isPlaying =
                        isRadarSource && playerState?.isPlaying == true;

                    return KeyedSubtree(
                      key: _radarPlayButtonKey,
                      child: HeartbeatPlayButton(
                        isPlaying: isPlaying,
                        onPressed: items.isEmpty
                            ? null
                            : () => _toggleRadarPlayback(items),
                        themeColor: const Color(0xFF0E7490),
                        size: 40,
                        iconSize: 25,
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '暂时没有可推荐的歌曲',
                  style: TextStyle(fontSize: 13, color: context.appColors.secondaryText),
                ),
              )
            else
              ...items.take(3).map(_buildRecSongRow),
          ],
        ),
      ),
    );
  }

  /// 今日雷达播放/暂停。
  Future<void> _toggleRadarPlayback(List<HomeRadarItem> items) async {
    if (items.isEmpty) {
      return;
    }

    final playerState = ref.read(playerControllerProvider);

    final isRadarSource =
        playerState?.source.type == SongSourceType.systemRadar;

    // 当前播放源就是“今日雷达”
    if (isRadarSource) {
      await ref.read(playerControllerProvider.notifier).togglePlayPause();
      return;
    }

    // 当前播放的不是“今日雷达”，重新播放今日雷达。
    // 播放前：从雷达播放按钮飞第一首封面到中央圆盘。
    _flyRadarCoverToDisc(items.first.song);

    await _playSongs(
      songs: items.map((item) => item.song).toList(),
      source: SongSource(type: SongSourceType.systemRadar, name: '今日雷达'),
      mode: PlayMode.loop,
    );
  }

  /// 今日雷达播放按钮 → 中央圆盘封面飞行。
  ///
  /// 始终使用列表第一首歌；无封面时使用黑色占位。
  void _flyRadarCoverToDisc(SongModel song) {
    final coverPath = song.coverThumbnailPath;

    // play() 之前立刻冻结，避免底栏跟着 currentSong 提前换图。
    KohaneDiscCoverSlot.freezeDiscArtwork(
      KohaneDiscCoverSlot.lastDisplayedCoverPath,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final renderObject = _radarPlayButtonKey.currentContext
          ?.findRenderObject();

      if (renderObject is! RenderBox || !renderObject.attached) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final fromRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;

      KohaneCoverFlight.flyToDisc(
        context: context,
        fromRect: fromRect,
        coverPath: coverPath,
        fromBorderRadius: BorderRadius.circular(999),
      );
    });
  }

  Widget _buildRecSongRow(HomeRadarItem item) {
    final title = _songTitle(item.song);
    final artist = _songArtist(item.song);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          _buildTinyCover(item.song),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: context.appColors.primaryText,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: context.appColors.tertiaryText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              item.reason,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 10, color: context.appColors.tertiaryText),
            ),
          ),
        ],
      ),
    );
  }

  /// 5. 横向三列常听精选。
  Widget _buildNewReleasesGrid(
    BuildContext context,
    List<HomeFavoriteItem> items,
  ) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 30),
        alignment: Alignment.center,
        child: const Text(
          '播放记录不足，暂时没有常听精选',
          style: TextStyle(fontSize: 13, color: Colors.grey),
        ),
      );
    }

    final chunkedItems = <List<HomeFavoriteItem>>[];

    for (var i = 0; i < items.length; i += 3) {
      chunkedItems.add(
        items.sublist(i, i + 3 > items.length ? items.length : i + 3),
      );
    }

    return Column(
      children: chunkedItems.asMap().entries.map((entry) {
        final rowIndex = entry.key;
        final rowItems = entry.value;

        return Padding(
          padding: EdgeInsets.only(
            bottom: rowIndex < chunkedItems.length - 1 ? 16.0 : 0.0,
          ),
          child: Row(
            children: [
              ...rowItems.map((item) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: _buildFavoriteItem(item),
                  ),
                );
              }),
              ...List.generate(
                3 - rowItems.length,
                (_) => const Expanded(child: SizedBox()),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFavoriteItem(HomeFavoriteItem item) {
    return GestureDetector(
      onTap: () => _onFavoriteItemTap(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 固定宽度，避免宽屏 Expanded 把唱片拉到右侧与封面脱开
          SizedBox(
            width: 118,
            height: 100,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 10,
                  child: Container(
                    width: 70,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF212121), Color(0xFFA8A8A8)],
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE0E0E0),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  child: Builder(
                    builder: (coverContext) {
                      // 按歌曲 id 记录封面 context，
                      // 点击时用于计算飞行动画起点。
                      //
                      // 必须按项分别记录，
                      // 不能用单个字段（最后一项会覆盖前面所有项）。
                      _favoriteCoverContexts[item.song.id] = coverContext;

                      return _buildCover(item.song, width: 88, height: 88);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _songTitle(item.song),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: context.appColors.primaryText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _songArtist(item.song),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: context.appColors.secondaryText),
          ),
          const SizedBox(height: 2),
          Text(
            '已播 ${item.playCount} 次',
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildTinyCover(SongModel song) {
    return _buildCover(song, width: 32, height: 32, radius: 8);
  }

  Widget _buildCover(
    SongModel song, {
    required double width,
    required double height,
    double radius = 12,
  }) {
    final path = song.coverThumbnailPath;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 6,
            offset: const Offset(2, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: path != null && path.isNotEmpty && File(path).existsSync()
            ? Image.file(
                File(path),
                width: width,
                height: height,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _buildPlaceholderContainer(width, height),
              )
            : _buildPlaceholderContainer(width, height),
      ),
    );
  }

  Widget _buildPlaceholderContainer(double width, double height) {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFFCFD8DC),
      child: const Icon(Icons.music_note, color: Colors.white, size: 24),
    );
  }

  String _songTitle(SongModel song) {
    final title = song.title?.trim();

    return title == null || title.isEmpty ? song.fileName : title;
  }

  String _songArtist(SongModel song) {
    final artist = song.artist?.trim();

    return artist == null || artist.isEmpty ? '未知歌手' : artist;
  }
}

/// 带心跳缩放的播放/暂停按钮。
///
/// 仅在 [isPlaying] 为 true 时启动动画，暂停时停止并复位，
/// 避免无意义的 ticker 消耗。
class HeartbeatPlayButton extends StatefulWidget {
  const HeartbeatPlayButton({
    super.key,
    required this.isPlaying,
    this.onPressed,
    this.themeColor = const Color(0xFFEE7968),
    this.size = 40,
    this.iconSize = 25,
  });

  final bool isPlaying;
  final VoidCallback? onPressed;
  final Color themeColor;
  final double size;
  final double iconSize;

  @override
  State<HeartbeatPlayButton> createState() => _HeartbeatPlayButtonState();
}

class _HeartbeatPlayButtonState extends State<HeartbeatPlayButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _animation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.22,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.22,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_controller);

    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant HeartbeatPlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.isPlaying) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final button = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.isPlaying ? Colors.white : widget.themeColor,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: widget.isPlaying
                ? widget.themeColor.withOpacity(0.65)
                : Colors.black.withOpacity(0.12),
            blurRadius: widget.isPlaying ? 16 : 8,
            spreadRadius: widget.isPlaying ? 3 : 0,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        color: widget.isPlaying ? widget.themeColor : Colors.white,
        size: widget.iconSize,
      ),
    );

    return GestureDetector(
      onTap: widget.onPressed,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: widget.size + 4,
        height: widget.size + 4,
        child: Center(
          child: widget.isPlaying
              ? ScaleTransition(scale: _animation, child: button)
              : button,
        ),
      ),
    );
  }
}

/// 💡 隔离横向滚动区域：拦截横向 Scroll / Overscroll 通知，
/// 避免松手或边缘回弹时带动外层 [SingleChildScrollView] 竖向滑动。
class _HorizontalScrollIsolate extends StatelessWidget {
  const _HorizontalScrollIsolate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        final axis = notification.metrics.axis;
        if (axis == Axis.horizontal) {
          // 吃掉横向滚动产生的全部通知（含 Overscroll）
          return true;
        }
        return false;
      },
      child: child,
    );
  }
}
