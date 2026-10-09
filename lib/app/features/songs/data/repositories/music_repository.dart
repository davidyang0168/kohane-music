
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

import '../../../../core/music_file_scanner.dart';
import '../datasources/music_database.dart';
import '../models/song_model.dart';
import '../models/song_palette.dart';
import '../services/audio_metadata_reader.dart';
import '../services/cover_storage.dart';
import '../services/palette_service.dart';

/// 音乐仓库。
///
/// 负责：
/// 1. MusicFile -> SongModel
/// 2. 元数据读取
/// 3. 封面保存
/// 4. 封面取色
/// 5. SQLite 音乐库重建
/// 6. 查询歌曲
class MusicRepository {
  MusicRepository({
    MusicDatabase? database,
    AudioMetadataReader? metadataReader,
    CoverStorage? coverStorage,
    PaletteService? paletteService,
  }) : _database = database ?? MusicDatabase.instance,
       _metadataReader = metadataReader ?? const AudioMetadataReader(),
       _coverStorage = coverStorage ?? CoverStorage(),
       _paletteService = paletteService ?? const PaletteService();

  final MusicDatabase _database;
  final AudioMetadataReader _metadataReader;
  final CoverStorage _coverStorage;

  /// 专门负责封面取色。
  final PaletteService _paletteService;

  /// 根据文件路径生成稳定的歌曲 ID。
  ///
  /// 同一个路径永远生成同一个 ID。
  String createSongId(String path) {
    final normalizedPath = path.trim();
    return sha256.convert(utf8.encode(normalizedPath)).toString();
  }

  /// 根据扫描结果重新建立整个音乐库。
  ///
  /// 重新扫描时：
  ///
  /// 已存在的歌曲：
  /// - 保留 addedAt
  /// - 保留 sortOrder
  /// - 保留 fileCreatedAt
  ///
  /// 新歌曲：
  /// - addedAt = 当前时间
  /// - sortOrder = 0
  /// - fileCreatedAt = null
  ///
  /// 注意：
  /// 当前 Dart FileStat 没有可靠的跨平台文件创建时间，
  /// 因此不能把 changed 当作 fileCreatedAt。
  Future<void> rebuildMusicLibrary(List<MusicFile> musicFiles) async {
    // ============================================================
    // 1. 先读取旧音乐库
    // ============================================================

    final oldSongs = await _database.getAllSongs();

    final oldSongsById = <String, SongModel>{
      for (final song in oldSongs) song.id: song,
    };

    // ============================================================
    // 2. 根据扫描结果生成新的 SongModel
    // ============================================================

    final songs = <SongModel>[];

    for (final file in musicFiles) {
      try {
        final songId = createSongId(file.path);

        final oldSong = oldSongsById[songId];

        final song = await _buildSong(
          file,
          addedAt: oldSong?.addedAt,
          sortOrder: oldSong?.sortOrder,
          fileCreatedAt: oldSong?.fileCreatedAt,
        );

        songs.add(song);
      } catch (e) {
        print('读取音乐失败: ${file.path}\n$e');
      }
    }

    // ============================================================
    // 3. 事务内替换整个音乐库
    // ============================================================

    final db = await _database.database;

    await db.transaction((txn) async {
      await _database.deleteAllSongs(txn);
      await _database.insertSongs(txn, songs);
    });
  }

