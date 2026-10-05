import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../songs/data/models/song_model.dart';
import '../songs/data/repositories/music_repository.dart';
import 'data/player_database.dart';
import 'models/play_request.dart';
import 'models/playback_state.dart';
import 'services/audio_player_service.dart';

/// PlayerController 的 Riverpod Provider。
///
/// 整个 App 共用一个播放器控制器。
final playerControllerProvider =
    NotifierProvider<PlayerController, PlaybackState?>(PlayerController.new);

/// 当前播放歌曲 ID。
final currentSongIdProvider = Provider<String?>((ref) {
  final playerState = ref.watch(playerControllerProvider);

  return playerState?.currentSongId;
});

/// 当前播放歌曲。
///
/// 根据当前歌曲 ID 从音乐数据库获取完整 SongModel。
final currentSongProvider = FutureProvider.autoDispose<SongModel?>((ref) async {
  final songId = ref.watch(currentSongIdProvider);

  if (songId == null) {
    return null;
  }

  final repository = MusicRepository();

  return repository.getSongById(songId);
});

/// 播放器控制器。
///
/// 职责：
///
/// 1. 管理播放队列
/// 2. 管理当前歌曲
/// 3. 管理播放位置
/// 4. 管理播放状态
/// 5. 调用 AudioPlayerService
/// 6. 持久化播放器状态
///
/// 真正的音频播放由 AudioPlayerService -> just_audio 负责。
class PlayerController extends Notifier<PlaybackState?> {
  late final PlayerDatabase _database;

  late final AudioPlayerService _audioPlayer;

  StreamSubscription<Duration>? _positionSubscription;

  StreamSubscription<PlayerState>? _playerStateSubscription;

  StreamSubscription<PlayerException>? _errorSubscription;

  /// 防止快速连续切歌时，旧的加载任务覆盖新的歌曲。
  int _operationId = 0;

