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

    state = restoredState;

    try {
      // -------------------------------------------------------------
      // 恢复整个播放列表。
      // -------------------------------------------------------------

      final paths = await _getSongPaths(
        restoredState.queue,
      );

      if (!ref.mounted) {
        return;
      }

      if (paths.length != restoredState.queue.length) {
        debugPrint('恢复播放列表失败：部分歌曲不存在');

        state = restoredState.copyWith(
          isPlaying: false,
        );

        return;
      }

      await _audioPlayer.setPlaylist(
        filePaths: paths,
        initialIndex: restoredState.currentIndex,
        initialPosition: Duration(
          milliseconds: restoredState.positionMs,
        ),
      );

      // -------------------------------------------------------------
      // 当前数据库没有保存播放模式。
      //
      // App 重启默认使用顺序播放。
      // -------------------------------------------------------------

      await _applyPlayMode(
        PlayMode.sequence,
        persist: false,
      );

      // -------------------------------------------------------------
      // 恢复之前的播放状态。
      // -------------------------------------------------------------

      if (restoredState.isPlaying) {
        await _audioPlayer.play();
      }
    } catch (e, stack) {
      debugPrint(
        '恢复播放器失败:\n'
        '$e\n'
        '$stack',
      );

      state = restoredState.copyWith(
        isPlaying: false,
      );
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