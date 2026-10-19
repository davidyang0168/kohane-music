
import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../models/song_model.dart';

/// 音乐库 SQLite 数据源。
///
/// 职责：
///
/// 只负责 songs 表的数据读写。
///
/// 不负责：
/// - 创建数据库
/// - 创建数据表
/// - 数据库版本管理
/// - 数据库迁移
///
/// 数据库结构统一由：
///
/// lib/app/core/database/app_database.dart
///
/// 管理。
class MusicDatabase {
  MusicDatabase._();

  static final MusicDatabase instance = MusicDatabase._();

  /// 获取数据库。
  Future<Database> get database {
    return AppDatabase.instance.database;
  }

  /// 删除全部歌曲。
  ///
  /// 用于重新扫描整个音乐库。
  Future<void> deleteAllSongs(DatabaseExecutor db) async {
    await db.delete('songs');
  }

  /// 批量插入歌曲。
  ///
  /// 使用 batch 可以减少大量歌曲插入时的 SQLite
  /// 调用次数。
  Future<void> insertSongs(
    DatabaseExecutor db,
    List<SongModel> songs,
  ) async {
    if (songs.isEmpty) {
      return;
    }

    final batch = db.batch();

    for (final song in songs) {
      batch.insert(
        'songs',
        song.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    await batch.commit(noResult: true);
  }

  /// 获取全部歌曲。
  Future<List<SongModel>> getAllSongs() async {
    final db = await database;

    final rows = await db.query(
      'songs',
      orderBy: 'modified_time DESC',
    );

    return rows.map(SongModel.fromMap).toList();
  }

  /// 根据歌曲 ID 获取歌曲。
  ///
  /// 返回：
  /// - 找到歌曲：SongModel
  /// - 找不到歌曲：null
  Future<SongModel?> getSongById(String id) async {
    final db = await database;

    final rows = await db.query(
      'songs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return SongModel.fromMap(rows.first);
  }

  /// 删除一首歌曲。
  ///
  /// 只删除 songs 表。关联表由 MusicRepository 在同一个事务里清理。
  Future<void> deleteSong(DatabaseExecutor db, String id) async {
    await db.delete('songs', where: 'id = ?', whereArgs: [id]);
  }

  /// 回写歌曲时长（毫秒字符串）。用于远程曲首次播放后补全。
  Future<void> updateSongDuration({
    required String id,
    required String durationMs,
  }) async {
    final db = await database;
    await db.update(
      'songs',
      {'duration': durationMs},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 回写歌词正文。
  Future<void> updateSongLyrics({
    required String id,
    required String lyrics,
  }) async {
    final db = await database;
    await db.update(
      'songs',
      {'lyrics': lyrics},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 深扫后回写远程曲元数据（仅更新传入的非空字段）。
  Future<void> updateSongRemoteMetadata({
    required String id,
    String? durationMs,
    String? title,
    String? artist,
    String? album,
    String? coverThumbnailPath,
    String? lyrics,
    Map<String, Object?>? paletteFields,
  }) async {
    final map = <String, Object?>{};
    if (durationMs != null && durationMs.isNotEmpty) {
      map['duration'] = durationMs;
    }
    if (title != null && title.isNotEmpty) {
      map['title'] = title;
    }
    if (artist != null && artist.isNotEmpty) {
      map['artist'] = artist;
    }
    if (album != null && album.isNotEmpty) {
      map['album'] = album;
    }
    if (coverThumbnailPath != null && coverThumbnailPath.isNotEmpty) {
      map['cover_thumbnail_path'] = coverThumbnailPath;
    }
    if (lyrics != null && lyrics.isNotEmpty) {
      map['lyrics'] = lyrics;
    }
    if (paletteFields != null && paletteFields.isNotEmpty) {
      map.addAll(paletteFields);
    }
    if (map.isEmpty) return;
    final db = await database;
    await db.update('songs', map, where: 'id = ?', whereArgs: [id]);
  }

  /// 按来源替换曲目：先删该 source 下全部，再批量插入。
  ///
  /// 不影响其他 source（含本地）。
  /// 会保留已有记录的 duration（若新值为 0/空）。
  Future<void> replaceSongsForSource({
    required String sourceId,
    required String sourceType,
    required List<SongModel> songs,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'songs',
        columns: ['id', 'duration', 'artist', 'album', 'lyrics', 'cover_thumbnail_path'],
        where: 'source_id = ? AND source_type = ?',
        whereArgs: [sourceId, sourceType],
      );
      final preserved = <String, Map<String, Object?>>{};
      for (final row in existingRows) {
        final id = row['id'] as String?;
        if (id == null) continue;
        preserved[id] = row;
      }

      final oldIds = preserved.keys.toSet();
      final newIds = {for (final s in songs) s.id};
      final removedIds = oldIds.difference(newIds).toList();

      await txn.delete(
        'songs',
        where: 'source_id = ? AND source_type = ?',
        whereArgs: [sourceId, sourceType],
      );

      // 清理收藏/歌单中指向已删除远程曲的引用
      if (removedIds.isNotEmpty) {
        const chunkSize = 200;
        for (var i = 0; i < removedIds.length; i += chunkSize) {
          final end = i + chunkSize > removedIds.length
              ? removedIds.length
              : i + chunkSize;
          final part = removedIds.sublist(i, end);
          final ph = List.filled(part.length, '?').join(',');
          await txn.rawDelete(
            'DELETE FROM favorite_songs WHERE song_id IN (' + ph + ')',
            part,
          );
          await txn.rawDelete(
            'DELETE FROM playlist_songs WHERE song_id IN (' + ph + ')',
            part,
          );
        }
      }

      if (songs.isEmpty) return;
      final batch = txn.batch();
      for (final song in songs) {
        final old = preserved[song.id];
        var map = song.toMap();
        if (old != null) {
          final oldDur = (old['duration'] as String?) ?? '0';
          final newDur = (map['duration'] as String?) ?? '0';
          final oldDurMs = int.tryParse(oldDur) ?? 0;
          final newDurMs = int.tryParse(newDur) ?? 0;
          if (oldDurMs > 0 && newDurMs <= 0) {
            map = Map<String, Object?>.from(map)..['duration'] = oldDur;
          }
          // 同步侧若无艺人/专辑，保留库中已有值
          if ((map['artist'] == null || (map['artist'] as String?)?.isEmpty == true) &&
              old['artist'] != null) {
            map = Map<String, Object?>.from(map)..['artist'] = old['artist'];
          }
          if ((map['album'] == null || (map['album'] as String?)?.isEmpty == true) &&
              old['album'] != null) {
            map = Map<String, Object?>.from(map)..['album'] = old['album'];
          }
          final oldLyrics = old['lyrics'] as String?;
          if ((map['lyrics'] == null || (map['lyrics'] as String?)?.isEmpty == true) &&
              oldLyrics != null &&
              oldLyrics.isNotEmpty) {
            map = Map<String, Object?>.from(map)..['lyrics'] = oldLyrics;
          }
          final oldCover = old['cover_thumbnail_path'] as String?;
          if ((map['cover_thumbnail_path'] == null ||
                  (map['cover_thumbnail_path'] as String?)?.isEmpty == true) &&
              oldCover != null &&
              oldCover.isNotEmpty) {
            map = Map<String, Object?>.from(map)
              ..['cover_thumbnail_path'] = oldCover;
          }
        }
        batch.insert(
          'songs',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }
}
