# 当前用户指令

开发阶段不使用数据库的版本迁移，

---

# AI 基础提示词

遇到不确定的事情，不要猜测，停下来询问我要相关资料。
修改代码时不要删除原有的功能。

---

# AI 项目上下文

## 项目信息


项目路径:
/Users/kohane/Projects/kohane

更新时间:
2026-10-07 01:46:25.654604

文件数量:
9



## 文件内容


### 文件：lib/app/core/database/app_database.dart

```dart
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const String _databaseName = 'music_app.db';

  /// 当前数据库版本。
  ///
  /// 以后修改数据库结构时：
  ///
  /// 1. version + 1
  /// 2. 在 onUpgrade 中增加迁移代码
  static const int _databaseVersion = 1;

  Database? _db;

  /// 获取数据库实例。
  Future<Database> get database async {
    if (_db != null) {
      return _db!;
    }

    final databasesPath = await getDatabasesPath();

    final path = join(databasesPath, _databaseName);

    _db = await openDatabase(
      path,

      // 数据库版本。
      version: _databaseVersion,

      // 第一次创建数据库。
      onCreate: _onCreate,

      // 已存在数据库升级。
      onUpgrade: _onUpgrade,
    );

    return _db!;
  }

  /// 创建数据库。
  ///
  /// 所有表的 CREATE TABLE 都统一放在这里。
  Future<void> _onCreate(Database db, int version) async {
    // ============================================================
    // 音乐库
    // ============================================================

    await db.execute('''
      CREATE TABLE songs (
        id TEXT PRIMARY KEY,

        path TEXT NOT NULL,
        file_name TEXT NOT NULL,
        extension TEXT NOT NULL,
        size TEXT NOT NULL,
        duration TEXT NOT NULL,

        title TEXT,
        artist TEXT,
        album TEXT,
        album_artist TEXT,
        lyrics TEXT,
        comment TEXT,
        genre TEXT,

        track TEXT,
        disc TEXT,
        year TEXT,
        encoder TEXT,

        cover_original_path TEXT,
        cover_thumbnail_path TEXT,
        modified_time INTEGER,

        -- ========================================================
        -- 歌曲调色板
        -- ========================================================

        -- 调色板算法版本。
        --
        -- 将来修改取色算法时，可以通过这个字段判断
        -- 当前歌曲是否需要重新生成调色板。
        palette_version INTEGER NOT NULL DEFAULT 1,

        -- UI 主色。
        palette_primary INTEGER NOT NULL DEFAULT 0xFF9E9E9E,

        -- UI 辅助色。
        palette_secondary INTEGER NOT NULL DEFAULT 0xFF616161,

        -- 页面背景色。
        palette_background INTEGER NOT NULL DEFAULT 0xFF151515,

        -- MeshGradient 颜色。
        palette_mesh_1 INTEGER NOT NULL DEFAULT 0xFF151515,
        palette_mesh_2 INTEGER NOT NULL DEFAULT 0xFF292929,
        palette_mesh_3 INTEGER NOT NULL DEFAULT 0xFF3A3A3A,
        palette_mesh_4 INTEGER NOT NULL DEFAULT 0xFF202020,
        palette_mesh_5 INTEGER NOT NULL DEFAULT 0xFF101010
      )
    ''');

    // ============================================================
    // 播放器状态
    // ============================================================

    await db.execute('''
      CREATE TABLE playback_state (
        id INTEGER PRIMARY KEY,

        current_song_id TEXT,
        current_index INTEGER NOT NULL,

        position_ms INTEGER NOT NULL DEFAULT 0,

        is_playing INTEGER NOT NULL DEFAULT 0,

        source_type TEXT NOT NULL,
        source_id INTEGER,
        source_name TEXT,

        updated_at INTEGER NOT NULL
      )
    ''');

    // ============================================================
    // 播放队列
    // ============================================================

    await db.execute('''
      CREATE TABLE playback_queue (
        queue_index INTEGER PRIMARY KEY,
        song_id TEXT NOT NULL
      )
    ''');
  }

  /// 数据库升级。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // 当前为初始版本 1，暂无升级逻辑。
  }

  /// 关闭数据库。
  Future<void> close() async {
    await _db?.close();

    _db = null;
  }
}

```



### 文件：lib/app/features/player/player_provider.dart

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:just_audio/just_audio.dart';

import '../songs/data/models/song_model.dart';
import '../songs/data/repositories/music_repository.dart';
import 'data/player_database.dart';
import 'models/play_mode.dart';
import 'models/play_request.dart';
import 'models/playback_state.dart';
import 'services/audio_player_service.dart';

/// PlayerController 的 Riverpod Provider。
///
/// 整个 App 共用一个播放器控制器。
final playerControllerProvider =
    NotifierProvider<PlayerController, PlaybackState?>(
  PlayerController.new,
);

/// 当前播放歌曲 ID。
final currentSongIdProvider = Provider<String?>((ref) {
  final playerState = ref.watch(playerControllerProvider);

  return playerState?.currentSongId;
});

/// 当前播放歌曲。
final currentSongProvider = FutureProvider.autoDispose<SongModel?>((ref) async {
  final songId = ref.watch(currentSongIdProvider);

  if (songId == null) {
    return null;
  }

  return MusicRepository().getSongById(songId);
});

