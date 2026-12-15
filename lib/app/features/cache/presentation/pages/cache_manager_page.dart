import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../../core/permission/permission_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_folder_browser.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/repositories/music_repository.dart';
import '../../../songs/data/services/cover_storage.dart';
import '../../../songs/presentation/providers/song_list_provider.dart';
import '../../../settings/library/data/services/remote_audio_cache_service.dart';

enum CacheRootKind { audio, covers }

/// 管理缓存入口 + 目录浏览。
class CacheManagerPage extends ConsumerStatefulWidget {
  const CacheManagerPage({
    super.key,
    this.kind,
    this.relativePath = '',
  });

  final CacheRootKind? kind;
  final String relativePath;

  @override
  ConsumerState<CacheManagerPage> createState() => _CacheManagerPageState();
}

class _CacheManagerPageState extends ConsumerState<CacheManagerPage> {
  String? _rootPath;
  Object? _error;
  Map<String, SongModel> _byCacheRel = const {};
  Map<String, SongModel> _byCoverPath = const {};
  int? _audioTotalBytes;
  int? _coverTotalBytes;
  bool _hubLoading = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final audioRoot = await RemoteAudioCacheService.instance.cacheRoot();
      final coverRoot = await CoverStorage().rootDirectory();
      final songs = await MusicRepository().getSongs();

      final byRel = <String, SongModel>{};
      final byCover = <String, SongModel>{};
      for (final song in songs) {
        if (song.coverThumbnailPath != null &&
            song.coverThumbnailPath!.isNotEmpty) {
          byCover[song.coverThumbnailPath!] = song;
        }
        if (!song.isOpenListSource) continue;
        final sid = song.sourceId?.trim() ?? '';
        if (sid.isEmpty) continue;
        var path = song.path.trim().replaceAll('\\', '/');
        if (path.startsWith('/')) path = path.substring(1);
        final key = p.normalize('$sid/$path').replaceAll('\\', '/');
        byRel[key] = song;
        byRel.putIfAbsent(p.basename(path).toLowerCase(), () => song);
      }

      final audioSize = await _calcDirSize(audioRoot);
      final coverSize = await _calcDirSize(coverRoot);

      if (!mounted) return;

