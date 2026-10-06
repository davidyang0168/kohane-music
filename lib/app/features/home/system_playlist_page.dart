import 'package:flutter/material.dart';
import 'carousel_banner_card.dart'; // 引入抽离出来的轮播图组件

class SystemPlaylistPage extends StatelessWidget {
  const SystemPlaylistPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text(
          '系统歌单',
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. 无参直接调用轮播图组件
            const CarouselBannerCard(),
            const SizedBox(height: 16),

            // 2. 快捷金刚区
            _buildQuickAccessGrid(context),
            const SizedBox(height: 16),

            // 3. 我的收藏卡片
            _buildFavoritesCard(context),
            const SizedBox(height: 24),

            // 4. 今日雷达
            _buildRecommendationCard(context),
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
            _buildNewReleasesGrid(context),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  /// 2. 金刚区（包含“最少播放”）
  Widget _buildQuickAccessGrid(BuildContext context) {
    final items = [
      {
        'title': '最近播放',
        'subtitle': '42 首',
        'colors': [const Color(0xFFFFE3EC), const Color(0xFFFFC6D9)],
        'icon': Icons.history,
      },
      {
        'title': '最近添加',
        'subtitle': '15 首',
        'colors': [const Color(0xFFE1F5FE), const Color(0xFFB3E5FC)],
        'icon': Icons.add_circle_outline,
      },
      {
        'title': '最常播放',
        'subtitle': '99 首',
        'colors': [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)],
        'icon': Icons.bar_chart,
      },
      {
        'title': '最少播放',
        'subtitle': '8 首',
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

  /// 4. 专属推荐卡片
  Widget _buildRecommendationCard(BuildContext context) {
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
            color: const Color(0xFF75E6DA).withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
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
                onPressed: () {},
                icon: const Icon(
                  Icons.play_circle_fill,
                  color: Colors.black87,
                  size: 36,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildRecSongRow('落日飞车 - Sunset Rollercoaster', '符合你常听的 Chill 风格'),
          _buildRecSongRow('Night Dancer - imase', '近期为你准备的节奏律动'),
        ],
      ),
    );
  }

  Widget _buildRecSongRow(String title, String reason) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Row(
        children: [
          const Icon(Icons.music_note, size: 16, color: Colors.black54),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
          ),
          Text(
            reason,
            style: const TextStyle(fontSize: 11, color: Colors.black45),
          ),
        ],
      ),
    );
  }

  /// 5. 横向三列常听精选
  Widget _buildNewReleasesGrid(BuildContext context) {
    final items = [
      {
        'title': 'vaikka se veis...',
        'artist': 'KEIJU',
        'info': '已播 86 次',
        'coverUrl': 'https://picsum.photos/200/200?random=1',
      },
      {
        'title': 'Mi Historia En...',
        'artist': 'Los Del Rio',
        'info': '已播 64 次',
        'coverUrl': 'https://picsum.photos/200/200?random=2',
      },
      {
        'title': 'Where We Ar...',
        'artist': '艺声',
        'info': '已播 52 次',
        'coverUrl': 'https://picsum.photos/200/200?random=3',
      },
      {
        'title': 'Rendezvous',
        'artist': 'Mili',
        'info': '已播 45 次',
        'coverUrl': 'https://picsum.photos/200/200?random=4',
      },
      {
        'title': 'Slow Grenade',
        'artist': 'Ellie Goulding',
        'info': '已播 38 次',
        'coverUrl': '',
      },
      {
        'title': 'Sunset Road',
        'artist': 'Phum Viphurit',
        'info': '已播 30 次',
        'coverUrl': 'https://picsum.photos/200/200?random=6',
      },
    ];

    List<List<Map<String, String>>> chunkedItems = [];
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
            children: rowItems.map((item) {
              final String? coverUrl = item['coverUrl'];

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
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
                                    colors: [
                                      Color(0xFF212121),
                                      Color.fromARGB(255, 168, 168, 168),
                                    ],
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
                              child: Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.08),
                                      blurRadius: 6,
                                      offset: const Offset(2, 2),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child:
                                      (coverUrl != null && coverUrl.isNotEmpty)
                                      ? Image.network(
                                          coverUrl,
                                          width: 88,
                                          height: 88,
                                          fit: BoxFit.cover,
                                          frameBuilder:
                                              (
                                                context,
                                                child,
                                                frame,
                                                wasSynchronouslyLoaded,
                                              ) {
                                                if (wasSynchronouslyLoaded ||
                                                    frame != null) {
                                                  return child;
                                                }
                                                return _buildPlaceholderContainer();
                                              },
                                          errorBuilder:
                                              (context, error, stackTrace) {
                                                return _buildPlaceholderContainer();
                                              },
                                        )
                                      : _buildPlaceholderContainer(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item['title']!,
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
                        item['artist']!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item['info']!,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPlaceholderContainer() {
    return Container(
      width: 88,
      height: 88,
      color: const Color(0xFFCFD8DC),
      child: const Icon(Icons.music_note, color: Colors.white, size: 36),
    );
  }
}
