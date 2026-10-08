import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../models/favorite_model.dart';

/// 收藏 SQLite 数据源。
///
/// 职责：
///
/// 只负责 favorite_songs 表的数据读写。
///
/// 不负责：
/// - 创建数据库
/// - 创建数据表
/// - 数据库版本管理
/// - SongModel 查询
///
/// 数据库结构统一由：
///
/// lib/app/core/database/app_database.dart
///
/// 管理。
class FavoriteDatabase {
  FavoriteDatabase._();

  static final FavoriteDatabase instance = FavoriteDatabase._();

  /// 获取数据库。
  Future<Database> get database {
    return AppDatabase.instance.database;
  }

  /// 收藏歌曲。
  ///
  /// 如果歌曲已经收藏，则不会重复插入。
  Future<void> addFavorite(String songId) async {
    final db = await database;

    // 如果已经收藏，直接返回。
    final existing = await db.query(
      'favorite_songs',
      columns: ['song_id'],
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      return;
    }

    // 获取当前最大的收藏排序值。
    final result = await db.rawQuery('''
      SELECT MAX(sort_order) AS max_sort_order
      FROM favorite_songs
    ''');

    final maxSortOrder = result.first['max_sort_order'] as int?;

    await db.insert('favorite_songs', {
      'song_id': songId,
      'added_at': DateTime.now().millisecondsSinceEpoch,
      'sort_order': (maxSortOrder ?? -1) + 1,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// 取消收藏。
  Future<void> removeFavorite(String songId) async {
    final db = await database;

    await db.delete(
      'favorite_songs',
      where: 'song_id = ?',
      whereArgs: [songId],
    );
  }

  /// 判断歌曲是否已经收藏。
  Future<bool> isFavorite(String songId) async {
    final db = await database;

    final rows = await db.query(
      'favorite_songs',
      columns: ['song_id'],
      where: 'song_id = ?',
      whereArgs: [songId],
      limit: 1,
    );

    return rows.isNotEmpty;
  }

  /// 获取收藏数量。
  Future<int> getFavoriteCount() async {
    final db = await database;

    final result = await db.rawQuery('''
      SELECT COUNT(*) AS count
      FROM favorite_songs
    ''');

    return (result.first['count'] as int?) ?? 0;
  }

  /// 获取全部收藏关系。
  ///
  /// 默认：
  /// 最近收藏的歌曲排在最前面。
  Future<List<FavoriteModel>> getAllFavorites() async {
    final db = await database;

    final rows = await db.query('favorite_songs', orderBy: 'added_at DESC');

    return rows.map(FavoriteModel.fromMap).toList();
  }

  /// 删除已经不存在于 songs 表中的收藏关系。
  ///
  /// 防止歌曲从音乐库中删除后，
  /// favorite_songs 留下无效记录。
  Future<void> removeOrphanFavorites() async {
    final db = await database;

    await db.rawDelete('''
      DELETE FROM favorite_songs
      WHERE song_id NOT IN (
        SELECT id FROM songs
      )
    ''');
  }
}
