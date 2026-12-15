import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:path/path.dart' as p;

import '../permission/permission_service.dart';
import '../theme/app_colors.dart';
import 'kohane_action_sheet.dart';
import 'kohane_bottom_inset.dart';
import 'kohane_loading.dart';

/// 浏览内容模式：仅音频 / 仅图片 / 全部。
enum FolderBrowserContentMode { audioOnly, imagesOnly, all, foldersOnly }

/// 可复用的「文件夹浏览」UI。
///
/// - 无顶栏返回/刷新（系统返回即可）
/// - 大标题 + 路径小字 + 本层合计
/// - 支持批量选择与操作
class KohaneFolderBrowserPage extends StatefulWidget {
  const KohaneFolderBrowserPage({
    super.key,
    required this.rootDirectory,
    this.relativePath = '',
    this.rootTitle = '根目录',
    this.contentMode = FolderBrowserContentMode.all,
    this.onOpenSubfolder,
    this.resolveSongVisual,
    this.onDeleteFiles,
    this.onMoveSongs,
    this.pickDirectoryMode = false,
    this.onConfirmDirectory,
    this.applyNavBottomInset = true,
  });

  final String rootDirectory;
  final String relativePath;
  final String rootTitle;
  final FolderBrowserContentMode contentMode;
  /// 打开子目录（通常 push 新路由）。返回后本页会重新统计占用大小。
  final Future<void> Function(String relativePath)? onOpenSubfolder;
  final FolderSongVisual? Function(File file)? resolveSongVisual;

  /// 批量/单项删除；返回成功删除的路径集合。
  final Future<Set<String>> Function(List<File> files)? onDeleteFiles;

  /// 批量/单项移动歌曲到目标目录。
  final Future<Set<String>> Function(List<File> files, String targetDir)?
      onMoveSongs;

  /// 为 true 时作为「选择文件夹」：仅浏览目录，底部「使用此文件夹」。
  final bool pickDirectoryMode;

  /// 选定目录的绝对路径回调（仅 [pickDirectoryMode]）。
  final void Function(String absolutePath)? onConfirmDirectory;

  /// 是否按底部导航条/圆盘预留高度。
  /// 管理缓存等全屏页无底栏时设为 false，仅保留系统安全区。
  final bool applyNavBottomInset;

