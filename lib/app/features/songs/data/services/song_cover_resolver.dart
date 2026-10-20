import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/data/repositories/media_source_repository.dart';
import '../../../settings/library/data/services/external_media_settings.dart';
import '../../../settings/library/data/services/openlist_client.dart';
import '../../../settings/library/data/services/remote_audio_cache_service.dart';
import '../datasources/music_database.dart';
import '../models/audio_metadata.dart';
import '../models/song_model.dart';
import 'audio_metadata_reader.dart';
import 'cover_storage.dart';
import 'palette_service.dart';
import 'sidecar_media_resolver.dart';

/// 按优先级解析封面，写入 [songs.cover_thumbnail_path] 缓存。
///
/// 优先级来源：
/// - **本地**：固定 内嵌 → 同目录 → 配置目录（与本地外置媒体说明一致）
/// - **OpenList**：该服务器 [MediaSourceModel.lyricsPriority]（与歌词共用），与本地设置独立
class SongCoverResolver {
  SongCoverResolver({
    MusicDatabase? database,
    MediaSourceRepository? mediaSources,
    OpenListClient? openListClient,
    CoverStorage? coverStorage,
    AudioMetadataReader? metadataReader,
    PaletteService? paletteService,
  }) : _db = database ?? MusicDatabase.instance,
       _sources = mediaSources ?? MediaSourceRepository(),
       _client = openListClient ?? OpenListClient(),
       _covers = coverStorage ?? CoverStorage(),
       _reader = metadataReader ?? const AudioMetadataReader(),
       _palette = paletteService ?? const PaletteService();

  final MusicDatabase _db;
  final MediaSourceRepository _sources;
  final OpenListClient _client;
  final CoverStorage _covers;
  final AudioMetadataReader _reader;
  final PaletteService _palette;

  static const _imageExts = ['jpg', 'jpeg', 'png', 'webp'];
  static const _fallbackStems = ['cover', 'folder', 'album'];

  /// 解析并落盘缩略图；返回缓存路径。
  Future<String?> resolveAndPersist(
    SongModel song, {
    bool preferCached = true,
    /// 为 true 时跳过内嵌（Range），只试同目录/配置目录。
    bool skipEmbedded = false,
  }) async {
    final cached = song.coverThumbnailPath?.trim();
    if (preferCached &&
        cached != null &&
        cached.isNotEmpty &&
        await File(cached).exists()) {
      // 封面已有但色板仍是默认灰时，从本地文件补取色
      final isFallbackGray =
          song.palette.primary.toARGB32() == 0xFF9E9E9E;
      if (isFallbackGray) {
        try {
          var imageBytes = await File(cached).readAsBytes();
          imageBytes = CoverStorage.prepareThumbnailJpeg(imageBytes);
          final palette = await _palette.generate(imageBytes);
          await _db.updateSongRemoteMetadata(
            id: song.id,
            paletteFields: palette.toMap(),
          );
        } catch (e) {
          debugPrint('[SongCover] refresh palette from cache failed: $e');
        }
      }
      return cached;
    }

    final Uint8List? bytes;
    if (song.isOpenListSource) {
      bytes = await _resolveOpenList(song, skipEmbedded: skipEmbedded);
    } else {
      bytes = await _resolveLocal(song, skipEmbedded: skipEmbedded);
    }

    if (bytes == null || bytes.isEmpty) return null;

    try {
      final jpeg = CoverStorage.prepareThumbnailJpeg(bytes);
      final saved = await _covers.saveThumbnail(
        songId: song.id,
        thumbnail: jpeg,
      );
      final path = saved.thumbnailPath;
      if (path != null && path.isNotEmpty) {
        Map<String, Object?>? paletteFields;
        try {
          final imageBytes = saved.thumbnailBytes ?? jpeg;
          final palette = await _palette.generate(imageBytes);
          paletteFields = palette.toMap();
        } catch (e) {
          debugPrint('[SongCover] palette failed: $e');
        }
        await _db.updateSongRemoteMetadata(
          id: song.id,
          coverThumbnailPath: path,
          paletteFields: paletteFields,
        );
        return path;
      }
    } catch (e) {
      debugPrint('[SongCover] persist failed: $e');
    }
    return null;
  }

