import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../songs/data/models/song_model.dart';
import 'remote_cache_settings.dart';

/// 远程音频本地缓存（边播边下）。
///
/// **与本地歌曲的区别**
/// - 只落在 Application Support 下的 [RemoteCacheSettingsKeys.cacheFolderName]，
///   不在用户 Music/Download 扫描目录内；扫描器也会显式跳过该目录名。
/// - 不写入 `songs` 为 local；库中仍是 `source_type=openlist`，播放时优先用缓存文件。
/// - 磁盘文件名与源文件名一致（保留远程相对路径结构）。
class RemoteAudioCacheService {
  RemoteAudioCacheService();

  static final RemoteAudioCacheService instance = RemoteAudioCacheService();

  /// songId -> 正在进行的下载，避免重复任务。
  final Map<String, Future<void>> _inflight = {};

  /// 取消标记：切歌时可打断（仅停止续写，不删已写部分除非配置）。
  final Map<String, bool> _cancelled = {};

  Directory? _root;

  Future<Directory> cacheRoot() async {
    if (_root != null) return _root!;
    final support = await getApplicationSupportDirectory();
    final dir = Directory(
      p.join(support.path, RemoteCacheSettingsKeys.cacheFolderName),
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _root = dir;
    return dir;
  }

  /// 完整缓存文件路径：`{root}/{sourceId}/{相对路径保留原文件名}`。
  Future<File> cacheFileFor(SongModel song) async {
    final root = await cacheRoot();
    final sourceId = (song.sourceId ?? 'unknown').trim();
    final relative = _remoteRelativePath(song);
    return File(p.join(root.path, sourceId, relative));
  }

  File _partialFile(File complete) =>
      File('${complete.path}.kohane_partial');

  File _metaFile(File complete) => File('${complete.path}.kohane_meta');

  /// 远程 path 转相对路径，保留原始文件名与层级。
  String _remoteRelativePath(SongModel song) {
    var path = song.path.trim();
    if (path.startsWith('/')) path = path.substring(1);
    path = path.replaceAll('\\', '/');
    // 去掉 `..` 段，避免跳出缓存根
    final parts = <String>[];
    for (final seg in path.split('/')) {
      if (seg.isEmpty || seg == '.' || seg == '..') continue;
      parts.add(seg);
    }
    if (parts.isEmpty) {
      parts.add(song.fileName.isNotEmpty ? song.fileName : '${song.id}.bin');
    }
    return p.joinAll(parts);
  }

  /// 是否已有完整缓存（存在且大小与 meta 一致，或 meta 缺失但文件非空且无 partial）。
  Future<String?> localPathIfComplete(SongModel song) async {
    try {
      final file = await cacheFileFor(song);
      if (!await file.exists()) return null;
      final len = await file.length();
      if (len <= 0) return null;
      final partial = _partialFile(file);
      if (await partial.exists()) return null;
      final meta = _metaFile(file);
      if (await meta.exists()) {
        final expected = int.tryParse((await meta.readAsString()).trim());
        if (expected != null && expected > 0 && len < expected) {
          return null;
        }
      }
      return file.path;
    } catch (e) {
      debugPrint('[RemoteCache] localPathIfComplete failed: $e');
      return null;
    }
  }

  /// 播放远程曲时触发：后台静默缓存，不阻塞播放调用方。
  ///
  /// - 延迟 [RemoteCacheConfig.startDelaySec] 再开下，先让播放缓冲/封面歌词占网
  /// - 全局限速 + 同时只跑 1 个下载任务
  /// - 小块读取并 yield，避免占满 CPU/带宽
  Future<void> enqueueCacheWhilePlaying({
    required SongModel song,
    required String url,
    Map<String, String>? headers,
    required RemoteCacheConfig config,
    int? expectedSize,
  }) async {
    if (!config.enabled || !config.cacheWhilePlaying) return;
    if (!song.isOpenListSource && song.sourceType != 'openlist') return;

    final id = song.id;
    if (_inflight.containsKey(id) || _queueIds.contains(id)) return;

    _cancelled[id] = false;
    final completer = Completer<void>();
    _inflight[id] = completer.future;
    _queue.add(() async {
      try {
        final delay = Duration(seconds: config.startDelaySec.clamp(0, 120));
        if (delay > Duration.zero) {
          await Future<void>.delayed(delay);
        }
        if (_cancelled[id] == true) return;
        await _download(
          song: song,
          url: url,
          headers: headers,
          config: config,
          expectedSize: expectedSize,
        );
      } finally {
        if (!completer.isCompleted) completer.complete();
        _inflight.remove(id);
        _cancelled.remove(id);
        _queueIds.remove(id);
      }
    });
    _queueIds.add(id);
    _pumpQueue();
    return completer.future;
  }

  final List<Future<void> Function()> _queue = [];
  final Set<String> _queueIds = {};
  bool _pumping = false;

  void _pumpQueue() {
    if (_pumping) return;
    _pumping = true;
    () async {
      while (_queue.isNotEmpty) {
        final job = _queue.removeAt(0);
        try {
          await job();
        } catch (e) {
          debugPrint('[RemoteCache] job error: $e');
        }
        // 任务间隙再让出事件循环
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      _pumping = false;
    }();
  }

  void cancelSong(String songId) {
    _cancelled[songId] = true;
  }

  void cancelAll() {
    for (final k in _cancelled.keys.toList()) {
      _cancelled[k] = true;
    }
  }

  /// 取消除 [keepSongId] 外的所有缓存任务（切歌时只留当前曲）。
  void cancelAllExcept(String keepSongId) {
    for (final k in {..._cancelled.keys, ..._inflight.keys, ..._queueIds}) {
      if (k != keepSongId) {
        _cancelled[k] = true;
      }
    }
  }

  Future<void> _download({
    required SongModel song,
    required String url,
    Map<String, String>? headers,
    required RemoteCacheConfig config,
    int? expectedSize,
  }) async {
    final complete = await cacheFileFor(song);
    final partial = _partialFile(complete);
    final meta = _metaFile(complete);

    if (await complete.exists() && !await partial.exists()) {
      final len = await complete.length();
      if (len > 0) {
        await complete.setLastModified(DateTime.now());
        return;
      }
    }

    await complete.parent.create(recursive: true);

    var start = 0;
    if (await partial.exists()) {
      start = await partial.length();
    } else if (await complete.exists()) {
      // 不完整的 complete 当 partial 处理
      start = await complete.length();
      if (start > 0) {
        await complete.rename(partial.path);
      }
    }

    if (expectedSize != null && expectedSize > 0 && start >= expectedSize) {
      if (await partial.exists()) {
        await partial.rename(complete.path);
      }
      await meta.writeAsString('$expectedSize');
      await _enforceLimits(config);
      return;
    }

    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 20);
    client.idleTimeout = const Duration(seconds: 15);
    client.maxConnectionsPerHost = 1;
    try {
      while (true) {
        if (_cancelled[song.id] == true) {
          if (!config.keepPartial && await partial.exists()) {
            try {
              await partial.delete();
            } catch (_) {}
          }
          return;
        }

        final req = await client.getUrl(Uri.parse(url));
        headers?.forEach(req.headers.set);
        if (start > 0) {
          final end = expectedSize != null && expectedSize > 0
              ? '${expectedSize - 1}'
              : '';
          req.headers.set(
            HttpHeaders.rangeHeader,
            end.isEmpty ? 'bytes=$start-' : 'bytes=$start-$end',
          );
        }

        final res = await req.close().timeout(const Duration(seconds: 60));
        if (res.statusCode != 200 && res.statusCode != 206) {
          debugPrint(
            '[RemoteCache] HTTP ${res.statusCode} for ${song.fileName}',
          );
          return;
        }

        final sink = partial.openWrite(mode: FileMode.append);
        // 限速：窗口内累计字节，超速则 sleep，把带宽让给播放器
        final maxBps = config.maxSpeedKBps <= 0
            ? 0
            : config.maxSpeedKBps * 1024;
        var windowStart = DateTime.now();
        var windowBytes = 0;
        try {
          await for (final chunk in res) {
            if (_cancelled[song.id] == true) {
              await sink.close();
              if (!config.keepPartial) {
                try {
                  await partial.delete();
                } catch (_) {}
              }
              return;
            }
            sink.add(chunk);
            start += chunk.length;
            windowBytes += chunk.length;

            if (maxBps > 0) {
              final elapsed =
                  DateTime.now().difference(windowStart).inMilliseconds;
              if (elapsed > 0) {
                final allowed = (maxBps * elapsed) / 1000.0;
                if (windowBytes > allowed) {
                  final over = windowBytes - allowed;
                  final sleepMs = (over / maxBps * 1000).ceil().clamp(1, 2000);
                  await Future<void>.delayed(Duration(milliseconds: sleepMs));
                }
              }
              if (DateTime.now().difference(windowStart).inMilliseconds >=
                  1000) {
                windowStart = DateTime.now();
                windowBytes = 0;
              }
            } else {
              // 不限速时也周期性让出事件循环，避免饿死 UI
              if (windowBytes > 256 * 1024) {
                windowBytes = 0;
                await Future<void>.delayed(const Duration(milliseconds: 16));
              }
            }
          }
        } finally {
          await sink.flush();
          await sink.close();
        }

        final contentRange = res.headers.value(HttpHeaders.contentRangeHeader);
        final totalFromHeader = _parseTotalFromContentRange(contentRange);
        final total = expectedSize ?? totalFromHeader;

        if (total != null && total > 0) {
          await meta.writeAsString('$total');
          if (start >= total) {
            if (await complete.exists()) {
              try {
                await complete.delete();
              } catch (_) {}
            }
            await partial.rename(complete.path);
            await complete.setLastModified(DateTime.now());
            await _enforceLimits(config);
            debugPrint(
              '[RemoteCache] complete ${song.fileName} bytes=$start',
            );
            return;
          }
          // 未下完，继续 Range
          continue;
        }

        // 无总长：整段 200 视为完成
        if (res.statusCode == 200 && start > 0) {
          if (await complete.exists()) {
            try {
              await complete.delete();
            } catch (_) {}
          }
          await partial.rename(complete.path);
          await meta.writeAsString('$start');
          await complete.setLastModified(DateTime.now());
          await _enforceLimits(config);
          return;
        }

        // 无法确认完整性，保留 partial
        return;
      }
    } catch (e) {
      debugPrint('[RemoteCache] download failed ${song.fileName}: $e');
    } finally {
      client.close(force: true);
    }
  }

  int? _parseTotalFromContentRange(String? header) {
    if (header == null || header.isEmpty) return null;
    // bytes 0-1023/5000
    final slash = header.lastIndexOf('/');
    if (slash < 0 || slash >= header.length - 1) return null;
    final total = header.substring(slash + 1).trim();
    if (total == '*') return null;
    return int.tryParse(total);
  }

  Future<({int fileCount, int totalBytes})> usage() async {
    final root = await cacheRoot();
    var count = 0;
    var bytes = 0;
    if (!await root.exists()) {
      return (fileCount: 0, totalBytes: 0);
    }
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.endsWith('.kohane_partial') || name.endsWith('.kohane_meta')) {
        continue;
      }
      try {
        bytes += await entity.length();
        count++;
      } catch (_) {}
    }
    return (fileCount: count, totalBytes: bytes);
  }

  /// 清空全部远程音频缓存（不删 songs 表记录）。
  Future<void> clearAll() async {
    cancelAll();
    final root = await cacheRoot();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
    _root = null;
    await cacheRoot();
  }

  Future<void> _enforceLimits(RemoteCacheConfig config) async {
    final root = await cacheRoot();
    if (!await root.exists()) return;

    final files = <File>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.endsWith('.kohane_partial') || name.endsWith('.kohane_meta')) {
        continue;
      }
      files.add(entity);
    }

    // LRU：按 lastModified 升序（最旧先删）
    final withTime = <({File file, DateTime mtime, int size})>[];
    for (final f in files) {
      try {
        final st = await f.stat();
        withTime.add((file: f, mtime: st.modified, size: st.size));
      } catch (_) {}
    }
    withTime.sort((a, b) => a.mtime.compareTo(b.mtime));

    var totalBytes = withTime.fold<int>(0, (s, e) => s + e.size);
    var count = withTime.length;
    final maxBytes =
        config.maxSizeMb <= 0 ? 0 : config.maxSizeMb * 1024 * 1024;
    final maxFiles = config.maxFiles;

    Future<void> deleteOne(({File file, DateTime mtime, int size}) e) async {
      try {
        await e.file.delete();
        final meta = File('${e.file.path}.kohane_meta');
        final part = File('${e.file.path}.kohane_partial');
        if (await meta.exists()) await meta.delete();
        if (await part.exists()) await part.delete();
      } catch (_) {}
      totalBytes -= e.size;
      count--;
    }

    var i = 0;
    while (i < withTime.length) {
      final overFiles = maxFiles > 0 && count > maxFiles;
      final overSize = maxBytes > 0 && totalBytes > maxBytes;
      if (!overFiles && !overSize) break;
      await deleteOne(withTime[i]);
      i++;
    }
  }

  /// 扫描器：路径是否在远程缓存目录内（应跳过，避免当成本地曲入库）。
  static bool isUnderRemoteCachePath(String filePath) {
    final norm = filePath.replaceAll('\\', '/');
    return norm.contains('/${RemoteCacheSettingsKeys.cacheFolderName}/') ||
        norm.contains('/${RemoteCacheSettingsKeys.cacheFolderName}');
  }
}
