import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../../songs/data/datasources/music_database.dart';
import '../../../../songs/data/models/song_model.dart';
import '../../../../songs/data/models/song_palette.dart';
import '../../../../songs/data/services/audio_metadata_reader.dart';
import '../../../../songs/data/services/cover_storage.dart';
import '../../../../songs/data/services/palette_service.dart';
import '../models/media_source_model.dart';
import 'external_media_settings.dart';
import '../repositories/media_source_repository.dart';
import 'openlist_client.dart';
import '../../../../songs/data/services/song_cover_resolver.dart';
import '../../../../songs/data/services/song_lyrics_resolver.dart';

/// OpenList 同步进度（快扫 / 深扫）。
class OpenListSyncProgress {
  const OpenListSyncProgress({
    required this.phase,
    required this.message,
    this.current = 0,
    this.total = 0,
    this.discovered = 0,
  });

  /// listing | deep | done
  final String phase;
  final String message;
  final int current;
  final int total;
  final int discovered;
}

/// 将 OpenList 远程目录同步进 songs 表（仅该 source_id，不动本地曲）。
///
/// 两阶段：
/// 1. 快扫：list 入库（文件名策略见 [MediaSourceModel.filenameStyle]）
/// 2. 深扫：Range 读头解析内嵌标签/时长/封面（源不支持则按 host 跳过）
class OpenListSyncService {
  OpenListSyncService({
    MediaSourceRepository? mediaSourceRepository,
    MusicDatabase? musicDatabase,
    OpenListClient? client,
    CoverStorage? coverStorage,
    AudioMetadataReader? metadataReader,
    PaletteService? paletteService,
  }) : _sources = mediaSourceRepository ?? MediaSourceRepository(),
       _musicDb = musicDatabase ?? MusicDatabase.instance,
       _client = client ?? OpenListClient(),
       _coverStorage = coverStorage ?? CoverStorage(),
       _metadataReader = metadataReader ?? const AudioMetadataReader(),
       _paletteService = paletteService ?? const PaletteService();

  final MediaSourceRepository _sources;
  final MusicDatabase _musicDb;
  final OpenListClient _client;
  final CoverStorage _coverStorage;
  final AudioMetadataReader _metadataReader;
  final PaletteService _paletteService;

  /// 深扫单文件前缀上限（字节）。到上限仍无关键字段则放弃，不整文件下载。
  static const int deepScanMaxBytes = 2 * 1024 * 1024;

