import '../../../core/database/app_database.dart';

/// app_settings 数据库操作。
///
/// 所有配置相关读写统一从这里处理。
///
/// 例如：
/// - 首页轮播规则
/// - 首页歌曲数量
/// - 今日雷达数量
/// - 其他页面配置
class SettingsDatabase {
  SettingsDatabase({AppDatabase? database})
    : _appDatabase = database ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  /// 获取配置值。
  Future<String?> getSetting(String key) async {
    final db = await _appDatabase.database;

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return rows.first['value']?.toString();
  }

  /// 保存配置值。
  ///
  /// 如果存在：
  /// update
  ///
  /// 如果不存在：
  /// insert
  Future<void> setSetting({
    required String key,
    required String value,
    String? shortDescription,
    String? fullDescription,
  }) async {
    final db = await _appDatabase.database;

    final updateData = <String, dynamic>{
      'value': value,
      // ignore: use_null_aware_elements
      if (shortDescription != null) 'short_description': shortDescription,
      // ignore: use_null_aware_elements
      if (fullDescription != null) 'full_description': fullDescription,
    };

    final count = await db.update(
      'app_settings',
      updateData,
      where: 'key = ?',
      whereArgs: [key],
    );

    if (count == 0) {
      if (shortDescription == null || fullDescription == null) {
        throw ArgumentError('新增配置 [$key] 必须提供描述信息');
      }

      await db.insert('app_settings', {
        'key': key,
        'value': value,
        'short_description': shortDescription,
        'full_description': fullDescription,
      });
    }
  }

  /// 删除配置。
  Future<void> deleteSetting(String key) async {
    final db = await _appDatabase.database;

    await db.delete('app_settings', where: 'key = ?', whereArgs: [key]);
  }
}
