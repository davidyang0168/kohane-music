# 当前用户指令

根据SettingPage和SystemPlaylistPage的设计风格、ui。重新设置SongListPage和SongTile的界面。要求不要删除功能，只修改界面样式。

---

# AI 基础提示词

遇到不确定的事情，不要猜测，停下来询问我要相关资料。
修改代码时不要删除原有的功能。

---

# AI 项目上下文

## 项目信息


项目路径:
/Users/kohane/Projects/kohane

更新时间:
2026-10-07 16:43:17.695976

文件数量:
5



## 文件内容


### 文件：lib/app/features/home/system_playlist_page.dart

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../player/models/play_mode.dart';
import '../player/models/playback_source.dart';
import '../player/player_provider.dart';
import '../songs/data/models/song_model.dart';
import 'carousel_banner_card.dart';
import 'data/home_repository.dart';

class SystemPlaylistPage extends ConsumerStatefulWidget {
  const SystemPlaylistPage({Key? key}) : super(key: key);

  @override
  ConsumerState<SystemPlaylistPage> createState() => _SystemPlaylistPageState();
}

class _SystemPlaylistPageState extends ConsumerState<SystemPlaylistPage> {
  final HomeRepository _repository = HomeRepository();

  late Future<_HomePageData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  Future<_HomePageData> _loadData() async {
    final results = await Future.wait([
      _repository.getTodayRadar(),
      _repository.getFrequentlyListened(),
    ]);

    return _HomePageData(
      radar: results[0] as List<HomeRadarItem>,
      frequentlyListened: results[1] as List<HomeFavoriteItem>,
    );
  }

