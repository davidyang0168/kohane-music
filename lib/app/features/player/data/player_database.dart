import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../songs/data/models/song_source.dart';
import '../../setting/data/settings_database.dart';
import '../models/playback_state.dart';
import '../models/play_mode.dart';

/// 播放器本地数据库。
///
/// 只负责播放器相关的 SQLite 数据。
///
/// 表：
///
/// playback_state
///     保存播放器当前状态
///
/// playback_queue
///     保存当前播放队列
///
/// 播放模式本身保存在 app_settings 表（key = 'play_mode'），
/// 因为这个 key 的生命周期和 playback_state 不一样：
///
/// playback_state 行只在第一次 replaceQueue 之后才存在，
/// 而用户可能在尚未播放任何歌曲时就已经切换过播放模式。
///
/// app_settings 表的读写统一通过 SettingsDatabase 完成。
class PlayerDatabase {
  PlayerDatabase._();

  static final PlayerDatabase instance = PlayerDatabase._();

  Future<Database> get database {
    return AppDatabase.instance.database;
  }

  /// app_settings 表统一操作入口。
  final SettingsDatabase _settings = SettingsDatabase();

  /// 保存一个新的播放队列。
  ///
  /// 这个方法会：
  ///
  /// 1. 删除旧 Queue
  /// 2. 写入新 Queue
  /// 3. 保存播放器当前状态
  ///
  /// 三个操作必须放在同一个事务中。
  Future<void> replaceQueue({
    required List<String> songIds,
    required int currentIndex,
    required int positionMs,
    required bool isPlaying,
    required SongSource source,
  }) async {
    final db = await database;

    await db.transaction((txn) async {
      /// 新的播放请求来了，旧 Queue 整体失效。
      await txn.delete('playback_queue');

      /// 写入新的 Queue。
      for (var i = 0; i < songIds.length; i++) {
        await txn.insert('playback_queue', {
          'queue_index': i,
          'song_id': songIds[i],
        });
      }

      /// 播放器状态只有一条记录。
      await txn.insert('playback_state', {
        'id': 1,
        'current_song_id': songIds[currentIndex],
        'current_index': currentIndex,
        'position_ms': positionMs,
        'is_playing': isPlaying ? 1 : 0,
        ...source.toMap(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// 更新当前播放歌曲。
  ///
  /// Queue 本身不发生变化。
  Future<void> updateCurrentIndex({
    required int currentIndex,
    required int positionMs,
    required bool isPlaying,
  }) async {
    final db = await database;

    final queue = await getQueue();

    if (queue.isEmpty || currentIndex < 0 || currentIndex >= queue.length) {
      return;
    }

    await db.update(
      'playback_state',
      {
        'current_song_id': queue[currentIndex],
        'current_index': currentIndex,
        'position_ms': positionMs,
        'is_playing': isPlaying ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  /// 更新播放进度。
  ///
  /// 这个方法不要每秒写一次 SQLite。
  /// 建议在暂停、切歌、退出页面等关键时机调用。
  Future<void> updatePosition({
    required int positionMs,
    required bool isPlaying,
  }) async {
    final db = await database;

    await db.update(
      'playback_state',
      {
        'position_ms': positionMs,
        'is_playing': isPlaying ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  /// 获取当前播放队列。
  Future<List<String>> getQueue() async {
    final db = await database;

    final rows = await db.query('playback_queue', orderBy: 'queue_index ASC');

    return rows.map((row) => row['song_id'] as String).toList();
  }

  /// 恢复完整播放器状态。
  Future<PlaybackState?> restoreState() async {
    final db = await database;

    final stateRows = await db.query(
      'playback_state',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    if (stateRows.isEmpty) {
      return null;
    }

    final state = stateRows.first;

    final queue = await getQueue();

    if (queue.isEmpty) {
      return null;
    }

    final currentIndex = state['current_index'] as int;

    /// 防止数据库数据异常导致数组越界。
    if (currentIndex < 0 || currentIndex >= queue.length) {
      return null;
    }

    return PlaybackState(
      queue: queue,
      currentIndex: currentIndex,
      positionMs: state['position_ms'] as int,
      isPlaying: (state['is_playing'] as int) == 1,
      source: SongSource(
        type: SongSourceType.values.firstWhere(
          (e) => e.name == state['source_type'],
          orElse: () => SongSourceType.library,
        ),
        id: state['source_id'] as String?,
        name: state['source_name'] as String?,
      ),
    );
  }

  Future<void> clear() async {
    final db = await database;

    await db.transaction((txn) async {
      await txn.delete('playback_queue');
      await txn.delete('playback_state');
    });
  }

  // =================================================================
  // 播放模式
  // =================================================================

  /// 保存用户手动选择的播放模式。
  ///
  /// 使用 app_settings 表而不是给 playback_state 加列：
  ///
  /// 1. 和 library_sort_rule / playlist_sort_rule 风格一致；
  /// 2. 不需要升级数据库版本；
  /// 3. playback_state 行只在第一次播放之后才存在，
  ///    用户首次启动就切换模式时那里没有行可写。
  ///
  /// 读写统一走 SettingsDatabase：
  /// 描述信息只在第一次插入时使用，
  /// 后续更新只改 value。
  Future<void> savePlayMode(PlayMode mode) async {
    await _settings.setSetting(
      key: _playModeKey,
      value: mode.name,
      shortDescription: '播放模式',
      fullDescription:
          '用户在播放器页面手动选择的播放模式'
          '（sequence 顺序播放 / shuffle 随机播放 /'
          ' singleLoop 单曲循环 / loop 列表循环）。'
          ' App 启动时自动恢复。',
    );
  }

  /// 读取历史播放模式。
  ///
  /// 以下情况都返回默认的顺序播放：
  ///
  /// 1. 首次启动，key 还不存在
  /// 2. 数据库里保存的模式名和当前枚举对不上（版本变化兜底）
  Future<PlayMode> loadPlayMode() async {
    final value = await _settings.getSetting(_playModeKey);

    if (value == null) {
      return PlayMode.sequence;
    }

    return PlayMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => PlayMode.sequence,
    );
  }

  /// app_settings 表中保存播放模式的 key。
  static const String _playModeKey = 'play_mode';
}
