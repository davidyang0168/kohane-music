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