/// 当前播放模式。
///
/// 这里必须使用响应式 Provider。
///
/// 不能把 PlayMode 只保存成 PlayerController 的普通字段，
/// 因为普通字段发生变化时不会通知 UI 重建。
///
/// UI：
///
/// PlayerMainPage
///      ↓
/// ref.watch(playModeProvider)
///      ↓
/// 播放模式发生变化
///      ↓
/// UI 自动刷新
final playModeProvider = StateProvider<PlayMode>((ref) {
  return PlayMode.sequence;
});

/// 播放器控制器。
///
/// 职责：
///
/// 1. 管理播放队列
/// 2. 管理当前歌曲
/// 3. 管理播放位置
/// 4. 管理播放状态
/// 5. 管理播放模式
/// 6. 调用 AudioPlayerService
/// 7. 持久化播放器状态
class PlayerController extends Notifier<PlaybackState?> {
  late final PlayerDatabase _database;

  late final AudioPlayerService _audioPlayer;

  StreamSubscription<Duration>? _positionSubscription;

  StreamSubscription<PlayerState>? _playerStateSubscription;

  StreamSubscription<PlayerException>? _errorSubscription;

  StreamSubscription<int?>? _currentIndexSubscription;

  /// 防止快速连续切歌时旧操作覆盖新操作。
  int _operationId = 0;

  /// 防止歌曲切换过程中重复处理 currentIndex。
  bool _ignoreIndexChange = false;

  @override
  PlaybackState? build() {
    _database = PlayerDatabase.instance;

    _audioPlayer = AudioPlayerService();

    // ===============================================================
    // just_audio -> Riverpod
    // ===============================================================

    _listenToAudioPlayer();

    // ===============================================================
    // 恢复 SQLite 状态
    // ===============================================================

    _restore();

    // ===============================================================
    // Provider 销毁
    // ===============================================================

    ref.onDispose(() {
      _positionSubscription?.cancel();
      _playerStateSubscription?.cancel();
      _errorSubscription?.cancel();
      _currentIndexSubscription?.cancel();

      _audioPlayer.dispose();
    });

    return null;
  }

  // =================================================================
  // just_audio 状态监听
  // =================================================================

  void _listenToAudioPlayer() {
    // ---------------------------------------------------------------
    // 播放位置
    // ---------------------------------------------------------------

    _positionSubscription = _audioPlayer.positionStream.listen((position) {
      final current = state;

      if (current == null) {
        return;
      }

      updatePosition(
        positionMs: position.inMilliseconds,
        isPlaying: _audioPlayer.playing,
      );
    });

    // ---------------------------------------------------------------
    // 播放状态
    // ---------------------------------------------------------------

    _playerStateSubscription =
        _audioPlayer.playerStateStream.listen((playerState) {
      final current = state;

      if (current == null) {
        return;
      }

      // -------------------------------------------------------------
      // 歌曲播放完成。
      //
      // 单曲循环 / 列表循环：
      //
      // just_audio 自己处理循环。
      //
      // 顺序 / 随机：
      //
      // 到达最后一首后停止。
      // -------------------------------------------------------------

      if (playerState.processingState == ProcessingState.completed) {
        final mode = ref.read(playModeProvider);

        if (mode == PlayMode.sequence ||
            mode == PlayMode.shuffle) {
          _handleCompleted();
        }

        return;
      }

      // -------------------------------------------------------------
      // 播放 / 暂停状态
      // -------------------------------------------------------------

      if (current.isPlaying != playerState.playing) {
        state = current.copyWith(
          isPlaying: playerState.playing,
        );
      }
    });

    // ---------------------------------------------------------------
    // 当前歌曲索引
    // ---------------------------------------------------------------

    _currentIndexSubscription =
        _audioPlayer.currentIndexStream.listen((index) {
      if (index == null) {
        return;
      }

      if (_ignoreIndexChange) {
        return;
      }

      final current = state;

      if (current == null) {
        return;
      }

      if (index < 0 || index >= current.queue.length) {
        return;
      }

      if (current.currentIndex == index) {
        return;
      }

      final newState = current.copyWith(
        currentIndex: index,
        positionMs: 0,
      );

      state = newState;

      _database
          .updateCurrentIndex(
            currentIndex: index,
            positionMs: 0,
            isPlaying: _audioPlayer.playing,
          )
          .catchError((e) {
        debugPrint('保存当前歌曲失败: $e');
      });
    });

    // ---------------------------------------------------------------
    // 播放错误
    // ---------------------------------------------------------------

    _errorSubscription = _audioPlayer.errorStream.listen((error) {
      debugPrint(
        'just_audio 播放错误: '
        'code=${error.code}, '
        'message=${error.message}, '
        'index=${error.index}',
      );
    });
  }

