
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
}
