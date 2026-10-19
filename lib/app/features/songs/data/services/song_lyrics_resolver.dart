import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/data/repositories/media_source_repository.dart';
import '../../../settings/library/data/services/external_media_settings.dart';
import '../../../settings/library/data/services/openlist_client.dart';
import '../datasources/music_database.dart';
import '../models/song_model.dart';
import 'audio_metadata_reader.dart';
import 'sidecar_media_resolver.dart';

/// 按优先级解析歌词，并写入 [songs.lyrics]。
///
/// - **本地**：优先级来自全局外置媒体设置（与设置-歌词页一致）。
/// - **OpenList**：优先级来自该服务器 [MediaSourceModel.lyricsPriority]，
///   与本地设置完全独立。
class SongLyricsResolver {
  SongLyricsResolver({
    MusicDatabase? database,
    MediaSourceRepository? mediaSources,
    OpenListClient? openListClient,
    AudioMetadataReader? metadataReader,
  }) : _db = database ?? MusicDatabase.instance,
       _sources = mediaSources ?? MediaSourceRepository(),
       _client = openListClient ?? OpenListClient(),
       _reader = metadataReader ?? const AudioMetadataReader();

  final MusicDatabase _db;
  final MediaSourceRepository _sources;
  final OpenListClient _client;
  final AudioMetadataReader _reader;

