import '../../../../core/database/app_database.dart';
import '../../../settings/data/settings_database.dart';
import '../../../songs/data/models/song_model.dart';

/// 首页系统歌单的数据仓库。
///
/// 负责：
/// - 首页轮播卡片规则
/// - 首页规则数量
/// - 最近播放
/// - 最近添加
/// - 最多播放
/// - 最少播放
/// - 智能推荐
/// - 今日雷达
/// - 常听精选
class HomeRepository {
  HomeRepository({AppDatabase? database, SettingsDatabase? settingsDatabase})
    : _appDatabase = database ?? AppDatabase.instance,
      _settingsDatabase = settingsDatabase ?? SettingsDatabase();

  final AppDatabase _appDatabase;

  /// app_settings 数据库操作。
  ///
  /// HomeRepository 不直接操作 app_settings 表。
  final SettingsDatabase _settingsDatabase;

  /// 默认规则改为「智能推荐」。
  static const String defaultRule = 'smartRecommend';

  static const int defaultCount = 20;

  static const Map<String, String> ruleKeys = {
    '智能推荐': 'smartRecommend',
    '最近播放': 'recentPlayed',
    '最近添加': 'recentAdded',
    '最多播放': 'mostPlayed',
    '最少播放': 'leastPlayed',
  };

  static const Map<String, String> ruleLabels = {
    'smartRecommend': '智能推荐',
    'recentPlayed': '最近播放',
    'recentAdded': '最近添加',
    'mostPlayed': '最多播放',
    'leastPlayed': '最少播放',
  };

  static const Map<String, String> modeSettingKeys = {
    'shuffle': 'home_roaming_rule_shuffle',
    'loop': 'home_roaming_rule_loop',
    'sequence': 'home_roaming_rule_sequence',
  };

  static const Map<String, String> countSettingKeys = {
    'smartRecommend': 'home_count_smartRecommend',
    'recentPlayed': 'home_count_recentPlayed',
    'recentAdded': 'home_count_recentAdded',
    'mostPlayed': 'home_count_mostPlayed',
    'leastPlayed': 'home_count_leastPlayed',
  };

  /// 获取某张首页轮播卡片当前规则。
  Future<String> getModeRule(String modeType) async {
    final key = modeSettingKeys[modeType];

    if (key == null) {
      return ruleLabels[defaultRule]!;
    }

    // app_settings 统一交给 SettingsDatabase。
    final value = await _settingsDatabase.getSetting(key);

    // 数据库中没有配置，使用默认规则「智能推荐」。
    if (value == null) {
      return ruleLabels[defaultRule]!;
    }

    // 数据库保存的是内部 key，
    // 转换成页面需要显示的中文名称。
    final label = ruleLabels[value];

    if (label == null) {
      return ruleLabels[defaultRule]!;
    }

    return label;
  }

  /// 保存某张首页轮播卡片当前规则。
  Future<void> setModeRule(String modeType, String rule) async {
    final key = modeSettingKeys[modeType];

    if (key == null) {
      return;
    }

    // 根据页面显示名称找到数据库内部 key。
    final ruleKey = ruleKeys[rule];

    if (ruleKey == null) {
      return;
    }

    // app_settings 统一交给 SettingsDatabase。
    await _settingsDatabase.setSetting(key: key, value: ruleKey);
  }

  /// 获取某个规则的歌曲数量。
  Future<int> getRuleCount(String rule) async {
    final key = countSettingKeys[rule];

    if (key == null) {
      return defaultCount;
    }

    // app_settings。
    final value = await _settingsDatabase.getSetting(key);

    final count = int.tryParse(value ?? '');

    if (count == null || count <= 0) {
      return defaultCount;
    }

    return count;
  }

  /// 根据首页卡片当前规则生成播放列表。
  Future<List<SongModel>> getRoamingSongs(String rule) async {
    switch (rule) {
      case 'smartRecommend':
        return getSmartRecommend(await getRuleCount(rule));

      case 'recentPlayed':
        return getRecentPlayed(await getRuleCount(rule));

      case 'recentAdded':
        return getRecentAdded(await getRuleCount(rule));

      case 'mostPlayed':
        return getMostPlayed(await getRuleCount(rule));

      case 'leastPlayed':
        return getLeastPlayed(await getRuleCount(rule));

      default:
        return getSmartRecommend(await getRuleCount('smartRecommend'));
    }
  }