  static String formatBytes(int n) {
    if (n < 1024) return '$n B';
    if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
    if (n < 1024 * 1024 * 1024) {
      return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(n / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// 若路径下仅有一个子目录且无匹配的媒体文件，则一路下钻，返回最终相对路径。
  static Future<String> collapseSingleChildPath({
    required String rootDirectory,
    required String relativePath,
    required FolderBrowserContentMode contentMode,
  }) async {
    var rel = relativePath.trim().replaceAll('\\', '/');
    if (rel == '.') rel = '';

    final showSongs = contentMode == FolderBrowserContentMode.audioOnly ||
        contentMode == FolderBrowserContentMode.all;
    final showImages = contentMode == FolderBrowserContentMode.imagesOnly ||
        contentMode == FolderBrowserContentMode.all;
    // foldersOnly：只看目录结构，不因「有文件」停下钻（仍在仅 1 子目录时下钻）

    const audioExt = {
      '.mp3', '.flac', '.m4a', '.aac', '.wav', '.ogg', '.opus', '.wma',
      '.aiff', '.ape',
    };
    const imageExt = {
      '.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp', '.heic',
    };

    for (var guard = 0; guard < 64; guard++) {
      final abs = rel.isEmpty
          ? rootDirectory
          : p.normalize(p.join(rootDirectory, rel));
      final dir = Directory(abs);
      if (!await dir.exists()) return rel;

      final folders = <Directory>[];
      var mediaCount = 0;

      await for (final entity in dir.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (name.startsWith('.')) continue;
        if (name.endsWith('.kohane_partial') || name.endsWith('.kohane_meta')) {
          continue;
        }
        if (entity is Directory) {
          folders.add(entity);
        } else if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (showSongs && audioExt.contains(ext)) mediaCount++;
          if (showImages && imageExt.contains(ext)) mediaCount++;
        }
      }

      if (folders.length == 1 && mediaCount == 0) {
        final name = p.basename(folders.first.path);
        rel = rel.isEmpty ? name : p.join(rel, name).replaceAll('\\', '/');
        continue;
      }
      break;
    }
    return rel.replaceAll('\\', '/');
  }

  @override
  State<KohaneFolderBrowserPage> createState() =>
      _KohaneFolderBrowserPageState();
}

class FolderSongVisual {
  const FolderSongVisual({
    required this.title,
    this.subtitle,
    this.coverPath,
  });

  final String title;
  final String? subtitle;
  final String? coverPath;
}

class _KohaneFolderBrowserPageState extends State<KohaneFolderBrowserPage> {
  static const _audioExt = {
    '.mp3',
    '.flac',
    '.m4a',
    '.aac',
    '.wav',
    '.ogg',
    '.opus',
    '.wma',
    '.aiff',
    '.ape',
  };

  static const _imageExt = {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.bmp',
    '.heic',
  };

  static const _folderColors = [
    Color(0xFF74B9FF),
    Color(0xFFE17055),
    Color(0xFF00B894),
    Color(0xFFA29BFE),
    Color(0xFFFDCB6E),
    Color(0xFFFD79A8),
  ];

  bool _loading = true;
  String? _error;
  List<Directory> _folders = const [];
  List<File> _songs = const [];
  List<File> _images = const [];
  final Map<String, int> _sizeByPath = {};
  int _layerTotalBytes = 0;

  bool _batchMode = false;
  final Set<String> _selected = {};

  /// 当前相对路径（选择目录模式下内部导航会改写）。
  late String _relPath;

  String get _absCurrent {
    final rel = _relPath.trim();
    if (rel.isEmpty) return widget.rootDirectory;
    return p.normalize(p.join(widget.rootDirectory, rel));
  }

  String get _folderTitle {
    final rel = _relPath.trim();
    if (rel.isEmpty) return widget.rootTitle;
    return p.basename(rel);
  }

  String get _pathSubtitle {
    final rel = _relPath.trim().replaceAll(r'\', '/');
    if (rel.isEmpty) return widget.rootTitle;
    return rel.startsWith('/') ? rel : '/$rel';
  }

  bool get _showSongs =>
      !widget.pickDirectoryMode &&
      (widget.contentMode == FolderBrowserContentMode.audioOnly ||
          widget.contentMode == FolderBrowserContentMode.all);

  bool get _showImages =>
      !widget.pickDirectoryMode &&
      (widget.contentMode == FolderBrowserContentMode.imagesOnly ||
          widget.contentMode == FolderBrowserContentMode.all);

  List<File> get _selectableFiles {
    final list = <File>[];
    if (_showSongs) list.addAll(_songs);
    if (_showImages) list.addAll(_images);
    return list;
  }

  @override
  void initState() {
    super.initState();
    _relPath = widget.relativePath;
    _load();
  }

  @override
  void didUpdateWidget(covariant KohaneFolderBrowserPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rootDirectory != widget.rootDirectory ||
        oldWidget.relativePath != widget.relativePath ||
        oldWidget.contentMode != widget.contentMode) {
      _relPath = widget.relativePath;
      _load();
    }
  }

  Future<int> _dirSize(Directory dir) async {
    var total = 0;
    try {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File) {
          try {
            total += await e.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _selected.clear();
    });
    try {
      final dir = Directory(_absCurrent);
      if (!await dir.exists()) {
        setState(() {
          _folders = const [];
          _songs = const [];
          _images = const [];
          _sizeByPath.clear();
          _layerTotalBytes = 0;
          _loading = false;
          _error = '目录不存在';
        });
        return;
      }

      final folders = <Directory>[];
      final songs = <File>[];
      final images = <File>[];
      final sizes = <String, int>{};
      var layerBytes = 0;

      await for (final entity in dir.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (name.startsWith('.')) continue;
        if (name.endsWith('.kohane_partial') || name.endsWith('.kohane_meta')) {
          continue;
        }
        if (entity is Directory) {
          folders.add(entity);
        } else if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (_audioExt.contains(ext)) {
            if (_showSongs) songs.add(entity);
          } else if (_imageExt.contains(ext)) {
            if (_showImages) images.add(entity);
          }
        }
      }

      folders.sort(
        (a, b) => p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase()),
      );
      songs.sort(
        (a, b) => p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase()),
      );
      images.sort(
        (a, b) => p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase()),
      );