  /// 解析并落库，返回歌词正文；无则 null。
  ///
  /// [preferCached] 为 true 且表中已有非空 lyrics 时直接返回，不重新拉取。
  Future<String?> resolveAndPersist(
    SongModel song, {
    bool preferCached = true,
    bool skipEmbedded = false,
  }) async {
    final cached = song.lyrics?.trim();
    if (preferCached && cached != null && cached.isNotEmpty) {
      return cached;
    }

    final String? text;
    if (song.isLocalSource) {
      text = await _resolveLocal(song, skipEmbedded: skipEmbedded);
    } else if (song.isOpenListSource) {
      text = await _resolveOpenList(song, skipEmbedded: skipEmbedded);
    } else {
      text = await _resolveLocal(song, skipEmbedded: skipEmbedded);
    }

    final trimmed = text?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      try {
        await _db.updateSongLyrics(id: song.id, lyrics: trimmed);
      } catch (e) {
        debugPrint('[SongLyrics] persist failed: $e');
      }
      return trimmed;
    }
    return null;
  }

  Future<String?> _resolveLocal(
    SongModel song, {
    bool skipEmbedded = false,
  }) async {
    return SidecarMediaResolver.resolveLyrics(
      audioPath: song.path,
      extension: song.extension,
      embeddedLyrics: skipEmbedded ? null : song.lyrics,
      skipEmbedded: skipEmbedded,
    );
  }

  Future<String?> _resolveOpenList(
    SongModel song, {
    bool skipEmbedded = false,
  }) async {
    final sourceId = song.sourceId;
    if (sourceId == null || sourceId.isEmpty) {
      return null;
    }
    final source = await _sources.getSourceById(sourceId);
    if (source == null) {
      return null;
    }

    final priority = ExternalMediaConfig.normalizePriority(
      source.lyricsPriority,
    );
    final stem = p.basenameWithoutExtension(song.fileName);

    for (final src in priority) {
      switch (src) {
        case LyricsSource.embedded:
          if (skipEmbedded) continue;
          final t = await _openListEmbedded(song, source);
          if (t != null) return t;
        case LyricsSource.sameDir:
          final t = await _openListSameDirLrc(song, source, stem);
          if (t != null) return t;
        case LyricsSource.configDir:
          final t = await _configDirLrc(source, stem);
          if (t != null) return t;
      }
    }
    return null;
  }

  /// 远程内嵌：重新 Range 读头 + taglib（不依赖本机 path）。
  Future<String?> _openListEmbedded(
    SongModel song,
    MediaSourceModel source,
  ) async {
    try {
      var token = source.token.trim();
      if (token.isEmpty) {
        token = await _client.login(
          baseUrl: source.baseUrl,
          username: source.username,
          password: source.password,
        );
      }
      final fs = await _client.getFile(
        baseUrl: source.baseUrl,
        token: token,
        path: song.path,
      );
      final url = _client.buildPlaybackUrl(
        file: fs,
        baseUrl: source.baseUrl,
        logicalPath: song.path,
      );
      if (url.isEmpty) return null;

      final headers = <String, String>{};
      final openHost = Uri.tryParse(source.normalizedBaseUrl)?.host;
      final host = Uri.tryParse(url)?.host;
      if (openHost != null && host == openHost && token.isNotEmpty) {
        headers['Authorization'] = token;
      }

      // 歌词可能在文件较后，仍遵守 2MB 上限
      const maxBytes = 2 * 1024 * 1024;
      final ranged = await _client.fetchRangeBytes(
        url: url,
        maxBytes: maxBytes,
        headers: headers.isEmpty ? null : headers,
      );
      if (ranged == null || ranged.bytes.isEmpty) return null;

      final meta = await _reader.readFromBytes(
        bytes: ranged.bytes,
        extension: song.extension,
      );
      final lyric = meta.lyrics?.trim();
      if (lyric != null && lyric.isNotEmpty) return lyric;
    } catch (e) {
      debugPrint('[SongLyrics] openlist embedded: $e');
    }
    return null;
  }

  /// 远程同目录：OpenList 父目录下同主名 .lrc。
  Future<String?> _openListSameDirLrc(
    SongModel song,
    MediaSourceModel source,
    String stem,
  ) async {
    try {
      var token = source.token.trim();
      if (token.isEmpty) {
        token = await _client.login(
          baseUrl: source.baseUrl,
          username: source.username,
          password: source.password,
        );
      }
      final parent = _parentPath(song.path);
      final listing = await _client.listDir(
        baseUrl: source.baseUrl,
        token: token,
        path: parent,
        page: 1,
        perPage: 200,
      );
      OpenListFsObject? lrcObj;
      final want = '${stem.toLowerCase()}.lrc';
      for (final o in listing.content) {
        if (o.isDir) continue;
        if (o.name.toLowerCase() == want) {
          lrcObj = o;
          break;
        }
      }
      if (lrcObj == null) return null;

      final info = await _client.getFile(
        baseUrl: source.baseUrl,
        token: token,
        path: lrcObj.fullPath,
      );
      final url = _client.buildPlaybackUrl(
        file: info,
        baseUrl: source.baseUrl,
        logicalPath: lrcObj.fullPath,
      );
      if (url.isEmpty) return null;

      final headers = <String, String>{};
      final openHost = Uri.tryParse(source.normalizedBaseUrl)?.host;
      final host = Uri.tryParse(url)?.host;
      if (openHost != null && host == openHost && token.isNotEmpty) {
        headers['Authorization'] = token;
      }

      // .lrc 通常很小，整文件拉（上限 512KB）
      final body = await _client.fetchRangeBytes(
        url: url,
        maxBytes: 512 * 1024,
        headers: headers.isEmpty ? null : headers,
      );
      if (body == null || body.bytes.isEmpty) return null;
      return utf8.decode(body.bytes, allowMalformed: true).trim();
    } catch (e) {
      debugPrint('[SongLyrics] openlist sameDir: $e');
    }
    return null;
  }

  Future<String?> _configDirLrc(MediaSourceModel source, String stem) async {
    final dirs = await _effectiveLyricsDirs(source);
    for (final dir in dirs) {
      final text = await _readLocalLrc(dir, stem);
      if (text != null) return text;
    }
    return null;
  }

  /// 本服务器 lyricsDir 优先；空则回退全局外置歌词目录。
  Future<List<String>> _effectiveLyricsDirs(MediaSourceModel source) async {
    final global = await SidecarMediaResolver.loadConfigForResolver();
    final d = source.lyricsDir.trim().isNotEmpty
        ? source.lyricsDir.trim()
        : global.lyricsDir.trim();
    return d.isEmpty ? const [] : [d];
  }

  Future<String?> _readLocalLrc(String dir, String stem) async {
    try {
      final file = File(p.join(dir, '$stem.lrc'));
      if (await file.exists()) {
        final t = (await file.readAsString()).trim();
        if (t.isNotEmpty) return t;
      }
      // 小写文件名
      final lower = File(p.join(dir, '${stem.toLowerCase()}.lrc'));
      if (await lower.exists()) {
        final t = (await lower.readAsString()).trim();
        if (t.isNotEmpty) return t;
      }
    } catch (_) {}
    return null;
  }

  static String _parentPath(String path) {
    var pth = path.trim();
    if (pth.isEmpty) return '/';
    if (!pth.startsWith('/')) pth = '/$pth';
    final i = pth.lastIndexOf('/');
    if (i <= 0) return '/';
    return pth.substring(0, i);
  }
}
