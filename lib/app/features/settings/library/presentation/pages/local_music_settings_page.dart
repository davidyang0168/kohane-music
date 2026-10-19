import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../songs/data/services/cover_rebuild_service.dart';

/// 本地音乐管理入口：扫描、外置歌词封面、修复索引、重建封面缓存。
class LocalMusicSettingsPage extends ConsumerWidget {
  const LocalMusicSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '本地音乐',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          KohaneBottomInset.ofContext(ref, context) + 24,
        ),
        children: [
          Text(
            '管理本机已扫描的音频：目录扫描、外置歌词/封面、索引修复与封面缓存。',
            style: TextStyle(fontSize: 12, color: colors.secondaryText),
          ),
          const SizedBox(height: 16),
          _card(colors, [
            _tile(
              context,
              icon: Icons.find_in_page_rounded,
              iconBg: const Color(0xFF6C5CE7),
              title: '扫描音乐',
              subtitle: '扫描本地音频文件',
              onTap: () =>
                  context.push('/settings/local_music/scan_directories'),
            ),
            _divider(colors),
            _tile(
              context,
              icon: Icons.folder_special_rounded,
              iconBg: const Color(0xFF00B894),
              title: '外置歌词与封面',
              subtitle: '配置外部 .lrc 与封面图所在文件夹',
              onTap: () => context.push('/settings/local_music/external_media'),
            ),
            _divider(colors),
            _tile(
              context,
              icon: Icons.build_circle_outlined,
              iconBg: const Color(0xFF0984E3),
              title: '修复索引',
              subtitle: '文件移动或重命名后，手动重新配对',
              onTap: () => context.push('/settings/local_music/repair_index'),
            ),
            _divider(colors),
            _tile(
              context,
              icon: Icons.image_outlined,
              iconBg: const Color(0xFFFDCB6E),
              title: '重建封面缓存',
              subtitle: '封面丢失或损坏后，从音频文件重新提取',
              onTap: () => CoverRebuildService.run(context, ref),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _card(AppColors colors, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: colors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _divider(AppColors colors) {
    return Divider(
      height: 1,
      indent: 60,
      endIndent: 16,
      color: colors.secondaryText.withValues(alpha: 0.12),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = context.appColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: iconBg.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconBg, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colors.primaryText,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: colors.secondaryText),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: colors.secondaryText,
      ),
      onTap: onTap,
    );
  }
}
