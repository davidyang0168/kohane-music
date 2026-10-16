import 'dart:convert';

import '../../../../../core/database/app_database.dart';
import '../../../data/settings_database.dart';

/// 扫描设置。
///
/// 目录列表与最小文件大小等扫描相关配置。
/// 默认值由 [AppDatabase] 写入；修改走 [SettingsDatabase]。
class ScanSettings {
  ScanSettings._();

  static const String _keyScanDirectories = 'scan_directories';
  static const String _keyMinFileSizeKb = 'scan_min_file_size_kb';

  /// 默认扫描目录。
  static const List<String> defaultDirectories = [
    '/storage/emulated/0/Music',
    '/storage/emulated/0/Download',
  ];

  /// 默认最小文件大小（KB）。小于该值的文件扫描时跳过。
  static const int defaultMinFileSizeKb = 100;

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
    await SettingsDatabase().updateSettingValue(
      key: _keyScanDirectories,
      value: jsonEncode(directories),
    );
  }

  /// 读取扫描最小文件大小（KB）。
  ///
  /// 0 表示不限制；非法值回退 [defaultMinFileSizeKb]。
  /// 旧库若缺少记录，会按默认值补一条（与 AppDatabase 描述一致）。
  static Future<int> getMinFileSizeKb() async {
    final db = SettingsDatabase();
    final raw = await db.getSetting(_keyMinFileSizeKb);
    if (raw == null || raw.isEmpty) {
      await db.setSetting(
        key: _keyMinFileSizeKb,
        value: '$defaultMinFileSizeKb',
        shortDescription: '扫描最小文件大小',
        fullDescription:
            '扫描时跳过小于该大小的音频文件，单位 KB。默认 100；填 0 表示不限制。',
      );
      return defaultMinFileSizeKb;
    }
    final value = int.tryParse(raw);
    if (value == null || value < 0) {
      return defaultMinFileSizeKb;
    }
    return value;
  }

  /// 保存扫描最小文件大小（KB）。
  static Future<void> saveMinFileSizeKb(int kb) async {
    final value = kb < 0 ? 0 : kb;
    // 先确保记录存在（兼容未跑过默认插入的旧库）。
    await getMinFileSizeKb();
    await SettingsDatabase().updateSettingValue(
      key: _keyMinFileSizeKb,
      value: '$value',
    );
  }

  /// 转为扫描器使用的字节数。
  static Future<int> getMinFileSizeBytes() async {
    final kb = await getMinFileSizeKb();
    return kb * 1024;
  }
}