  // =================================================================
  // 恢复播放器
  // =================================================================
Future<void> _restore() async {
    final restoredState = await _database.restoreState();

    if (!ref.mounted) {
      return;
    }

    if (restoredState == null || restoredState.queue.isEmpty) {
      return;
    }

    // App 重启后恢复歌曲、播放队列、播放位置，
    // 但不恢复“正在播放”状态。
    state = restoredState.copyWith(isPlaying: false);

    try {
      // -------------------------------------------------------------
      // 恢复整个播放列表。
      // -------------------------------------------------------------

      final paths = await _getSongPaths(restoredState.queue);

      if (!ref.mounted) {
        return;
      }

      if (paths.length != restoredState.queue.length) {
        debugPrint('恢复播放列表失败：部分歌曲不存在');

        state = restoredState.copyWith(isPlaying: false);

        return;
      }

      await _audioPlayer.setPlaylist(
        filePaths: paths,
        initialIndex: restoredState.currentIndex,
        initialPosition: Duration(milliseconds: restoredState.positionMs),
      );

      // -------------------------------------------------------------
      // 当前数据库没有保存播放模式。
      //
      // App 重启默认使用顺序播放。
      // -------------------------------------------------------------

      await _applyPlayMode(PlayMode.sequence, persist: false);

      // -------------------------------------------------------------
      // App 重启后自动播放。
      // if (restoredState.isPlaying) {
      //   await _audioPlayer.play();
      // }
      // -------------------------------------------------------------
    } catch (e, stack) {
      debugPrint(
        '恢复播放器失败:\n'
        '$e\n'
        '$stack',
      );

      state = restoredState.copyWith(isPlaying: false);
    }
  }

  // =================================================================
  // 获取歌曲文件路径
  // =================================================================

  Future<List<String>> _getSongPaths(
    List<String> songIds,
  ) async {
    final repository = MusicRepository();

    final paths = <String>[];

    for (final songId in songIds) {
      final song = await repository.getSongById(songId);

      if (song == null || song.path.trim().isEmpty) {
        throw StateError(
          '找不到歌曲文件: $songId',
        );
      }

      paths.add(song.path);
    }

    return paths;
  }

  // =================================================================
  // 播放新的 PlayRequest
  // =================================================================

