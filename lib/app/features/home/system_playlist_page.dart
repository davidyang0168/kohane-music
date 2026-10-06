import 'package:flutter/material.dart';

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
            // 1. 顶部大 Banner：一键随机漫游 (参考图1顶部)
            _buildShuffleBanner(context),
            const SizedBox(height: 16),

            // 2. 快捷金刚区：最近播放 / 最近添加 / 最常播放 (参考图1中部)
            _buildQuickAccessGrid(context),
            const SizedBox(height: 16),

            // 3. 核心大卡片：我的收藏 (参考图1紫灰卡片)
            _buildFavoritesCard(context),
            const SizedBox(height: 24),

            // 4. 专属推荐卡片：今日雷达
            _buildRecommendationCard(context),
            const SizedBox(height: 24),

            // 5. 新碟首发样式（横向三列卡片 + 半露唱片封面）(参考图2新碟首发)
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

  /// 1. 顶部随机漫游 Banner (参考图1顶部粉橙渐变大卡片)
  Widget _buildShuffleBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 130,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFFFFC0C7), Color(0xFFFFE0D3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFC0C7).withOpacity(0.4),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  '随心漫游',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '打乱顺序，重温本地音乐库',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.black.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 20,
            bottom: 20,
            child: ElevatedButton.icon(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.shuffle, size: 18),
              label: const Text(
                '随机播放',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 2. 三大快捷金刚区 (参考图1中部 3 块小卡片)
  Widget _buildQuickAccessGrid(BuildContext context) {
    return Row(
      children: [
        _buildSmallCard(
          title: '最近播放',
          subtitle: '42 首',
          gradientColors: [const Color(0xFFFFE3EC), const Color(0xFFFFC6D9)],
          icon: Icons.history,
          onTap: () {},
        ),
        const SizedBox(width: 10),
        _buildSmallCard(
          title: '最近添加',
          subtitle: '15 首',
          gradientColors: [const Color(0xFFE1F5FE), const Color(0xFFB3E5FC)],
          icon: Icons.add_circle_outline,
          onTap: () {},
        ),
        const SizedBox(width: 10),
        _buildSmallCard(
          title: '最常播放',
          subtitle: '99 首',
          gradientColors: [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)],
          icon: Icons.bar_chart,
          onTap: () {},
        ),
      ],
    );
  }

  Widget _buildSmallCard({
    required String title,
    required String subtitle,
    required List<Color> gradientColors,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 95,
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
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                  ),
                  Icon(icon, size: 18, color: Colors.black45),
                ],
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 3. 我的收藏大卡片 (参考图1紫灰渐变卡片)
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
              children: [
                const Text(
                  '我的收藏',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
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

  /// 4. 专属推荐卡片（今日雷达）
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

  /// 5. 按照参考图2“新碟首发”样式实现的横向三列卡片
  Widget _buildNewReleasesGrid1(BuildContext context) {
    // 静态演示数据
    final items = [
      {'title': 'vaikka se veis...', 'artist': 'KEIJU', 'info': '已播 86 次'},
      {
        'title': 'Mi Historia En...',
        'artist': 'Los Del Rio',
        'info': '已播 64 次',
      },
      {'title': 'Where We Ar...', 'artist': '艺声', 'info': '已播 52 次'},
    ];

    return Row(
      children: items.map((item) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 经典半露黑胶唱片封面容器 (参考图2)
                SizedBox(
                  height: 100,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 后方黑胶唱片盘
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 10,
                        child: Container(
                          width: 70,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF212121),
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
                      // 前方专辑封面正方形卡片
                      Positioned(
                        left: 0,
                        top: 0,
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: const Color(0xFFCFD8DC),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 6,
                                offset: const Offset(2, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.music_note,
                            color: Colors.white,
                            size: 36,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // 歌名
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
                // 歌手
                Text(
                  item['artist']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
                const SizedBox(height: 2),
                // 播放信息/标签
                Text(
                  item['info']!,
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildNewReleasesGrid(BuildContext context) {
    // 静态演示数据（扩展到 6 首）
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
        'coverUrl': '', // 模拟无图片/加载失败，触发默认占位 UI
      },
      {
        'title': 'Sunset Road',
        'artist': 'Phum Viphurit',
        'info': '已播 30 次',
        'coverUrl': 'https://picsum.photos/200/200?random=6',
      },
    ];

    // 将 6 个数据按每 3 个分组，生成两行 Row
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
                      // 经典半露黑胶唱片封面容器 (参考图2)[cite: 2]
                      SizedBox(
                        height: 100,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // 后方黑胶唱片盘
                            Positioned(
                              right: 0,
                              top: 0,
                              bottom: 10,
                              child: Container(
                                width: 70,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  // 添加垂直方向上深下浅的线性渐变
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      const Color(0xFF212121), // 顶部深色
                                      const Color.fromARGB(
                                        255,
                                        168,
                                        168,
                                        168,
                                      ), // 底部浅色（可按需调整浅色值）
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
                            // 前方专辑封面正方形卡片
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
                                          // 图片正在加载时的占位 UI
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
                                          // 图片加载失败/地址错误时的占位 UI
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
                      // 歌名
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
                      // 歌手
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
                      // 播放信息/标签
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

  /// 默认的封面图片占位容器
  Widget _buildPlaceholderContainer() {
    return Container(
      width: 88,
      height: 88,
      color: const Color(0xFFCFD8DC),
      child: const Icon(Icons.music_note, color: Colors.white, size: 36),
    );
  }
}
