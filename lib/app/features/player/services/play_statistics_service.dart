import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';

/// 播放统计服务。
///
/// 职责：
///
/// 1. 管理播放统计阈值
/// 2. 保存播放历史
/// 3. 按小时聚合播放次数
///
/// 注意：
///
/// 这里记录的是“有效播放次数”，
/// 而不是每一次 positionStream 回调。
class PlayStatisticsService {
  PlayStatisticsService({AppDatabase? database})
    : _appDatabase = database ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  // =================================================================
  // 常量
  // =================================================================

  /// 播放统计阈值的设置 Key。
  static const String thresholdKey = 'play_count_threshold';

  /// 默认播放统计阈值。
  ///
  /// 0.5 = 50%
  static const double defaultThreshold = 0.5;

  // =================================================================
  // 播放阈值
  // =================================================================

  /// 获取当前播放统计阈值。
  ///
  /// 返回值范围：
  ///
  /// 0.0 ~ 1.0
  ///
  /// 例如：
  ///
  /// 0.5 = 50%
  /// 0.3 = 30%
  /// 0.8 = 80%
  Future<double> getThreshold() async {
    final db = await _appDatabase.database;

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [thresholdKey],
      limit: 1,
    );

    if (rows.isEmpty) {
      return defaultThreshold;
    }

    final value = double.tryParse(rows.first['value']?.toString() ?? '');

    if (value == null) {
      return defaultThreshold;
    }

    // 防止数据库中的配置异常。
    if (value < 0.0 || value > 1.0) {
      return defaultThreshold;
    }

    return value;
  }

  /// 设置播放统计阈值。
  ///
  /// [threshold]
  ///
  /// 必须在 0.0 ~ 1.0 之间。
  ///
  /// 例如：
  ///
  /// 50%：
  /// setThreshold(0.5)
  ///
  /// 30%：
  /// setThreshold(0.3)
  ///
  /// 80%：
  /// setThreshold(0.8)
  Future<void> setThreshold(double threshold) async {
    if (threshold < 0.0 || threshold > 1.0) {
      throw RangeError.value(
        threshold,
        'threshold',
        'Threshold must be between 0.0 and 1.0',
      );
    }

    final db = await _appDatabase.database;

    await db.insert('app_settings', {
      'key': thresholdKey,
      'value': threshold.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // =================================================================
  // 播放统计
  // =================================================================

  /// 判断当前播放位置是否已经达到统计阈值。
  Future<bool> hasReachedThreshold({
    required int positionMs,
    required int durationMs,
  }) async {
    if (positionMs <= 0 || durationMs <= 0) {
      return false;
    }

    final threshold = await getThreshold();

    final progress = positionMs / durationMs;

    return progress >= threshold;
  }

  /// 记录一次有效播放。
  ///
  /// 一次有效播放会同时写入两个地方：
  ///
  /// 1. play_history：保存这一次播放事件，保留播放时间线。
  /// 2. play_hourly_stats：按小时聚合播放次数。
  ///
  /// 两张表必须使用同一个事务，避免一张表写成功、另一张表写失败。
  ///
  /// [songId]
  ///
  /// 当前歌曲 ID。
  Future<void> recordPlay(String songId) async {
    if (songId.trim().isEmpty) {
      return;
    }

    final db = await _appDatabase.database;

    final now = DateTime.now();
    final hour = DateTime(now.year, now.month, now.day, now.hour);
    final hourTimestamp = hour.millisecondsSinceEpoch;
    final nowTimestamp = now.millisecondsSinceEpoch;

    await db.transaction((txn) async {
      // 保存这一次有效播放事件。
      await txn.insert('play_history', {
        'song_id': songId,
        'played_at': nowTimestamp,
      });

      // 同时更新小时聚合统计。
      await txn.execute(
        '''
        INSERT INTO play_hourly_stats (
          song_id,
          hour_timestamp,
          hourly_count,
          last_played_at
        )
        VALUES (?, ?, 1, ?)
        ON CONFLICT(song_id, hour_timestamp)
        DO UPDATE SET
          hourly_count = hourly_count + 1,
          last_played_at = excluded.last_played_at
        ''',
        [songId, hourTimestamp, nowTimestamp],
      );
    });
  }

  // =================================================================
  // 查询统计
  // =================================================================

  /// 获取某首歌曲的总播放次数。
  Future<int> getTotalPlayCount(String songId) async {
    final db = await _appDatabase.database;

    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(hourly_count), 0) AS total_count
      FROM play_hourly_stats
      WHERE song_id = ?
      ''',
      [songId],
    );

    if (rows.isEmpty) {
      return 0;
    }

    return (rows.first['total_count'] as num?)?.toInt() ?? 0;
  }

  /// 获取某首歌曲的播放统计。
  ///
  /// 返回原始 SQLite 数据。
  Future<List<Map<String, Object?>>> getSongHourlyStats(String songId) async {
    final db = await _appDatabase.database;

    return db.query(
      'play_hourly_stats',
      where: 'song_id = ?',
      whereArgs: [songId],
      orderBy: 'hour_timestamp ASC',
    );
  }
}