  /// MusicFile -> SongModel。
  ///
  /// [addedAt]
  /// 已存在歌曲传入旧值，新歌曲传 null。
  ///
  /// [sortOrder]
  /// 已存在歌曲传入旧值，新歌曲使用 0。
  ///
  /// [fileCreatedAt]
  /// 已存在歌曲保留旧值。
  Future<SongModel> _buildSong(
    MusicFile file, {
    int? addedAt,
    int? sortOrder,
    int? fileCreatedAt,
  }) async {
    final metadata = await _metadataReader.read(file);
    final songId = createSongId(file.path);

    var palette = SongPalette.fallback();
    String? originalCoverPath;
    String? thumbnailCoverPath;

    final cover = metadata.cover;

    if (cover != null && cover.isNotEmpty) {
      final result = await _saveCover(
        songId: songId,
        cover: cover,
      );

      originalCoverPath = result.originalPath;
      thumbnailCoverPath = result.thumbnailPath;

      if (result.thumbnailBytes != null) {
        palette = await _paletteService.generate(
          result.thumbnailBytes!,
        );
      }
    }

    return SongModel.fromMusicFile(
      id: songId,
      file: file,
      metadata: metadata,

      // 已存在歌曲保留原来的 added_at。
      // 新歌曲使用当前时间。
      addedAt: addedAt ?? DateTime.now().millisecondsSinceEpoch,

      // 已存在歌曲保留原来的 sort_order。
      // 新歌曲默认为 0。
      sortOrder: sortOrder ?? 0,

      // 当前扫描器无法可靠获取文件创建时间。
      // 已存在歌曲保留旧值，新歌曲为 null。
      fileCreatedAt: fileCreatedAt,

      coverOriginalPath: originalCoverPath,
      coverThumbnailPath: thumbnailCoverPath,
      palette: palette,
    );
  }

  /// 保存封面。
  ///
  /// 原图保持原始图片格式。
  /// thumbnail 最大边 512px，JPEG quality 60。
  Future<CoverStorageResult> _saveCover({
    required String songId,
    required Uint8List cover,
  }) async {
    final image = img.decodeImage(cover);

    if (image == null) {
      return _coverStorage.save(
        songId: songId,
        original: cover,
        thumbnail: cover,
      );
    }

    final thumbnailImage = img.copyResize(
      image,
      width: image.width >= image.height ? 512 : null,
      height: image.height > image.width ? 512 : null,
      interpolation: img.Interpolation.average,
    );

    final thumbnail = Uint8List.fromList(
      img.encodeJpg(
        thumbnailImage,
        quality: 60,
      ),
    );

    return _coverStorage.save(
      songId: songId,
      original: cover,
      thumbnail: thumbnail,
    );
  }

/// 从音乐库移除。
  ///
  /// 删除歌曲记录、两张封面，以及引用这首歌的关联数据。
  /// 不删除音频文件。
  Future<void> removeFromLibrary(SongModel song) async {
    final db = await _database.database;
    final songId = song.id;

    await db.transaction((txn) async {
      await txn.delete(
        'playlist_songs',
        where: 'song_id = ?',
        whereArgs: [songId],
      );
      await txn.delete(
        'favorite_songs',
        where: 'song_id = ?',
        whereArgs: [songId],
      );
      await txn.delete(
        'play_history',
        where: 'song_id = ?',
        whereArgs: [songId],
      );
      await txn.delete(
        'play_hourly_stats',
        where: 'song_id = ?',
        whereArgs: [songId],
      );
      await txn.delete(
        'playback_queue',
        where: 'song_id = ?',
        whereArgs: [songId],
      );
      await txn.update(
        'playback_state',
        {'current_song_id': null, 'is_playing': 0},
        where: 'current_song_id = ?',
        whereArgs: [songId],
      );

      await _database.deleteSong(txn, songId);
    });

    await _deleteIfExists(song.coverOriginalPath);

    if (song.coverThumbnailPath != song.coverOriginalPath) {
      await _deleteIfExists(song.coverThumbnailPath);
    }
  }

  /// 删除歌曲文件。
  ///
  /// 先执行 [removeFromLibrary]，再删除音频文件。
  ///
  /// 返回 false：音乐库记录已经删除，但音频文件删除失败。
  Future<bool> deleteSongFile(SongModel song) async {
    await removeFromLibrary(song);

    try {
      await _deleteIfExists(song.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteIfExists(String? path) async {
    if (path == null || path.trim().isEmpty) {
      return;
    }

    final file = File(path);

    if (!await file.exists()) {
      return;
    }

    await file.delete();
  }


  /// 获取全部歌曲。
  Future<List<SongModel>> getSongs() {
    return _database.getAllSongs();
  }

  /// 根据 ID 获取歌曲。
  Future<SongModel?> getSongById(String id) {
    return _database.getSongById(id);
  }
}
