import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../data/services/external_media_settings.dart';
import '../../../../../core/theme/app_colors.dart';

/// 外置歌词 / 封面设置页。
///
/// - 模式：同一文件夹 / 分别指定
/// - 歌词文件夹路径始终占一个配置位
/// - separate 时额外配置封面文件夹
class ExternalMediaSettingsPage extends ConsumerWidget {
  const ExternalMediaSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(externalMediaConfigProvider);

    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '外置歌词与封面',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: configAsync.when(
        loading: () => const Center(child: KohaneLoading.page()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (config) => ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            KohaneBottomInset.ofContext(ref, context),
          ),
          children: [
            Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                '歌词按下方优先级依次尝试，修改后播放页立即生效（不入库）。'
                '封面：内嵌 → 歌曲同目录 → 配置目录（播放时现取；列表缩略图在扫盘时生成）。',
                style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
              ),
            ),
            _sectionHeader(context, '歌词优先级'),
            const SizedBox(height: 8),
            _card(context, [
              for (var i = 0; i < config.lyricsPriority.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 16, endIndent: 16),
                _priorityTile(context, ref, config, i),
              ],
            ]),
            const SizedBox(height: 20),
            _sectionHeader(context, '文件夹模式'),
            const SizedBox(height: 8),
            _card(context, [
              _modeTile(
                context,
                ref,
                config,
                ExternalMediaMode.shared,
                '歌词和封面在同一个文件夹',
                '只配置一个路径，同时用于 .lrc 与封面图',
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              _modeTile(
                context,
                ref,
                config,
                ExternalMediaMode.separate,
                '分别指定文件夹',
                '歌词文件夹与封面文件夹各自独立',
              ),
            ]),
            const SizedBox(height: 20),
            _sectionHeader(context, '路径'),
            const SizedBox(height: 8),
            _card(context, [
              _pathTile(
                context,
                title: config.mode == ExternalMediaMode.shared
                    ? '歌词与封面文件夹'
                    : '歌词文件夹',
                subtitle: config.lyricsDir.isEmpty
                    ? '未设置（仅搜索歌曲同目录）'
                    : config.lyricsDir,
                onPick: () => _pickDir(context, ref, isLyrics: true),
                onClear: config.lyricsDir.isEmpty
                    ? null
                    : () => ref
                        .read(externalMediaConfigProvider.notifier)
                        .clearLyricsDir(),
              ),
              if (config.mode == ExternalMediaMode.separate) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                _pathTile(
                  context,
                  title: '封面文件夹',
                  subtitle: config.coverDir.isEmpty
                      ? '未设置（仅搜索歌曲同目录）'
                      : config.coverDir,
                  onPick: () => _pickDir(context, ref, isLyrics: false),
                  onClear: config.coverDir.isEmpty
                      ? null
                      : () => ref
                          .read(externalMediaConfigProvider.notifier)
                          .clearCoverDir(),
                ),
              ],
            ]),
            const SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '匹配规则：歌词为「主文件名.lrc」；封面为同名图片或 cover/folder/album'
                '（jpg/png/webp），忽略大小写。',
                style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: context.appColors.secondaryText,
        ),
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _priorityTile(
    BuildContext context,
    WidgetRef ref,
    ExternalMediaConfig config,
    int index,
  ) {
    final source = config.lyricsPriority[index];
    final canUp = index > 0;
    final canDown = index < config.lyricsPriority.length - 1;
    return ListTile(
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: const Color(0xFF6C5CE7).withValues(alpha: 0.12),
        child: Text(
          '${index + 1}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Color(0xFF6C5CE7),
          ),
        ),
      ),
      title: Text(
        source.label,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: Text(
        source.description,
        style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: canUp
                ? () => ref
                    .read(externalMediaConfigProvider.notifier)
                    .moveLyricsPriority(index, up: true)
                : null,
            icon: const Icon(Icons.keyboard_arrow_up_rounded),
            color: canUp ? context.appColors.primaryText : context.appColors.iconMuted,
          ),
          IconButton(
            onPressed: canDown
                ? () => ref
                    .read(externalMediaConfigProvider.notifier)
                    .moveLyricsPriority(index, up: false)
                : null,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            color: canDown ? context.appColors.primaryText : context.appColors.iconMuted,
          ),
        ],
      ),
    );
  }

  Widget _modeTile(
    BuildContext context,
    WidgetRef ref,
    ExternalMediaConfig config,
    ExternalMediaMode mode,
    String title,
    String subtitle,
  ) {
    final selected = config.mode == mode;
    return ListTile(
      onTap: () =>
          ref.read(externalMediaConfigProvider.notifier).setMode(mode),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
      ),
      trailing: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        color: selected ? Color(0xFF6C5CE7) : context.appColors.tertiaryText,
      ),
    );
  }

  Widget _pathTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required VoidCallback onPick,
    VoidCallback? onClear,
  }) {
    return ListTile(
      onTap: onPick,
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onClear != null)
            IconButton(
              icon: const Icon(Icons.clear_rounded, size: 20),
              color: context.appColors.tertiaryText,
              onPressed: onClear,
            ),
          const Icon(Icons.folder_open_rounded, color: Color(0xFF6C5CE7)),
        ],
      ),
    );
  }

  Future<void> _pickDir(
    BuildContext context,
    WidgetRef ref, {
    required bool isLyrics,
  }) async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            const _DirectoryBrowserPage(initialPath: '/storage/emulated/0'),
      ),
    );
    if (picked == null || !context.mounted) {
      return;
    }
    final notifier = ref.read(externalMediaConfigProvider.notifier);
    if (isLyrics) {
      await notifier.setLyricsDir(picked);
    } else {
      await notifier.setCoverDir(picked);
    }
  }
}

