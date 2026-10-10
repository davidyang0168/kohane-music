import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kohane/app/features/setting/music_library_management/scan_directories_page.dart';
import 'package:kohane/app/core/widget/kohane_toast.dart';
import 'package:kohane/app/features/songs/data/repositories/music_repository.dart';
import 'package:kohane/app/features/songs/presentation/providers/song_list_provider.dart';
import 'package:kohane/app/features/setting/music_library_management/repair_index_page.dart';
import 'package:kohane/app/features/home/data/home_repository.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import 'package:kohane/app/features/setting/statistics/statistics_page.dart';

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
                _buildQuickAccessGrid(context, ref),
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
                      context.push('/setting/statistics');
                    },
                  ),
                ]),
                const SizedBox(height: 20),

                // 4. 设置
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


                // 5. 音乐库管理
                _buildSectionHeader('音乐库管理'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  // 完美保留原有 ScanFile.handle(context, ref) 逻辑
                  _buildListTile(
                    icon: Icons.find_in_page_rounded,
                    iconBgColor: const Color(0xFF6C5CE7),
                    title: '扫描音乐',
                    subtitle: '扫描本地音频文件',
                    onTap: () {
                      // 打开扫描范围页面，在该页面内开始扫描
                      context.push('/setting/scan_directories');
                    },
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.build_circle_outlined,
                    iconBgColor: const Color(0xFF0984E3),
                    title: '修复索引',
                    subtitle: '文件移动或重命名后，手动重新配对',
                    onTap: () {
                      context.push('/setting/repair_index');
                    },
                  ),
                  _buildDivider(),
                  _buildListTile(
                    icon: Icons.cleaning_services_rounded,
                    iconBgColor: const Color(0xFFE17055),
                    title: '清理数据',
                    subtitle: '重置本地数据与清理缓存',
                    onTap: () => _showClearDatabaseDialog(context, ref),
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
  Widget _buildQuickAccessGrid(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: _buildGridCard(
            icon: Icons.favorite_rounded,
            color: const Color(0xFFFF758C),
            title: '我的收藏',
            onTap: () {
              context.push('/home/favorite');
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.history_rounded,
            color: const Color(0xFFA29BFE),
            title: '最近播放',
            onTap: () => _openRecentPlayed(context, ref),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.queue_music_rounded,
            color: const Color(0xFF6C5CE7),
            title: '我的歌单',
            onTap: () {
              context.push('/playlist');
            },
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

  /// 打开最近播放。
  ///
  /// 复用首页系统歌单详情页（/home/system_playlist），
  /// 与参考文件 SystemPlaylistPage._openSystemPlaylist 的
  /// recentPlayed 分支保持一致。
  Future<void> _openRecentPlayed(BuildContext context, WidgetRef ref) async {
    final repository = HomeRepository();

    final count = await repository.getRuleCount('recentPlayed');

    final songs = await repository.getRecentPlayed(count);

    if (!context.mounted) {
      return;
    }

    context.push(
      '/home/system_playlist',
      extra: {
        'title': '最近播放',
        'description': '播放记录',
        'songList': songs,
        'sourceType': SongSourceType.systemRecentPlayed,
        'sourceName': '最近播放',
        'headerIcon': Icons.history,
      },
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

  /// 清理数据提示框
  void _showClearDatabaseDialog(BuildContext context, WidgetRef ref) {
    // 确认输入框控制器
    final inputController = TextEditingController();

    // 允许清理操作前必须输入的确认文字
    const confirmText = '我了解';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            '清理数据',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '将清空歌曲列表、播放历史和统计（收藏、自建歌单会保留），'
                '清理后需要重新扫描音乐。不会删除设备上的音乐文件。',
              ),
              const SizedBox(height: 14),
              // 输入确认文字后才允许清理
              TextField(
                controller: inputController,
                onChanged: (_) {
                  // 输入变化时刷新按钮可用状态
                  setDialogState(() {});
                },
                decoration: InputDecoration(
                  hintText: '请输入「$confirmText」以确认操作',
                  hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                  filled: true,
                  fillColor: const Color(0xFFF2F3F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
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
              // 只有输入完全匹配确认文字时按钮才可点击
              onPressed: inputController.text.trim() == confirmText
                  ? () async {
                      Navigator.pop(context);

                      try {
                        await MusicRepository().clearMusicLibrary();

                        // 封面文件已删除，清掉图片缓存，
                        // 避免界面继续显示旧封面
                        PaintingBinding.instance.imageCache
                          ..clear()
                          ..clearLiveImages();

                        // 通知歌曲列表刷新
                        ref.invalidate(songsProvider);

                        if (context.mounted) {
                          KohaneToast.success(
                            context,
                            '已清理数据，请重新扫描音乐',
                            bottomOffset: 100,
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          KohaneToast.error(context, '清理失败：$e');
                        }
                      }
                    }
                  : null,
              child: const Text('清理', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