  Future<void> play(PlayRequest request) async {
    if (request.songIds.isEmpty) {
      throw StateError('播放列表不能为空');
    }

    if (request.index < 0 ||
        request.index >= request.songIds.length) {
      throw RangeError.index(
        request.index,
        request.songIds,
        'index',
      );
    }

    final newState = PlaybackState(
      queue: List.unmodifiable(
        request.songIds,
      ),
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    state = newState;

    // ---------------------------------------------------------------
    // 保存 SQLite 队列。
    // ---------------------------------------------------------------

    await _database.replaceQueue(
      songIds: request.songIds,
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    // ---------------------------------------------------------------
    // 获取全部歌曲文件路径。
    // ---------------------------------------------------------------

    final paths = await _getSongPaths(
      request.songIds,
    );

    if (!ref.mounted) {
      return;
    }

    final operationId = ++_operationId;

    _ignoreIndexChange = true;

    try {
      // -------------------------------------------------------------
      // 设置 just_audio Playlist。
      // -------------------------------------------------------------

      await _audioPlayer.setPlaylist(
        filePaths: paths,
        initialIndex: request.index,
        initialPosition: Duration.zero,
      );

      if (!ref.mounted ||
          operationId != _operationId) {
        return;
      }

      // -------------------------------------------------------------
      // 应用当前播放模式。
      // -------------------------------------------------------------

      await _applyPlayMode(
        ref.read(playModeProvider),
        persist: false,
      );

      if (!ref.mounted ||
          operationId != _operationId) {
        return;
      }

      await _audioPlayer.play();

      if (!ref.mounted ||
          operationId != _operationId) {
        return;
      }

      state = newState.copyWith(
        isPlaying: true,
        positionMs: 0,
      );
    } finally {
      _ignoreIndexChange = false;
    }
  }

  // =================================================================
  // 播放指定 Queue 项
  // =================================================================

  Future<void> playAt(int index) async {
    final current = state;

    if (current == null) {
      throw StateError('播放器尚未初始化');
    }

    if (index < 0 ||
        index >= current.queue.length) {
      throw RangeError.index(
        index,
        current.queue,
        'index',
      );
    }

    final newState = current.copyWith(
      currentIndex: index,
      positionMs: 0,
      isPlaying: true,
    );

    state = newState;

    final operationId = ++_operationId;

    _ignoreIndexChange = true;

    try {
      await _audioPlayer.playAt(index);

      if (!ref.mounted ||
          operationId != _operationId) {
        return;
      }

      await _database.updateCurrentIndex(
        currentIndex: index,
        positionMs: 0,
        isPlaying: true,
      );
    } finally {
      _ignoreIndexChange = false;
    }
  }

  // =================================================================
  // 播放模式
  // =================================================================

  /// 设置播放模式。
  ///
  /// 这里同时完成两件事情：
  ///
  /// 1. 更新 Riverpod 的 playModeProvider
  /// 2. 更新 just_audio 的真实播放模式
  Future<void> setPlayMode(
    PlayMode mode,
  ) async {
    await _applyPlayMode(
      mode,
      persist: true,
    );
  }

  Future<void> _applyPlayMode(
    PlayMode mode, {
    required bool persist,
  }) async {
    // =============================================================
    // 第一件事：
    //
    // 更新 Riverpod。
    //
    // 这是之前 UI 不刷新的根本修复。
    // =============================================================

    ref.read(playModeProvider.notifier).state = mode;

    // =============================================================
    // 第二件事：
    //
    // 真正更新 just_audio。
    // =============================================================

    await _audioPlayer.setPlayMode(mode);

    // =============================================================
    // 当前数据库还没有 playback_mode 字段。
    //
    // 所以暂时只保存在内存中。
    // =============================================================

    if (persist) {
      debugPrint(
        '播放模式已切换: ${mode.label}',
      );
    }
  }

  // =================================================================
  // 播放 / 暂停
  // =================================================================

  Future<void> togglePlayPause() async {
    final current = state;

    if (current == null) {
      return;
    }

    if (_audioPlayer.playing) {
      await pause();
    } else {
      await resume();
    }
  }

  // =================================================================
  // 恢复播放
  // =================================================================

  Future<void> resume() async {
    final current = state;

    if (current == null) {
      return;
    }

    try {
      await _audioPlayer.play();

      if (!ref.mounted) {
        return;
      }

      state = current.copyWith(
        positionMs:
            _audioPlayer.position.inMilliseconds,
        isPlaying: true,
      );

      await _database.updatePosition(
        positionMs:
            _audioPlayer.position.inMilliseconds,
        isPlaying: true,
      );
    } catch (e) {
      debugPrint(
        '恢复播放失败: $e',
      );

      await _reloadCurrentSongAndPlay(
        current,
      );
    }
  }

  // =================================================================
  // 重新加载当前歌曲
  // =================================================================

  Future<void> _reloadCurrentSongAndPlay(
    PlaybackState current,
  ) async {
    final paths = await _getSongPaths(
      current.queue,
    );

    if (!ref.mounted) {
      return;
    }

    _ignoreIndexChange = true;

    try {
      await _audioPlayer.setPlaylist(
        filePaths: paths,
        initialIndex: current.currentIndex,
        initialPosition: Duration(
          milliseconds: current.positionMs,
        ),
      );

      await _applyPlayMode(
        ref.read(playModeProvider),
        persist: false,
      );

      await _audioPlayer.play();

      if (!ref.mounted) {
        return;
      }

      state = current.copyWith(
        isPlaying: true,
      );
    } finally {
      _ignoreIndexChange = false;
    }
  }

  // =================================================================
  // 暂停
  // =================================================================

  Future<void> pause() async {
    final current = state;

    if (current == null) {
      return;
    }

    final positionMs =
        _audioPlayer.position.inMilliseconds;

    await _audioPlayer.pause();

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(
      positionMs: positionMs,
      isPlaying: false,
    );

    await _database.updatePosition(
      positionMs: positionMs,
      isPlaying: false,
    );
  }

  // =================================================================
  // Seek
  // =================================================================

  Future<void> seek(
    Duration position,
  ) async {
    final current = state;

    if (current == null) {
      return;
    }

    await _audioPlayer.seek(position);

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(
      positionMs: position.inMilliseconds,
    );
  }

  // =================================================================
  // 下一首
  // =================================================================

  Future<void> next() async {
    final current = state;

    if (current == null ||
        current.queue.isEmpty) {
      return;
    }

    final mode =
        ref.read(playModeProvider);

    // ---------------------------------------------------------------
    // 列表循环
    // ---------------------------------------------------------------

    if (mode == PlayMode.loop) {
      if (_audioPlayer.hasNext) {
        await _audioPlayer.next();
      } else {
        await _audioPlayer.playAt(0);
      }

      return;
    }

    // ---------------------------------------------------------------
    // 随机 / 顺序
    // ---------------------------------------------------------------

    if (_audioPlayer.hasNext) {
      await _audioPlayer.next();

      return;
    }

    // ---------------------------------------------------------------
    // 已经到最后一首。
    // 顺序 / 随机模式停止。
    // ---------------------------------------------------------------

    await _stopAtEnd();
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() async {
    final current = state;

    if (current == null ||
        current.queue.isEmpty) {
      return;
    }

    // ---------------------------------------------------------------
    // just_audio 会自己维护：
    //
    // shuffle order
    // previous history
    //
    // 所以随机模式下上一首也是真正正确的。
    // ---------------------------------------------------------------

    if (_audioPlayer.hasPrevious) {
      await _audioPlayer.previous();

      return;
    }

    // ---------------------------------------------------------------
    // 第一首：
    //
    // 保持原来的行为，回到当前歌曲开头。
    // ---------------------------------------------------------------

    await _audioPlayer.seek(
      Duration.zero,
    );
  }

  // =================================================================
  // 播放完成
  // =================================================================

  Future<void> _handleCompleted() async {
    final current = state;

    if (current == null) {
      return;
    }

    final mode =
        ref.read(playModeProvider);

    // ---------------------------------------------------------------
    // 单曲循环 / 列表循环
    //
    // just_audio 自己处理。
    // ---------------------------------------------------------------

    if (mode == PlayMode.singleLoop ||
        mode == PlayMode.loop) {
      return;
    }

    // ---------------------------------------------------------------
    // 顺序 / 随机
    //
    // 到最后停止。
    // ---------------------------------------------------------------

    await _stopAtEnd();
  }

  // =================================================================
  // 播放列表结束
  // =================================================================

  Future<void> _stopAtEnd() async {
    final current = state;

    if (current == null) {
      return;
    }

    final positionMs =
        _audioPlayer.position.inMilliseconds;

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(
      positionMs: positionMs,
      isPlaying: false,
    );

    await _database.updatePosition(
      positionMs: positionMs,
      isPlaying: false,
    );
  }

  // =================================================================
  // 更新播放进度
  // =================================================================

  void updatePosition({
    required int positionMs,
    required bool isPlaying,
  }) {
    final current = state;

    if (current == null) {
      return;
    }

    state = current.copyWith(
      positionMs: positionMs,
      isPlaying: isPlaying,
    );
  }

  // =================================================================
  // 清空播放器
  // =================================================================

  Future<void> clear() async {
    ++_operationId;

    await _audioPlayer.stop();

    await _database.clear();

    if (!ref.mounted) {
      return;
    }

    state = null;
  }
}
```



### 文件：lib/app/features/player/services/audio_player_service.dart

```dart
import 'package:just_audio/just_audio.dart';

/// just_audio 播放服务。
///
/// 职责：
///
/// 1. 管理 AudioPlayer
/// 2. 管理播放列表
/// 3. 播放 / 暂停
/// 4. Seek
/// 5. 下一首 / 上一首
/// 6. 随机播放
/// 7. 顺序播放
/// 8. 单曲循环
/// 9. 列表循环
///
/// PlayerController 不直接操作 just_audio。
/// 所有底层播放操作统一经过这个 Service。
class AudioPlayerService {
  AudioPlayerService() : _player = AudioPlayer();

  final AudioPlayer _player;

  // =================================================================
  // 基础状态
  // =================================================================

  /// 当前播放位置。
  Duration get position => _player.position;

  /// 当前是否正在播放。
  bool get playing => _player.playing;

  /// 当前播放器状态。
  PlayerState get playerState => _player.playerState;

  /// 当前歌曲时长。
  Duration? get duration => _player.duration;

  /// 当前歌曲索引。
  int? get currentIndex => _player.currentIndex;

  /// 当前是否存在下一首。
  bool get hasNext => _player.hasNext;

  /// 当前是否存在上一首。
  bool get hasPrevious => _player.hasPrevious;

  /// 当前循环模式。
  LoopMode get loopMode => _player.loopMode;

  /// 当前是否开启随机播放。
  bool get shuffleModeEnabled => _player.shuffleModeEnabled;

  // =================================================================
  // Stream
  // =================================================================

  /// 播放位置。
  Stream<Duration> get positionStream => _player.positionStream;

  /// 播放器状态。
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  /// 播放错误。
  Stream<PlayerException> get errorStream => _player.errorStream;

  /// 当前歌曲索引变化。
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  // =================================================================
  // 设置播放列表
  // =================================================================

  /// 设置整个播放列表。
  ///
  /// [filePaths]
  ///     本地音乐文件路径。
  ///
  /// [initialIndex]
  ///     初始播放歌曲索引。
  ///
  /// [initialPosition]
  ///     初始播放位置。
  ///
  /// 例如：
  ///
  /// A
  /// B
  /// C
  /// D
  ///
  /// initialIndex = 2
  ///
  /// 就从 C 开始。
  Future<void> setPlaylist({
    required List<String> filePaths,
    required int initialIndex,
    Duration initialPosition = Duration.zero,
  }) async {
    if (filePaths.isEmpty) {
      throw StateError('播放列表不能为空');
    }

    if (initialIndex < 0 || initialIndex >= filePaths.length) {
      throw RangeError.index(initialIndex, filePaths, 'initialIndex');
    }

    final sources = filePaths
        .map((path) {
          return AudioSource.file(path);
        })
        .toList(growable: false);

    await _player.setAudioSources(
      sources,
      initialIndex: initialIndex,
      initialPosition: initialPosition,
      // useLazyPreparation: true,
      shuffleOrder: DefaultShuffleOrder(),
    );
  }

  // =================================================================
  // 播放
  // =================================================================

  Future<void> play() {
    return _player.play();
  }

  // =================================================================
  // 播放 / 加载指定文件
  // =================================================================

  /// 保留单文件播放能力。
  ///
  /// 当前播放器主要使用 setPlaylist()。
  /// 这个方法保留是为了兼容原有调用。
  Future<Duration?> playFile(
    String filePath, {
    Duration initialPosition = Duration.zero,
  }) async {
    final duration = await _player.setFilePath(
      filePath,
      initialPosition: initialPosition,
      preload: true,
    );

    await _player.play();

    return duration;
  }

  // =================================================================
  // 播放模式
  // =================================================================

  /// 设置播放模式。
  ///
  /// shuffle:
  ///     随机播放
  ///
  /// sequence:
  ///     顺序播放
  ///
  /// singleLoop:
  ///     当前歌曲无限循环
  ///
  /// loop:
  ///     播放列表循环
  Future<void> setPlayMode(dynamic mode) async {
    // ---------------------------------------------------------------
    // 这里不直接依赖 App 层 PlayMode。
    //
    // 使用字符串判断，Service 可以保持底层独立。
    // ---------------------------------------------------------------

    switch (mode.toString()) {
      case 'PlayMode.shuffle':
        await _player.setLoopMode(LoopMode.off);
        await _player.setShuffleModeEnabled(true);
        break;

      case 'PlayMode.sequence':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.off);
        break;

      case 'PlayMode.singleLoop':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.one);
        break;

      case 'PlayMode.loop':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.all);
        break;

      default:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.off);
    }
  }

  // =================================================================
  // 下一首
  // =================================================================

  Future<void> next() {
    return _player.seekToNext();
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() {
    return _player.seekToPrevious();
  }

  // =================================================================
  // 播放指定歌曲
  // =================================================================

  /// 播放播放列表中的指定索引。
  ///
  /// 这里使用 just_audio 的：
  ///
  /// seek(position, index: index)
  ///
  /// 而不是重新加载整个播放列表。
  Future<void> playAt(int index, {Duration position = Duration.zero}) async {
    await _player.seek(position, index: index);

    await _player.play();
  }

  // =================================================================
  // 暂停
  // =================================================================

  Future<void> pause() {
    return _player.pause();
  }

  // =================================================================
  // Seek
  // =================================================================

  Future<void> seek(Duration position) {
    return _player.seek(position);
  }

  // =================================================================
  // 停止
  // =================================================================

  Future<void> stop() {
    return _player.stop();
  }

  // =================================================================
  // 释放
  // =================================================================

  Future<void> dispose() {
    return _player.dispose();
  }
}

