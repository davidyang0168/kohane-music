import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../../../songs/data/repositories/music_repository.dart';
import '../../../../songs/presentation/providers/song_list_provider.dart';
import '../../data/services/music_scan_flow.dart';
import '../../data/services/scan_settings.dart';
import 'repair_index_page.dart';
import '../../../../../core/theme/app_colors.dart';

/// 扫描范围设置页。
///
/// 点击设置页「扫描音乐」后进入。
///
/// 页面内容：
/// 1. 已配置的扫描目录列表（默认目录灰色显示、不可删除）
/// 2. 操作区块（添加目录 + 开始扫描）
/// 3. 全盘扫描（默认灰色低调展示，点击后先弹出确认对话框）
class ScanDirectoriesPage extends ConsumerStatefulWidget {
  const ScanDirectoriesPage({super.key});

  @override
  ConsumerState<ScanDirectoriesPage> createState() =>
      _ScanDirectoriesPageState();
}

class _ScanDirectoriesPageState extends ConsumerState<ScanDirectoriesPage> {
  List<String> _directories = const [];
  int _minFileSizeKb = ScanSettings.defaultMinFileSizeKb;

  @override
  void initState() {
    super.initState();
    _loadDirectories();
    _loadMinFileSize();
  }

  Future<void> _loadDirectories() async {
    final directories = await ScanSettings.getDirectories();

    if (mounted) {
      setState(() => _directories = directories);
    }
  }

  Future<void> _loadMinFileSize() async {
    final kb = await ScanSettings.getMinFileSizeKb();
    if (mounted) {
      setState(() => _minFileSizeKb = kb);
    }
  }