  /// 同步指定服务器。
  ///
  /// [enableDeepScan] 为 false 时仅快扫。
  /// [isCancelled] 返回 true 时中止。
  Future<({int songCount, int deepOk, int deepSkip})> syncSource(
    String sourceId, {
    bool enableDeepScan = false,
    void Function(OpenListSyncProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    bool cancelled() => isCancelled?.call() == true;

    final source = await _sources.getSourceById(sourceId);
    if (source == null) {
      throw Exception('找不到服务器配置');
    }
    if (!source.enabled) {
      throw Exception('该服务器已禁用');
    }

    onProgress?.call(
      const OpenListSyncProgress(
        phase: 'listing',
        message: '正在登录并列出远程目录…',
      ),
    );

    var token = source.token.trim();
    try {
      if (token.isEmpty) {
        token = await _client.login(
          baseUrl: source.baseUrl,
          username: source.username,
          password: source.password,
        );
      }
      await _client.listDir(
        baseUrl: source.baseUrl,
        token: token,
        path: source.rootPath.isEmpty ? '/' : source.rootPath,
        page: 1,
        perPage: 1,
      );
    } catch (_) {
      token = await _client.login(
        baseUrl: source.baseUrl,
        username: source.username,
        password: source.password,
      );
    }

    await _sources.saveSource(
      source.copyWith(
        token: token,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    if (cancelled()) {
      return (songCount: 0, deepOk: 0, deepSkip: 0);
    }

    onProgress?.call(
      const OpenListSyncProgress(
        phase: 'listing',
        message: '正在递归扫描远程音频文件…',
      ),
    );

    final files = await _client.listAudioFilesRecursive(
      baseUrl: source.baseUrl,
      token: token,
      rootPath: source.rootPath.isEmpty ? '/' : source.rootPath,
    );

    if (cancelled()) {
      return (songCount: 0, deepOk: 0, deepSkip: 0);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final songs = <SongModel>[];
    var order = 0;

    for (final file in files) {
      final id = _remoteSongId(source.id, file.fullPath);
      final parsed = RemoteFilenameParser.parse(
        file.name,
        style: source.filenameStyle,
      );
      songs.add(
        SongModel(
          id: id,
          path: file.fullPath,
          fileName: file.name,
          extension: file.extension,
          size: file.size.toString(),
          duration: '0',
          title: parsed.title,
          artist: parsed.artist,
          album: null,
          addedAt: now,
          sortOrder: order++,
          sourceType: MediaSourceType.openlist.storageValue,
          sourceId: source.id,
          modifiedTime: _parseModified(file.modified),
          palette: SongPalette.fallback(),
        ),
      );
    }

    onProgress?.call(
      OpenListSyncProgress(
        phase: 'listing',
        message: '正在写入曲库（${songs.length} 首）…',
        discovered: songs.length,
        total: songs.length,
        current: songs.length,
      ),
    );

    await _musicDb.replaceSongsForSource(
      sourceId: source.id,
      sourceType: MediaSourceType.openlist.storageValue,
      songs: songs,
    );

    var deepOk = 0;
    var deepSkip = 0;

    if (songs.isEmpty) {
      onProgress?.call(
        OpenListSyncProgress(
          phase: 'done',
          message: '完成，共 0 首',
          discovered: 0,
          total: 0,
          current: 0,
        ),
      );
      return (songCount: 0, deepOk: 0, deepSkip: 0);
    }

    // host -> 是否支持 Range（null 未测）
    final rangeOkByHost = <String, bool>{};

    final dbSongs = await _musicDb.getAllSongs();
    final byId = {for (final s in dbSongs) s.id: s};
    final coverResolver = SongCoverResolver();
    final lyricsResolver = SongLyricsResolver();

    for (var i = 0; i < songs.length; i++) {
      if (cancelled()) break;

      var song = byId[songs[i].id] ?? songs[i];
      onProgress?.call(
        OpenListSyncProgress(
          phase: 'deep',
          message: enableDeepScan
              ? '解析元数据 ${i + 1}/${songs.length}'
              : '缓存外置封面/歌词 ${i + 1}/${songs.length}',
          current: i + 1,
          total: songs.length,
          discovered: songs.length,
        ),
      );

      try {
        // 1) 先按优先级处理「高于内嵌」的同目录/配置目录
        try {
          await coverResolver.resolveAndPersist(
            song,
            preferCached: true,
            skipEmbedded: true,
          );
        } catch (_) {}
        try {
          await lyricsResolver.resolveAndPersist(
            song,
            preferCached: true,
            skipEmbedded: true,
          );
        } catch (_) {}

        // 重新读库，判断是否已有外置数据
        song = await _musicDb.getSongById(song.id) ?? song;
        final hasSidecarCover =
            (song.coverThumbnailPath?.trim().isNotEmpty ?? false);
        final hasSidecarLyrics = (song.lyrics?.trim().isNotEmpty ?? false);

        // 2) 深扫内嵌：仅当开关开启，且优先级中内嵌仍需要
        final needEmbedded = enableDeepScan &&
            _shouldDeepScanEmbedded(
              source: source,
              hasSidecarCover: hasSidecarCover,
              hasSidecarLyrics: hasSidecarLyrics,
            );

        var ok = false;
        if (needEmbedded) {
          ok = await _deepScanOne(
            source: source,
            token: token,
            song: song,
            rangeOkByHost: rangeOkByHost,
          );
          // 深扫后补全（含内嵌）
          try {
            await coverResolver.resolveAndPersist(
              song,
              preferCached: true,
            );
          } catch (_) {}
          try {
            await lyricsResolver.resolveAndPersist(
              song,
              preferCached: true,
            );
          } catch (_) {}
        }

        if (ok || hasSidecarCover || hasSidecarLyrics) {
          deepOk++;
        } else {
          deepSkip++;
        }
      } catch (e) {
        debugPrint('[OpenListSync] deep fail ${song.path}: $e');
        deepSkip++;
      }
    }

    onProgress?.call(
      OpenListSyncProgress(
        phase: 'done',
        message: '完成，共 ${songs.length} 首（元数据成功 $deepOk，跳过 $deepSkip）',
        discovered: songs.length,
        total: songs.length,
        current: songs.length,
      ),
    );

    return (songCount: songs.length, deepOk: deepOk, deepSkip: deepSkip);
  }

  /// 优先级里若「高于内嵌」的来源已有封面与歌词，可跳过内嵌 Range 深扫。
  bool _shouldDeepScanEmbedded({
    required MediaSourceModel source,
    required bool hasSidecarCover,
    required bool hasSidecarLyrics,
  }) {
    final priority =
        ExternalMediaConfig.normalizePriority(source.lyricsPriority);
    final embIdx = priority.indexOf(LyricsSource.embedded);
    if (embIdx < 0) return false;
    if (embIdx == 0) return true;
    if (hasSidecarCover && hasSidecarLyrics) return false;
    return true;
  }

  Future<bool> _deepScanOne({
    required MediaSourceModel source,
    required String token,
    required SongModel song,
    required Map<String, bool> rangeOkByHost,
  }) async {
    // 已有有效时长则跳过深扫（增量）
    final existingDur = int.tryParse(song.duration) ?? 0;
    final existingCover = song.coverThumbnailPath?.trim() ?? '';
    if (existingDur > 0 && existingCover.isNotEmpty) {
      // 已有时长+封面：跳过网络深扫，但仍可从本地封面补取色
      await _refreshPaletteFromCoverFile(song.id, existingCover);
      return true;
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
    if (url.isEmpty) {
      return false;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host;
    if (rangeOkByHost[host] == false) {
      return false;
    }

    final headers = <String, String>{};
    // 同 OpenList 主机才带 Authorization
    final openHost = Uri.tryParse(source.normalizedBaseUrl)?.host;
    if (openHost != null &&
        host == openHost &&
        token.isNotEmpty) {
      headers['Authorization'] = token;
    }

    // 递增前缀
    const steps = [256 * 1024, 512 * 1024, 1024 * 1024, deepScanMaxBytes];
    Uint8List? bestBytes;
    var gotPartial = false;

    for (final maxBytes in steps) {
      final result = await _client.fetchRangeBytes(
        url: url,
        maxBytes: maxBytes,
        headers: headers.isEmpty ? null : headers,
      );
      if (result == null) {
        rangeOkByHost[host] = false;
        return false;
      }
      if (!result.isPartial && result.bytes.length >= (int.tryParse(song.size) ?? 0) * 0.9) {
        // 接近整文件，视为不支持安全读头
        rangeOkByHost[host] = false;
        return false;
      }
      if (result.isPartial) {
        rangeOkByHost[host] = true;
        gotPartial = true;
      }
      bestBytes = result.bytes;

      final applied = await _tryApplyMetadata(
        song: song,
        bytes: bestBytes,
        extension: song.extension,
      );
      if (applied) {
        return true;
      }
    }

    if (!gotPartial && bestBytes != null) {
      // 非 partial 但字节较少时仍尝试一次（部分源只给 200）
      final applied = await _tryApplyMetadata(
        song: song,
        bytes: bestBytes,
        extension: song.extension,
      );
      return applied;
    }
    return false;
  }

  Future<bool> _tryApplyMetadata({
    required SongModel song,
    required Uint8List bytes,
    required String extension,
  }) async {
    if (bytes.length < 64) return false;

    int? durationMs;
    final ext = extension.toLowerCase();
    if (ext == 'flac') {
      durationMs = _FlacDurationFromBytes.parse(bytes);
    }

    String? title;
    String? artist;
    String? album;
    String? albumArtist;
    String? comment;
    String? genre;
    String? track;
    String? disc;
    String? year;
    String? encoder;
    String? lyrics;
    Uint8List? cover;

    try {
      final meta = await _metadataReader.readFromBytes(
        bytes: bytes,
        extension: extension,
      );
      title = meta.title?.trim();
      artist = meta.artist?.trim();
      album = meta.album?.trim();
      albumArtist = meta.albumArtist?.trim();
      comment = meta.comment?.trim();
      genre = meta.genre?.trim();
      track = meta.track?.trim();
      disc = meta.disc?.trim();
      year = meta.year?.trim();
      encoder = meta.encoder?.trim();
      lyrics = meta.lyrics?.trim();
      cover = meta.cover;
    } catch (_) {
      // taglib 对残缺前缀可能失败，仍可用 FLAC 时长
    }

    bool filled(String? s) => s != null && s.isNotEmpty;
    final hasTag = filled(title) ||
        filled(artist) ||
        filled(album) ||
        filled(albumArtist) ||
        filled(genre) ||
        filled(track) ||
        filled(year) ||
        (durationMs != null && durationMs > 0) ||
        filled(lyrics) ||
        (cover != null && cover.isNotEmpty);

    if (!hasTag) return false;

    String? coverPath;
    Map<String, Object?>? paletteFields;
    if (cover != null && cover.isNotEmpty) {
      try {
        final saved = await _coverStorage.saveThumbnail(
          songId: song.id,
          thumbnail: cover,
        );
        coverPath = saved.thumbnailPath;
        final imageBytes = saved.thumbnailBytes ?? cover;
        try {
          final palette = await _paletteService.generate(imageBytes);
          paletteFields = palette.toMap();
        } catch (e) {
          debugPrint('[OpenListSync] palette failed ${song.id}: $e');
        }
      } catch (_) {}
    }

    await _musicDb.updateSongRemoteMetadata(
      id: song.id,
      durationMs: durationMs != null && durationMs > 0
          ? durationMs.toString()
          : null,
      title: filled(title) ? title : null,
      artist: filled(artist) ? artist : null,
      album: filled(album) ? album : null,
      albumArtist: filled(albumArtist) ? albumArtist : null,
      comment: filled(comment) ? comment : null,
      genre: filled(genre) ? genre : null,
      track: filled(track) ? track : null,
      disc: filled(disc) ? disc : null,
      year: filled(year) ? year : null,
      encoder: filled(encoder) ? encoder : null,
      coverThumbnailPath: coverPath,
      lyrics: filled(lyrics) ? lyrics : null,
      paletteFields: paletteFields,
    );
    return true;
  }


  /// 从已缓存的封面文件重新取色并写入（补历史 fallback 灰）。
  Future<void> _refreshPaletteFromCoverFile(
    String songId,
    String coverPath,
  ) async {
    try {
      final file = File(coverPath);
      if (!await file.exists()) return;
      var bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      bytes = CoverStorage.prepareThumbnailJpeg(bytes);
      final palette = await _paletteService.generate(bytes);
      await _musicDb.updateSongRemoteMetadata(
        id: songId,
        paletteFields: palette.toMap(),
      );
    } catch (e) {
      debugPrint('[OpenListSync] refresh palette failed $songId: $e');
    }
  }

  String _remoteSongId(String sourceId, String remotePath) {
    final key = 'openlist:$sourceId:$remotePath';
    return sha256.convert(utf8.encode(key)).toString();
  }

  int? _parseModified(String? modified) {
    if (modified == null || modified.isEmpty) return null;
    try {
      return DateTime.parse(modified).millisecondsSinceEpoch;
    } catch (_) {
      return null;
    }
  }
}

/// 从 FLAC 文件前缀字节解析时长（毫秒）。
class _FlacDurationFromBytes {
  static int? parse(Uint8List data) {
    if (data.length < 42) return null;
    if (data[0] != 0x66 ||
        data[1] != 0x4C ||
        data[2] != 0x61 ||
        data[3] != 0x43) {
      return null;
    }
    var offset = 4;
    while (offset + 4 <= data.length) {
      final header0 = data[offset];
      final isLast = (header0 & 0x80) != 0;
      final blockType = header0 & 0x7F;
      final length =
          (data[offset + 1] << 16) | (data[offset + 2] << 8) | data[offset + 3];
      offset += 4;
      if (offset + length > data.length) return null;
      if (blockType == 0) {
        if (length < 34) return null;
        final block = data.sublist(offset, offset + length);
        final sampleRate =
            (block[10] << 12) | (block[11] << 4) | (block[12] >> 4);
        final totalSamples = ((block[13] & 0x0F) << 32) |
            (block[14] << 24) |
            (block[15] << 16) |
            (block[16] << 8) |
            block[17];
        if (sampleRate <= 0 || totalSamples <= 0) return null;
        return (totalSamples * 1000) ~/ sampleRate;
      }
      offset += length;
      if (isLast) return null;
    }
    return null;
  }
}