  /// 智能推荐。
  ///
  /// 规则：
  /// 1. 使用当前本地时间的小时作为基准。
  /// 2. 初始窗口：当前小时 00 分 ~ 59 分（例如 16:15 → 16:00–16:59）。
  /// 3. 在过去 90 天内，取该时间窗口的播放记录，按歌曲去重，
  ///    以该歌曲在窗口内最近一次播放时间倒序排序。
  /// 4. 若去重后不足 [count] 首，扩大窗口：
  ///    - 第 2 次：(H-1):00 ~ (H+1):59（跨度约 3 小时）
  ///    - 第 3 次：(H-2):00 ~ (H+2):59（跨度约 5 小时）
  ///    最多扩大 3 次（含初始），最终跨度 5 小时。
  /// 5. 时间窗口仍不足时，依次从以下规则补齐（全程去重）：
  ///    - 最近添加
  ///    - 最近播放
  ///    - 最多播放
  /// 6. 跨午夜时小时按 24 取模（例如 1 点第 3 次窗口含 23、0、1、2、3 点）。
  Future<List<SongModel>> getSmartRecommend(int count) async {
    if (count <= 0) {
      return const [];
    }

    final now = DateTime.now();
    final currentHour = now.hour;

    // 过去 90 天起点（毫秒时间戳）。
    final since = now.subtract(const Duration(days: 90)).millisecondsSinceEpoch;

    // ------------------------------------------------------------
    // 1. 按时间窗口取歌（最多扩展 3 次）
    // ------------------------------------------------------------

    List<SongModel> songs = const [];

    for (var expansion = 0; expansion <= 2; expansion++) {
      final hours = _hoursInWindow(currentHour, expansion);

      songs = await _querySongsByHours(
        hours: hours,
        sinceMs: since,
        limit: count,
      );

      if (songs.length >= count) {
        return songs;
      }
    }

    // ------------------------------------------------------------
    // 2. 时间窗口不足时，依次用「最近添加 → 最近播放 → 最多播放」补齐
    // ------------------------------------------------------------

    final existingIds = songs.map((song) => song.id).toSet();
    final result = List<SongModel>.from(songs);

    Future<void> fillFrom(Future<List<SongModel>> Function(int) fetcher) async {
      if (result.length >= count) {
        return;
      }

      // 多取一些，避免与已有结果重复后仍不够。
      final remaining = count - result.length;
      final candidates = await fetcher(remaining + existingIds.length);

      for (final song in candidates) {
        if (result.length >= count) {
          break;
        }

        if (existingIds.add(song.id)) {
          result.add(song);
        }
      }
    }

    await fillFrom(getRecentAdded);
    await fillFrom(getRecentPlayed);
    await fillFrom(getMostPlayed);

    return result;
  }

  /// 根据当前小时与扩展级数，得到需要匹配的小时列表（0–23）。
  ///
  /// expansion=0 → [H]
  /// expansion=1 → [H-1, H, H+1]
  /// expansion=2 → [H-2, H-1, H, H+1, H+2]
  List<int> _hoursInWindow(int currentHour, int expansion) {
    final hours = <int>{};

    for (var i = -expansion; i <= expansion; i++) {
      hours.add((currentHour + i + 24) % 24);
    }

    return hours.toList()..sort();
  }

  /// 在指定小时集合内查询过去播放记录，按最近一次播放时间倒序去重取 [limit] 首。
  Future<List<SongModel>> _querySongsByHours({
    required List<int> hours,
    required int sinceMs,
    required int limit,
  }) async {
    if (hours.isEmpty || limit <= 0) {
      return const [];
    }

    final db = await _appDatabase.database;

    final hourPlaceholders = List.filled(hours.length, '?').join(',');

    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM songs s
      INNER JOIN (
        SELECT
          song_id,
          MAX(played_at) AS last_played_at,
          MAX(id) AS last_history_id
        FROM play_history
        WHERE played_at >= ?
          AND CAST(
            strftime('%H', played_at / 1000, 'unixepoch', 'localtime')
            AS INTEGER
          ) IN ($hourPlaceholders)
        GROUP BY song_id
      ) h ON h.song_id = s.id
      ORDER BY h.last_played_at DESC, h.last_history_id DESC
      LIMIT ?
      ''',
      [sinceMs, ...hours, limit],
    );

    return rows.map((row) => SongModel.fromMap(row)).toList();
  }

  /// 最近播放：取最后 N 首不同歌曲。
  ///
  /// 同一首歌曲可能存在多条 play_history。
  ///
  /// 这里按照：
  /// 1. 每首歌曲最后一次播放时间
  /// 2. play_history.id
  ///
  /// 排序后去重。
  Future<List<SongModel>> getRecentPlayed(int count) async {
    final db = await _appDatabase.database;

    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM songs s
      INNER JOIN (
        SELECT
          song_id,
          MAX(played_at) AS last_played_at,
          MAX(id) AS last_history_id
        FROM play_history
        GROUP BY song_id
      ) h ON h.song_id = s.id
      ORDER BY h.last_played_at DESC, h.last_history_id DESC
      LIMIT ?
      ''',
      [count],
    );

