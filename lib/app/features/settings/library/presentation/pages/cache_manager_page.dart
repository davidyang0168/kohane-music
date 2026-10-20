import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../../../core/widgets/kohane_folder_browser.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../../../songs/data/models/song_model.dart';
import '../../../../songs/data/repositories/music_repository.dart';
import '../../data/services/remote_audio_cache_service.dart';

/// 管理远程音频缓存：按目录结构浏览（侧边栏「页面 → 管理缓存」）。
class CacheManagerPage extends ConsumerStatefulWidget {
  const CacheManagerPage({super.key, this.relativePath = ''});

  final String relativePath;

  @override
  ConsumerState<CacheManagerPage> createState() => _CacheManagerPageState();
}

class _CacheManagerPageState extends ConsumerState<CacheManagerPage> {
  String? _rootPath;
  Object? _error;
  Map<String, SongModel> _byCacheRel = const {};

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final root = await RemoteAudioCacheService.instance.cacheRoot();
      final songs = await MusicRepository().getSongs();
      final map = <String, SongModel>{};
      for (final song in songs) {
        if (!song.isOpenListSource) continue;
        final sid = song.sourceId?.trim() ?? '';
        if (sid.isEmpty) continue;
        var path = song.path.trim().replaceAll('\\', '/');
        if (path.startsWith('/')) path = path.substring(1);
        final key = p.normalize('$sid/$path').replaceAll('\\', '/');
        map[key] = song;
        // 仅文件名兜底
        map.putIfAbsent(p.basename(path).toLowerCase(), () => song);
      }
      if (!mounted) return;
      setState(() {
        _rootPath = root.path;
        _byCacheRel = map;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  FolderSongVisual? _resolve(File file) {
    final root = _rootPath;
    if (root == null) return null;
    var rel = p.relative(file.path, from: root).replaceAll('\\', '/');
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
    return FolderSongVisual(
      title: p.basenameWithoutExtension(file.path),
      subtitle: _formatSize(file),
    );
  }

  String? _formatSize(File file) {
    try {
      final n = file.lengthSync();
      if (n < 1024) return '$n B';
      if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
      return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
    } catch (_) {
      return null;
    }
  }

  void _openSub(String relativePath) {
    final q = Uri.encodeQueryComponent(relativePath);
    context.push('/cache_manager?path=$q');
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('管理缓存')),
        body: Center(child: Text('无法打开缓存目录：$_error')),
      );
    }
    final root = _rootPath;
    if (root == null) {
      return const Scaffold(
        body: Center(child: KohaneLoading.page()),
      );
    }

    return KohaneFolderBrowserPage(
      rootDirectory: root,
      relativePath: widget.relativePath,
      rootTitle: '音频缓存',
      onOpenSubfolder: _openSub,
      resolveSongVisual: _resolve,
    );
  }
}