  @override
  PlaybackState? build() {
    _database = PlayerDatabase.instance;

    _audioPlayer = AudioPlayerService();

    // =============================================================
    // just_audio -> Riverpod
    // =============================================================

    _listenToAudioPlayer();

    // =============================================================
    // 恢复 SQLite 中的播放器状态。
    // =============================================================

    _restore();

    // =============================================================
    // Provider 销毁时释放 just_audio。
    // =============================================================

    ref.onDispose(() {
      _positionSubscription?.cancel();
      _playerStateSubscription?.cancel();
      _errorSubscription?.cancel();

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
    //
    // just_audio 的 positionStream 会持续提供播放位置。
    //
    // 这里：
    //
    // just_audio
    //      ↓
    // updatePosition()
    //      ↓
    // Riverpod
    //
    // 不写 SQLite。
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
    // 播放器状态
    // ---------------------------------------------------------------

    _playerStateSubscription = _audioPlayer.playerStateStream.listen((
      playerState,
    ) {
      final current = state;

      if (current == null) {
        return;
      }

      // -----------------------------------------------------------
      // 歌曲播放完成。
      // -----------------------------------------------------------

      if (playerState.processingState == ProcessingState.completed) {
        _handleCompleted();
        return;
      }

      // -----------------------------------------------------------
      // 播放 / 暂停状态变化。
      // -----------------------------------------------------------

      if (current.isPlaying != playerState.playing) {
        state = current.copyWith(isPlaying: playerState.playing);
      }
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

    if (restoredState == null) {
      return;
    }

    state = restoredState;

    // ---------------------------------------------------------------
    // 如果之前是播放状态：
    //
    // SQLite
    //   ↓
    // 当前歌曲
    //   ↓
    // 音频文件
    //   ↓
    // 恢复到 position
    // ---------------------------------------------------------------

    if (restoredState.isPlaying) {
      await _loadCurrentSongAndPlay(
        restoredState,
        initialPosition: Duration(milliseconds: restoredState.positionMs),
      );
    }
  }

  // =================================================================
  // 播放新的 PlayRequest
  // =================================================================

  Future<void> play(PlayRequest request) async {
    if (request.songIds.isEmpty) {
      throw StateError('播放列表不能为空');
    }

    if (request.index < 0 || request.index >= request.songIds.length) {
      throw RangeError.index(request.index, request.songIds, 'index');
    }

    final newState = PlaybackState(
      queue: List.unmodifiable(request.songIds),
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    // ---------------------------------------------------------------
    // 立即更新 Riverpod。
    //
    // UI 不需要等待音频文件加载。
    // ---------------------------------------------------------------

    state = newState;

    // ---------------------------------------------------------------
    // SQLite 持久化。
    // ---------------------------------------------------------------

    _database
        .replaceQueue(
          songIds: request.songIds,
          currentIndex: request.index,
          positionMs: 0,
          isPlaying: true,
          source: request.source,
        )
        .catchError((e) {
          debugPrint('持久化队列失败: $e');
        });

    // ---------------------------------------------------------------
    // 真正开始播放。
    // ---------------------------------------------------------------

    await _loadCurrentSongAndPlay(newState);
  }

  // =================================================================
  // 播放指定 Queue 项
  // =================================================================

  Future<void> playAt(int index) async {
    final current = state;

    if (current == null) {
      throw StateError('播放器尚未初始化');
    }

    if (index < 0 || index >= current.queue.length) {
      throw RangeError.index(index, current.queue, 'index');
    }

    final newState = current.copyWith(
      currentIndex: index,
      positionMs: 0,
      isPlaying: true,
    );

    state = newState;

    await _database.updateCurrentIndex(
      currentIndex: index,
      positionMs: 0,
      isPlaying: true,
    );

    await _loadCurrentSongAndPlay(newState);
  }

  // =================================================================
  // 加载当前歌曲
  // =================================================================

  Future<void> _loadCurrentSongAndPlay(
    PlaybackState playbackState, {
    Duration initialPosition = Duration.zero,
  }) async {
    final songId = playbackState.currentSongId;

    if (songId == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 每次播放操作生成新的 ID。
    //
    // 例如：
    //
    // A 正在加载
    // ↓
    // 用户马上点击 B
    //
    // A 加载完成后不能重新播放 A。
    // ---------------------------------------------------------------

    final operationId = ++_operationId;

    final repository = MusicRepository();

    final song = await repository.getSongById(songId);

    if (!ref.mounted || operationId != _operationId) {
      return;
    }

    if (song == null) {
      debugPrint('找不到歌曲: $songId');

      state = playbackState.copyWith(isPlaying: false);

      return;
    }

    final filePath = song.path;

    if (filePath.trim().isEmpty) {
      debugPrint('歌曲文件路径为空: $songId');

      state = playbackState.copyWith(isPlaying: false);

      return;
    }

    try {
      await _audioPlayer.playFile(filePath, initialPosition: initialPosition);

      // -------------------------------------------------------------
      // 如果加载过程中用户又切了下一首：
      //
      // 当前操作已经失效。
      // -------------------------------------------------------------

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      final current = state;

      if (current == null) {
        return;
      }

      state = current.copyWith(
        positionMs: initialPosition.inMilliseconds,
        isPlaying: true,
      );
    } on PlayerInterruptedException {
      // -------------------------------------------------------------
      // 快速切歌时，just_audio 可能主动中断旧的加载操作。
      //
      // 这种情况不是播放错误。
      // -------------------------------------------------------------

      if (operationId != _operationId) {
        return;
      }

      debugPrint('歌曲加载被新的播放操作中断: $filePath');
    } catch (e, stack) {
      debugPrint(
        '加载歌曲失败: $filePath\n'
        '$e\n'
        '$stack',
      );

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      final current = state;

      if (current != null) {
        state = current.copyWith(isPlaying: false);
      }

      await _database.updatePosition(positionMs: 0, isPlaying: false);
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

  /// 播放。
  Future<void> resume() async {
    final current = state;

    if (current == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 已经有音频源时，直接恢复。
    // ---------------------------------------------------------------

    try {
      await _audioPlayer.play();

      if (!ref.mounted) {
        return;
      }

      final newPosition = _audioPlayer.position.inMilliseconds;

      state = current.copyWith(positionMs: newPosition, isPlaying: true);

      await _database.updatePosition(positionMs: newPosition, isPlaying: true);
    } catch (e) {
      debugPrint('恢复播放失败: $e');

      // -------------------------------------------------------------
      // 如果 AudioPlayer 当前没有音频源，
      // 重新加载当前歌曲。
      // -------------------------------------------------------------

      await _loadCurrentSongAndPlay(
        current,
        initialPosition: Duration(milliseconds: current.positionMs),
      );
    }
  }

  /// 暂停。
  Future<void> pause() async {
    final current = state;

    if (current == null) {
      return;
    }

    final positionMs = _audioPlayer.position.inMilliseconds;

    await _audioPlayer.pause();

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(positionMs: positionMs, isPlaying: false);

    await _database.updatePosition(positionMs: positionMs, isPlaying: false);
  }

  // =================================================================
  // Seek
  // =================================================================

  Future<void> seek(Duration position) async {
    final current = state;

    if (current == null) {
      return;
    }

    await _audioPlayer.seek(position);

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(positionMs: position.inMilliseconds);
  }

  // =================================================================
  // 下一首
  // =================================================================

  Future<void> next() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    final nextIndex = current.currentIndex + 1;

    if (nextIndex >= current.queue.length) {
      // 已经是最后一首。
      //
      // 暂时保持现有“顺序播放到末尾停止”的行为。
      final positionMs = _audioPlayer.position.inMilliseconds;

      state = current.copyWith(positionMs: positionMs, isPlaying: false);

      await _database.updatePosition(positionMs: positionMs, isPlaying: false);

      return;
    }

    await playAt(nextIndex);
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    final previousIndex = current.currentIndex - 1;

    if (previousIndex < 0) {
      // 已经是第一首。
      //
      // 保留原来的行为。
      return;
    }

    await playAt(previousIndex);
  }

  // =================================================================
  // 歌曲播放完成
  // =================================================================

  Future<void> _handleCompleted() async {
    final current = state;

    if (current == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 如果还有下一首：
    //
    // 自动播放下一首。
    // ---------------------------------------------------------------

    final nextIndex = current.currentIndex + 1;

    if (nextIndex < current.queue.length) {
      await playAt(nextIndex);
      return;
    }

    // ---------------------------------------------------------------
    // Queue 已经播放完成。
    //
    // 当前保持：
    //
    // 最后一首播放结束
    // ↓
    // 停止
    //
    // 后面接入 PlayMode 时再处理：
    // - 单曲循环
    // - 列表循环
    // - 随机播放
    // ---------------------------------------------------------------

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(
      positionMs: _audioPlayer.position.inMilliseconds,
      isPlaying: false,
    );

    await _database.updatePosition(
      positionMs: _audioPlayer.position.inMilliseconds,
      isPlaying: false,
    );
  }

  // =================================================================
  // 更新播放进度
  // =================================================================

  /// 更新播放进度。
  ///
  /// 这个方法可能非常高频调用。
  ///
  /// 这里只更新 Riverpod。
  ///
  /// 不写 SQLite。
  void updatePosition({required int positionMs, required bool isPlaying}) {
    final current = state;

    if (current == null) {
      return;
    }

    state = current.copyWith(positionMs: positionMs, isPlaying: isPlaying);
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