```



### 文件：lib/app/features/player/models/playback_state.dart

```dart
import 'playback_source.dart';

/// 播放器当前的完整状态。
///
/// 这个对象代表“播放器现在是什么状态”。
class PlaybackState {
  /// 当前播放队列。
  ///
  /// 数字代表 Song.id。
  final List<String> queue;

  /// 当前歌曲在 queue 中的位置。
  final int currentIndex;

  /// 当前播放位置。
  final int positionMs;

  /// 是否正在播放。
  final bool isPlaying;

  /// 当前播放队列的来源。
  final PlaybackSource source;

  const PlaybackState({
    required this.queue,
    required this.currentIndex,
    required this.positionMs,
    required this.isPlaying,
    required this.source,
  });

  /// 当前歌曲 ID。
  String? get currentSongId {
    if (queue.isEmpty) {
      return null;
    }

    if (currentIndex < 0 || currentIndex >= queue.length) {
      return null;
    }

    return queue[currentIndex];
  }

  PlaybackState copyWith({
    List<String>? queue,
    int? currentIndex,
    int? positionMs,
    bool? isPlaying,
    PlaybackSource? source,
  }) {
    return PlaybackState(
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      positionMs: positionMs ?? this.positionMs,
      isPlaying: isPlaying ?? this.isPlaying,
      source: source ?? this.source,
    );
  }
}

