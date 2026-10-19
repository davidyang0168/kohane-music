import 'package:sqflite/sqflite.dart';

import '../../../../../core/database/app_database.dart';
import '../models/media_source_model.dart';

/// 媒体来源配置表数据源。
///
/// 只负责 media_sources 表读写；建表与迁移由 AppDatabase 管理。
class MediaSourceDatabase {
  MediaSourceDatabase._();

  static final MediaSourceDatabase instance = MediaSourceDatabase._();

  Future<Database> get database => AppDatabase.instance.database;

  Future<List<MediaSourceModel>> getAll() async {
    final db = await database;
    final rows = await db.query(
      'media_sources',
      orderBy: 'created_at ASC',
    );
    return rows.map(MediaSourceModel.fromMap).toList();
  }

  Future<List<MediaSourceModel>> getEnabled() async {
    final db = await database;
    final rows = await db.query(
      'media_sources',
      where: 'enabled = ?',
      whereArgs: [1],
      orderBy: 'created_at ASC',
    );
    return rows.map(MediaSourceModel.fromMap).toList();
  }

  Future<MediaSourceModel?> getById(String id) async {
    final db = await database;
    final rows = await db.query(
      'media_sources',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MediaSourceModel.fromMap(rows.first);
  }

  Future<void> insert(MediaSourceModel source) async {
    final db = await database;
    await db.insert(
      'media_sources',
      source.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> update(MediaSourceModel source) async {
    final db = await database;
    await db.update(
      'media_sources',
      source.toMap(),
      where: 'id = ?',
      whereArgs: [source.id],
    );
  }

  Future<void> delete(String id) async {
    final db = await database;
    await db.delete(
      'media_sources',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
