import 'package:flutter/material.dart';

import '../../../../core/widgets/kohane_bottom_inset.dart';

/// 关于页面。
///
/// 视觉风格与「设置」页面（SettingsPage）保持一致：
/// 背景色、白色圆角卡片、彩色图标列表项、组标题配色
/// 全部复用相同取值，保证两个页面观感统一。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  /// 应用版本号。
  ///
  /// 与「设置」页面关于入口的版本号保持一致；
  /// 如果后续引入 package_info_plus，可改为动态读取。
  static const String _kVersion = '1.0.0';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '关于',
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
                // 1. 应用信息头部卡片（复用「设置」页面的紫色渐变）
                _buildAppHeaderCard(),
                const SizedBox(height: 24),

                // 2. 功能介绍
                _buildIntroCard(),
                const SizedBox(height: 24),

                // 3. 应用信息
                _buildSectionHeader('应用信息'),
                const SizedBox(height: 8),
                _buildCardGroup([
                  _buildListTile(
                    icon: Icons.tag_rounded,
                    iconBgColor: const Color(0xFFB2BEC3),
                    title: '版本信息',
                    trailingText: 'v$_kVersion',
                    onTap: () {},
                  ),
                  _buildDivider(),
                  // 使用 Flutter SDK 自带的许可页，无需新增依赖
                  _buildListTile(
                    icon: Icons.code_rounded,
                    iconBgColor: const Color(0xFF6C5CE7),
                    title: '开源软件许可',
                    subtitle: '查看应用使用的开源组件许可',
                    onTap: () => _showOpenSourceLicenses(context),
                  ),
                ]),
                const SizedBox(height: 24),

                // 4. 底部说明
                _buildFooter(),

                const KohaneBottomInsetSpace(),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  /// 应用信息头部卡片
  Widget _buildAppHeaderCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28),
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
      child: Column(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: Colors.white.withOpacity(0.2),
            child: const Icon(
              Icons.music_note_rounded,
              size: 36,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Kohane Music',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'v$_kVersion',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '享受纯粹的本地音乐体验',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// 功能介绍卡片
  Widget _buildIntroCard() {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '关于 Kohane Music',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D3436),
            ),
          ),
          SizedBox(height: 10),
          Text(
            '一款本地优先的音乐播放器，支持本地音频扫描与标签编辑、'
            '沉浸式歌词体验、自建歌单与收藏、听歌数据统计，'
            '让你的音乐回归纯粹。',
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Color(0xFF636E72),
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

  /// 通用列表项 ListTile（与「设置」页面完全一致）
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

  /// 底部说明文字
  Widget _buildFooter() {
    return const Column(
      children: [
        Text(
          'Kohane Music · v$_kVersion',
          style: TextStyle(fontSize: 12, color: Color(0xFFB2BEC3)),
        ),
        SizedBox(height: 6),
        Text(
          '本地优先 · 纯粹听歌体验',
          style: TextStyle(fontSize: 11, color: Color(0xFFDFE6E9)),
        ),
      ],
    );
  }

  /// 打开开源软件许可页。
  ///
  /// 使用 Flutter SDK 自带的 showLicensePage，
  /// 自动聚合 pubspec.yaml 中所有依赖的许可证，无需新增插件。
  void _showOpenSourceLicenses(BuildContext context) {
    showLicensePage(
      context: context,
      applicationName: 'Kohane Music',
      applicationVersion: _kVersion,
    );
  }
}