  Future<void> _playSongs({
    required List<SongModel> songs,
    required PlaybackSource source,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text(
          '系统歌单',
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        centerTitle: false,
      ),
      body: FutureBuilder<_HomePageData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                '首页数据加载失败：${snapshot.error}',
                style: const TextStyle(color: Colors.black54),
              ),
            );
          }

          final data = snapshot.data ?? const _HomePageData.empty();

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. 系统播放轮播区
                const CarouselBannerCard(),
                const SizedBox(height: 16),

                // 2. 快捷金刚区
                _buildQuickAccessGrid(context),
                const SizedBox(height: 16),

                // 3. 我的收藏卡片
                _buildFavoritesCard(context),
                const SizedBox(height: 24),

                // 4. 今日雷达
                _buildRecommendationCard(context, data.radar),
                const SizedBox(height: 24),

                // 5. 常听精选
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      '常听精选',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '听不够的单曲循环',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildNewReleasesGrid(context, data.frequentlyListened),
                const SizedBox(height: 100),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 2. 金刚区（包含“最少播放”）
  Widget _buildQuickAccessGrid(BuildContext context) {
    final items = [
      {
        'title': '最近播放',
        'subtitle': '播放记录',
        'colors': [const Color(0xFFFFE3EC), const Color(0xFFFFC6D9)],
        'icon': Icons.history,
      },
      {
        'title': '最近添加',
        'subtitle': '最新入库',
        'colors': [const Color(0xFFE1F5FE), const Color(0xFFB3E5FC)],
        'icon': Icons.add_circle_outline,
      },
      {
        'title': '最常播放',
        'subtitle': '播放排行',
        'colors': [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)],
        'icon': Icons.bar_chart,
      },
      {
        'title': '最少播放',
        'subtitle': '寻找冷门',
        'colors': [const Color(0xFFFFF3E0), const Color(0xFFFFE0B2)],
        'icon': Icons.hourglass_empty_rounded,
      },
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: items.map((item) {
          return Container(
            width: 110,
            margin: const EdgeInsets.only(right: 10),
            child: _buildSmallCard(
              title: item['title'] as String,
              subtitle: item['subtitle'] as String,
              gradientColors: item['colors'] as List<Color>,
              icon: item['icon'] as IconData,
              onTap: () {},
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
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.black87,
                  ),
                ),
                Icon(icon, size: 16, color: Colors.black45),
              ],
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  /// 3. 我的收藏卡片
  Widget _buildFavoritesCard(BuildContext context) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        width: double.infinity,
        height: 95,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFFEBE7FF), Color(0xFFDCD6FF)],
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
              children: const [
                Text(
                  '我的收藏',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '128 首红心标记歌曲',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: Colors.white,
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

  /// 4. 今日雷达
  Widget _buildRecommendationCard(
    BuildContext context,
    List<HomeRadarItem> items,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFFD4F1F4), Color(0xFF75E6DA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x4D75E6DA),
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
                children: const [
                  Text(
                    '今日雷达',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '唤醒灵感的声音',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
              IconButton(
                onPressed: items.isEmpty
                    ? null
                    : () => _playSongs(
                        songs: items.map((item) => item.song).toList(),
                        source: const PlaybackSource(
                          type: PlaybackSourceType.systemRadar,
                          name: '今日雷达',
                        ),
                        mode: PlayMode.loop,
                      ),
                icon: const Icon(
                  Icons.play_circle_fill,
                  color: Colors.black87,
                  size: 36,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '暂时没有可推荐的歌曲',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
            )
          else
            ...items.take(3).map(_buildRecSongRow),
        ],
      ),
    );
  }

  Widget _buildRecSongRow(HomeRadarItem item) {
    final title = _songTitle(item.song);
    final artist = _songArtist(item.song);

    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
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
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Colors.black45),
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
              style: const TextStyle(fontSize: 10, color: Colors.black45),
            ),
          ),
        ],
      ),
    );
  }

  /// 5. 横向三列常听精选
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
      onTap: () => _playSongs(
        songs: [item.song],
        source: const PlaybackSource(
          type: PlaybackSourceType.systemFavorite,
          name: '常听精选',
        ),
        mode: PlayMode.singleLoop,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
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
                  child: _buildCover(item.song, width: 88, height: 88),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _songTitle(item.song),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _songArtist(item.song),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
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

class _HomePageData {
  const _HomePageData({required this.radar, required this.frequentlyListened});

  const _HomePageData.empty() : radar = const [], frequentlyListened = const [];

  final List<HomeRadarItem> radar;
  final List<HomeFavoriteItem> frequentlyListened;
}

```



### 文件：lib/app/features/setting/page.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kohane/app/features/setting/scan_file.dart';

class SettingPage extends ConsumerWidget {
  const SettingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '我的',
          style: TextStyle(
            color: Color(0xFF2D3436),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // 1. 用户个人头部区域
                _buildUserProfileCard(),
                const SizedBox(height: 16),

                // 2. 我的音乐 (网格快捷入口)
                _buildSectionHeader('我的音乐'),
                const SizedBox(height: 8),
                _buildQuickAccessGrid(context),
                const SizedBox(height: 20),

                // 3. 数据统计 (独立卡片)
                _buildSectionHeader('数据分析'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.bar_chart_rounded,
                    iconBgColor: const Color(0xFFFF7675),
                    title: '数据统计',
                    subtitle: '查看你的听歌偏好与时长统计',
                    onTap: () {
                      // 跳转数据统计
                    },
                  ),
                ]),
                const SizedBox(height: 20),

                // 4. 音乐库管理
                _buildSectionHeader('音乐库管理'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  // 完美保留原有 ScanFile.handle(context, ref) 逻辑
                  _buildListTile(
                    icon: Icons.find_in_page_rounded,
                    iconBgColor: const Color(0xFF6C5CE7),
                    title: '扫描音乐',
                    subtitle: '全盘扫描本地音频文件',
                    onTap: () => ScanFile.handle(context, ref),
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.folder_special_rounded,
                    iconBgColor: const Color(0xFF00CEC9),
                    title: '音乐目录',
                    subtitle: '管理音乐扫描文件夹路径',
                    onTap: () {
                      // 音乐目录设置
                    },
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.cleaning_services_rounded,
                    iconBgColor: const Color(0xFFE17055),
                    title: '清理数据库',
                    subtitle: '重置本地数据与失效索引',
                    onTap: () => _showClearDatabaseDialog(context),
                  ),
                ]),
                const SizedBox(height: 20),

                // 5. 设置
                _buildSectionHeader('应用设置'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.play_circle_outline_rounded,
                    iconBgColor: const Color(0xFF0984E3),
                    title: '播放设置',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.color_lens_outlined,
                    iconBgColor: const Color(0xFFFD79A8),
                    title: '外观设置',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.subtitles_outlined,
                    iconBgColor: const Color(0xFF6C5CE7),
                    title: '歌词设置',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.equalizer_rounded,
                    iconBgColor: const Color(0xFF00B894),
                    title: '音频设置',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.sd_storage_outlined,
                    iconBgColor: const Color(0xFFFDCB6E),
                    title: '存储管理',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.security_rounded,
                    iconBgColor: const Color(0xFFE84393),
                    title: '权限管理',
                    onTap: () {},
                  ),
                ]),
                const SizedBox(height: 20),

                // 6. 关于
                _buildSectionHeader('其他'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.info_outline_rounded,
                    iconBgColor: const Color(0xFFB2BEC3),
                    title: '关于',
                    trailingText: 'v1.0.0',
                    onTap: () {},
                  ),
                ]),

                // 统一保留底部 100 像素留白
                const SizedBox(height: 100),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  /// 头部个人信息卡片
  Widget _buildUserProfileCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C5CE7).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white.withOpacity(0.2),
            child: const Icon(
              Icons.person_rounded,
              size: 32,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kohane Music',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '享受纯粹的本地音乐体验',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 组标题
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Color(0xFF636E72),
        ),
      ),
    );
  }

  /// 我的音乐：三列网格快捷入口（我喜欢、最近播放、我的歌单）
  Widget _buildQuickAccessGrid(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _buildGridCard(
            icon: Icons.favorite_rounded,
            color: const Color(0xFFFF758C),
            title: '我喜欢',
            onTap: () {},
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.history_rounded,
            color: const Color(0xFFA29BFE),
            title: '最近播放',
            onTap: () {},
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.queue_music_rounded,
            color: const Color(0xFF6C5CE7),
            title: '我的歌单',
            onTap: () {},
          ),
        ),
      ],
    );
  }

  Widget _buildGridCard({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2D3436),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 卡片外框组
  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  /// 通用列表项 ListTile
  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconBgColor, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF2D3436),
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null)
            Text(
              trailingText,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: Color(0xFFDFE6E9),
            size: 22,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  /// 通用分割线
  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 0.6,
      indent: 56,
      endIndent: 16,
      color: Color(0xFFF1F2F6),
    );
  }

  /// 清理数据库提示框
  void _showClearDatabaseDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '清理数据库',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text('确定要清理数据库吗？这将会清空本地缓存的索引信息，你需要重新扫描音乐。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7675),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            onPressed: () {
              Navigator.pop(context);
              // 清理逻辑
            },
            child: const Text('清理', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

```



### 文件：lib/app/features/songs/presentation/pages/song_list_page.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../player/models/play_request.dart';
import '../../../player/models/playback_source.dart';
import '../../../player/player_provider.dart';
import '../../data/models/song_model.dart';
import '../providers/song_list_provider.dart';
import '../widgets/song_tile.dart';
import '../widgets/song_tile_style.dart';

class SongListPage extends ConsumerStatefulWidget {
  const SongListPage({super.key});

  @override
  ConsumerState<SongListPage> createState() => _SongListPageState();
}

class _SongListPageState extends ConsumerState<SongListPage> {
  @override
  Widget build(BuildContext context) {
    //监听所有歌曲
    final songs = ref.watch(songsProvider);

    return songs.when(
      loading: () => const CircularProgressIndicator(),
      error: (error, stack) => Text('加载失败：$error'),
      data: (list) {
        return _buildContent(lenth: list.length, songList: list);
      },
    );
  }

  Widget _buildContent({
    required int lenth,
    required List<SongModel> songList,
  }) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 顶栏：全部歌曲 + 计数 + 排序筛选按钮
            _buildHeader(lenth: lenth),
            SizedBox(height: 10.w),
            // 歌曲列表区域（带有圆角白底背景）
            Expanded(
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: 12.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(vertical: 8.w),
                    itemCount: lenth,
                    itemBuilder: (context, index) {
                      return _buildSongTile(index: index, songList: songList);
                    },
                    separatorBuilder: (context, index) => const Divider(
                      height: 2,
                      thickness: 2,
                      color: Color.fromARGB(100, 239, 239, 239),
                      indent: 16, // 左侧留白（可选）
                      endIndent: 16, // 右侧留白（可选）
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      // 右下角置顶/快捷图标按钮
      // floatingActionButton: FloatingActionButton.small(
      //   onPressed: () {},
      //   backgroundColor: Colors.white,
      //   elevation: 2,
      //   shape: const CircleBorder(),
      //   child: const Icon(Icons.keyboard_double_arrow_up, color: Colors.grey),
      // ),
    );
  }

  // 构建页头
  Widget _buildHeader({required int lenth}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.w, 20.w, 4.w),
      child: Row(
        children: [
          Text(
            '全部歌曲',
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            '$lenth 首',
            style: TextStyle(fontSize: 14.sp, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _buildSongTile({
    required int index,
    required List<SongModel> songList,
  }) {
    // 1. 监听播放器当前状态
    final playerState = ref.watch(playerControllerProvider);
    final currentSong = songList[index];

    // 2. 动态判断当前列表项是否正在播放（建议通过 songId 比对，更稳妥）
    final isCurrentSong =
        playerState != null && playerState.currentSongId == currentSong.id;

    final isPlaying = isCurrentSong && playerState!.isPlaying;

    final isPaused = isCurrentSong && !playerState.isPlaying;

    return Column(
      children: [
        SongTile(
          song: currentSong,
          isPlaying: isPlaying,
          isPaused: isPaused,
          theme: SongTileTheme.colorful,
          onTap: () => _songTileOnTap(index: index, songList: songList),
        ),
      ],
    );
  }

  // 点击歌曲
  void _songTileOnTap({
    required int index,
    required List<SongModel> songList,
  }) async {
    final controller = ref.read(playerControllerProvider.notifier);

    final playerState = ref.read(playerControllerProvider);

    final clickedSong = songList[index];

    // ============================================================
    // 点击的就是当前歌曲
    // ============================================================

    if (playerState?.currentSongId == clickedSong.id) {
      // 当前正在播放 → 暂停
      if (playerState!.isPlaying) {
        await controller.pause();
      }
      // 当前已经暂停 → 继续播放
      else {
        await controller.resume();
      }

      return;
    }

    // ============================================================
    // 点击的是其他歌曲
    //
    // 正常切换歌曲，并从头开始播放。
    // ============================================================

    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}

```



### 文件：lib/app/features/songs/presentation/widgets/song_tile.dart

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';
import 'song_tile_style.dart';

/// 公共歌曲列表 Item。
///
/// 不同页面通过 [theme] 控制视觉风格：
///
/// black    : 黑色文字，适合普通歌曲列表。
/// white    : 白色文字，适合播放列表页 / 深色背景。
/// colorful : 使用歌曲自己的动态调色板。
///
/// 当前歌曲可以进一步区分：
///
/// isPlaying = true
///   正在播放
///
/// isPaused = true
///   当前歌曲，但已经暂停
class SongTile extends StatelessWidget {
  final SongModel song;

  /// 是否是当前正在播放的歌曲。
  final bool isPlaying;

  /// 是否是当前歌曲，但处于暂停状态。
  final bool isPaused;

  /// 点击歌曲。
  final VoidCallback? onTap;

  /// 点击右侧更多按钮。
  final VoidCallback? onMoreTap;

  /// 右侧更多按钮图标。
  final IconData? moreIcon;

  /// SongTile 的视觉主题。
  final SongTileTheme theme;

  /// 完整的颜色配置。
  ///
  /// 如果传入，则优先于 [theme]。
  final SongTileColors? colors;

  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
    this.isPaused = false,
    this.onTap,
    this.onMoreTap,
    this.moreIcon,
    this.theme = SongTileTheme.black,
    this.colors,
  });

  @override
  Widget build(BuildContext context) {
    // 如果外部提供完整 colors，则直接使用。
    // 否则根据 theme 自动生成颜色。
    final resolvedColors = colors ?? SongTileColors.fromTheme(theme, song);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: _buildSongTile(song, colors: resolvedColors),
    );
  }

  /// 构建单行歌曲 Item。
  Widget _buildSongTile(SongModel song, {required SongTileColors colors}) {
    // ------------------------------------------------------------
    // 歌曲名称
    // ------------------------------------------------------------

    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;

    // ------------------------------------------------------------
    // 歌手
    // ------------------------------------------------------------

    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';

    // ------------------------------------------------------------
    // 专辑
    // ------------------------------------------------------------

    final displayAlbum = song.album;

    // ------------------------------------------------------------
    // 封面
    // ------------------------------------------------------------

    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    // 当前歌曲是否处于某种播放状态。
    final hasPlaybackState = isPlaying || isPaused;

    return Container(
      color: hasPlaybackState ? colors.activeBackground : Colors.transparent,
      padding: EdgeInsets.only(left: 16.w, top: 8.w, bottom: 8.w, right: 6.w),
      child: Row(
        children: [
          // ============================================================
          // 封面
          // ============================================================
          ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: (coverPath != null && coverPath.isNotEmpty)
                ? Image.file(
                    File(coverPath),
                    width: 46.w,
                    height: 46.w,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return _buildPlaceholder(
                        backgroundColor: colors.placeholder,
                        iconColor: colors.placeholderIcon,
                      );
                    },
                  )
                : _buildPlaceholder(
                    backgroundColor: colors.placeholder,
                    iconColor: colors.placeholderIcon,
                  ),
          ),

          SizedBox(width: 12.w),

          // ============================================================
          // 歌曲信息
          // ============================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ------------------------------------------------------
                // 歌名
                // ------------------------------------------------------
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: hasPlaybackState ? colors.active : colors.title,
                  ),
                ),

                SizedBox(height: 8.w),

                // ------------------------------------------------------
                // 标签 + 播放状态 + 歌手 + 专辑
                // ------------------------------------------------------
                Row(
                  children: [
                    // --------------------------------------------------
                    // 格式标签
                    // --------------------------------------------------
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4.w,
                        vertical: 1.w,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tagBackground,
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        song.extension.toUpperCase(),
                        style: TextStyle(
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w600,
                          color: colors.tag,
                        ),
                      ),
                    ),

                    SizedBox(width: 6.w),

                    // --------------------------------------------------
                    // 播放状态 / 歌手 / 专辑
                    // --------------------------------------------------
                    Expanded(
                      child: _buildSecondaryInfo(
                        displayArtist: displayArtist,
                        displayAlbum: displayAlbum,
                        colors: colors,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ============================================================
          // 更多操作
          // ============================================================
          IconButton(
            onPressed: onMoreTap,
            icon: Icon(moreIcon ?? Icons.more_horiz, color: colors.moreIcon),
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  /// 构建：
  ///
  /// 播放状态
  /// 歌手
  /// 专辑
  ///
  /// 三者分别使用不同颜色。
  Widget _buildSecondaryInfo({
    required String displayArtist,
    required String? displayAlbum,
    required SongTileColors colors,
  }) {
    final hasAlbum = displayAlbum != null && displayAlbum.isNotEmpty;

    return ClipRect(
      child: Text.rich(
        TextSpan(
          children: [
            // ------------------------------------------------------------
            // 播放状态
            // ------------------------------------------------------------
            if (isPlaying || isPaused) ...[
              TextSpan(
                text: isPlaying ? '正在播放' : '已暂停',
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: colors.playbackState,
                ),
              ),

              TextSpan(
                text: ' · ',
                style: TextStyle(fontSize: 12.sp, color: colors.playbackState),
              ),
            ],

            // ------------------------------------------------------------
            // 歌手
            // ------------------------------------------------------------
            TextSpan(
              text: displayArtist,
              style: TextStyle(fontSize: 10.sp, color: colors.artist),
            ),

            // ------------------------------------------------------------
            // 专辑
            // ------------------------------------------------------------
            if (hasAlbum) ...[
              TextSpan(
                text: ' · ',
                style: TextStyle(fontSize: 10.sp, color: colors.album),
              ),
              TextSpan(
                text: displayAlbum,
                style: TextStyle(fontSize: 10.sp, color: colors.album),
              ),
            ],
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// 无封面时的占位图。
  Widget _buildPlaceholder({
    required Color backgroundColor,
    required Color iconColor,
  }) {
    return Container(
      width: 52.w,
      height: 52.w,
      color: backgroundColor,
      child: Icon(Icons.music_note, color: iconColor, size: 28.sp),
    );
  }
}

```



### 文件：lib/app/features/songs/presentation/widgets/song_tile_style.dart

```dart
import 'package:flutter/material.dart';

import '../../data/models/song_model.dart';

/// SongTile 的视觉主题。
///
/// black    : 黑色文字，适合普通歌曲列表。
/// white    : 白色文字，适合播放列表页 / 深色背景。
/// colorful : 使用歌曲自己的动态调色板。
enum SongTileTheme { black, white, colorful }

/// SongTile 的颜色配置。
///
/// 将 SongTile 所有颜色集中到这里，避免在 SongTile 中出现大量
/// Color? 参数，也方便不同页面复用统一的视觉风格。
class SongTileColors {
  /// 歌曲标题颜色。
  final Color title;

  /// 兼容旧代码的次要颜色。
  ///
  /// 新的 SongTile 已经分别使用：
  /// artist / album / playbackState。
  final Color secondary;

  /// 格式标签文字颜色。
  final Color tag;

  /// 格式标签背景颜色。
  final Color tagBackground;

  /// 当前歌曲标题颜色。
  final Color active;

  /// 当前歌曲背景颜色。
  final Color activeBackground;

  /// 播放状态颜色。
  final Color playbackState;

  /// 歌手颜色。
  final Color artist;

  /// 专辑颜色。
  final Color album;

  /// 右侧更多按钮颜色。
  final Color moreIcon;

  /// 兼容旧代码的图标颜色。
  final Color icon;

  /// 分割线颜色。
  final Color divider;

  /// 封面占位背景颜色。
  final Color placeholder;

  /// 封面占位图标颜色。
  final Color placeholderIcon;

  const SongTileColors({
    required this.title,
    required this.secondary,
    required this.tag,
    required this.tagBackground,
    required this.active,
    required this.activeBackground,
    required this.playbackState,
    required this.artist,
    required this.album,
    required this.moreIcon,
    required this.icon,
    required this.divider,
    required this.placeholder,
    required this.placeholderIcon,
  });

  /// 黑色歌曲列表。
  ///
  /// 适合白色 / 浅色背景。
  const SongTileColors.black()
    : title = Colors.black87,
      secondary = Colors.black54,
      tag = Colors.black87,
      tagBackground = const Color(0x14000000),
      active = Colors.black87,
      activeBackground = const Color(0x0F000000),
      playbackState = Colors.black87,
      artist = Colors.black54,
      album = Colors.black45,
      moreIcon = Colors.black54,
      icon = Colors.black54,
      divider = const Color(0x18000000),
      placeholder = const Color(0x12000000),
      placeholderIcon = Colors.black45;

  /// 白色歌曲列表。
  ///
  /// 适合深色、图片或播放页背景。
  const SongTileColors.white()
    : title = Colors.white,
      secondary = Colors.white70,
      tag = Colors.white,
      tagBackground = const Color(0x1FFFFFFF),
      active = Colors.white,
      activeBackground = const Color(0x1AFFFFFF),
      playbackState = Colors.white,
      artist = Colors.white70,
      album = Colors.white54,
      moreIcon = Colors.white70,
      icon = Colors.white70,
      divider = const Color(0x26FFFFFF),
      placeholder = const Color(0x26FFFFFF),
      placeholderIcon = Colors.white70;

  /// 根据歌曲动态调色板生成颜色。
  factory SongTileColors.colorful(SongModel song) {
    final palette = song.palette;

    final primary = palette.primary;
    final secondary = palette.secondary;

    return SongTileColors(
      title: primary,
      secondary: secondary,

      // 格式标签
      tag: secondary,
      tagBackground: secondary.withValues(alpha: 0.3),

      // 当前歌曲
      active: primary,
      activeBackground: primary.withValues(alpha: 0.12),

      // 播放状态
      playbackState: primary,

      // 歌手
      artist: secondary.withValues(alpha: 0.5),

      // 专辑
      album: palette.mesh1.withValues(alpha: 0.35),

      // 右侧三个点
      moreIcon: secondary.withValues(alpha: 0.65),

      // 兼容旧字段
      icon: secondary.withValues(alpha: 0.65),

      divider: palette.mesh1.withValues(alpha: 0.18),
      placeholder: palette.background,
      placeholderIcon: secondary,
    );
  }

  /// 根据 SongTileTheme 获取对应颜色。
  factory SongTileColors.fromTheme(SongTileTheme theme, SongModel song) {
    switch (theme) {
      case SongTileTheme.black:
        return const SongTileColors.black();

      case SongTileTheme.white:
        return const SongTileColors.white();

      case SongTileTheme.colorful:
        return SongTileColors.colorful(song);
    }
  }

  /// 根据外部传入的颜色进行覆盖。
  ///
  /// 用于极少数特殊场景。
  SongTileColors copyWith({
    Color? title,
    Color? secondary,
    Color? tag,
    Color? tagBackground,
    Color? active,
    Color? activeBackground,
    Color? playbackState,
    Color? artist,
    Color? album,
    Color? moreIcon,
    Color? icon,
    Color? divider,
    Color? placeholder,
    Color? placeholderIcon,
  }) {
    return SongTileColors(
      title: title ?? this.title,
      secondary: secondary ?? this.secondary,
      tag: tag ?? this.tag,
      tagBackground: tagBackground ?? this.tagBackground,
      active: active ?? this.active,
      activeBackground: activeBackground ?? this.activeBackground,
      playbackState: playbackState ?? this.playbackState,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      moreIcon: moreIcon ?? this.moreIcon,
      icon: icon ?? this.icon,
      divider: divider ?? this.divider,
      placeholder: placeholder ?? this.placeholder,
      placeholderIcon: placeholderIcon ?? this.placeholderIcon,
    );
  }
}

```