  Future<void> _editMinFileSize() async {
    final controller = TextEditingController(text: '$_minFileSizeKb');
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return KohaneDialog(
          topIcon: Icons.filter_alt_outlined,
          title: '最小文件大小',
          subtitle: '扫描时跳过小于该大小的音频文件（单位 KB）。填 0 表示不限制。',
          body: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '例如 100',
              suffixText: 'KB',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          confirmText: '保存',
          onConfirm: () {
            final raw = controller.text.trim();
            final value = int.tryParse(raw);
            if (value == null || value < 0) {
              Navigator.pop(dialogContext);
              return;
            }
            Navigator.pop(dialogContext, value);
          },
          cancelText: '取消',
          onCancel: () => Navigator.pop(dialogContext),
        );
      },
    );
    // 等对话框从树上卸下后再 dispose，避免
    // TextField 仍依赖 controller 时触发 _dependents.isEmpty 断言。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.dispose();
    });
    if (result == null || !mounted) {
      return;
    }
    await ScanSettings.saveMinFileSizeKb(result);
    if (mounted) {
      setState(() => _minFileSizeKb = result);
      KohaneToast.success(context, '已保存最小文件大小');
    }
  }

  Future<void> _addDirectory() async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            const _DirectoryBrowserPage(initialPath: '/storage/emulated/0'),
      ),
    );

    if (picked == null || _directories.contains(picked)) {
      return;
    }

    final updated = [..._directories, picked];

    await ScanSettings.saveDirectories(updated);

    if (mounted) {
      setState(() => _directories = updated);
    }
  }

  Future<void> _removeDirectory(int index) async {
    final directory = _directories[index];

    // 弹出确认框，让用户选择移除方式
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => KohaneDialog(
        topIcon: Icons.folder_delete_rounded,
        title: '移除文件夹',
        subtitle:
            '「$directory」将从扫描范围中移除。\n\n'
            '仅停止扫描：保留该文件夹中已入库的歌曲；\n'
            '同时移除歌曲：把该文件夹中的歌曲从音乐库删除'
            '（收藏、历史等数据一并清除，音乐文件本身不受影响）。',
        // 次要操作：仅停止扫描
        secondaryText: '仅停止扫描',
        onSecondary: () => Navigator.pop(dialogContext, 'keepSongs'),
        // 主操作：同时移除歌曲（危险操作，红色）
        confirmText: '同时移除歌曲',
        isDestructive: true,
        onConfirm: () => Navigator.pop(dialogContext, 'removeSongs'),
        cancelText: '取消',
        onCancel: () => Navigator.pop(dialogContext),
      ),
    );

    // 用户取消
    if (choice == null || !mounted) {
      return;
    }

    // 1. 无论哪种选择，都先把目录从扫描范围中移除
    final updated = [..._directories]..removeAt(index);

    await ScanSettings.saveDirectories(updated);

    if (!mounted) {
      return;
    }

    setState(() => _directories = updated);

    // 2. 用户选择"同时移除歌曲"
    if (choice == 'removeSongs') {
      try {
        final removedCount = await MusicRepository().removeSongsUnderDirectory(
          directory,
        );

        ref.invalidate(songsProvider);

        if (mounted) {
          KohaneToast.success(context, '已移除 $removedCount 首歌曲');
        }
      } catch (e) {
        if (mounted) {
          KohaneToast.error(context, '移除歌曲失败：$e');
        }
      }
    }
  }


  /// 全盘扫描确认弹窗。
  ///
  /// 使用通用确认对话框（kohane_dialog），确认后才执行。
  Future<void> _showFullDiskScanDialog() async {
    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '全盘扫描',
      subtitle: '将扫描整个设备存储，可能需要较长时间。\n平时使用「开始扫描」即可，全盘扫描用于兜底找不到的音乐。',
      topIcon: Icons.dns_rounded,
      confirmText: '开始全盘扫描',
      iconGradientColors: [context.appColors.tertiaryText, context.appColors.secondaryText],
    );

    if (!confirmed || !mounted) {
      return;
    }

    await MusicScanFlow.handleFullDisk(context, ref);
  }

  /// 修复索引入口。
  ///
  /// 音乐文件被移动 / 重命名后，在这里手动配对，
  /// 保留收藏、歌单等引用。
  Widget _buildRepairEntry() {
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const RepairIndexPage()));
        },
        icon: const Icon(Icons.build_circle_outlined, size: 18),
        label: const Text(
          '修复索引',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
        style: TextButton.styleFrom(
          backgroundColor: context.appColors.divider,
          foregroundColor: context.appColors.secondaryText,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '扫描音乐',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        // 底部留白：避开导航条 / 圆盘
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          KohaneBottomInset.ofContext(ref, context),
        ),
        children: [
          // 说明卡片
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF6C5CE7).withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '开始扫描时，只会在以下目录中查找音乐文件，可显著缩短扫描时间。\n'
              '找不到的音乐可以在这里添加对应文件夹。',
              style: TextStyle(
                fontSize: 13,
                color: context.appColors.primaryText,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 目录列表（缩减垂直间距）
          //
          // 默认扫描目录（ScanSettings.defaultDirectories）：
          // - 灰色字体显示
          // - 不显示删除按钮，不可删除
          ...List.generate(_directories.length, (index) {
            final directory = _directories[index];

            // 是否为默认扫描目录
            final isDefault = ScanSettings.defaultDirectories.contains(
              directory,
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                decoration: BoxDecoration(
                  color: context.appColors.cardBg,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.02),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListTile(
                  dense: true,
                  visualDensity: const VisualDensity(vertical: -1),
                  leading: Icon(
                    Icons.folder_rounded,
                    color: isDefault
                        ? context.appColors.tertiaryText
                        : const Color(0xFF6C5CE7),
                    size: 22,
                  ),
                  title: Text(
                    directory,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      // 默认目录用灰色字体，与普通目录区分
                      color: isDefault ? Colors.grey : context.appColors.primaryText,
                    ),
                  ),
                  // 默认目录不可删除，不显示删除按钮
                  trailing: isDefault
                      ? null
                      : IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: context.appColors.secondaryText,
                            size: 20,
                          ),
                          onPressed: () => _removeDirectory(index),
                        ),
                ),
              ),
            );
          }),

          const SizedBox(height: 10),

          // 操作区块（包含“添加目录”与“开始扫描”）
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.appColors.cardBg,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                // 1. 添加目录
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _addDirectory,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6C5CE7).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.folder_special_rounded,
                            color: Color(0xFF00CEC9),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '添加目录',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: context.appColors.primaryText,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '将新的文件夹加入扫描范围',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.appColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.appColors.iconMuted,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: context.appColors.divider),
                ),
                // 2. 排除过小文件
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _editMinFileSize,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDCB6E).withOpacity(0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.filter_alt_outlined,
                            color: Color(0xFFE17055),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '忽略过小文件',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: context.appColors.primaryText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _minFileSizeKb <= 0
                                    ? '不限制文件大小'
                                    : '跳过小于 $_minFileSizeKb KB 的音频',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.appColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.appColors.iconMuted,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: context.appColors.divider),
                ),
                // 3. 开始扫描（主操作）
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => MusicScanFlow.handle(context, ref),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text(
                      '开始扫描',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color.fromARGB(255, 17, 169, 169),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 全盘扫描（默认灰色低调显示，表示不推荐点）
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _showFullDiskScanDialog,
              icon: const Icon(Icons.dns_rounded, size: 18),
              label: const Text(
                '全盘扫描',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
              ),
              style: TextButton.styleFrom(
                backgroundColor: context.appColors.divider,
                foregroundColor: context.appColors.secondaryText,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 内置目录浏览器。
///
/// 不依赖第三方文件选择器，直接用 dart:io 浏览目录。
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

        // 跳过隐藏目录
        if (name.startsWith('.')) {
          continue;
        }

        directories.add(entity);
      }

      directories.sort((a, b) => a.path.compareTo(b.path));
    } catch (_) {
      // 无权限或目录不存在时保持空列表
    }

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
                          color: context.appColors.iconMuted,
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
