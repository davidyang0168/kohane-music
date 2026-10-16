import '../../../../../core/database/app_database.dart';

/// 某小时的听歌统计。
class HourListeningStat {
  HourListeningStat({
    required this.hour,
    required this.playCount,
    required this.listeningMs,
  });

  /// 0-23。
  final int hour;

  int playCount;

  int listeningMs;
}

/// 某一天的听歌统计。
class DayListeningStat {
  DayListeningStat({
    required this.date,
    required this.playCount,
    required this.listeningMs,
    required this.hours,
  });

  /// 当天 0 点的本地时间。
  final DateTime date;

  int playCount;

  int listeningMs;

  /// 24 个小时桶，下标即小时。
  final List<HourListeningStat> hours;

  bool get hasData => playCount > 0;
}

/// 听歌统计汇总。
class ListeningSummary {
  const ListeningSummary({
    required this.totalPlayCount,
    required this.totalListeningMs,
    required this.activeDays,
    required this.days,
  });

  /// 累计有效播放次数。
  final int totalPlayCount;

  /// 累计听歌时长（毫秒，按整曲时长估算）。
  final int totalListeningMs;

  /// 累计活跃天数（有播放记录的天数）。
  final int activeDays;

  /// 最近 7 天（今天往前共 7 天），每天 24 小时桶。
  final List<DayListeningStat> days;

  /// 最近 7 天总时长（毫秒）。
  int get weekListeningMs => days.fold(0, (sum, day) => sum + day.listeningMs);

  /// 最近 7 天播放次数。
  int get weekPlayCount => days.fold(0, (sum, day) => sum + day.playCount);

  /// 最近 7 天活跃天数。
  int get weekActiveDays => days.where((day) => day.hasData).length;

  /// 累计日均时长（毫秒，按活跃天平均）。
  int get averageDailyMs =>
      activeDays == 0 ? 0 : totalListeningMs ~/ activeDays;

  /// 最近 7 天最活跃的小时（0-23），无记录返回 null。
  int? get dominantHour {
    final totals = List.filled(24, 0);

    for (final day in days) {
      for (final hour in day.hours) {
        totals[hour.hour] += hour.listeningMs;
      }
    }

    var bestMs = 0;
    var bestHour = 0;

    for (var i = 0; i < 24; i++) {
      if (totals[i] > bestMs) {
        bestMs = totals[i];
        bestHour = i;
      }
    }

    return bestMs > 0 ? bestHour : null;
  }
}

/// 听歌统计数据源。
///
/// 只读取现有表：
/// - play_history（播放时间戳）
/// - songs.duration（歌曲时长）
class StatisticsRepository {
  /// 获取听歌统计汇总。
  Future<ListeningSummary> getSummary() async {
    final db = await AppDatabase.instance.database;

    // ============================================================
    // 1. 总量：累计次数 / 累计时长 / 活跃天数
    // ============================================================
    final totalRows = await db.rawQuery('''
      SELECT
        COUNT(*) AS play_count,
        IFNULL(SUM(CAST(s.duration AS INTEGER)), 0) AS total_ms,
        COUNT(DISTINCT date(h.played_at / 1000, 'unixepoch', 'localtime')) AS active_days
      FROM play_history h
      LEFT JOIN songs s ON s.id = h.song_id
    ''');

    final totalRow = totalRows.first;

    final totalPlayCount = (totalRow['play_count'] as int?) ?? 0;
    final totalListeningMs = (totalRow['total_ms'] as int?) ?? 0;
    final activeDays = (totalRow['active_days'] as int?) ?? 0;

    // ============================================================
    // 2. 最近 7 天逐条记录，在 Dart 侧分天 / 分时汇总
    //    （避免 SQLite 时区函数的坑，且数据量可控）
    // ============================================================
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(const Duration(days: 6));

    final rows = await db.rawQuery(
      '''
      SELECT
        h.played_at AS played_at,
        CAST(s.duration AS INTEGER) AS duration
      FROM play_history h
      LEFT JOIN songs s ON s.id = h.song_id
      WHERE h.played_at >= ?
      ORDER BY h.played_at ASC
    ''',
      [weekStart.millisecondsSinceEpoch],
    );

    // 初始化 7 天 x 24 小时空桶
    final days = List.generate(7, (index) {
      final date = weekStart.add(Duration(days: index));

      return DayListeningStat(
        date: date,
        playCount: 0,
        listeningMs: 0,
        hours: List.generate(
          24,
          (hour) => HourListeningStat(hour: hour, playCount: 0, listeningMs: 0),
        ),
      );
    });

    for (final row in rows) {
      final playedAt = (row['played_at'] as int?) ?? 0;
      final duration = (row['duration'] as int?) ?? 0;

      final playedDateTime = DateTime.fromMillisecondsSinceEpoch(playedAt);

      final dayIndex = DateTime(
        playedDateTime.year,
        playedDateTime.month,
        playedDateTime.day,
      ).difference(weekStart).inDays;

      if (dayIndex < 0 || dayIndex > 6) {
        continue;
      }

      final hourIndex = playedDateTime.hour;

      final day = days[dayIndex];

      day.playCount++;
      day.listeningMs += duration;

      final hour = day.hours[hourIndex];

      hour.playCount++;
      hour.listeningMs += duration;
    }

    return ListeningSummary(
      totalPlayCount: totalPlayCount,
      totalListeningMs: totalListeningMs,
      activeDays: activeDays,
      days: days,
    );
  }
}