  Future<Uint8List?> _resolveLocal(
    SongModel song, {
    bool skipEmbedded = false,
  }) async {
    if (!skipEmbedded) {
      try {
        final emb = await _reader.readEmbeddedCover(
          path: song.path,
          extension: song.extension,
        );
        if (emb != null && emb.isNotEmpty) return emb;
      } catch (_) {}
    }
    // 同目录 + 配置目录（Sidecar 固定顺序）
    return SidecarMediaResolver.readCoverBytes(song.path);
  }

  Future<Uint8List?> _resolveOpenList(
    SongModel song, {
    bool skipEmbedded = false,
  }) async {
    final sourceId = song.sourceId;
    if (sourceId == null || sourceId.isEmpty) return null;
    final source = await _sources.getSourceById(sourceId);
    if (source == null) return null;

    final priority = ExternalMediaConfig.normalizePriority(
      source.coverPriority,
    );
    final stem = p.basenameWithoutExtension(song.fileName);

    for (final src in priority) {
      switch (src) {
        case LyricsSource.embedded:
          if (skipEmbedded) continue;
          final b = await _openListEmbedded(song, source);
          if (b != null) return b;
        case LyricsSource.sameDir:
          final b = await _openListSameDir(song, source, stem);
          if (b != null) return b;
        case LyricsSource.configDir:
          final b = await _configDirCover(source, stem);
          if (b != null) return b;
      }
    }
    return null;
  }

  Future<Uint8List?> _openListEmbedded(
    SongModel song,
    MediaSourceModel source,
  ) async {
    try {
      final token = await _ensureToken(source);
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
      final headers = _authHeaders(source, url, token);
      final ranged = await _client.fetchRangeBytes(
        url: url,
        maxBytes: 2 * 1024 * 1024,
        headers: headers,
      );
      if (ranged == null || ranged.bytes.isEmpty) return null;
      final meta = await _reader.readFromBytes(
        bytes: ranged.bytes,
        extension: song.extension,
      );
      // 顺带补标签（仅填空字段）
      try {
        await _db.updateSongRemoteMetadata(
          id: song.id,
          title: (song.title == null || song.title!.trim().isEmpty)
              ? meta.title?.trim()
              : null,
          artist: (song.artist == null || song.artist!.trim().isEmpty)
              ? meta.artist?.trim()
              : null,
          album: (song.album == null || song.album!.trim().isEmpty)
              ? meta.album?.trim()
              : null,
          albumArtist:
              (song.albumArtist == null || song.albumArtist!.trim().isEmpty)
                  ? meta.albumArtist?.trim()
                  : null,
          comment: (song.comment == null || song.comment!.trim().isEmpty)
              ? meta.comment?.trim()
              : null,
          genre: (song.genre == null || song.genre!.trim().isEmpty)
              ? meta.genre?.trim()
              : null,
          track: (song.track == null || song.track!.trim().isEmpty)
              ? meta.track?.trim()
              : null,
          disc: (song.disc == null || song.disc!.trim().isEmpty)
              ? meta.disc?.trim()
              : null,
          year: (song.year == null || song.year!.trim().isEmpty)
              ? meta.year?.trim()
              : null,
          encoder: (song.encoder == null || song.encoder!.trim().isEmpty)
              ? meta.encoder?.trim()
              : null,
        );
      } catch (_) {}
      final c = meta.cover;
      if (c != null && c.isNotEmpty) return c;
    } catch (e) {
      debugPrint('[SongCover] openlist embedded: $e');
    }
    return null;
  }

