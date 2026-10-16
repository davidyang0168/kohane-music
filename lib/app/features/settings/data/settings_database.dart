import 'dart:convert';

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

  /// 获取 JSON 配置值。
  ///
  /// key 不存在时返回 null；
  /// 存储内容不是合法 JSON 对象时同样返回 null（按未配置处理，
  /// 避免一处脏数据导致整个读取流程崩溃）。
  Future<Map<String, dynamic>?> getSettingJson(String key) async {
    final raw = await getSetting(key);

    if (raw == null) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  /// 一次性获取多个 JSON 配置值。
  ///
  /// 返回 key 到 JSON 对象的映射；
  /// 不存在的 key、以及内容不是合法 JSON 的 key 不会出现在结果中。
  ///
  /// 例如：
  /// final values = await db.getSettingsJson(['lyric_style_config', 'x']);
  /// final lyric = values['lyric_style_config'];
  Future<Map<String, Map<String, dynamic>>> getSettingsJson(
    List<String> keys,
  ) async {
    final result = <String, Map<String, dynamic>>{};

    for (final key in keys) {
      final value = await getSettingJson(key);

      if (value != null) {
        result[key] = value;
      }
    }

    return result;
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

  /// 保存 JSON 配置值。
  ///
  /// value 会被 jsonEncode 成字符串后写入 [setSetting]，
  /// 描述信息规则与 [setSetting] 一致（新增条目必须提供描述）。
  Future<void> setSettingJson({
    required String key,
    required Map<String, dynamic> value,
    String? shortDescription,
    String? fullDescription,
  }) {
    return setSetting(
      key: key,
      value: jsonEncode(value),
      shortDescription: shortDescription,
      fullDescription: fullDescription,
    );
  }

  /// 只更新已存在配置的 value（不 insert）。
  ///
  /// 记录的初始化统一由 AppDatabase 负责
  /// （新装 onCreate / 升级 onUpgrade），
  /// 到调用本方法时记录必然已存在。
  /// 若记录不存在，本次更新静默无效——这是有意行为，
  /// 用于发现"忘记在 AppDatabase 初始化"的配置项。
  Future<void> updateSettingValue({
    required String key,
    required String value,
  }) async {
    final db = await _appDatabase.database;

    await db.update(
      'app_settings',
      {'value': value},
      where: 'key = ?',
      whereArgs: [key],
    );
  }

  /// 只更新已存在配置的 JSON value（不 insert）。
  ///
  /// 规则与 [updateSettingValue] 一致。
  Future<void> updateSettingJson({
    required String key,
    required Map<String, dynamic> value,
  }) {
    return updateSettingValue(key: key, value: jsonEncode(value));
  }

  /// 删除配置。
  Future<void> deleteSetting(String key) async {
    final db = await _appDatabase.database;

    await db.delete('app_settings', where: 'key = ?', whereArgs: [key]);
  }
}