    return rows.map((row) => SongModel.fromMap(row)).toList();
  }

  /// 最近添加：当前歌曲表中按 modified_time 倒序取 N 首。
  ///
  /// 当前项目没有单独的 added_time 字段，因此使用现有
  /// modified_time 作为“最近添加”的时间依据。
  Future<List<SongModel>> getRecentAdded(int count) async {
    final db = await _appDatabase.database;

    final rows = await db.query(
      'songs',
      orderBy: 'modified_time DESC, id DESC',
      limit: count,
    );

    return rows.map((row) => SongModel.fromMap(row)).toList();
  }

  /// 最多播放：按 play_hourly_stats 汇总总播放次数。
  ///
  /// 每首歌曲在统计结果中只有一条，因此天然去重。
  Future<List<SongModel>> getMostPlayed(int count) async {
    final db = await _appDatabase.database;

    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM songs s
      INNER JOIN (
        SELECT song_id, SUM(hourly_count) AS total_count
        FROM play_hourly_stats
        GROUP BY song_id
      ) stats ON stats.song_id = s.id
      ORDER BY stats.total_count DESC, s.modified_time DESC, s.id DESC
      LIMIT ?
      ''',
      [count],
    );

    return rows.map((row) => SongModel.fromMap(row)).toList();
  }

  /// 最少播放：包含从未播放过的歌曲。
  ///
  /// 没有 play_hourly_stats 记录的歌曲视为 0 次播放。
  ///
  /// 每首歌曲只有一条结果，因此天然去重。
  Future<List<SongModel>> getLeastPlayed(int count) async {
    final db = await _appDatabase.database;

    final rows = await db.rawQuery(
      '''
      SELECT s.*,
             COALESCE(stats.total_count, 0) AS total_count
      FROM songs s
      LEFT JOIN (
        SELECT song_id, SUM(hourly_count) AS total_count
        FROM play_hourly_stats
        GROUP BY song_id
      ) stats ON stats.song_id = s.id
      ORDER BY total_count ASC, s.modified_time DESC, s.id DESC
      LIMIT ?
      ''',
      [count],
    );

    return rows.map((row) => SongModel.fromMap(row)).toList();
  }

  /// 今日雷达。
  ///
  /// 规则：
  /// 1. 从 app_settings 读取 today_radar_count，决定获取歌曲数量。
  /// 2. 如果没有配置或配置无效，默认获取 20 首。
  /// 3. 优先选择最近 7 天没有有效播放记录的歌曲，并随机选择。
  /// 4. 如果不足配置数量，再从最近添加的歌曲中补齐。
  /// 5. 最近 7 天未播放的歌曲显示“近期未播放，换点新鲜感”。
  /// 6. 从最近添加歌曲中补齐的歌曲显示“最近添加，来听听新歌”。
  /// 7. 首页最多展示 3 首，但这里返回完整数量。
  Future<List<HomeRadarItem>> getTodayRadar() async {
    final db = await _appDatabase.database;

    const settingKey = 'today_radar_count';

    const defaultCount = 20;

    // ------------------------------------------------------------
    // 1. 获取今日雷达歌曲数量
    // ------------------------------------------------------------

    final settingValue = await _settingsDatabase.getSetting(settingKey);

    final configuredCount = int.tryParse(settingValue ?? '') ?? defaultCount;

    final count = configuredCount > 0 ? configuredCount : defaultCount;

    // ------------------------------------------------------------
    // 2. 查询最近 7 天没有播放记录的歌曲
    // ------------------------------------------------------------

    final since = DateTime.now()
        .subtract(const Duration(days: 7))
        .millisecondsSinceEpoch;

    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM songs s
      WHERE NOT EXISTS (
        SELECT 1
        FROM play_history h
        WHERE h.song_id = s.id
          AND h.played_at >= ?
      )
      ORDER BY RANDOM()
      LIMIT ?
      ''',
      [since, count],
    );

    final songs = <SongModel>[];

    // 记录每首歌曲对应的推荐理由。
    final reasons = <String, String>{};

    for (final row in rows) {
      final song = SongModel.fromMap(row);

      songs.add(song);

      reasons[song.id] = '近期未播放，换点新鲜感';
    }

    // ------------------------------------------------------------
    // 3. 不足数量时，从最近添加的歌曲中补齐
    // ------------------------------------------------------------

    if (songs.length < count) {
      final existingIds = songs.map((song) => song.id).toSet();

      final remaining = count - songs.length;

      final fallbackRows = await db.query(
        'songs',
        orderBy: 'modified_time DESC, id DESC',
        limit: remaining + count,
      );

      for (final row in fallbackRows) {
        if (songs.length >= count) {
          break;
        }

        final song = SongModel.fromMap(row);

        // 防止与前面的“最近 7 天未播放”结果重复。
        if (existingIds.add(song.id)) {
          songs.add(song);

          reasons[song.id] = '最近添加，来听听新歌';
        }
      }
    }

    // ------------------------------------------------------------
    // 4. 转换成 HomeRadarItem
    // ------------------------------------------------------------

    return songs.map((song) {
      return HomeRadarItem(song: song, reason: reasons[song.id] ?? '今日为你推荐');
    }).toList();
  }

  /// 常听精选。
  ///
  /// 先取最近 30 次有效播放。
  /// 如果不同歌曲不足 6 首，再取 31~60、61~90……，
  /// 直到凑够 6 首或者播放历史已经没有更多记录。
  /// 最后按这些历史记录中的出现次数倒序取前 6 首。
  ///
  /// counts 使用 song_id 作为 key，因此最终结果天然不会重复。
  Future<List<HomeFavoriteItem>> getFrequentlyListened() async {
    final db = await _appDatabase.database;

    const batchSize = 30;

    const targetCount = 6;

    var offset = 0;

    final counts = <String, int>{};

    final lastPlayedAt = <String, int>{};

    while (counts.length < targetCount) {
      final rows = await db.query(
        'play_history',
        columns: ['id', 'song_id', 'played_at'],
        orderBy: 'played_at DESC, id DESC',
        limit: batchSize,
        offset: offset,
      );

      if (rows.isEmpty) {
        break;
      }

      for (final row in rows) {
        final songId = row['song_id'] as String;

        final playedAt = (row['played_at'] as num).toInt();

        counts[songId] = (counts[songId] ?? 0) + 1;

        lastPlayedAt[songId] = maxInt(lastPlayedAt[songId] ?? 0, playedAt);
      }

      if (rows.length < batchSize) {
        break;
      }

      offset += batchSize;
    }

    if (counts.isEmpty) {
      return const [];
    }

    final ids = counts.keys.toList();

    final placeholders = List.filled(ids.length, '?').join(',');

    final songRows = await db.rawQuery(
      'SELECT * FROM songs WHERE id IN ($placeholders)',
      ids,
    );

    final songs = <String, SongModel>{
      for (final row in songRows) row['id'] as String: SongModel.fromMap(row),
    };

    final items = counts.entries
        .where((entry) => songs.containsKey(entry.key))
        .map((entry) {
          return HomeFavoriteItem(
            song: songs[entry.key]!,
            playCount: entry.value,
            lastPlayedAt: lastPlayedAt[entry.key] ?? 0,
          );
        })
        .toList();

    items.sort((a, b) {
      final countCompare = b.playCount.compareTo(a.playCount);

      if (countCompare != 0) {
        return countCompare;
      }

      return b.lastPlayedAt.compareTo(a.lastPlayedAt);
    });

    return items.take(targetCount).toList();
  }

  static int maxInt(int a, int b) {
    return a > b ? a : b;
  }
}

/// 今日雷达的一首歌曲及推荐理由。
class HomeRadarItem {
  const HomeRadarItem({required this.song, required this.reason});

  final SongModel song;

  final String reason;
}

/// 常听精选的一首歌曲及播放统计。
class HomeFavoriteItem {
  const HomeFavoriteItem({
    required this.song,
    required this.playCount,
    required this.lastPlayedAt,
  });

  final SongModel song;

  final int playCount;

  final int lastPlayedAt;
}