```



### 文件：lib/app/features/player/data/player_database.dart

```dart
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../models/playback_source.dart';
import '../models/playback_state.dart';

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
class PlayerDatabase {
  PlayerDatabase._();

  static final PlayerDatabase instance = PlayerDatabase._();

  Future<Database> get database {
    return AppDatabase.instance.database;
  }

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
    required PlaybackSource source,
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
      source: PlaybackSource(
        type: PlaybackSourceType.values.firstWhere(
          (e) => e.name == state['source_type'],
          orElse: () => PlaybackSourceType.library,
        ),
        id: state['source_id'] as int?,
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


}

```



### 文件：lib/app/features/player/models/play_request.dart

```dart
import 'playback_source.dart';

/// 用户从某个页面点击歌曲后产生的播放请求。
///
/// 注意：
/// PlayRequest 是一次性的“播放命令”。
/// 真正长期存在的是 PlaybackState。
class PlayRequest {
  /// 本次播放来自哪里。
  final PlaybackSource source;

  /// 本次播放要使用的歌曲列表。
  ///
  /// 例如：
  /// 音乐库 -> 当前音乐库所有歌曲
  /// 歌单   -> 当前歌单所有歌曲
  /// 搜索   -> 当前搜索结果
  final List<String> songIds;

  /// 用户点击的歌曲在 songIds 中的位置。
  final int index;

  const PlayRequest({
    required this.source,
    required this.songIds,
    required this.index,
  });

  /// 当前点击的歌曲 ID。
  String get currentSongId => songIds[index];
}

```



### 文件：lib/app/features/player/models/playback_source.dart

```dart
/// 播放队列的来源类型。
enum PlaybackSourceType {
  library,
  playlist,
  album,
  artist,
  search,
  favorites,
  history,
}

/// 描述当前播放队列是从哪里来的。
class PlaybackSource {
  /// 来源类型。
  final PlaybackSourceType type;

  /// 来源实体 ID。
  ///
  /// 例如：
  /// playlist -> playlistId
  /// album    -> albumId
  /// artist   -> artistId
  ///
  /// library/search/favorites/history 可以为空。
  final int? id;

  /// 来源名称。
  ///
  /// 主要用于 UI 显示和恢复状态时辅助使用。
  ///
  /// 例如：
  /// playlist -> 歌单名称
  /// album    -> 专辑名称
  /// search   -> 搜索关键词
  final String? name;

  const PlaybackSource({required this.type, this.id, this.name});

  String get typeValue => type.name;