      final kind = widget.kind;
      setState(() {
        _byCacheRel = byRel;
        _byCoverPath = byCover;
        _audioTotalBytes = audioSize;
        _coverTotalBytes = coverSize;
        _hubLoading = false;
        if (kind == CacheRootKind.audio) {
          _rootPath = audioRoot.path;
        } else if (kind == CacheRootKind.covers) {
          _rootPath = coverRoot.path;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _hubLoading = false;
      });
    }
  }

  Future<int> _calcDirSize(Directory dir) async {
    var total = 0;
    if (!await dir.exists()) return 0;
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

  FolderSongVisual? _resolveSong(File file) {
    final root = _rootPath;
    if (root == null) return null;
    final rel = p.relative(file.path, from: root).replaceAll('\\', '/');
    final song = _byCacheRel[rel] ??
        _byCacheRel[p.basename(file.path).toLowerCase()];
    if (song != null) {
      final title = (song.title?.trim().isNotEmpty == true)
          ? song.title!.trim()
          : p.basenameWithoutExtension(file.path);
      final artist = song.artist?.trim();
      return FolderSongVisual(
        title: title,
        subtitle: (artist != null && artist.isNotEmpty) ? artist : null,
        coverPath: song.coverThumbnailPath,
      );
    }
    return FolderSongVisual(title: p.basenameWithoutExtension(file.path));
  }

  Future<void> _openSub(String relativePath) async {
    final kind = widget.kind;
    if (kind == null) return;
    final root = _rootPath;
    if (root == null) return;
    final mode = kind == CacheRootKind.audio
        ? FolderBrowserContentMode.audioOnly
        : FolderBrowserContentMode.imagesOnly;
    final collapsed = await KohaneFolderBrowserPage.collapseSingleChildPath(
      rootDirectory: root,
      relativePath: relativePath,
      contentMode: mode,
    );
    final kindParam = kind == CacheRootKind.audio ? 'audio' : 'covers';
    final q = Uri.encodeQueryComponent(collapsed);
    if (!mounted) return;
    // await：子页返回后由 FolderBrowser 重算本层占用
    await context.push('/cache_manager?kind=$kindParam&path=$q');
  }

  Future<bool> _confirmDelete(String message) async {
    return KohaneAlertDialog.show(
      context: context,
      topIcon: Icons.delete_outline_rounded,
      title: '确认删除',
      message: message,
      confirmText: '删除',
      cancelText: '取消',
      isDestructive: true,
    );
  }

  Future<Set<String>> _deleteFiles(List<File> files) async {
    if (files.isEmpty) return {};
    final isAudio = widget.kind == CacheRootKind.audio;
    final msg = files.length == 1
        ? (isAudio
            ? '删除缓存文件「${p.basename(files.first.path)}」？\n不会删除曲库记录，仍可在线播放。'
            : '删除图片「${p.basename(files.first.path)}」？')
        : '删除选中的 ${files.length} 个文件？';
    final ok = await _confirmDelete(msg);
    if (!ok) return {};

    final removed = <String>{};
    for (final file in files) {
      try {
        final path = file.path;
        if (await file.exists()) await file.delete();
        if (isAudio) {
          final meta = File('$path.kohane_meta');
          final part = File('$path.kohane_partial');
          if (await meta.exists()) await meta.delete();
          if (await part.exists()) await part.delete();
        } else {
          try {
            await FileImage(File(path)).evict();
          } catch (_) {}
          final song = _byCoverPath[path];
          final id = p.basenameWithoutExtension(path);
          await CoverStorage().delete(id);
          if (song != null) {
            await MusicRepository().clearSongCoverPath(song.id);
          }
        }
        removed.add(path);
      } catch (_) {}
    }

    if (removed.isNotEmpty && !isAudio) {
      ref.invalidate(songsProvider);
    }
    if (mounted && removed.isNotEmpty) {
      KohaneToast.success(context, '已删除 ${removed.length} 项');
    }
    return removed;
  }

  Future<Set<String>> _moveSongs(List<File> files, String targetDir) async {
    if (files.isEmpty) return {};

    final granted =
        await const PermissionService().ensureFullDiskScanPermission();
    if (!granted) {
      if (mounted) {
        KohaneToast.error(context, '需要存储权限才能写入系统目录');
      }
      return {};
    }

    final removed = <String>{};
    try {
      final destDir = Directory(targetDir);
      if (!await destDir.exists()) {
        await destDir.create(recursive: true);
      }

      for (final file in files) {
        try {
          var finalPath = p.join(targetDir, p.basename(file.path));
          if (await File(finalPath).exists()) {
            final base = p.basenameWithoutExtension(file.path);
            final ext = p.extension(file.path);
            finalPath = p.join(
              targetDir,
              '${base}_${DateTime.now().millisecondsSinceEpoch}$ext',
            );
          }
          await file.copy(finalPath);
          if (await file.exists()) await file.delete();
          final meta = File('${file.path}.kohane_meta');
          final part = File('${file.path}.kohane_partial');
          if (await meta.exists()) await meta.delete();
          if (await part.exists()) await part.delete();
          removed.add(file.path);
        } catch (_) {}
      }

      if (mounted) {
        if (removed.isEmpty) {
          KohaneToast.error(context, '移动失败');
        } else {
          KohaneToast.success(
            context,
            '已移动 ${removed.length} 首到 $targetDir',
          );
        }
      }
    } catch (e) {
      if (mounted) KohaneToast.error(context, '移动失败：$e');
    }
    return removed;
  }


  Future<void> _openRoot(CacheRootKind kind) async {
    try {
      final root = kind == CacheRootKind.audio
          ? await RemoteAudioCacheService.instance.cacheRoot()
          : await CoverStorage().rootDirectory();
      final mode = kind == CacheRootKind.audio
          ? FolderBrowserContentMode.audioOnly
          : FolderBrowserContentMode.imagesOnly;
      final collapsed = await KohaneFolderBrowserPage.collapseSingleChildPath(
        rootDirectory: root.path,
        relativePath: '',
        contentMode: mode,
      );
      final kindParam = kind == CacheRootKind.audio ? 'audio' : 'covers';
      if (!mounted) return;
      if (collapsed.isEmpty) {
        await context.push('/cache_manager?kind=$kindParam');
      } else {
        final q = Uri.encodeQueryComponent(collapsed);
        await context.push('/cache_manager?kind=$kindParam&path=$q');
      }
      // 从音频/图片缓存返回入口页时刷新占用数字
      if (mounted) await _refreshHubTotals();
    } catch (e) {
      if (mounted) KohaneToast.error(context, '打开失败：$e');
    }
  }

  /// 重新统计入口页「音频缓存 / 图片缓存」占用。
  Future<void> _refreshHubTotals() async {
    try {
      final audioRoot = await RemoteAudioCacheService.instance.cacheRoot();
      final coverRoot = await CoverStorage().rootDirectory();
      final audioSize = await _calcDirSize(audioRoot);
      final coverSize = await _calcDirSize(coverRoot);
      if (!mounted) return;
      setState(() {
        _audioTotalBytes = audioSize;
        _coverTotalBytes = coverSize;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && widget.kind == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('管理缓存')),
        body: Center(child: Text('无法打开：$_error')),
      );
    }

    if (widget.kind == null) {
      return _buildHub(context);
    }

    final root = _rootPath;
    if (root == null) {
      return const Scaffold(body: Center(child: KohaneLoading.page()));
    }

    final isAudio = widget.kind == CacheRootKind.audio;
    return KohaneFolderBrowserPage(
      rootDirectory: root,
      relativePath: widget.relativePath,
      rootTitle: isAudio ? '音频缓存' : '图片缓存',
      contentMode: isAudio
          ? FolderBrowserContentMode.audioOnly
          : FolderBrowserContentMode.imagesOnly,
      onOpenSubfolder: _openSub,
      resolveSongVisual: isAudio ? _resolveSong : null,
      onDeleteFiles: _deleteFiles,
      onMoveSongs: isAudio ? _moveSongs : null,
      applyNavBottomInset: false,
    );
  }

  Widget _buildHub(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        title: Text(
          '管理缓存',
          style: TextStyle(
            color: colors.primaryText,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: IconThemeData(color: colors.primaryText),
      ),
      body: _hubLoading
          ? const Center(child: KohaneLoading.page())
          : ListView(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 100.h),
              children: [
                Text(
                  '浏览并管理本机缓存文件',
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: colors.secondaryText,
                  ),
                ),
                SizedBox(height: 16.h),
                _HubCard(
                  icon: Icons.audiotrack_rounded,
                  iconColor: const Color(0xFF6C5CE7),
                  title: '音频缓存',
                  subtitle:
                      '远程边播缓存 · ${KohaneFolderBrowserPage.formatBytes(_audioTotalBytes ?? 0)}',
                  onTap: () => _openRoot(CacheRootKind.audio),
                ),
                SizedBox(height: 12.h),
                _HubCard(
                  icon: Icons.image_rounded,
                  iconColor: const Color(0xFF00B894),
                  title: '图片缓存',
                  subtitle:
                      '封面缩略图 · ${KohaneFolderBrowserPage.formatBytes(_coverTotalBytes ?? 0)}',
                  onTap: () => _openRoot(CacheRootKind.covers),
                ),
              ],
            ),
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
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
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
          child: Row(
            children: [
              Container(
                width: 48.w,
                height: 48.w,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Icon(icon, color: iconColor, size: 26.sp),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      subtitle,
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