/// 简易目录浏览器（与扫描目录页交互一致）。
class _DirectoryBrowserPage extends StatefulWidget {
  const _DirectoryBrowserPage({required this.initialPath});

  final String initialPath;

  @override
  State<_DirectoryBrowserPage> createState() => _DirectoryBrowserPageState();
}

class _DirectoryBrowserPageState extends State<_DirectoryBrowserPage> {
  late String _currentPath;
  List<Directory> _subDirectories = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final directories = <Directory>[];
    try {
      await for (final entity in Directory(
        _currentPath,
      ).list(followLinks: false)) {
        if (entity is! Directory) {
          continue;
        }
        final name = entity.path.split('/').last;
        if (name.startsWith('.')) {
          continue;
        }
        directories.add(entity);
      }
      directories.sort((a, b) => a.path.compareTo(b.path));
    } catch (_) {}
    if (mounted) {
      setState(() {
        _subDirectories = directories;
        _loading = false;
      });
    }
  }

  void _enter(Directory directory) {
    setState(() => _currentPath = directory.path);
    _load();
  }

  void _goUp() {
    final index = _currentPath.lastIndexOf('/');
    if (index <= 0) {
      return;
    }
    setState(() => _currentPath = _currentPath.substring(0, index));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final canGoUp = _currentPath.lastIndexOf('/') > 0;

    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        title: Text(
          _currentPath,
          style: TextStyle(fontSize: 14, color: context.appColors.primaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_currentPath),
            child: const Text(
              '选择此文件夹',
              style: TextStyle(
                color: Color(0xFF6C5CE7),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (canGoUp)
            ListTile(
              leading: const Icon(Icons.arrow_upward_rounded),
              title: const Text('上一级目录'),
              onTap: _goUp,
            ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF6C5CE7)),
                  )
                : ListView.builder(
                    itemCount: _subDirectories.length,
                    itemBuilder: (context, index) {
                      final directory = _subDirectories[index];
                      final name = directory.path.split('/').last;
                      return ListTile(
                        leading: const Icon(
                          Icons.folder_rounded,
                          color: Color(0xFF00CEC9),
                        ),
                        title: Text(
                          name,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.appColors.primaryText,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: context.appColors.tertiaryText,
                        ),
                        onTap: () => _enter(directory),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
