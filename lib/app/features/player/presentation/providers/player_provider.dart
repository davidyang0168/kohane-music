import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart' hide PlaybackState;
import 'package:flutter/foundation.dart';
import '../../../../core/widgets/kohane_dialog.dart';
import 'package:flutter/material.dart';
import 'package:kohane/app/core/router.dart';
import 'package:kohane/app/core/widgets/kohane_toast.dart';
import '../../../songs/data/services/media_playback_resolver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kohane/app/core/audio/audio_service_initializer.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import '../../../../core/audio/audio_handler.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/repositories/music_repository.dart';
import '../../../songs/presentation/providers/song_list_provider.dart';
import '../../../songs/data/services/song_cover_resolver.dart';
import '../../../songs/data/services/song_lyrics_resolver.dart';
import '../../../settings/library/data/services/remote_audio_cache_service.dart';
import '../../../settings/library/data/services/remote_cache_settings.dart';
import '../../data/datasources/player_database.dart';
import '../../data/models/play_mode.dart';
import '../../data/models/play_request.dart';
import '../../data/models/playback_state.dart';
import '../../data/services/audio_player_service.dart';
import '../../data/services/play_statistics_service.dart';

/// PlayerController 的 Riverpod Provider。
///
/// 整个 App 共用一个播放器控制器。
final playerControllerProvider =
    NotifierProvider<PlayerController, PlaybackState?>(PlayerController.new);

/// 有效播放记录版本号。
///
/// 每成功记录一次有效播放（play_history + play_hourly_stats），
/// 版本号 +1。
///
/// 首页「常听精选」「今日雷达」等依赖播放统计的区域
/// 监听这个 Provider，播放后自动刷新。
final playRecordVersionProvider = StateProvider<int>((ref) {
  return 0;
});

/// 当前播放歌曲 ID。
final currentSongIdProvider = Provider<String?>((ref) {
  final playerState = ref.watch(playerControllerProvider);

  return playerState?.currentSongId;
});

