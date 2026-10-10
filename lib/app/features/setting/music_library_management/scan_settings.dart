import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';

/// 扫描设置。
///
/// 目前只负责「扫描目录列表」的持久化，
/// 存储在 app_settings 表中。
class ScanSettings {
  ScanSettings._();

  static const String _keyScanDirectories = 'scan_directories';

  /// 默认扫描目录。
  static const List<String> defaultDirectories = [
    '/storage/emulated/0/Music',
    '/storage/emulated/0/Download',
  ];

  /// 读取扫描目录列表。
  ///
  /// 从未设置过时返回 [defaultDirectories]。
  static Future<List<String>> getDirectories() async {
    final db = await AppDatabase.instance.database;

    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [_keyScanDirectories],
    );

    if (rows.isEmpty) {
      return List.of(defaultDirectories);
    }

    try {
      final decoded = jsonDecode(rows.first['value'] as String);

      if (decoded is! List) {
        return List.of(defaultDirectories);
      }

      return decoded.cast<String>();
    } catch (_) {
      return List.of(defaultDirectories);
    }
  }

  /// 保存扫描目录列表。
  static Future<void> saveDirectories(List<String> directories) async {
    final db = await AppDatabase.instance.database;

    await db.insert('app_settings', {
      'key': _keyScanDirectories,
      'value': jsonEncode(directories),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