      for (final f in folders) {
        final size = await _dirSize(f);
        sizes[f.path] = size;
        layerBytes += size;
      }
      for (final f in [...songs, ...images]) {
        try {
          final size = await f.length();
          sizes[f.path] = size;
          layerBytes += size;
        } catch (_) {
          sizes[f.path] = 0;
        }
      }

      if (!mounted) return;
      setState(() {
        _folders = folders;
        _songs = songs;
        _images = images;
        _sizeByPath
          ..clear()
          ..addAll(sizes);
        _layerTotalBytes = layerBytes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _openFolder(Directory folder) async {
    if (_batchMode) return;
    final name = p.basename(folder.path);
    final rel = _relPath.trim().isEmpty ? name : p.join(_relPath, name);
    final normalized = rel.replaceAll(r'\', '/');
    // 选目录模式：不自动下钻，避免跳过用户想选的中间层
    if (widget.pickDirectoryMode) {
      setState(() => _relPath = normalized);
      await _load();
      return;
    }
    final collapsed = await KohaneFolderBrowserPage.collapseSingleChildPath(
      rootDirectory: widget.rootDirectory,
      relativePath: normalized,
      contentMode: widget.contentMode,
    );
    // 等待子页关闭后再重算本层合计与各文件夹占用（删除缓存后数字会更新）
    await widget.onOpenSubfolder?.call(collapsed.replaceAll(r'\', '/'));
    if (mounted) await _load();
  }

  void _toggleSelect(String path) {
    setState(() {
      if (_selected.contains(path)) {
        _selected.remove(path);
      } else {
        _selected.add(path);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selected
        ..clear()
        ..addAll(_selectableFiles.map((f) => f.path));
    });
  }

  void _exitBatch() {
    setState(() {
      _batchMode = false;
      _selected.clear();
    });
  }

  Future<void> _batchDelete() async {
    final files =
        _selectableFiles.where((f) => _selected.contains(f.path)).toList();
    if (files.isEmpty) return;
    final removed = await widget.onDeleteFiles?.call(files) ?? {};
    if (!mounted) return;
    if (removed.isNotEmpty) {
      _exitBatch();
      await _load();
    }
  }

  Future<void> _batchMove(String targetDir) async {
    final files = _songs.where((f) => _selected.contains(f.path)).toList();
    if (files.isEmpty) return;
    final removed =
        await widget.onMoveSongs?.call(files, targetDir) ?? {};
    if (!mounted) return;
    if (removed.isNotEmpty) {
      _exitBatch();
      await _load();
    }
  }

  Future<void> _showFileActions(File file, {required bool isSong}) async {
    final colors = context.appColors;
    await KohaneActionSheet.show<void>(
      context: context,
      title: p.basename(file.path),
      subtitle: KohaneFolderBrowserPage.formatBytes(_sizeByPath[file.path] ?? 0),
      items: [
        if (isSong && widget.onMoveSongs != null)
          KohaneActionSheetItem(
            id: 'move',
            icon: Icons.drive_file_move_outline,
            title: '移动到系统文件夹',
            onTap: () async {
              final dir = await _pickTargetDir();
              if (dir == null || !mounted) return;
              final removed = await widget.onMoveSongs!.call([file], dir);
              if (removed.isNotEmpty && mounted) await _load();
            },
          ),
        if (widget.onDeleteFiles != null)
          KohaneActionSheetItem(
            id: 'delete',
            icon: Icons.delete_outline_rounded,
            title: '删除',
            isDestructive: true,
            textColor: colors.danger,
            iconColor: colors.danger,
            onTap: () async {
              final removed = await widget.onDeleteFiles!.call([file]);
              if (removed.isNotEmpty && mounted) await _load();
            },
          ),
      ],
    );
  }

  /// 返回目标目录路径；`null` 表示用户取消；空字符串表示「系统选择位置」。
  /// 返回目标目录绝对路径；`null` 表示用户取消。
  Future<String?> _pickTargetDir() async {
    const browseToken = '__browse__';
    final result = await KohaneActionSheet.show<String>(
      context: context,
      title: '移动到系统文件夹',
      subtitle: '选择目标位置（支持批量）',
      items: [
        KohaneActionSheetItem(
          id: 'music',
          icon: Icons.library_music_outlined,
          title: 'Music',
          subtitle: '/storage/emulated/0/Music',
          closeOnTap: false,
          onTap: () =>
              Navigator.pop(context, '/storage/emulated/0/Music'),
        ),
        KohaneActionSheetItem(
          id: 'download',
          icon: Icons.download_outlined,
          title: 'Download',
          subtitle: '/storage/emulated/0/Download',
          closeOnTap: false,
          onTap: () =>
              Navigator.pop(context, '/storage/emulated/0/Download'),
        ),
        KohaneActionSheetItem(
          id: 'documents',
          icon: Icons.folder_open_outlined,
          title: 'Documents',
          subtitle: '/storage/emulated/0/Documents',
          closeOnTap: false,
          onTap: () =>
              Navigator.pop(context, '/storage/emulated/0/Documents'),
        ),
        KohaneActionSheetItem(
          id: 'browse',
          icon: Icons.folder_special_outlined,
          title: '浏览选择文件夹',
          subtitle: '进入目录后点「使用此文件夹」',
          closeOnTap: false,
          onTap: () => Navigator.pop(context, browseToken),
        ),
      ],
    );

    if (result == null) return null;
    if (result != browseToken) return result;

    if (!mounted) return null;
    final granted =
        await const PermissionService().ensureFullDiskScanPermission();
    if (!granted) return null;
    if (!mounted) return null;
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (ctx) => KohaneFolderBrowserPage(
          rootDirectory: '/storage/emulated/0',
          rootTitle: '内部存储',
          contentMode: FolderBrowserContentMode.foldersOnly,
          pickDirectoryMode: true,
          onConfirmDirectory: (abs) => Navigator.pop(ctx, abs),
        ),
      ),
    );
  }


  /// 仅「选目录」模式用内部路径上一级；缓存浏览靠路由栈返回。
  bool get _canGoUp =>
      widget.pickDirectoryMode && _relPath.trim().isNotEmpty;

  /// 返回：选目录时上一级；否则 / 已在根时关闭当前页。
  void _goBack() {
    if (_canGoUp) {
      final rel = _relPath.trim().replaceAll(r'\', '/');
      var parent = p.dirname(rel);
      if (parent == '.' || parent == '/') {
        parent = '';
      }
      setState(() => _relPath = parent);
      _load();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    // 底部栏留白规则（避免反复算错）：
    // - 管理缓存：applyNavBottomInset=false → 仅系统安全区
    // - 选目录（全屏 push，无底栏壳）：同样只留安全区 + 少量间距
    // - 其它需避让导航/圆盘的场景：才用 kohaneBottomInsetProvider
    double barBottomPad = safeBottom;
    if (widget.pickDirectoryMode) {
      barBottomPad = safeBottom + 8;
    } else if (widget.applyNavBottomInset) {
      double navInset = 0;
      try {
        navInset = ProviderScope.containerOf(context).read(
          kohaneBottomInsetProvider(MediaQuery.sizeOf(context).width),
        );
      } catch (_) {
        navInset = 0;
      }
      barBottomPad = safeBottom > navInset ? safeBottom : navInset;
    }

    return PopScope(
      canPop: !_canGoUp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _goBack();
      },
      child: Scaffold(
        backgroundColor: colors.scaffoldBg,
        appBar: AppBar(
          backgroundColor: colors.scaffoldBg,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 18.sp,
              color: colors.primaryText,
            ),
            onPressed: _goBack,
          ),
          title: Text(
            _folderTitle,
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w600,
              color: colors.primaryText,
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: KohaneLoading.page())
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: const Color(0xFF6C5CE7),
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          16.w,
                          0,
                          16.w,
                          (widget.pickDirectoryMode || _batchMode)
                              ? 24.h
                              : 100.h,
                        ),
                        children: [
                          // 路径 + 摘要：与列表同左对齐，字号贴近设置页副文案
                          Text(
                            _pathSubtitle,
                            style: TextStyle(
                              fontSize: 13.sp,
                              color: colors.secondaryText,
                              height: 1.3,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            _summaryLine(),
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: colors.tertiaryText,
                              height: 1.3,
                            ),
                          ),
                          SizedBox(height: 16.h),
                          if (_error != null) ...[
                            SizedBox(height: 16.h),
                            Text(
                              _error!,
                              style: TextStyle(
                                color: colors.danger,
                                fontSize: 13.sp,
                              ),
                            ),
                          ],
                          if (_folders.isNotEmpty) ...[
                            SizedBox(height: 20.h),
                            _sectionTitle(colors, '子文件夹'),
                            SizedBox(height: 12.h),
                            ...List.generate(_folders.length, (i) {
                              final folder = _folders[i];
                              final name = p.basename(folder.path);
                              final color =
                                  _folderColors[i % _folderColors.length];
                              final size = _sizeByPath[folder.path] ?? 0;
                              return Padding(
                                padding: EdgeInsets.only(bottom: 10.h),
                                child: _FolderTile(
                                  name: name,
                                  color: color,
                                  sizeLabel:
                                      KohaneFolderBrowserPage.formatBytes(size),
                                  onTap: () => _openFolder(folder),
                                ),
                              );
                            }),
                          ],
                          if (_showSongs) ...[
                            SizedBox(height: 20.h),
                            _sectionHeader(
                              colors,
                              title: '歌曲',
                              countLabel: '${_songs.length} 首',
                              showBatch: !widget.pickDirectoryMode,
                            ),
                            SizedBox(height: 12.h),
                            if (_songs.isEmpty)
                              _emptyHint(colors, '本层没有歌曲')
                            else
                              ..._songs.map((file) => _buildMediaRow(
                                    file: file,
                                    isSong: true,
                                  )),
                          ],
                          if (_showImages) ...[
                            SizedBox(height: 20.h),
                            _sectionHeader(
                              colors,
                              title: '图片',
                              countLabel: '${_images.length} 张',
                              showBatch: !_showSongs,
                            ),
                            SizedBox(height: 12.h),
                            if (_images.isEmpty)
                              _emptyHint(colors, '本层没有图片')
                            else
                              ..._images.map((file) => _buildMediaRow(
                                    file: file,
                                    isSong: false,
                                  )),
                          ],
                        ],
                      ),
                    ),
            ),
            if (widget.pickDirectoryMode)
              _buildUseFolderBar(colors, barBottomPad)
            else if (_batchMode)
              _buildBatchBar(colors, barBottomPad),
          ],
        ),
      ),
    );
  }

  String _summaryLine() {
    final parts = <String>[
      '本层合计 ${KohaneFolderBrowserPage.formatBytes(_layerTotalBytes)}',
      '文件夹 ${_folders.length}',
    ];
    if (_showSongs) parts.add('歌曲 ${_songs.length}');
    if (_showImages) parts.add('图片 ${_images.length}');
    if (widget.pickDirectoryMode) {
      return '选择目录 · 文件夹 ${_folders.length}';
    }
    return parts.join(' · ');
  }

  Widget _buildMediaRow({required File file, required bool isSong}) {
    final visual = isSong ? widget.resolveSongVisual?.call(file) : null;
    final title = isSong
        ? (visual?.title ?? p.basenameWithoutExtension(file.path))
        : p.basename(file.path);
    final size = _sizeByPath[file.path] ?? 0;
    final subParts = <String>[
      if (isSong &&
          visual?.subtitle != null &&
          visual!.subtitle!.isNotEmpty)
        visual.subtitle!,
      KohaneFolderBrowserPage.formatBytes(size),
    ];
    final selected = _selected.contains(file.path);

    return _MediaTile(
      title: title,
      subtitle: subParts.join(' · '),
      coverPath: isSong ? visual?.coverPath : file.path,
      isImagePreview: !isSong,
      batchMode: _batchMode,
      selected: selected,
      onTap: () {
        if (_batchMode) {
          _toggleSelect(file.path);
        }
      },
      onMore: _batchMode
          ? null
          : () => _showFileActions(file, isSong: isSong),
      onToggle: () => _toggleSelect(file.path),
    );
  }

  Widget _buildUseFolderBar(AppColors colors, double bottomInset) {
    return Material(
      color: colors.scaffoldBg,
      elevation: 0,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, bottomInset),
        child: SizedBox(
          width: double.infinity,
          height: 48.h,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C5CE7),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24.r),
              ),
            ),
            onPressed: () {
              widget.onConfirmDirectory?.call(_absCurrent);
            },
            child: Text(
              '使用此文件夹',
              style: TextStyle(
                fontSize: 15.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBatchBar(AppColors colors, double bottomInset) {
    final count = _selected.length;
    final canMove = _showSongs &&
        widget.onMoveSongs != null &&
        _songs.any((f) => _selected.contains(f.path));

    return Material(
      elevation: 8,
      color: colors.cardBg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 10.h + bottomInset),
        child: Row(
          children: [
            TextButton(
              onPressed: _selectAll,
              child: Text('全选', style: TextStyle(color: colors.primaryText)),
            ),
            Text(
              '已选 $count',
              style: TextStyle(fontSize: 13.sp, color: colors.secondaryText),
            ),
            const Spacer(),
            if (canMove)
              TextButton(
                onPressed: count == 0
                    ? null
                    : () async {
                        final dir = await _pickTargetDir();
                        if (dir == null) return;
                        await _batchMove(dir);
                      },
                child: Text(
                  '移动',
                  style: TextStyle(color: colors.primaryText),
                ),
              ),
            TextButton(
              onPressed: count == 0 ? null : _batchDelete,
              child: Text(
                '删除',
                style: TextStyle(color: colors.danger),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(AppColors colors, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 18.sp,
        fontWeight: FontWeight.bold,
        color: colors.primaryText,
      ),
    );
  }

  Widget _sectionHeader(
    AppColors colors, {
    required String title,
    required String countLabel,
    required bool showBatch,
  }) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
            color: colors.primaryText,
          ),
        ),
        const Spacer(),
        Text(
          countLabel,
          style: TextStyle(fontSize: 13.sp, color: colors.secondaryText),
        ),
        if (showBatch) ...[
          SizedBox(width: 8.w),
          if (!_batchMode)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 8.w),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _selectableFiles.isEmpty
                  ? null
                  : () => setState(() => _batchMode = true),
              child: Text(
                '批量',
                style: TextStyle(
                  fontSize: 13.sp,
                  color: colors.primaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 8.w),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _exitBatch,
              child: Text(
                '取消',
                style: TextStyle(fontSize: 13.sp, color: colors.secondaryText),
              ),
            ),
        ],
      ],
    );
  }

  Widget _emptyHint(AppColors colors, String text) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 16.h),
      child: Center(
        child: Text(
          text,
          style: TextStyle(fontSize: 14.sp, color: colors.tertiaryText),
        ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.name,
    required this.color,
    required this.sizeLabel,
    required this.onTap,
  });

  final String name;
  final Color color;
  final String sizeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.cardBg,
      borderRadius: BorderRadius.circular(16.r),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.r),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
          child: Row(
            children: [
              Container(
                width: 44.w,
                height: 44.w,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(Icons.folder_rounded, color: color, size: 26.sp),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      sizeLabel,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.tertiaryText,
                size: 22.sp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({
    required this.title,
    required this.subtitle,
    this.coverPath,
    this.isImagePreview = false,
    this.batchMode = false,
    this.selected = false,
    this.onTap,
    this.onMore,
    this.onToggle,
  });

  final String title;
  final String subtitle;
  final String? coverPath;
  final bool isImagePreview;
  final bool batchMode;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onMore;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasCover = coverPath != null &&
        coverPath!.isNotEmpty &&
        File(coverPath!).existsSync();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap ?? (batchMode ? onToggle : null),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          child: Row(
            children: [
              if (batchMode) ...[
                Checkbox(
                  value: selected,
                  onChanged: (_) => onToggle?.call(),
                  activeColor: const Color(0xFF6C5CE7),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                SizedBox(width: 4.w),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(10.r),
                child: SizedBox(
                  width: 48.w,
                  height: 48.w,
                  child: hasCover
                      ? Image.file(
                          File(coverPath!),
                          key: ValueKey(coverPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _placeholder(colors),
                        )
                      : _placeholder(colors),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              if (!batchMode && onMore != null)
                IconButton(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: colors.tertiaryText,
                    size: 20.sp,
                  ),
                  onPressed: onMore,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder(AppColors colors) {
    return Container(
      color: colors.cardBg,
      alignment: Alignment.center,
      child: Icon(
        isImagePreview ? Icons.image_outlined : Icons.music_note_rounded,
        color: colors.tertiaryText,
        size: 22.sp,
      ),
    );
  }
}
