import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:path/path.dart' as p;

import '../theme/app_colors.dart';
import 'kohane_loading.dart';

/// 可复用的「文件夹浏览」UI（参考文件管理式乐库页）。
///
/// - 大标题：当前文件夹名
/// - 小字：当前路径
/// - 「子文件夹」卡片列表
/// - 「歌曲」列表（封面 + 标题）
///
/// 不含播放全部 / 随机播放 / 排除文件夹等操作。
class KohaneFolderBrowserPage extends StatefulWidget {
  const KohaneFolderBrowserPage({
    super.key,
    required this.rootDirectory,
    this.relativePath = '',
    this.rootTitle = '根目录',
    this.onOpenSubfolder,
    this.onSongTap,
    this.resolveSongVisual,
  });

  /// 浏览根目录的绝对路径。
  final String rootDirectory;

  /// 相对 [rootDirectory] 的当前路径（空 = 根）。
  final String relativePath;

  /// 根目录时大标题文案。
  final String rootTitle;

  /// 点击子文件夹；由调用方导航（推荐 push 保留返回栈）。
  final void Function(String relativePath)? onOpenSubfolder;

  /// 点击歌曲文件。
  final void Function(File file)? onSongTap;

  /// 为音频文件解析封面路径与展示名（如从曲库匹配）。
  final FolderSongVisual? Function(File file)? resolveSongVisual;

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

  String get _absCurrent {
    final rel = widget.relativePath.trim();
    if (rel.isEmpty) return widget.rootDirectory;
    return p.normalize(p.join(widget.rootDirectory, rel));
  }

  String get _folderTitle {
    final rel = widget.relativePath.trim();
    if (rel.isEmpty) return widget.rootTitle;
    return p.basename(rel);
  }

  String get _pathSubtitle {
    final rel = widget.relativePath.trim().replaceAll('\\', '/');
    if (rel.isEmpty) return widget.rootTitle;
    return rel.startsWith('/') ? rel : '/$rel';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant KohaneFolderBrowserPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rootDirectory != widget.rootDirectory ||
        oldWidget.relativePath != widget.relativePath) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dir = Directory(_absCurrent);
      if (!await dir.exists()) {
        setState(() {
          _folders = const [];
          _songs = const [];
          _loading = false;
          _error = '目录不存在';
        });
        return;
      }

      final folders = <Directory>[];
      final songs = <File>[];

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
            songs.add(entity);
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

      if (!mounted) return;
      setState(() {
        _folders = folders;
        _songs = songs;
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

  void _openFolder(Directory folder) {
    final name = p.basename(folder.path);
    final rel = widget.relativePath.trim().isEmpty
        ? name
        : p.join(widget.relativePath, name);
    final normalized = rel.replaceAll('\\', '/');
    widget.onOpenSubfolder?.call(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: colors.primaryText,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: colors.primaryText),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: KohaneLoading.page())
          : RefreshIndicator(
              onRefresh: _load,
              color: const Color(0xFF6C5CE7),
              child: ListView(
                padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 100.h),
                children: [
                  Text(
                    _folderTitle,
                    style: TextStyle(
                      fontSize: 28.sp,
                      fontWeight: FontWeight.bold,
                      color: colors.primaryText,
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    _pathSubtitle,
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: colors.secondaryText,
                    ),
                  ),
                  if (_error != null) ...[
                    SizedBox(height: 16.h),
                    Text(
                      _error!,
                      style: TextStyle(color: colors.danger, fontSize: 13.sp),
                    ),
                  ],
                  SizedBox(height: 24.h),
                  Text(
                    '子文件夹',
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.bold,
                      color: colors.primaryText,
                    ),
                  ),
                  SizedBox(height: 12.h),
                  if (_folders.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                      child: Text(
                        '无子文件夹',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: colors.tertiaryText,
                        ),
                      ),
                    )
                  else
                    ...List.generate(_folders.length, (i) {
                      final folder = _folders[i];
                      final name = p.basename(folder.path);
                      final color = _folderColors[i % _folderColors.length];
                      return Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: _FolderTile(
                          name: name,
                          color: color,
                          onTap: () => _openFolder(folder),
                        ),
                      );
                    }),
                  SizedBox(height: 20.h),
                  Row(
                    children: [
                      Text(
                        '歌曲',
                        style: TextStyle(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          color: colors.primaryText,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_songs.length} 首',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: colors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  if (_songs.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 24.h),
                      child: Center(
                        child: Text(
                          '本层没有歌曲',
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: colors.tertiaryText,
                          ),
                        ),
                      ),
                    )
                  else
                    ..._songs.map((file) {
                      final visual = widget.resolveSongVisual?.call(file);
                      final title = visual?.title ??
                          p.basenameWithoutExtension(file.path);
                      final subtitle = visual?.subtitle;
                      final cover = visual?.coverPath;
                      return _SongTile(
                        title: title,
                        subtitle: subtitle,
                        coverPath: cover,
                        onTap: widget.onSongTap == null
                            ? null
                            : () => widget.onSongTap!(file),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.name,
    required this.color,
    required this.onTap,
  });

  final String name;
  final Color color;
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
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                    color: colors.primaryText,
                  ),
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

class _SongTile extends StatelessWidget {
  const _SongTile({
    required this.title,
    this.subtitle,
    this.coverPath,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? coverPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasCover = coverPath != null &&
        coverPath!.isNotEmpty &&
        File(coverPath!).existsSync();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          child: Row(
            children: [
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
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      SizedBox(height: 2.h),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: colors.secondaryText,
                        ),
                      ),
                    ],
                  ],
                ),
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
        Icons.music_note_rounded,
        color: colors.tertiaryText,
        size: 22.sp,
      ),
    );
  }
}