/// 当前播放歌曲。
final currentSongProvider = FutureProvider.autoDispose<SongModel?>((ref) async {
  final songId = ref.watch(currentSongIdProvider);
  // 封面/色板/歌词/时长入库后重新读库
  ref.watch(songMetadataRevisionProvider);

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
///
/// 初始值由 PlayerController._restore() 从 SQLite 恢复，
/// 在恢复完成之前读取到的都是这里的默认值（顺序播放）。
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

  /// 播放统计服务。
  late final PlayStatisticsService _playStatistics;

  StreamSubscription<Duration>? _positionSubscription;

  StreamSubscription<PlayerState>? _playerStateSubscription;

  StreamSubscription<PlayerException>? _errorSubscription;

  StreamSubscription<int?>? _currentIndexSubscription;

  /// 防止快速连续切歌时旧操作覆盖新操作。
  int _operationId = 0;

  /// 防止歌曲切换过程中重复处理 currentIndex。
  ///
  /// 使用 token（Object 身份）而不是布尔值：
  /// 并发切换（连点下一首、播放中点击新歌单）时，
  /// 后一个操作释放保护不会误清除前一个操作还未结束的保护，
  /// 避免被保护的 currentIndex 事件泄漏处理导致状态错位。
  Object? _indexChangeGuard;

  /// 防止切歌/重载播放列表过程中，playing 流把 isPlaying 打成 false
  /// 导致 UI 闪烁。
  ///
  /// 道理同 _indexChangeGuard。
  Object? _playingChangeGuard;

  // =================================================================
  // 播放进度定时持久化 (SQLite)
  // =================================================================

  /// 上一次保存播放进度到 SQLite 的时间戳（毫秒）。
  /// 用于每隔 10 秒定时写库。
  int _lastDbSavedPositionMs = 0;

  // =================================================================
  // 播放统计
  // =================================================================

  /// 当前歌曲这一轮播放是否已经统计过。
  ///
  /// false：
  ///
  /// 还没有达到播放阈值。
  ///
  /// true：
  ///
  /// 已经达到阈值并记录过一次。
  ///
  /// 注意：
  ///
  /// 这个变量只表示“当前这一轮播放”。
  ///
  /// 单曲循环重新开始后会重新变成 false。
  bool _playCountedForCurrentSession = false;

  /// 上一次收到的播放位置。
  ///
  /// 用于辅助判断单曲循环是否已经从歌曲结尾重新回到开头。
  int _lastPositionMs = 0;

  /// 当前播放统计对应的歌曲 ID。
  ///
  /// 防止歌曲切换过程中旧的 positionStream
  /// 被错误地统计到新歌曲。
  String? _playStatisticsSongId;

  @override
  PlaybackState? build() {
    _database = PlayerDatabase.instance;

    // >>> 复用系统播放栏 Handler 内部的 AudioPlayer，
    // >>> 保证系统栏按钮和业务层操作同一个播放器。
    _audioPlayer = AudioPlayerService(
      player: AudioServiceInitializer.handler.player,
    );

    _playStatistics = PlayStatisticsService();

    // ===============================================================
    // just_audio -> Riverpod
    // ===============================================================

    _listenToAudioPlayer();

    // ===============================================================
    // 恢复 SQLite 状态
    // ===============================================================

    _restore();

    // ===============================================================
    // 系统播放栏按钮 -> PlayerController
    //
    // 复用 App 现有的 resume / pause / seek / next / previous，
    // 保证通知栏里的行为和 App 内完全一致。
    // ===============================================================

    final KohaneAudioHandler handler = AudioServiceInitializer.handler;

    handler
      ..onPlay = resume
      ..onPause = pause
      ..onSeek = seek
      ..onSkipToNext = next
      ..onSkipToPrevious = previous;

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
  // 并发保护（token 化）
  // =================================================================

  /// 持有一次「忽略底层状态上报」的保护。
  ///
  /// 返回的 guard 必须在 finally 中配合 [_releaseGuard] 释放。
  ///
  /// 用 token 而不是布尔值：并发切换（连点下一首、播放中点击新歌单）
  /// 时，各操作互不干扰，不会互相清除对方的保护。
  Object _holdStateGuards({bool index = true, bool playing = true}) {
    final guard = Object();

    if (index) {
      _indexChangeGuard = guard;
    }

    if (playing) {
      _playingChangeGuard = guard;
    }

    return guard;
  }

  /// 释放 [_holdStateGuards] 持有的保护。
  ///
  /// 只有 guard 的持有者本人才能解除保护：
  /// 持有期间如果已有新操作接管了保护，本次释放不生效，
  /// 防止并发切换提前清除别人的保护。
  void _releaseGuard(Object guard, {bool index = true, bool playing = true}) {
    if (index && identical(_indexChangeGuard, guard)) {
      _indexChangeGuard = null;
    }

    if (playing && identical(_playingChangeGuard, guard)) {
      _playingChangeGuard = null;
    }
  }

  // =================================================================
  // 播放统计
  // =================================================================

  /// 开始一个新的播放统计周期。
  ///
  /// 以下情况都会调用：
  ///
  /// 1. 用户播放新的歌曲
  /// 2. 用户重新播放 Queue 中的歌曲
  /// 3. 单曲循环重新开始
  ///
  /// 暂停 / 继续不会调用。
  void _startNewPlayStatisticsSession() {
    _playCountedForCurrentSession = false;
    _lastPositionMs = 0;
    _lastDbSavedPositionMs = 0; // 切歌/新轮次时重置自动保存基准
    _playStatisticsSongId = state?.currentSongId;
  }

  /// 重置当前播放统计状态。
  ///
  /// 下一次播放时会重新建立统计周期。
  void _resetPlayStatisticsSession() {
    _playCountedForCurrentSession = false;
    _lastPositionMs = 0;
    _lastDbSavedPositionMs = 0;
    _playStatisticsSongId = null;
  }

  /// 检查当前播放进度是否达到统计阈值。
  ///
  /// 达到阈值后：
  ///
  /// 1. 当前播放周期只记录一次
  /// 2. 写入 play_hourly_stats
  ///
  /// 单曲循环重新开始后，
  /// _playCountedForCurrentSession 会被重置，
  /// 所以下一轮可以再次统计。
  Future<void> _checkPlayStatistics(int positionMs) async {
    final current = state;

    if (current == null) {
      return;
    }

    final songId = current.currentSongId;

    if (songId == null || songId.isEmpty) {
      return;
    }

    // ---------------------------------------------------------------
    // 当前播放周期已经统计过。
    // ---------------------------------------------------------------

    if (_playCountedForCurrentSession) {
      return;
    }

    // ---------------------------------------------------------------
    // 防止歌曲切换过程中，
    // 旧歌曲的 positionStream 被统计到新歌曲。
    // ---------------------------------------------------------------

    if (_playStatisticsSongId != songId) {
      return;
    }

    final duration = _audioPlayer.duration;

    if (duration == null) {
      return;
    }

    final durationMs = duration.inMilliseconds;

    if (durationMs <= 0) {
      return;
    }

    // ---------------------------------------------------------------
    // 判断是否达到播放阈值。
    // ---------------------------------------------------------------

    final reached = await _playStatistics.hasReachedThreshold(
      positionMs: positionMs,
      durationMs: durationMs,
    );

    if (!reached) {
      return;
    }

    // ---------------------------------------------------------------
    // positionStream 是异步的。
    //
    // 在真正写入数据库之前再次检查，
    // 防止连续 positionStream 导致重复记录。
    // ---------------------------------------------------------------

    if (_playCountedForCurrentSession) {
      return;
    }

    _playCountedForCurrentSession = true;

    try {
      await _playStatistics.recordPlay(songId);

      // 通知所有监听方刷新依赖播放统计的界面
      // （例如首页「常听精选」「今日雷达」）。
      ref.read(playRecordVersionProvider.notifier).state++;

      debugPrint(
        '播放统计 +1: '
        'songId=$songId, '
        'position=${positionMs}ms, '
        'duration=${durationMs}ms',
      );
    } catch (e) {
      // 数据库写入失败时恢复状态，
      // 后面的 positionStream 可以再次尝试。
      _playCountedForCurrentSession = false;

      debugPrint('保存播放统计失败: $e');
    }
  }

  /// 判断是否发生了单曲循环重新开始。
  ///
  /// 例如：
  ///
  /// 第一轮：
  ///
  /// 0ms
  /// ↓
  /// 30000ms
  /// ↓
  /// 60000ms
  ///
  /// 第二轮：
  ///
  /// 60000ms
  /// ↓
  /// 0ms
  ///
  /// 当 position 从接近歌曲结尾突然回到开头时，
  /// 说明 just_audio 开始了下一轮循环。
  bool _isSingleLoopRestart({
    required int positionMs,
    required int durationMs,
  }) {
    if (durationMs <= 0) {
      return false;
    }

    if (_lastPositionMs <= 0) {
      return false;
    }

    // 上一次已经接近歌曲结尾。
    final wasNearEnd = _lastPositionMs >= (durationMs * 0.8);

    // 当前已经回到歌曲开头。
    final returnedToStart = positionMs <= (durationMs * 0.1);

    return wasNearEnd && returnedToStart;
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

      final positionMs = position.inMilliseconds;

      final duration = _audioPlayer.duration;

      // -------------------------------------------------------------
      // 单曲循环重新开始。
      // -------------------------------------------------------------

      if (duration != null &&
          _isSingleLoopRestart(
            positionMs: positionMs,
            durationMs: duration.inMilliseconds,
          )) {
        final mode = ref.read(playModeProvider);

        if (mode == PlayMode.singleLoop) {
          _startNewPlayStatisticsSession();
        }
      }

      // 加载新列表期间不跟随底层 playing，避免 isPlaying 被打成 false 闪烁。
      //
      // 播完（completed）后 just_audio 的 playing 仍是 true，
      // 但 App 已经停止（_stopAtEnd 置为 false），
      // 不能把 isPlaying 打回 true 造成播放按钮闪烁。
      final completed =
          _audioPlayer.playerState.processingState == ProcessingState.completed;

      final isPlaying = (_playingChangeGuard != null || completed)
          ? current.isPlaying
          : _audioPlayer.playing;

      updatePosition(positionMs: positionMs, isPlaying: isPlaying);

      // -------------------------------------------------------------
      // 每隔 10 秒（10,000 ms）自动持久化播放进度到 SQLite
      // -------------------------------------------------------------

      if (_audioPlayer.playing &&
          (positionMs - _lastDbSavedPositionMs).abs() >= 10000) {
        _lastDbSavedPositionMs = positionMs;
        _database
            .updatePosition(positionMs: positionMs, isPlaying: true)
            .catchError((e) {
              debugPrint('自动保存播放进度失败: $e');
            });
      }

      // -------------------------------------------------------------
      // 检查播放统计。
      // -------------------------------------------------------------

      if (_audioPlayer.playing) {
        _checkPlayStatistics(positionMs);
      }

      _lastPositionMs = positionMs;
    });

    // ---------------------------------------------------------------
    // 播放状态
    // ---------------------------------------------------------------

    _playerStateSubscription = _audioPlayer.playerStateStream.listen((
      playerState,
    ) {
      final current = state;

      if (current == null) {
        return;
      }

      // -------------------------------------------------------------
      // 歌曲播放完成。
      // -------------------------------------------------------------

      if (playerState.processingState == ProcessingState.completed) {
        final mode = ref.read(playModeProvider);

        // 逻辑队列：播放器只有一首，必须由 App 推进下一首。
        if (_isLogicalQueueMode(current)) {
          unawaited(_onLogicalTrackCompleted(current, mode));
          return;
        }

        if (mode == PlayMode.singleLoop) {
          _startNewPlayStatisticsSession();
        } else if (mode == PlayMode.sequence || mode == PlayMode.shuffle) {
          // 只有真正播完整个队列（hasNext == false）才停止 App 状态。
          //
          // 中间歌曲播完时 just_audio 会自动续播下一首，
          // completed 只是「上一首结束 -> 下一首加载」之间的过渡态：
          //
          // - 过渡态如果调 _stopAtEnd()（isPlaying=false + 写库），
          //   会和紧接而来的 currentIndexStream -> _applyIndexSwitch
          //   （isPlaying=true）竞争，造成播放状态抖动和错误写库；
          // - 过渡态的歌曲切换统一交给 currentIndexStream 处理。
          if (!_audioPlayer.hasNext) {
            _handleCompleted();
          }
        }

        return;
      }

      // -------------------------------------------------------------
      // 播放 / 暂停状态
      // -------------------------------------------------------------

      if (_playingChangeGuard != null) {
        return;
      }

      // completed 事件在上面已经 return 了，这里只同步非 completed 的
      // playing 变化（暂停 / 播放 / 切歌）。
      if (current.isPlaying != playerState.playing) {
        state = current.copyWith(isPlaying: playerState.playing);
      }
    });

    // ---------------------------------------------------------------
    // 当前歌曲索引
    // ---------------------------------------------------------------

    _currentIndexSubscription = _audioPlayer.currentIndexStream.listen((index) {
      if (index == null) {
        return;
      }

      if (_indexChangeGuard != null) {
        return;
      }

      final current = state;

      if (current == null) {
        return;
      }

      // 逻辑队列模式：播放器序列只有当前一首，just_audio 索引恒为 0，
      // 不能用来改 state.currentIndex（否则选中态永远停在队首）。
      if (_isLogicalQueueMode(current)) {
        return;
      }

      if (index < 0 || index >= current.queue.length) {
        return;
      }

      if (current.currentIndex == index) {
        return;
      }

      // 切换歌曲（更新 state、播放统计和 SQLite）。
      unawaited(_applyIndexSwitch(index));
    });

    // ---------------------------------------------------------------
    // 播放错误
    // ---------------------------------------------------------------

    _errorSubscription = _audioPlayer.errorStream.listen((error) {
      debugPrint(
        '[KohanePlay] just_audio errorStream '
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
    // ===============================================================
    // 恢复历史播放模式
    //
    // 必须在下面的判空返回之前读取：
    //
    // playback_state 行只在第一次 replaceQueue 之后才存在，
    // 如果用户从未播放过任何歌曲就直接 return，
    // 他第一次切换的播放模式将永远无法被恢复。
    // ===============================================================

    // 在第一次 await 之前递增操作号：
    // 恢复期间用户可能已经开始点歌，
    // 用户的新操作必须能使本次恢复的 setPlaylist 失效，
    // 避免冷启动恢复覆盖用户最新的操作。
    final operationId = ++_operationId;

    final restoredMode = await _database.loadPlayMode();

    if (!ref.mounted || operationId != _operationId) {
      return;
    }

    ref.read(playModeProvider.notifier).state = restoredMode;

    final restoredState = await _database.restoreState();

    if (!ref.mounted || operationId != _operationId) {
      return;
    }

    if (restoredState == null || restoredState.queue.isEmpty) {
      return;
    }

    state = restoredState.copyWith(isPlaying: false);
    AudioServiceInitializer.handler.setQueueIndex(
      restoredState.currentIndex.clamp(0, restoredState.queue.length - 1),
    );

    _startNewPlayStatisticsSession();

    try {
      // 与 play() 一致：只解析当前曲，避免启动时对远程队列逐首 fs/get。
      final idx = restoredState.currentIndex.clamp(
        0,
        restoredState.queue.length - 1,
      );
      final focusId = restoredState.queue[idx];
      debugPrint(
        '[KohanePlay] _restore resolve ONLY current index=$idx id=$focusId',
      );
      final playables = await _getSongPlayables([focusId]);
      final paths = playables.paths;

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      if (paths.isEmpty) {
        debugPrint('恢复播放列表失败：当前歌曲不存在');

        state = restoredState.copyWith(isPlaying: false);

        return;
      }

      await _audioPlayer.setPlaylist(
        filePaths: paths,
        httpHeaders: playables.headers,
        initialIndex: 0,
        initialPosition: Duration(milliseconds: restoredState.positionMs),
      );

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      // >>> 同步系统播放栏队列。
      unawaited(_syncSystemQueue(restoredState.queue));

      // 恢复播放列表后应用历史播放模式，
      // 不再硬编码顺序播放。
      await _applyPlayMode(restoredMode, persist: false);
    } catch (e, stack) {
      debugPrint(
        '恢复播放器失败:\n'
        '$e\n'
        '$stack',
      );

      // 失败是用户新操作（新的 setPlaylist）导致时，
      // 不能再用旧状态覆盖用户最新的操作。
      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      state = restoredState.copyWith(isPlaying: false);
      _notifyPlayFailure(e);
    }
  }

  // =================================================================
  // 播放失败提示
  // =================================================================

  /// 播放/解析失败时弹窗提示用户（不抛未处理异常）。
  void _notifyPlayFailure(Object error) {
    final message = mediaSourceErrorMessage(error);
    debugPrint('[KohanePlay] play failure dialog: $message');

    void showUi() {
      final nav = AppRouter.rootNavigatorKey.currentState;
      final ctx = nav?.context ?? AppRouter.rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) {
        debugPrint('[KohanePlay] dialog skipped: no navigator context');
        return;
      }

      KohaneAlertDialog.showInfo(
        context: ctx,
        topIcon: Icons.music_off_rounded,
        title: '无法播放',
        message: message,
        confirmText: '知道了',
      );
    }

    // 等当前帧结束，避免在同步路径里 Navigator 未就绪
    WidgetsBinding.instance.addPostFrameCallback((_) => showUi());
  }


  // =================================================================
  // 获取歌曲文件路径
  // =================================================================

  Future<({List<String> paths, List<Map<String, String>?> headers})>
  _getSongPlayables(List<String> songIds) async {
    final repository = MusicRepository();
    final resolver = MediaPlaybackResolver();

    final paths = <String>[];
    final headers = <Map<String, String>?>[];

    debugPrint(
      '[KohanePlay] _getSongPlayables count=${songIds.length} ids=$songIds',
    );

    for (final songId in songIds) {
      final song = await repository.getSongById(songId);

      if (song == null || song.path.trim().isEmpty) {
        debugPrint('[KohanePlay] song missing or empty path id=$songId');
        throw StateError('找不到歌曲文件: $songId');
      }

      debugPrint(
        '[KohanePlay] resolve song id=$songId '
        'sourceType=${song.sourceType} sourceId=${song.sourceId} '
        'path=${song.path}',
      );

      // 本地：文件路径；OpenList：http(s) 直链 + Authorization。
      try {
        final media = await resolver.resolve(song);
        debugPrint(
          '[KohanePlay] resolved uri=${media.uri} '
          'hasHeaders=${media.headers != null} '
          'isNetwork=${media.isNetwork}',
        );
        paths.add(media.uri);
        headers.add(media.headers);
      } catch (e, st) {
        debugPrint('[KohanePlay] resolve FAILED id=$songId error=$e');
        debugPrint('[KohanePlay] stack: $st');
        rethrow;
      }
    }

    return (paths: paths, headers: headers);
  }

  Future<List<String>> _getSongPaths(List<String> songIds) async {
    final r = await _getSongPlayables(songIds);
    return r.paths;
  }

  // =================================================================
  // 系统播放栏队列同步
  // =================================================================

  /// 把歌曲 ID 列表转换成 MediaItem 列表，同步给系统播放栏。
  ///
  /// 只影响系统栏的标题 / 歌手 / 封面 / 队列显示，
  /// 不参与音频播放逻辑，失败时仅打印日志，不影响播放。
  Future<void> _syncSystemQueue(List<String> songIds) async {
    final operationId = _operationId;

    try {
      final repository = MusicRepository();

      final items = <MediaItem>[];

      for (final songId in songIds) {
        // 播放列表已被更新的操作覆盖，放弃这次同步。
        if (operationId != _operationId) {
          return;
        }

        final song = await repository.getSongById(songId);

        if (song == null) {
          continue;
        }

        items.add(_buildMediaItem(song));
      }

      if (operationId != _operationId) {
        return;
      }

      final idx = state?.currentIndex ?? 0;
      AudioServiceInitializer.handler.syncQueue(items, currentIndex: idx);
    } catch (e) {
      debugPrint('同步系统播放栏队列失败: $e');
    }
  }

  /// 元数据补全后刷新通知栏当前项。
  Future<void> _refreshSystemMediaItem(String songId) async {
    try {
      final st = state;
      if (st == null) return;
      final idx = st.queue.indexOf(songId);
      if (idx < 0) return;
      final song = await MusicRepository().getSongById(songId);
      if (song == null) return;
      AudioServiceInitializer.handler.updateItemAt(idx, _buildMediaItem(song));
    } catch (e) {
      debugPrint('刷新系统播放栏失败: $e');
    }
  }

  /// SongModel -> 系统播放栏 MediaItem。
  MediaItem _buildMediaItem(SongModel song) {
    // song.duration 是 MusicFile.duration 的字符串形式，
    // 按毫秒解析；解析失败时系统栏不显示时长，不影响播放
    // （播放统计等逻辑使用的是播放器的真实时长）。
    final durationMs = int.tryParse(song.duration);

    final title = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;

    final artist = (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';

    return MediaItem(
      id: song.id,
      album: (song.album != null && song.album!.trim().isNotEmpty)
          ? song.album!
          : '本地音乐',
      title: title,
      artist: artist,
      duration: durationMs != null ? Duration(milliseconds: durationMs) : null,
      artUri: song.coverThumbnailPath != null
          ? Uri.file(song.coverThumbnailPath!)
          : null,
      extras: {'filePath': song.path},
    );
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

    // 在第一次 await 之前递增操作号：
    // play 排队期间（写库 / 查询歌曲路径）用户可能发起新的切换，
    // 新操作必须能使本次 play 后续尚未执行的 setPlaylist 失效，
    // 避免旧播放请求覆盖用户最新的操作。
    final operationId = ++_operationId;

    final newState = PlaybackState(
      queue: List.unmodifiable(request.songIds),
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    state = newState;
    AudioServiceInitializer.handler.setQueueIndex(request.index);

    _startNewPlayStatisticsSession();

    await _database.replaceQueue(
      songIds: request.songIds,
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    // 日志证据：对整队 272 首逐个 fs/get 会卡死点播。
    // 只解析当前要播的一首；队列 ID 仍完整保存在 state。
    final focusId = request.songIds[request.index];
    debugPrint(
      '[KohanePlay] play() resolve ONLY current '
      'index=${request.index} id=$focusId queueLen=${request.songIds.length}',
    );

    late final ({List<String> paths, List<Map<String, String>?> headers})
        playables;
    try {
      playables = await _getSongPlayables([focusId]);
    } catch (e, st) {
      debugPrint('[KohanePlay] play() resolve FAILED: $e');
      debugPrint('[KohanePlay] stack: $st');
      if (ref.mounted && operationId == _operationId) {
        state = newState.copyWith(isPlaying: false);
        _notifyPlayFailure(e);
      }
      return;
    }

    final paths = playables.paths;
    debugPrint(
      '[KohanePlay] play() resolve done paths=${paths.length} '
      'uri=${paths.isNotEmpty ? paths.first : "empty"}',
    );

    if (!ref.mounted || operationId != _operationId) {
      return;
    }

    final guard = _holdStateGuards();

    try {
      await _audioPlayer.setPlaylist(
        filePaths: paths,
        httpHeaders: playables.headers,
        initialIndex: 0,
        initialPosition: Duration.zero,
      );
      debugPrint('[KohanePlay] play() setPlaylist ok (single current track)');

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      unawaited(_persistDurationIfNeeded(focusId));
      unawaited(_enrichMetadataAfterPlay(focusId));
      unawaited(_cacheRemoteIfNeeded(
        focusId,
        paths.isNotEmpty ? paths.first : null,
        playables.headers.isNotEmpty ? playables.headers.first : null,
      ));

      // >>> 同步系统播放栏队列。
      unawaited(_syncSystemQueue(request.songIds));

      await _applyPlayMode(ref.read(playModeProvider), persist: false);

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      state = newState.copyWith(isPlaying: true, positionMs: 0);
    } catch (e, st) {
      debugPrint('[KohanePlay] play() setPlaylist/apply FAILED: $e');
      debugPrint('[KohanePlay] stack: $st');
      if (ref.mounted && operationId == _operationId) {
        state = newState.copyWith(isPlaying: false);
        _notifyPlayFailure(e);
      }
      return;
    } finally {
      _releaseGuard(guard);
    }

    // just_audio 的 play() Future 要等暂停/停止/播完才会完成。
    //
    // 列表循环（LoopMode.all）下播放永远不会「播完」，
    // 如果带着保护等待 play()，
    // 切歌的 currentIndex 事件会被永久忽略，
    // 出现「声音切了但标题/封面/歌词不更新」的问题。
    unawaited(
      _audioPlayer.play().catchError((Object e) {
        debugPrint('开始播放失败: $e');
      }),
    );
  }

  // =================================================================
  // 下一首播放
  // =================================================================

  /// 将歌曲插入到当前播放歌曲的下一位。
  ///
  /// 若当前没有队列，则直接开始播放这首歌。
  Future<void> playNext({
    required String songId,
    required SongSource source,
  }) async {
    final current = state;

    // 队列为空 → 直接播放
    if (current == null || current.queue.isEmpty) {
      await play(PlayRequest(source: source, songIds: [songId], index: 0));
      return;
    }

    final insertIndex = current.currentIndex + 1;
    final newQueue = List<String>.from(current.queue)
      ..insert(insertIndex, songId);

    // 先更新内存状态（currentIndex 不变）
    state = current.copyWith(queue: List.unmodifiable(newQueue));

    try {
      final song = await _getSingleSong(songId);

      if (!ref.mounted) {
        return;
      }

      final playable = await MediaPlaybackResolver().resolve(song);
      await _audioPlayer.insertFile(
        insertIndex,
        playable.uri,
        headers: playable.headers,
      );

      // >>> 同步系统播放栏队列。
      AudioServiceInitializer.handler.insertItem(
        insertIndex,
        _buildMediaItem(song),
      );

      if (!ref.mounted) {
        return;
      }

      await _database.replaceQueue(
        songIds: newQueue,
        currentIndex: current.currentIndex,
        positionMs: current.positionMs,
        isPlaying: current.isPlaying,
        source: current.source,
      );
    } catch (e) {
      // 失败时回滚内存状态
      if (ref.mounted) {
        state = current;
      }
      debugPrint('下一首播放失败: $e');
      rethrow;
    }
  }

  // =================================================================
  // 加入播放队列
  // =================================================================

  /// 将歌曲追加到播放队列末尾。
  ///
  /// 若当前没有队列，则直接开始播放这首歌。
  Future<void> addToQueue({
    required String songId,
    required SongSource source,
  }) async {
    final current = state;

    // 队列为空 → 直接播放
    if (current == null || current.queue.isEmpty) {
      await play(PlayRequest(source: source, songIds: [songId], index: 0));
      return;
    }

    final newQueue = List<String>.from(current.queue)..add(songId);

    state = current.copyWith(queue: List.unmodifiable(newQueue));

    try {
      final song = await _getSingleSong(songId);

      if (!ref.mounted) {
        return;
      }

      final playable = await MediaPlaybackResolver().resolve(song);
      await _audioPlayer.addFile(playable.uri, headers: playable.headers);

      // >>> 同步系统播放栏队列。
      AudioServiceInitializer.handler.addItem(_buildMediaItem(song));

      if (!ref.mounted) {
        return;
      }

      await _database.replaceQueue(
        songIds: newQueue,
        currentIndex: current.currentIndex,
        positionMs: current.positionMs,
        isPlaying: current.isPlaying,
        source: current.source,
      );
    } catch (e) {
      if (ref.mounted) {
        state = current;
      }
      debugPrint('加入播放队列失败: $e');
      rethrow;
    }
  }

  /// 获取单首歌曲。
  Future<SongModel> _getSingleSong(String songId) async {
    final repository = MusicRepository();
    final song = await repository.getSongById(songId);

    if (song == null || song.path.trim().isEmpty) {
      throw StateError('找不到歌曲文件: $songId');
    }

    return song;
  }

  /// 获取单首歌曲的可播放路径（本地文件或 http 直链）。
  Future<String> _getSingleSongPath(String songId) async {
    final song = await _getSingleSong(songId);
    return MediaPlaybackResolver().resolvePlayablePath(song);
  }

  // =================================================================
  // 播放首页系统歌单
  // =================================================================
  Future<void> playSystemPlaylist({
    required List<String> songIds,
    required int index,
    required SongSource source,
    required PlayMode mode,
  }) async {
    if (songIds.isEmpty) {
      return;
    }

    // 不再先 clear()：避免 state=null 导致首页播放按钮先灭再亮闪烁。
    // play() 会整体替换队列并 setPlaylist，足以覆盖旧播放。
    //
    // persist: false —— 首页系统歌单切模式只是本次播放的行为，
    // 不写入 SQLite，避免覆盖用户在播放器页面手动选择的播放模式。
    await setPlayMode(mode, persist: false);

    await play(PlayRequest(source: source, songIds: songIds, index: index));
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

    await _playIndexSafely(index);
  }

  /// 安全地切换到指定歌曲索引。
  ///
  /// [play]
  ///     true：切换后强制开始播放（点歌、恢复播放）
  ///     false：保持原来的播放/暂停状态（点击下一首/上一首）
  ///
  /// 为什么叫「安全」：
  ///
  /// 1. loading 状态下会静默忽略 seek（不抛错、也不切换），
  ///    直接调用 playAt 可能整次点击都丢失。
  ///
  /// 这里：
  ///
  /// 1. loading 时先等它结束
  /// 2. seek 之后验证 currentIndex 是否真的切过去了
  /// 3. 没有切过去就重试
  Future<void> _playIndexSafely(int index, {bool play = true}) async {
    final current = state;

    if (current == null) {
      return;
    }

    if (index < 0 || index >= current.queue.length) {
      return;
    }

    // completed 状态下 just_audio 的 playing 仍是 true，
    // seek 到新索引后会自动续播；
    // 此时用户主动切歌应视为播放意图，不能保持暂停。
    final wasCompleted =
        _audioPlayer.playerState.processingState == ProcessingState.completed;

    final newState = current.copyWith(
      currentIndex: index,
      positionMs: 0,
      isPlaying: play || wasCompleted || current.isPlaying,
    );

    state = newState;
    AudioServiceInitializer.handler.setQueueIndex(index);

    _startNewPlayStatisticsSession();

    final operationId = ++_operationId;

    final guard = _holdStateGuards();

    var switched = false;

    try {
      // 播放器可能只有「当前一首」源（远程队列避免预解析整队）。
      // 逻辑索引与 just_audio 索引不一致时，按 songId 重新 setPlaylist。
      final sequenceLen = _audioPlayer.sequenceLength;
      final needResolveSource =
          sequenceLen <= 1 || index >= sequenceLen;

      if (needResolveSource) {
        final songId = current.queue[index];
        debugPrint(
          '[KohanePlay] _playIndexSafely resolve on demand '
          'logicalIndex=$index id=$songId sequenceLen=$sequenceLen',
        );
        try {
          final playables = await _getSongPlayables([songId]);
          if (!ref.mounted || operationId != _operationId) {
            return;
          }
          await _audioPlayer.setPlaylist(
            filePaths: playables.paths,
            httpHeaders: playables.headers,
            initialIndex: 0,
            initialPosition: Duration.zero,
          );
          unawaited(_persistDurationIfNeeded(songId));
          unawaited(_enrichMetadataAfterPlay(songId));
          unawaited(_cacheRemoteIfNeeded(
            songId,
            playables.paths.isNotEmpty ? playables.paths.first : null,
            playables.headers.isNotEmpty ? playables.headers.first : null,
          ));
          switched = true;
        } catch (e, st) {
          debugPrint('[KohanePlay] _playIndexSafely resolve FAILED: $e');
          debugPrint('[KohanePlay] stack: $st');
          if (ref.mounted && operationId == _operationId) {
            state = current.copyWith(isPlaying: false);
            _notifyPlayFailure(e);
          }
          return;
        }
        if (play || wasCompleted || current.isPlaying) {
          unawaited(
            _audioPlayer.play().catchError((Object e) {
              debugPrint('[KohanePlay] play after index switch failed: $e');
            }),
          );
        }
      } else {
        for (var attempt = 0; attempt < 5 && !switched; attempt++) {
          if (_audioPlayer.playerState.processingState ==
              ProcessingState.loading) {
            // 等 loading 结束再 seek，否则这次 seek 会被静默忽略。
            await _audioPlayer.playerStateStream
                .firstWhere((s) => s.processingState != ProcessingState.loading)
                .timeout(
                  const Duration(seconds: 3),
                  onTimeout: () => _audioPlayer.playerState,
                );
          }

          if (play) {
            await _audioPlayer.playAt(index);
          } else {
            await _audioPlayer.seekTo(index);
          }

          // seek 返回不代表索引已切换（loading 期间可能被静默忽略），
          // 以 currentIndex 实际变化为准。
          switched = _audioPlayer.currentIndex == index;

          if (!switched) {
            // 切换没有生效（例如正好撞上 loading），稍后重试。
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
        }
      }

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      if (switched) {
        // 以 just_audio 的实际播放状态回写，
        // 避免底层状态（例如 completed 自动续播）与应用状态长期不一致。
        final actualPlaying = _audioPlayer.playing;

        state = newState.copyWith(isPlaying: actualPlaying);

        await _database.updateCurrentIndex(
          currentIndex: index,
          positionMs: 0,
          isPlaying: actualPlaying,
        );
      } else {
        debugPrint(
          '切歌失败: index=$index, currentIndex=${_audioPlayer.currentIndex}',
        );

        // 切换失败：回滚到原来的状态，避免 UI 显示的歌和声音不一致。
        state = current.copyWith(
          positionMs: current.positionMs,
          isPlaying: _audioPlayer.playing,
        );
      }
    } finally {
      _releaseGuard(guard);
    }
  }

  /// 把 App 状态切换到指定歌曲索引。
  ///
  /// 调用时机：
  ///
  /// 1. just_audio 的 currentIndexStream 广播新索引时（自动切歌）
  /// 2. next() 的随机播放手动切歌之后
  ///
  /// isPlaying 默认取 just_audio 的实际播放状态，
  /// 这样随机顺序耗尽后切歌（playing 仍是 true）能正确记录为播放中。



  /// 远程曲直链播放时后台边下边缓存（完整后下次走本地文件，仍为远程源）。
  Future<void> _cacheRemoteIfNeeded(
    String songId,
    String? playUri,
    Map<String, String>? headers,
  ) async {
    try {
      if (playUri == null || playUri.isEmpty) return;
      if (!playUri.startsWith('http://') && !playUri.startsWith('https://')) {
        return; // 已是本地缓存或本地文件
      }
      final config = await RemoteCacheConfig.load();
      if (!config.enabled || !config.cacheWhilePlaying) return;

      final song = await MusicRepository().getSongById(songId);
      if (song == null || !song.isOpenListSource) return;

      final size = int.tryParse(song.size);
      // 只保当前曲缓存任务，取消其它后台下载，避免多路抢带宽
      RemoteAudioCacheService.instance.cancelAllExcept(songId);
      unawaited(
        RemoteAudioCacheService.instance.enqueueCacheWhilePlaying(
          song: song,
          url: playUri,
          headers: headers,
          config: config,
          expectedSize: size != null && size > 0 ? size : null,
        ),
      );

      if (config.prefetchNext) {
        final st = state;
        if (st != null && st.queue.length > 1) {
          final nextIdx = (st.currentIndex + 1) % st.queue.length;
          final nextId = st.queue[nextIdx];
          if (nextId != songId) {
            unawaited(_prefetchRemoteSong(nextId, config));
          }
        }
      }
    } catch (e) {
      debugPrint('[KohanePlay] cache enqueue failed: $e');
    }
  }

  Future<void> _prefetchRemoteSong(
    String songId,
    RemoteCacheConfig config,
  ) async {
    try {
      final song = await MusicRepository().getSongById(songId);
      if (song == null || !song.isOpenListSource) return;
      final cached =
          await RemoteAudioCacheService.instance.localPathIfComplete(song);
      if (cached != null) return;
      final playable = await MediaPlaybackResolver().resolve(song);
      if (!playable.isNetwork) return;
      final size = int.tryParse(song.size);
      await RemoteAudioCacheService.instance.enqueueCacheWhilePlaying(
        song: song,
        url: playable.uri,
        headers: playable.headers,
        config: config,
        expectedSize: size != null && size > 0 ? size : null,
      );
    } catch (e) {
      debugPrint('[KohanePlay] prefetch failed: $e');
    }
  }

  /// 播放后补封面/色板（及可能的歌词侧写在播放页），入库后通知 UI 局部刷新。
  Future<void> _enrichMetadataAfterPlay(String songId) async {
    try {
      final repo = MusicRepository();
      final song = await repo.getSongById(songId);
      if (song == null) return;
      final coverResolver = SongCoverResolver();
      final coverPath = await coverResolver.resolveAndPersist(
        song,
        preferCached: true,
      );
      try {
        await SongLyricsResolver().resolveAndPersist(
          song,
          preferCached: true,
        );
      } catch (_) {}
      // 封面/歌词之外：补全 artist/album/genre 等标签字段
      try {
        await coverResolver.enrichTagsAndPersist(song);
      } catch (e) {
        debugPrint('[KohanePlay] enrich tags failed: $e');
      }
      if (ref.mounted) {
        if (coverPath != null && coverPath.isNotEmpty) {
          try {
            await FileImage(File(coverPath)).evict();
          } catch (_) {}
        }
        // 无论封面是否新建，都通知：色板/歌词/标签可能已写入
        notifySongMetadataUpdated(ref, songId);
        unawaited(_refreshSystemMediaItem(songId));
      }
    } catch (e) {
      debugPrint('[KohanePlay] enrich metadata failed: $e');
    }
  }

  /// 播放器已解析到真实时长时，补写到 songs.duration（仅当库中为 0/空）。
  Future<void> _persistDurationIfNeeded(String songId) async {
    try {
      // 部分源 duration 在 setAudioSources 后稍晚才就绪
      var dur = _audioPlayer.duration;
      if (dur == null || dur.inMilliseconds <= 0) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        dur = _audioPlayer.duration;
      }
      if (dur == null || dur.inMilliseconds <= 0) {
        return;
      }
      final repo = MusicRepository();
      final song = await repo.getSongById(songId);
      if (song == null) {
        return;
      }
      final existing = int.tryParse(song.duration) ?? 0;
      if (existing > 0) {
        return;
      }
      final ms = dur.inMilliseconds.toString();
      await repo.updateSongDuration(id: songId, durationMs: ms);
      debugPrint('[KohanePlay] duration persisted id=$songId ms=$ms');
      if (ref.mounted) {
        notifySongMetadataUpdated(ref, songId);
      }
    } catch (e) {
      debugPrint('[KohanePlay] duration persist failed: $e');
    }
  }

  Future<void> _applyIndexSwitch(int index, {bool? isPlaying}) async {
    final current = state;

    if (current == null) {
      return;
    }

    if (index < 0 || index >= current.queue.length) {
      return;
    }

    final playing = isPlaying ?? _audioPlayer.playing;

    state = current.copyWith(
      currentIndex: index,
      positionMs: 0,
      isPlaying: playing,
    );
    AudioServiceInitializer.handler.setQueueIndex(index);

    _startNewPlayStatisticsSession();

    await _database
        .updateCurrentIndex(
          currentIndex: index,
          positionMs: 0,
          isPlaying: playing,
        )
        .catchError((e) {
          debugPrint('保存当前歌曲失败: $e');
        });
  }

  // =================================================================
  // 播放模式
  // =================================================================

  /// 切换播放模式。
  ///
  /// [persist]
  ///     true（默认）：用户手动切换，写入 SQLite，
  ///     下次启动自动恢复。
  ///
  ///     false：只是本次播放临时使用（如首页系统歌单），
  ///     不写入 SQLite，避免覆盖用户手动选择的历史模式。
  Future<void> setPlayMode(PlayMode mode, {bool persist = true}) async {
    await _applyPlayMode(mode, persist: persist);

    if (!persist) {
      return;
    }

    // 写库失败不影响内存中的切换结果，
    // 下次启动最多回退到默认值。
    await _database.savePlayMode(mode).catchError((e) {
      debugPrint('保存播放模式失败: $e');
    });
  }

  Future<void> _applyPlayMode(PlayMode mode, {required bool persist}) async {
    ref.read(playModeProvider.notifier).state = mode;

    await _audioPlayer.setPlayMode(mode);

    if (persist) {
      debugPrint('播放模式已切换: ${mode.label}');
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

    // 播完（completed）时 just_audio 的 playing 仍是 true，
    // 但实际已经没有声音了。把它当成「未在播放」，
    // 点击播放按钮时走 resume() 从头重播当前歌曲。
    final completed =
        _audioPlayer.playerState.processingState == ProcessingState.completed;

    if (!completed && _audioPlayer.playing) {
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

    // 播放列表已播完（completed）：
    //
    // 此时直接 play() 不会出声（两端播放队列都已耗尽），
    // 但 playing 会被置成 true，出现「按钮显示暂停、实际没有声音」。
    //
    // 改为从头重播当前歌曲。
    if (_audioPlayer.playerState.processingState == ProcessingState.completed) {
      await _playIndexSafely(current.currentIndex);
      return;
    }

    try {
      final positionMs = _audioPlayer.position.inMilliseconds;

      state = current.copyWith(positionMs: positionMs, isPlaying: true);

      // 恢复播放时更新数据库并刷新基准
      _lastDbSavedPositionMs = positionMs;
      await _database.updatePosition(positionMs: positionMs, isPlaying: true);

      // 同 play()：play() 的 Future 在列表循环下永不完成，不能 await。
      unawaited(
        _audioPlayer.play().catchError((Object e) async {
          debugPrint('恢复播放失败: $e');

          if (ref.mounted) {
            await _reloadCurrentSongAndPlay(current);
          }
        }),
      );
    } catch (e) {
      debugPrint('恢复播放失败: $e');

      await _reloadCurrentSongAndPlay(current);
    }
  }

  // =================================================================
  // 重新加载当前歌曲
  // =================================================================
  Future<void> _reloadCurrentSongAndPlay(PlaybackState current) async {
    final idx = current.currentIndex.clamp(0, current.queue.length - 1);
    final playables = await _getSongPlayables([current.queue[idx]]);
    final paths = playables.paths;

    if (!ref.mounted) {
      return;
    }

    // 重载前递增操作号：
    // 重载是 resume 失败的兜底，执行期间用户可能已发起新的播放，
    // 新操作必须能使本次重载失效。
    final operationId = ++_operationId;

    final guard = _holdStateGuards();

    try {
      await _audioPlayer.setPlaylist(
        filePaths: paths,
        httpHeaders: playables.headers,
        initialIndex: 0,
        initialPosition: Duration(milliseconds: current.positionMs),
      );

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      // >>> 同步系统播放栏队列。
      unawaited(_syncSystemQueue(current.queue));

      await _applyPlayMode(ref.read(playModeProvider), persist: false);

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      state = current.copyWith(isPlaying: true);
    } finally {
      _releaseGuard(guard);
    }

    // 同 play()：play() 的 Future 在列表循环下永不完成，
    // 不能在持有保护时等待它。
    unawaited(
      _audioPlayer.play().catchError((Object e) {
        debugPrint('重新加载后播放失败: $e');
      }),
    );
  }

  // =================================================================
  // 暂停
  // =================================================================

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

    // 暂停时立刻保存，并刷新计数基准
    _lastDbSavedPositionMs = positionMs;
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

    final positionMs = position.inMilliseconds;
    state = current.copyWith(positionMs: positionMs);

    // 手动拖动进度条后立刻保存，并重置自动保存基准
    _lastDbSavedPositionMs = positionMs;
    await _database.updatePosition(
      positionMs: positionMs,
      isPlaying: _audioPlayer.playing,
    );
  }

  // =================================================================
  // 下一首
  // =================================================================

  /// 下一首。
  ///
  /// 不再依赖 just_audio 的 hasNext + seekToNext：
  ///
  /// 1. 随机顺序 / 顺序队列播完后 hasNext 恒为 false，
  ///    点击下一首会一直走进 _stopAtEnd，永远没有反应；
  /// 2. seekToNext 在 loading 状态下会被静默忽略，
  ///    点击可能整个丢失（有概率切不过去）；
  /// 3. completed 状态下 just_audio 的 playing 仍是 true，
  ///    和 App 的 isPlaying=false 不一致，播放按钮会闪烁。
  Future<void> next() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    final mode = ref.read(playModeProvider);

    switch (mode) {
      case PlayMode.loop:
        // 列表循环：手动切歌也循环到队首。
        await _playIndexSafely(
          (_latestIndex(current) + 1) % current.queue.length,
          play: false,
        );
        return;

      case PlayMode.sequence:
        // 顺序播放：队列尾时回到队首，保证点击下一首总有响应。
        final nextIndex = _latestIndex(current) + 1;

        await _playIndexSafely(
          nextIndex >= current.queue.length ? 0 : nextIndex,
          play: false,
        );
        return;

      case PlayMode.singleLoop:
        // 单曲循环：保持原有行为，从头重播当前歌曲。
        await _playIndexSafely(_latestIndex(current), play: false);
        return;

      case PlayMode.shuffle:
        await _nextShuffle();
        return;
    }
  }

  /// 随机播放的下一首。
  ///
  /// 随机顺序播完后 just_audio 不会再生成新的随机顺序，
  /// hasNext 会一直为 false。这里重新洗牌后继续播放。
  Future<void> _nextShuffle() async {
    final current = state;
    if (current != null && _isLogicalQueueMode(current)) {
      await _nextShuffleLogical(play: false);
      return;
    }

    if (!_audioPlayer.hasNext) {
      // 随机顺序耗尽：重新洗牌。
      // 当前歌曲会排在新顺序的队首，洗完后一定有下一首。
      await _audioPlayer.shuffle();
    }

    final newIndex = await _seekToNextSafely();

    if (newIndex == null) {
      debugPrint('随机播放切换失败: currentIndex=${_audioPlayer.currentIndex}');
      return;
    }

    // 更新 state、播放统计和 SQLite。
    //
    // isPlaying 取 just_audio 的实际状态：
    //
    // - 随机顺序耗尽时（completed）playing 仍是 true，
    //   seek 到新歌后两端会自动继续播放，state 需要跟着变 true；
    // - 用户暂停后点下一首，保持暂停状态（和旧行为一致）。
    await _applyIndexSwitch(newIndex);
  }

  /// 切到随机顺序的下一首，返回切换后的索引。
  ///
  /// 和 _playIndexSafely 一样处理 loading 状态下 seek 被静默忽略的问题。
  Future<int?> _seekToNextSafely() async {
    final guard = _holdStateGuards(playing: false);

    try {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (_audioPlayer.playerState.processingState ==
            ProcessingState.loading) {
          await _audioPlayer.playerStateStream
              .firstWhere((s) => s.processingState != ProcessingState.loading)
              .timeout(
                const Duration(seconds: 3),
                onTimeout: () => _audioPlayer.playerState,
              );
        }

        final before = _audioPlayer.currentIndex;

        await _audioPlayer.next();

        final now = _audioPlayer.currentIndex;

        if (now != null && now != before) {
          return now;
        }

        // 切换没有生效，稍后重试。
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      return null;
    } finally {
      _releaseGuard(guard, playing: false);
    }
  }

  /// 优先使用 just_audio 的最新索引。
  ///
  /// 点击下一首可能正好撞上自动切歌，
  /// 用旧索引计算下一首会切回正在自动切换的那首歌。
  int _latestIndex(PlaybackState current) {
    // 逻辑队列下 just_audio 索引恒为 0，必须用 state 的逻辑索引。
    if (_isLogicalQueueMode(current)) {
      return current.currentIndex;
    }

    final index = _audioPlayer.currentIndex;

    if (index != null && index >= 0 && index < current.queue.length) {
      return index;
    }

    return current.currentIndex;
  }

  /// 播放器序列长度 < 逻辑队列：只挂了当前曲（远程避免整队预解析）。
  bool _isLogicalQueueMode(PlaybackState current) {
    final seq = _audioPlayer.sequenceLength;
    return seq > 0 && seq < current.queue.length;
  }

  /// 逻辑队列下当前曲播完：按播放模式推进。
  Future<void> _onLogicalTrackCompleted(
    PlaybackState current,
    PlayMode mode,
  ) async {
    switch (mode) {
      case PlayMode.singleLoop:
        _startNewPlayStatisticsSession();
        await _playIndexSafely(current.currentIndex, play: true);
        return;
      case PlayMode.loop:
        await _playIndexSafely(
          (current.currentIndex + 1) % current.queue.length,
          play: true,
        );
        return;
      case PlayMode.sequence:
        final nextIndex = current.currentIndex + 1;
        if (nextIndex >= current.queue.length) {
          await _handleCompleted();
          return;
        }
        await _playIndexSafely(nextIndex, play: true);
        return;
      case PlayMode.shuffle:
        await _nextShuffleLogical(play: true);
        return;
    }
  }

  /// 逻辑队列下的随机下一首（不依赖 just_audio 多源随机顺序）。
  Future<void> _nextShuffleLogical({bool play = true}) async {
    final current = state;
    if (current == null || current.queue.isEmpty) {
      return;
    }
    if (current.queue.length == 1) {
      await _playIndexSafely(0, play: play);
      return;
    }
    // 简单随机：尽量不连播同一首
    final cur = current.currentIndex;
    var next = cur;
    for (var i = 0; i < 8 && next == cur; i++) {
      next = DateTime.now().microsecondsSinceEpoch % current.queue.length;
    }
    if (next == cur) {
      next = (cur + 1) % current.queue.length;
    }
    await _playIndexSafely(next, play: play);
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    // 逻辑队列：按 state 索引切上一首（或从头）。
    if (_isLogicalQueueMode(current)) {
      final idx = _latestIndex(current);
      final position = _audioPlayer.position;
      // 超过 3 秒回本曲开头，否则上一首（与常见播放器一致）
      if (position.inMilliseconds > 3000) {
        await _audioPlayer.seek(Duration.zero);
        return;
      }
      final prev = idx <= 0 ? current.queue.length - 1 : idx - 1;
      await _playIndexSafely(prev, play: false);
      return;
    }

    if (_audioPlayer.hasPrevious) {
      await _audioPlayer.previous();

      return;
    }

    await _audioPlayer.seek(Duration.zero);
  }

  // =================================================================
  // 播放完成
  // =================================================================

  Future<void> _handleCompleted() async {
    final current = state;

    if (current == null) {
      return;
    }

    final mode = ref.read(playModeProvider);

    if (mode == PlayMode.singleLoop || mode == PlayMode.loop) {
      return;
    }

    await _stopAtEnd();
  }

  // =================================================================
  // 播放列表结束
  // =================================================================

  /// 播放列表播完后停止 App 状态。
  ///
  /// 注意：这里不调用 _audioPlayer.stop()。
  ///
  /// stop() 会销毁并重建底层播放器，之后必须整表重载播放列表，
  /// 而 just_audio 播完（completed）后 playing 仍是 true，
  /// 重载时会从歌曲结尾恢复，立刻又触发 completed，形成死循环。
  ///
  /// completed 状态下的状态同步由事件监听里的守卫负责
  /// （见 _positionSubscription / _playerStateSubscription），
  /// 那里保证播放按钮不会被 just_audio 的 playing=true 打回造成闪烁。
  Future<void> _stopAtEnd() async {
    final current = state;

    if (current == null) {
      return;
    }

    final positionMs = _audioPlayer.position.inMilliseconds;

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(positionMs: positionMs, isPlaying: false);

    _lastDbSavedPositionMs = positionMs;
    await _database.updatePosition(positionMs: positionMs, isPlaying: false);
  }

  // =================================================================
  // 更新播放进度
  // =================================================================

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

    _resetPlayStatisticsSession();

    if (!ref.mounted) {
      return;
    }

    state = null;
  }

  // =================================================================
  // 从播放队列移除指定索引
  // =================================================================

  /// 从当前队列移除一首歌，不整表重载。
  ///
  /// - 删除非当前曲：当前播放不受影响
  /// - 删除当前曲：切到同位置的下一首（或上一首），保持原播放/暂停状态
  /// - 删到空队列：清空播放器
  /// 从当前队列移除一首歌，不整表重载。
  ///
  /// - 删除非当前曲：当前播放不受影响
  /// - 删除当前曲：切到同位置的下一首（或上一首），并暂停播放
  /// - 删到空队列：清空播放器
  Future<void> removeQueueAt(int index) async {
    final current = state;

    if (current == null) {
      return;
    }

    if (index < 0 || index >= current.queue.length) {
      return;
    }

    final newQueue = List<String>.from(current.queue)..removeAt(index);

    if (newQueue.isEmpty) {
      await clear();
      return;
    }

    final wasCurrent = index == current.currentIndex;

    int newIndex = current.currentIndex;

    if (index < current.currentIndex) {
      newIndex = current.currentIndex - 1;
    } else if (index == current.currentIndex) {
      if (newIndex >= newQueue.length) {
        newIndex = newQueue.length - 1;
      }
    }

    final positionMs = wasCurrent ? 0 : current.positionMs;
    final isPlaying = wasCurrent ? false : current.isPlaying;

    final newState = current.copyWith(
      queue: List.unmodifiable(newQueue),
      currentIndex: newIndex,
      positionMs: positionMs,
      isPlaying: isPlaying,
    );

    state = newState;

    if (wasCurrent) {
      _startNewPlayStatisticsSession();
    }

    final operationId = ++_operationId;

    final guard = _holdStateGuards(playing: false);

    try {
      await _audioPlayer.removeAt(index);

      // >>> 同步系统播放栏队列。
      AudioServiceInitializer.handler.removeItemAt(index);

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      if (wasCurrent) {
        await _audioPlayer.playAt(newIndex, position: Duration.zero);

        if (!ref.mounted || operationId != _operationId) {
          return;
        }

        await _audioPlayer.pause();

        if (!ref.mounted || operationId != _operationId) {
          return;
        }

        state = newState.copyWith(isPlaying: false, positionMs: 0);
      }

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      await _database.replaceQueue(
        songIds: newQueue,
        currentIndex: newIndex,
        positionMs: positionMs,
        isPlaying: isPlaying,
        source: current.source,
      );
    } catch (e) {
      debugPrint('从队列移除失败: $e');

      if (ref.mounted) {
        state = current;
      }

      rethrow;
    } finally {
      _releaseGuard(guard, playing: false);
  }
  }
}