  Future<Uint8List?> _openListSameDir(
    SongModel song,
    MediaSourceModel source,
    String stem,
  ) async {
    try {
      final token = await _ensureToken(source);
      final parent = _parentPath(song.path);
      final listing = await _client.listDir(
        baseUrl: source.baseUrl,
        token: token,
        path: parent,
        page: 1,
        perPage: 200,
      );
      final candidates = <String>{
        for (final ext in _imageExts) '${stem.toLowerCase()}.$ext',
        for (final name in _fallbackStems)
          for (final ext in _imageExts) '$name.$ext',
      };
      OpenListFsObject? hit;
      for (final o in listing.content) {
        if (o.isDir) continue;
        if (candidates.contains(o.name.toLowerCase())) {
          hit = o;
          break;
        }
      }
      if (hit == null) return null;

      final info = await _client.getFile(
        baseUrl: source.baseUrl,
        token: token,
        path: hit.fullPath,
      );
      final url = _client.buildPlaybackUrl(
        file: info,
        baseUrl: source.baseUrl,
        logicalPath: hit.fullPath,
      );
      if (url.isEmpty) return null;
      final headers = _authHeaders(source, url, token);
      final body = await _client.fetchRangeBytes(
        url: url,
        maxBytes: 4 * 1024 * 1024,
        headers: headers,
      );
      if (body == null || body.bytes.isEmpty) return null;
      return body.bytes;
    } catch (e) {
      debugPrint('[SongCover] openlist sameDir: $e');
    }
    return null;
  }