  factory PlaybackSource.fromMap(Map<String, dynamic> map) {
    return PlaybackSource(
      type: PlaybackSourceType.values.firstWhere(
        (e) => e.name == map['source_type'],
        orElse: () => PlaybackSourceType.library,
      ),
      id: map['source_id'] as int?,
      name: map['source_name'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {'source_type': type.name, 'source_id': id, 'source_name': name};
  }
}

```



### 文件：lib/app/features/songs/data/models/song_model.dart

```dart

import 'package:flutter/material.dart';

import '../../../../core/music_file_scanner.dart';
import 'audio_metadata.dart';
import 'song_palette.dart';

/// SQLite 中对应一首歌曲的数据模型。
class SongModel {
  const SongModel({
    required this.id,
    required this.path,
    required this.fileName,
    required this.extension,
    required this.size,
    required this.duration,
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.lyrics,
    this.comment,
    this.genre,
    this.track,
    this.disc,
    this.year,
    this.encoder,
    this.coverOriginalPath,
    this.coverThumbnailPath,
    this.modifiedTime,

    /// 歌曲调色板。
    ///
    /// 如果没有传入，则使用默认调色板。
    this.palette = const SongPalette(
      version: 1,
      primary: Color(ColorValue.primary) ,
      secondary: Color(ColorValue.secondary),
      background: Color(ColorValue.background),
      mesh1: Color(ColorValue.mesh1),
      mesh2: Color(ColorValue.mesh2),
      mesh3: Color(ColorValue.mesh3),
      mesh4: Color(ColorValue.mesh4),
      mesh5: Color(ColorValue.mesh5),
    ),
  });

  final String id;

  final String path;
  final String fileName;
  final String extension;
  final String size;
  final String duration;

  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? lyrics;
  final String? comment;
  final String? genre;
  final String? track;
  final String? disc;
  final String? year;
  final String? encoder;
  final int? modifiedTime;

  /// 原始封面文件路径。
  final String? coverOriginalPath;

  /// 低质量封面文件路径。
  ///
  /// 用于：
  /// - 播放器背景
  /// - 调色
  /// - MeshGradient
  final String? coverThumbnailPath;

  /// 歌曲颜色主题。
  final SongPalette palette;

  /// 从扫描文件 + 音频元数据创建 SongModel。
  factory SongModel.fromMusicFile({
    required String id,
    required MusicFile file,
    required AudioMetadata metadata,
    String? coverOriginalPath,
    String? coverThumbnailPath,
    SongPalette? palette,
  }) {
    return SongModel(
      id: id,
      path: file.path,
      fileName: file.fileName,
      extension: file.extension,
      size: file.size.toString(),
      duration: file.duration.toString(),
      title: metadata.title,
      artist: metadata.artist,
      album: metadata.album,
      albumArtist: metadata.albumArtist,
      lyrics: metadata.lyrics,
      comment: metadata.comment,
      genre: metadata.genre,
      track: metadata.track,
      disc: metadata.disc,
      year: metadata.year,
      encoder: metadata.encoder,
      coverOriginalPath: coverOriginalPath,
      coverThumbnailPath: coverThumbnailPath,
      modifiedTime: metadata.modifiedTime,
      palette: palette ?? SongPalette.fallback(),
    );
  }

  /// 转换成 SQLite Map。
  Map<String, Object?> toMap() {
    return {
      'id': id,
      'path': path,
      'file_name': fileName,
      'extension': extension,
      'size': size,
      'duration': duration,
      'title': title,
      'artist': artist,
      'album': album,
      'album_artist': albumArtist,
      'lyrics': lyrics,
      'comment': comment,
      'genre': genre,
      'track': track,
      'disc': disc,
      'year': year,
      'encoder': encoder,
      'cover_original_path': coverOriginalPath,
      'cover_thumbnail_path': coverThumbnailPath,
      'modified_time': modifiedTime,

      // 调色板字段。
      ...palette.toMap(),
    };
  }

  /// 从 SQLite Map 创建 SongModel。
  factory SongModel.fromMap(Map<String, Object?> map) {
    return SongModel(
      id: map['id'] as String,
      path: map['path'] as String,
      fileName: map['file_name'] as String,
      extension: map['extension'] as String,
      size: map['size'] as String,
      duration: map['duration'] as String,
      title: map['title'] as String?,
      artist: map['artist'] as String?,
      album: map['album'] as String?,
      albumArtist: map['album_artist'] as String?,
      lyrics: map['lyrics'] as String?,
      comment: map['comment'] as String?,
      genre: map['genre'] as String?,
      track: map['track'] as String?,
      disc: map['disc'] as String?,
      year: map['year'] as String?,
      encoder: map['encoder'] as String?,
      coverOriginalPath: map['cover_original_path'] as String?,
      coverThumbnailPath: map['cover_thumbnail_path'] as String?,
      modifiedTime: map['modified_time'] as int?,

      // 从 SQLite 恢复颜色。
      palette: SongPalette.fromMap(map),
    );
  }
}

/// SongModel 默认颜色常量。
///
/// 这里只是为了让 const SongModel 构造函数能够使用 const。
/// 正常情况下没有封面时也建议使用 SongPalette.fallback()。
class ColorValue {
  static const int primary = 0xFF9E9E9E;
  static const int secondary = 0xFF616161;
  static const int background = 0xFF151515;

  static const int mesh1 = 0xFF151515;
  static const int mesh2 = 0xFF292929;
  static const int mesh3 = 0xFF3A3A3A;
  static const int mesh4 = 0xFF202020;
  static const int mesh5 = 0xFF101010;
}

```



### 文件：lib/app/features/songs/data/repositories/music_repository.dart

```dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

import '../../../../core/music_file_scanner.dart';
import '../datasources/music_database.dart';
import '../models/song_model.dart';
import '../models/song_palette.dart';
import '../services/audio_metadata_reader.dart';
import '../services/cover_storage.dart';
import '../services/palette_service.dart';

/// 音乐仓库。
///
/// 负责：
/// 1. MusicFile -> SongModel
/// 2. 元数据读取
/// 3. 封面保存
/// 4. 封面取色
/// 5. SQLite 音乐库重建
/// 6. 查询歌曲
class MusicRepository {
  MusicRepository({
    MusicDatabase? database,
    AudioMetadataReader? metadataReader,
    CoverStorage? coverStorage,
    PaletteService? paletteService,
  }) : _database = database ?? MusicDatabase.instance,
       _metadataReader = metadataReader ?? const AudioMetadataReader(),
       _coverStorage = coverStorage ?? CoverStorage(),
       _paletteService = paletteService ?? const PaletteService();

  final MusicDatabase _database;

  final AudioMetadataReader _metadataReader;

  final CoverStorage _coverStorage;

  /// 专门负责封面取色。
  final PaletteService _paletteService;

  /// 根据文件路径生成稳定的歌曲 ID。
  ///
  /// 同一个路径永远生成同一个 ID。
  String createSongId(String path) {
    final normalizedPath = path.trim();

    return sha256.convert(utf8.encode(normalizedPath)).toString();
  }

  /// 根据扫描结果重新建立整个音乐库。
  ///
  /// 流程：
  ///
  /// MusicFile
  ///   ↓
  /// 读取元数据
  ///   ↓
  /// 保存封面
  ///   ↓
  /// 缩略图取色
  ///   ↓
  /// SongPalette
  ///   ↓
  /// SongModel
  ///   ↓
  /// SQLite
  Future<void> rebuildMusicLibrary(List<MusicFile> musicFiles) async {
    final songs = <SongModel>[];

    for (final file in musicFiles) {
      try {
        final song = await _buildSong(file);

        songs.add(song);
      } catch (e) {
        // 单个文件损坏时，不影响其他歌曲。
        //
        // 正式项目这里可以换成 logger。
        print('读取音乐失败: ${file.path}\n$e');
      }
    }

    final db = await _database.database;

    // 使用事务。
    //
    // 如果写入过程中发生异常：
    // 整个 songs 表恢复到事务开始前的状态。
    await db.transaction((txn) async {
      await _database.deleteAllSongs(txn);

      await _database.insertSongs(txn, songs);
    });
  }

  /// MusicFile -> SongModel。
  Future<SongModel> _buildSong(MusicFile file) async {
    // ------------------------------------------------------------
    // 1. 读取音频元数据
    // ------------------------------------------------------------

    final metadata = await _metadataReader.read(file);

    // ------------------------------------------------------------
    // 2. 创建歌曲 ID
    // ------------------------------------------------------------

    final songId = createSongId(file.path);

    // ------------------------------------------------------------
    // 3. 默认调色板
    // ------------------------------------------------------------

    var palette = SongPalette.fallback();

    String? originalCoverPath;

    String? thumbnailCoverPath;

    // ------------------------------------------------------------
    // 4. 保存封面 + 生成调色板
    // ------------------------------------------------------------

    final cover = metadata.cover;

    if (cover != null && cover.isNotEmpty) {
      final result = await _saveCover(songId: songId, cover: cover);

      originalCoverPath = result.originalPath;

      thumbnailCoverPath = result.thumbnailPath;

      // ----------------------------------------------------------
      // 5. 使用 thumbnail 进行取色
      //
      // 不再使用原始大尺寸封面。
      //
      // _saveCover 已经生成：
      //
      // 512px JPEG
      // ----------------------------------------------------------

      if (result.thumbnailBytes != null) {
        palette = await _paletteService.generate(result.thumbnailBytes!);
      }
    }

    // ------------------------------------------------------------
    // 6. 创建 SongModel
    // ------------------------------------------------------------

    return SongModel.fromMusicFile(
      id: songId,
      file: file,
      metadata: metadata,
      coverOriginalPath: originalCoverPath,
      coverThumbnailPath: thumbnailCoverPath,
      palette: palette,
    );
  }

  /// 保存封面。
  ///
  /// 原图：
  /// 保持原始图片格式。
  ///
  /// thumbnail：
  /// 512px JPEG。
  ///
  /// 同时把 thumbnail bytes 返回给调用者，
  /// 避免保存完成后再次从磁盘读取图片。
  Future<CoverStorageResult> _saveCover({
    required String songId,
    required Uint8List cover,
  }) async {
    // 解码原始封面。
    final image = img.decodeImage(cover);

    // 图片无法解析时：
    //
    // 原图仍然保存。
    // thumbnail 直接使用原图。
    if (image == null) {
      return _coverStorage.save(
        songId: songId,
        original: cover,
        thumbnail: cover,
      );
    }

    // ------------------------------------------------------------
    // 缩放成最长边 512px。
    //
    // copyResize 会保持比例。
    // ------------------------------------------------------------

    final thumbnailImage = img.copyResize(
      image,
      width: image.width >= image.height ? 512 : null,
      height: image.height > image.width ? 512 : null,
      interpolation: img.Interpolation.average,
    );

    // ------------------------------------------------------------
    // 编码成 JPEG。
    //
    // quality 60：
    // 足够用于：
    // - 播放器背景
    // - 调色
    // - MeshGradient
    //
    // 同时比原始封面小很多。
    // ------------------------------------------------------------

    final thumbnail = Uint8List.fromList(
      img.encodeJpg(thumbnailImage, quality: 60),
    );

    return _coverStorage.save(
      songId: songId,
      original: cover,
      thumbnail: thumbnail,
    );
  }

  /// 从 SQLite 获取音乐列表。
  Future<List<SongModel>> getSongs() {
    return _database.getAllSongs();
  }

  /// 根据歌曲 ID 获取歌曲。
  ///
  /// 这是播放器根据 currentSongId 获取完整 SongModel 的入口。
  Future<SongModel?> getSongById(String id) {
    return _database.getSongById(id);
  }
}

```

