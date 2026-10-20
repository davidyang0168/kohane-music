import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite/sqflite.dart';

import '../../../../features/settings/library/data/services/music_file_scanner.dart';
import '../datasources/music_database.dart';
import '../models/song_model.dart';
import '../models/song_palette.dart';
import '../services/audio_metadata_reader.dart';
import '../services/cover_storage.dart';
import '../services/palette_service.dart';
import '../services/sidecar_media_resolver.dart';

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
  /// - sortOrder = 当前音乐库最大值 + 1（排在最后）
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
    // 新增歌曲的 sort_order 从当前最大值 + 1 开始递增。
    //
    // 保证新歌曲稳定地排在已有歌曲之后，
    // 不会插入到用户已保存顺序的中间。
    // ============================================================

    var nextSortOrder = _maxSortOrder(oldSongs) + 1;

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
          sortOrder: oldSong?.sortOrder ?? nextSortOrder++,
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

    // 仅替换本地曲：远程源（OpenList 等）整表删除会误伤
    final remoteSongs =
        oldSongs.where((s) => !s.isLocalSource).toList(growable: false);

    await db.transaction((txn) async {
      await _database.deleteAllSongs(txn);
      if (remoteSongs.isNotEmpty) {
        await _database.insertSongs(txn, remoteSongs);
      }
      if (songs.isNotEmpty) {
        await _database.insertSongs(txn, songs);
      }
    });
  }

  /// 清空音乐库。
  ///
  /// 用于设置页「清理数据库」功能。
  ///
  /// 清理范围：
  /// - songs 歌曲索引
  /// - play_history 播放历史
  /// - play_hourly_stats 播放统计
  /// - playback_queue 播放队列
  /// - playback_state 播放器状态
  /// - 磁盘上的封面缓存文件
  ///
  /// 保留：
  /// - favorite_songs 收藏
  /// - playlists / playlist_songs 自建歌单
  /// （歌曲 id 为路径哈希，重新扫描后会自动重新连上）
  /// - app_settings 所有设置
  Future<void> clearMusicLibrary() async {
    final db = await _database.database;

    await db.transaction((txn) async {
      // 1. 歌曲索引
      await _database.deleteAllSongs(txn);

      // 2. 收藏
      // await txn.delete('favorite_songs');

      // 3. 播放历史
      await txn.delete('play_history');

      // 4. 播放统计
      await txn.delete('play_hourly_stats');

      // 5. 播放队列
      await txn.delete('playback_queue');

      // 6. 播放器状态（停止播放、清空当前歌曲）
      await txn.update('playback_state', {
        'current_song_id': null,
        'is_playing': 0,
        'position_ms': 0,
        'current_index': 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
    });

    // 7. 磁盘封面缓存（事务外执行文件 IO）
    await _coverStorage.clearAll();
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

    // 封面：元数据优先；缺失时读同目录 / 配置目录外部图。
    // 只生成并缓存缩略图；歌词不入库，播放时实时解析。
    var palette = SongPalette.fallback();
    String? thumbnailCoverPath;

    Uint8List? coverBytes = metadata.cover;
    if (coverBytes == null || coverBytes.isEmpty) {
      coverBytes = await SidecarMediaResolver.readCoverBytes(file.path);
    }

    if (coverBytes != null && coverBytes.isNotEmpty) {
      final result = await _saveCover(songId: songId, cover: coverBytes);
      thumbnailCoverPath = result.thumbnailPath;

      if (result.thumbnailBytes != null) {
        palette = await _paletteService.generate(result.thumbnailBytes!);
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

      // 不再缓存大图路径。
      coverThumbnailPath: thumbnailCoverPath,
      palette: palette,
    );
  }

  /// 生成并仅保存缩略图。
  ///
  /// thumbnail 最大边 512px，JPEG quality 60。
  /// 大图不落盘，播放时现解压。
  Future<CoverStorageResult> _saveCover({
    required String songId,
    required Uint8List cover,
  }) async {
    final image = img.decodeImage(cover);

    if (image == null) {
      return _coverStorage.saveThumbnail(songId: songId, thumbnail: cover);
    }

    final thumbnailImage = img.copyResize(
      image,
      width: image.width >= image.height ? 512 : null,
      height: image.height > image.width ? 512 : null,
      interpolation: img.Interpolation.average,
    );

    final thumbnail = Uint8List.fromList(
      img.encodeJpg(thumbnailImage, quality: 60),
    );

    return _coverStorage.saveThumbnail(songId: songId, thumbnail: thumbnail);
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

    await _deleteIfExists(song.coverThumbnailPath);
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

  /// 根据扫描结果增量同步音乐库。
  ///
  /// 与 [rebuildMusicLibrary] 的区别：
  ///
  /// 文件未变更（路径 + 大小 + fileModified 一致）的歌曲：
  /// - 跳过元数据读取、封面保存、取色等耗时操作
  /// - 直接保留数据库中的旧记录
  ///
  /// 新增或变更的歌曲：
  /// - 走完整的元数据读取流程
  /// - 保留旧记录的 addedAt / sortOrder / fileCreatedAt
  ///
  /// 消失的歌曲（不在本次扫描结果中）分两种情况（**仅针对本地曲**）：
  /// - 文件物理已不存在（被删除 / 移动走）→ 删除歌曲记录，
  ///   并清理收藏、历史、队列等关联数据
  /// - 文件仍然存在（例如所属文件夹被移出了扫描范围）→ 保留记录，
  ///   歌曲依然可播放
  ///
  /// OpenList 等远程曲不参与本流程，不会因本地扫描被删除。
  ///
  /// [onProgress] 每处理一个文件回调一次（completed 从 1 开始），
  /// 用于界面显示"12/50"式进度。
  Future<MusicLibrarySyncResult> syncMusicLibrary(
    List<MusicFile> musicFiles, {
    void Function(int completed, int total)? onProgress,
  }) async {
    // ============================================================
    // 1. 先读取旧音乐库
    // ============================================================

    final oldSongs = await _database.getAllSongs();

    final oldSongsById = <String, SongModel>{
      for (final song in oldSongs) song.id: song,
    };

    // ============================================================
    // 2. 对比签名，分离出「未变更 / 新增 / 变更」三类
    // ============================================================

    final toInsert = <SongModel>[];
    final toUpdate = <SongModel>[];
    final currentIds = <String>{};
    var unchanged = 0;

    for (var i = 0; i < musicFiles.length; i++) {
      final file = musicFiles[i];

      // 每处理一个文件上报一次进度（总数 = 本次扫描到的音乐文件数）
      onProgress?.call(i + 1, musicFiles.length);

      final songId = createSongId(file.path);

      currentIds.add(songId);

      final oldSong = oldSongsById[songId];

      // 签名一致：文件大小和修改时间都没变，直接复用旧记录。
      // 这是增量扫描的核心提速点——不读元数据、不存封面、不取色。
      if (oldSong != null &&
          oldSong.size == file.size.toString() &&
          oldSong.fileModified == file.modified) {
        unchanged++;
        continue;
      }

      try {
        final song = await _buildSong(
          file,
          addedAt: oldSong?.addedAt,
          sortOrder: oldSong?.sortOrder,
          fileCreatedAt: oldSong?.fileCreatedAt,
        );

        if (oldSong == null) {
          toInsert.add(song);
        } else {
          toUpdate.add(song);
        }
      } catch (e) {
        print('读取音乐失败: ${file.path}\n$e');
      }
    }

    // ============================================================
    // 3. 区分"真正消失"与"只是不在扫描范围"
    //
    // 不在本次扫描结果里的歌，必须检查文件是否物理存在：
    // - 不存在 → 真正移除
    // - 仍存在（例如所属文件夹被移出了扫描范围）→ 保留，
    //   歌曲依然可播放
    // ============================================================

    final removedSongs = <SongModel>[];

    for (final song in oldSongs) {
      // 远程源（OpenList 等）不参与本地扫描的「消失」判定。
      // 其 path 为远端逻辑路径，File.exists 恒为 false，若误删会清空整源曲库与封面。
      if (!song.isLocalSource) {
        continue;
      }

      if (currentIds.contains(song.id)) {
        continue;
      }

      if (await File(song.path).exists()) {
        // 文件还在，只是不在扫描范围内，保留记录
        continue;
      }

      removedSongs.add(song);
    }

    // ============================================================
    // 4. 事务内应用变更
    // ============================================================

    final db = await _database.database;

    await db.transaction((txn) async {
      // 4.1 移除真正消失的歌曲，并清理关联数据
      for (final song in removedSongs) {
        final songId = song.id;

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
      }

      // 4.2 插入新增歌曲
      if (toInsert.isNotEmpty) {
        await _database.insertSongs(txn, toInsert);
      }

      // 4.3 更新变更歌曲
      for (final song in toUpdate) {
        await txn.update(
          'songs',
          song.toMap(),
          where: 'id = ?',
          whereArgs: [song.id],
        );
      }
    });

    // ============================================================
    // 5. 删除已移除歌曲的封面文件（事务外执行文件 IO）
    // ============================================================

    for (final song in removedSongs) {
      await _deleteIfExists(song.coverThumbnailPath);
    }

    return MusicLibrarySyncResult(
      total: currentIds.length,
      inserted: toInsert.length,
      updated: toUpdate.length,
      removed: removedSongs.length,
      unchanged: unchanged,
    );
  }

  /// 移除某个目录下的全部歌曲。
  ///
  /// 用于「移除扫描文件夹」时用户选择"同时移除歌曲"：
  /// 删除该目录（含子目录）下所有已入库的歌曲，
  /// 并连带清理收藏、历史、队列等关联数据，删除封面缓存。
  ///
  /// 不影响目录里的音乐文件本身。
  ///
  /// 返回实际移除的歌曲数量。
  Future<int> removeSongsUnderDirectory(String directory) async {
    final prefix = directory.endsWith('/') ? directory : '$directory/';

    final songs = await _database.getAllSongs();

    final targets = songs
        .where(
          (song) =>
              song.isLocalSource && song.path.startsWith(prefix),
        )
        .toList();

    if (targets.isEmpty) {
      return 0;
    }

    // ============================================================
    // 1. 事务内删除歌曲并清理关联数据
    // ============================================================

    final db = await _database.database;

    await db.transaction((txn) async {
      for (final song in targets) {
        final songId = song.id;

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
      }
    });

    // ============================================================
    // 2. 删除封面文件（事务外执行文件 IO）
    // ============================================================

    for (final song in targets) {
      await _deleteIfExists(song.coverThumbnailPath);
    }

    return targets.length;
  }

  /// 修复索引：重新关联移动过的歌曲 + 删除确认失效的歌曲。
  ///
  /// [relLinks] 用户手动配对的列表：
  /// 把旧记录的 path 更新为新路径，id 不变，
  /// 收藏 / 歌单 / 历史 / 统计等所有引用自动跟随。
  ///
  /// [deleteSongIds] 用户确认文件已不存在、需要删除的歌曲。
  Future<void> applyIndexRepairs({
    List<({String songId, String newPath})> relLinks = const [],
    List<String> deleteSongIds = const [],
  }) async {
    // ============================================================
    // 1. 先在事务外收集信息（文件 IO）
    // ============================================================

    // 1.1 配对：读取新路径的文件信息，构造更新后的记录
    final updates = <SongModel>[];

    for (final relink in relLinks) {
      final oldSong = await _database.getSongById(relink.songId);

      if (oldSong == null) {
        continue;
      }

      final stat = await File(relink.newPath).stat();

      updates.add(
        SongModel(
          id: oldSong.id,
          path: relink.newPath,
          fileName: relink.newPath.split('/').last,
          extension: oldSong.extension,
          size: stat.size.toString(),
          duration: oldSong.duration,
          addedAt: oldSong.addedAt,
          sortOrder: oldSong.sortOrder,
          title: oldSong.title,
          artist: oldSong.artist,
          album: oldSong.album,
          albumArtist: oldSong.albumArtist,
          comment: oldSong.comment,
          genre: oldSong.genre,
          track: oldSong.track,
          disc: oldSong.disc,
          year: oldSong.year,
          encoder: oldSong.encoder,
          coverThumbnailPath: oldSong.coverThumbnailPath,
          fileCreatedAt: oldSong.fileCreatedAt,
          modifiedTime: oldSong.modifiedTime,
          fileModified: stat.modified.millisecondsSinceEpoch,
          palette: oldSong.palette,
        ),
      );
    }

    // 1.2 删除：取出完整记录（需要封面路径）
    final toDelete = <SongModel>[];

    for (final id in deleteSongIds) {
      final song = await _database.getSongById(id);

      if (song != null) {
        toDelete.add(song);
      }
    }

    // ============================================================
    // 2. 事务内应用
    // ============================================================

    final db = await _database.database;

    await db.transaction((txn) async {
      // 2.1 应用配对（只改路径相关字段，id 不变）
      for (final song in updates) {
        await txn.update(
          'songs',
          song.toMap(),
          where: 'id = ?',
          whereArgs: [song.id],
        );
      }

      // 2.2 应用删除（连带清理关联数据，与 syncMusicLibrary 的移除逻辑一致）
      for (final song in toDelete) {
        final songId = song.id;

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
      }
    });

    // ============================================================
    // 3. 删除被移除歌曲的封面文件（事务外执行文件 IO）
    // ============================================================

    for (final song in toDelete) {
      await _deleteIfExists(song.coverThumbnailPath);
    }
  }

  /// 重新读取并刷新一首歌的元数据、封面与调色板。
  ///
  /// 使用场景：
  /// Lyrico 等外部标签编辑器保存成功后，
  /// 调用此方法刷新音乐库中对应歌曲的数据。
  ///
  /// 与 [syncMusicLibrary] 的区别：
  /// 只处理一首歌，不做全库对比，开销极小。
  ///
  /// 保留 addedAt / sortOrder / fileCreatedAt，
  /// 封面重新生成，路径变化的旧封面文件会被删除。
  ///
  /// 返回刷新后的 SongModel。
  /// 歌曲不存在或文件已丢失时返回 null（或旧数据）。
  Future<SongModel?> refreshSong(String songId) async {
    final oldSong = await _database.getSongById(songId);

    if (oldSong == null) {
      return null;
    }

    // 文件已不存在：不改动数据库，直接返回旧数据。
    if (!await File(oldSong.path).exists()) {
      return oldSong;
    }

    final song = await _buildSong(
      _musicFileFromSong(oldSong),
      addedAt: oldSong.addedAt,
      sortOrder: oldSong.sortOrder,
      fileCreatedAt: oldSong.fileCreatedAt,
    );

    final db = await _database.database;

    await db.update(
      'songs',
      song.toMap(),
      where: 'id = ?',
      whereArgs: [song.id],
    );

    // 缩略图路径变化时清理旧文件。
    if (song.coverThumbnailPath != oldSong.coverThumbnailPath) {
      await _deleteIfExists(oldSong.coverThumbnailPath);
    }

    return song;
  }

  /// 从已有 SongModel 重建 MusicFile。
  ///
  /// size / modified 重新从文件系统读取：
  /// 外部标签写入会改变文件大小和修改时间。
  ///
  /// duration 复用旧记录：
  /// 标签编辑不会改变音频时长，而完整时长解析开销较大。
  MusicFile _musicFileFromSong(SongModel song) {
    final stat = File(song.path).statSync();

    return MusicFile(
      path: song.path,
      fileName: song.fileName,
      extension: song.extension,
      size: stat.size,
      duration: int.tryParse(song.duration) ?? 0,
      modified: stat.modified.millisecondsSinceEpoch,
    );
  }

  /// 获取全部歌曲。
  ///
  /// 按照 sort_order 升序返回（数值越小越靠前）。
  ///
  /// 排序说明：
  /// - 使用稳定排序，sort_order 相同的歌曲
  ///   保持数据库原有相对顺序，不会被打乱。
  Future<List<SongModel>> getSongs() async {
    final songs = await _database.getAllSongs();

    // ============================================================
    // 稳定排序：
    //
    // Dart 的 List.sort 不保证稳定，
    // 因此额外用原始下标打破平局，
    // 避免打乱 sort_order 相同歌曲的相对顺序。
    // ============================================================

    final indexed = <(int, SongModel)>[
      for (var i = 0; i < songs.length; i++) (i, songs[i]),
    ];

    indexed.sort((a, b) {
      final bySortOrder = a.$2.sortOrder.compareTo(b.$2.sortOrder);

      if (bySortOrder != 0) {
        return bySortOrder;
      }

      return a.$1.compareTo(b.$1);
    });

    return [for (final entry in indexed) entry.$2];
  }

  /// 获取全部歌曲的播放统计。
  ///
  /// 返回：歌曲 ID -> （播放次数, 最近一次播放时间）。
  ///
  /// 数据来源：play_history 表。
  /// 只聚合表内存在的记录，
  /// 从未播放过的歌曲不在返回结果中。
  Future<Map<String, ({int playCount, int lastPlayedAt})>>
  getPlayStats() async {
    final db = await _database.database;

    final rows = await db.rawQuery('''
      SELECT
        song_id,
        COUNT(*) AS play_count,
        MAX(played_at) AS last_played_at
      FROM play_history
      GROUP BY song_id
    ''');

    return {
      for (final row in rows)
        row['song_id'] as String: (
          playCount: (row['play_count'] as int?) ?? 0,
          lastPlayedAt: (row['last_played_at'] as int?) ?? 0,
        ),
    };
  }

  /// 保存全部歌曲的排序结果。
  ///
  /// 与歌单的 reorderSongs 对应：
  /// 把 sort_order 按传入的 ID 顺序依次写入数据库，
  /// 退出页面、重新扫描后仍然保持该顺序。
  ///
  /// 已存在歌曲的 sortOrder 在重建 / 增量同步时会被保留，
  /// 因此这里写入的顺序可以长期生效。
  Future<void> reorderLibrarySongs(List<String> songIds) async {
    final db = await _database.database;

    await db.transaction((txn) async {
      for (var i = 0; i < songIds.length; i++) {
        await txn.update(
          'songs',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [songIds[i]],
        );
      }
    });
  }

  /// 读取全部歌曲的排序规则。
  ///
  /// 规则保存在 app_settings 表的 library_sort_rule 记录中。
  ///
  /// 没有记录时返回 null（页面显示为「默认顺序」）。
  Future<String?> getLibrarySortRule() async {
    final db = await _database.database;

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['library_sort_rule'],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return rows.first['value'] as String?;
  }

  /// 保存全部歌曲的排序规则。
  Future<void> saveLibrarySortRule(String ruleId) async {
    final db = await _database.database;

    await db.update(
      'app_settings',
      {'value': ruleId}, // 只更新 value 字段
      where: 'key = ?',
      whereArgs: ['library_sort_rule'],
    );
  }

  /// 一组歌曲中最大的 sort_order。
  int _maxSortOrder(List<SongModel> songs) {
    var maxSortOrder = 0;

    for (final song in songs) {
      if (song.sortOrder > maxSortOrder) {
        maxSortOrder = song.sortOrder;
      }
    }

    return maxSortOrder;
  }

  /// 根据 ID 获取歌曲。
  Future<SongModel?> getSongById(String id) {
    return _database.getSongById(id);
  }

  /// 清除歌曲封面路径与色板（缓存文件已删时调用）。
  Future<void> clearSongCoverPath(String id) async {
    final db = await _database.database;
    await db.update(
      'songs',
      {
        'cover_thumbnail_path': null,
        'palette_version': 0,
        'palette_primary': null,
        'palette_secondary': null,
        'palette_background': null,
        'palette_mesh_1': null,
        'palette_mesh_2': null,
        'palette_mesh_3': null,
        'palette_mesh_4': null,
        'palette_mesh_5': null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 回写时长（毫秒字符串）。远程曲首次播放后补全列表展示。
  Future<void> updateSongDuration({
    required String id,
    required String durationMs,
  }) {
    return _database.updateSongDuration(id: id, durationMs: durationMs);
  }
}

/// 增量同步音乐库的结果统计。
class MusicLibrarySyncResult {
  const MusicLibrarySyncResult({
    required this.total,
    required this.inserted,
    required this.updated,
    required this.removed,
    required this.unchanged,
  });

  /// 同步后音乐库的总歌曲数。
  final int total;

  /// 本次新增的歌曲数。
  final int inserted;

  /// 本次重新解析（文件有变更）的歌曲数。
  final int updated;

  /// 本次从音乐库移除的歌曲数。
  final int removed;

  /// 文件未变更、直接复用旧记录的歌曲数。
  final int unchanged;
}