  Future<Uint8List?> _configDirCover(
    MediaSourceModel source,
    String stem,
  ) async {
    final dirs = await _effectiveCoverDirs(source);
    final names = <String>[
      for (final ext in _imageExts) '$stem.$ext',
      for (final ext in _imageExts) '${stem.toLowerCase()}.$ext',
      for (final name in _fallbackStems)
        for (final ext in _imageExts) '$name.$ext',
    ];
    for (final dir in dirs) {
      for (final name in names) {
        try {
          final f = File(p.join(dir, name));
          if (await f.exists()) {
            final b = await f.readAsBytes();
            if (b.isNotEmpty) return b;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  /// 本服务器路径优先，空则回退全局外置设置。
  Future<List<String>> _effectiveCoverDirs(MediaSourceModel source) async {
    final global = await SidecarMediaResolver.loadConfigForResolver();
    if (source.externalMediaMode == ExternalMediaMode.shared) {
      final d = source.lyricsDir.trim().isNotEmpty
          ? source.lyricsDir.trim()
          : global.lyricsDir.trim();
      return d.isEmpty ? const [] : [d];
    }
    final d = source.coverDir.trim().isNotEmpty
        ? source.coverDir.trim()
        : global.coverDir.trim().isNotEmpty
            ? global.coverDir.trim()
            : global.lyricsDir.trim();
    return d.isEmpty ? const [] : [d];
  }


  /// 播放时补全缺失的标签字段（title/artist/album/genre 等）。
  ///
  /// 封面/歌词由各自 Resolver 处理；本方法只负责文本类元数据入库。
  Future<bool> enrichTagsAndPersist(SongModel song) async {
    if (!_needsTagFill(song)) return false;

    try {
      final meta = await _loadTags(song);
      if (meta == null) return false;

      String? pick(String? current, String? neu) {
        final c = current?.trim();
        if (c != null && c.isNotEmpty) return null; // 已有则不覆盖
        final n = neu?.trim();
        if (n == null || n.isEmpty) return null;
        return n;
      }

      final title = pick(song.title, meta.title);
      final artist = pick(song.artist, meta.artist);
      final album = pick(song.album, meta.album);
      final albumArtist = pick(song.albumArtist, meta.albumArtist);
      final comment = pick(song.comment, meta.comment);
      final genre = pick(song.genre, meta.genre);
      final track = pick(song.track, meta.track);
      final disc = pick(song.disc, meta.disc);
      final year = pick(song.year, meta.year);
      final encoder = pick(song.encoder, meta.encoder);

      final any = title != null ||
          artist != null ||
          album != null ||
          albumArtist != null ||
          comment != null ||
          genre != null ||
          track != null ||
          disc != null ||
          year != null ||
          encoder != null;
      if (!any) return false;

      await _db.updateSongRemoteMetadata(
        id: song.id,
        title: title,
        artist: artist,
        album: album,
        albumArtist: albumArtist,
        comment: comment,
        genre: genre,
        track: track,
        disc: disc,
        year: year,
        encoder: encoder,
      );
      return true;
    } catch (e) {
      debugPrint('[SongCover] enrichTags failed ${song.id}: $e');
      return false;
    }
  }

  bool _needsTagFill(SongModel song) {
    bool empty(String? s) => s == null || s.trim().isEmpty;
    // title 常由文件名填入，不能据此认为标签已齐
    return empty(song.artist) ||
        empty(song.album) ||
        empty(song.albumArtist) ||
        empty(song.genre) ||
        empty(song.year) ||
        empty(song.track);
  }

  Future<AudioMetadata?> _loadTags(SongModel song) async {
    // 1) 远程完整缓存文件
    if (song.isOpenListSource) {
      try {
        final cache = await RemoteAudioCacheService.instance.cacheFileFor(song);
        if (await cache.exists()) {
          final bytes = await cache.readAsBytes();
          if (bytes.length > 64) {
            return await _reader.readFromBytes(
              bytes: bytes,
              extension: song.extension,
            );
          }
        }
      } catch (_) {}

      // 2) Range 读头
      final sourceId = song.sourceId;
      if (sourceId == null || sourceId.isEmpty) return null;
      final source = await _sources.getSourceById(sourceId);
      if (source == null) return null;
      try {
        final token = await _ensureToken(source);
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
        final headers = _authHeaders(source, url, token);
        // 逐步加大，与深扫一致
        const steps = [256 * 1024, 512 * 1024, 1024 * 1024, 2 * 1024 * 1024];
        for (final maxB in steps) {
          final ranged = await _client.fetchRangeBytes(
            url: url,
            maxBytes: maxB,
            headers: headers,
          );
          if (ranged == null || ranged.bytes.length < 64) continue;
          try {
            final meta = await _reader.readFromBytes(
              bytes: ranged.bytes,
              extension: song.extension,
            );
            final has = (meta.artist?.trim().isNotEmpty == true) ||
                (meta.album?.trim().isNotEmpty == true) ||
                (meta.title?.trim().isNotEmpty == true) ||
                (meta.genre?.trim().isNotEmpty == true);
            if (has) return meta;
            if (!ranged.isPartial || ranged.bytes.length < maxB) break;
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('[SongCover] loadTags openlist: $e');
      }
      return null;
    }

    // 本地文件
    try {
      final f = File(song.path);
      if (!await f.exists()) return null;
      final bytes = await f.readAsBytes();
      if (bytes.length < 64) return null;
      return await _reader.readFromBytes(
        bytes: bytes,
        extension: song.extension,
      );
    } catch (e) {
      debugPrint('[SongCover] loadTags local: $e');
      return null;
    }
  }

  Future<String> _ensureToken(MediaSourceModel source) async {
    final t = source.token.trim();
    if (t.isNotEmpty) return t;
    return _client.login(
      baseUrl: source.baseUrl,
      username: source.username,
      password: source.password,
    );
  }

  Map<String, String>? _authHeaders(
    MediaSourceModel source,
    String url,
    String token,
  ) {
    final openHost = Uri.tryParse(source.normalizedBaseUrl)?.host;
    final host = Uri.tryParse(url)?.host;
    if (openHost != null && host == openHost && token.isNotEmpty) {
      return {'Authorization': token};
    }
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
