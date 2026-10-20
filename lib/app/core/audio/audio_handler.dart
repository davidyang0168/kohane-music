import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

/// 系统播放栏（通知栏 / 锁屏 / 控制中心）与音频焦点（来电暂停）支持。
///
/// 设计约定：
///
/// 1. 这个 Handler 不管理播放业务逻辑。
///    它内部持有一个 [AudioPlayer]，通过 [player] 暴露给
///    AudioPlayerService 复用，保证系统栏和业务层操作同一个播放器；
///
/// 2. PlayerController 在每次队列变化后调用
///    [syncQueue] / [insertItem] / [addItem] / [removeItemAt]
///    同步系统栏显示的队列；
///
/// 3. 系统栏按钮（播放 / 暂停 / 上一首 / 下一首 / 拖动进度）通过
///    [onPlay] / [onPause] / [onSeek] / [onSkipToNext] / [onSkipToPrevious]
///    回调转发回 PlayerController，复用 App 现有的全部播放逻辑
///    （顺序模式回绕、随机重洗、单曲循环等行为和 App 内完全一致）。
class KohaneAudioHandler extends BaseAudioHandler with SeekHandler {
  KohaneAudioHandler() : _player = AudioPlayer() {
    _init();
  }

  final AudioPlayer _player;

  // =================================================================
  // 系统栏按钮 -> PlayerController 的回调（由 PlayerController 注入）
  // =================================================================

  Future<void> Function()? onPlay;

  Future<void> Function()? onPause;

  Future<void> Function(Duration position)? onSeek;

  Future<void> Function()? onSkipToNext;

  Future<void> Function()? onSkipToPrevious;

  // =================================================================
  // 内部状态
  // =================================================================

  /// 当前队列（与 PlayerController 的 queue 保持同步）。
  List<MediaItem> _items = const [];

  /// 逻辑队列当前下标（与 PlaybackState.currentIndex 一致）。
  ///
  /// 远程曲只向 just_audio 挂当前一首时，[AudioPlayer.currentIndex] 恒为 0，
  /// 系统通知栏必须用本字段取标题/封面，否则会永远显示队首歌曲。
  int _queueIndex = 0;

  /// 来电等音频焦点中断时记录，挂断后用于恢复播放。
  bool _interrupted = false;

  /// duck（导航播报等临时降音量）前的原始音量。
  double _volumeBeforeDuck = 1.0;

  /// 暴露给 AudioPlayerService，保证系统栏按钮和业务层
  /// 操作的是同一个 just_audio 播放器。
  AudioPlayer get player => _player;

  Future<void> _init() async {
    // ===============================================================
    // 音频会话（音频焦点）：来电 / 闹钟 / 导航播报自动处理
    // ===============================================================

    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    session.interruptionEventStream.listen((event) {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            // 系统要求临时降音量（如导航播报）。
            _volumeBeforeDuck = _player.volume;
            unawaited(_player.setVolume(_volumeBeforeDuck * 0.3));
            break;

          case AudioInterruptionType.pause:
          case AudioInterruptionType.unknown:
            // 来电等：暂停并记录，挂断后恢复。
            if (_player.playing) {
              _player.pause();
              _interrupted = true;
            }
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            // 降音量结束，恢复原始音量。
            unawaited(_player.setVolume(_volumeBeforeDuck));
            break;

          case AudioInterruptionType.pause:
            if (_interrupted) {
              _interrupted = false;
              _player.play();
            }
            break;

          case AudioInterruptionType.unknown:
            _interrupted = false;
            break;
        }
      }
    });

    // 耳机拔出（becoming noisy）自动暂停。
    session.becomingNoisyEventStream.listen((_) {
      _player.pause();
    });

    // ===============================================================
    // 播放器状态 -> 系统播放栏状态
    // ===============================================================

    _player.playbackEventStream.listen((event) {
      final playing = _player.playing;

      playbackState.add(
        PlaybackState(
          controls: [
            MediaControl.skipToPrevious,
            if (playing) MediaControl.pause else MediaControl.play,
            MediaControl.skipToNext,
          ],
          systemActions: const {MediaAction.seek},
          androidCompactActionIndices: const [0, 1, 2],
          processingState: const {
            ProcessingState.idle: AudioProcessingState.idle,
            ProcessingState.loading: AudioProcessingState.loading,
            ProcessingState.buffering: AudioProcessingState.buffering,
            ProcessingState.ready: AudioProcessingState.ready,
            ProcessingState.completed: AudioProcessingState.completed,
          }[_player.processingState]!,
          playing: playing,
          updatePosition: _player.position,
          bufferedPosition: _player.bufferedPosition,
          speed: _player.speed,
          queueIndex: event.currentIndex,
        ),
      );
    });

    // 当前歌曲 -> 系统播放栏（标题 / 歌手 / 封面）
    //
    // sequenceState 在歌曲切换 / 队列整体替换时都会广播，
    // 只监听 currentIndexStream 会错过队列刚同步完成前的显示窗口，
    // 两个流一起驱动，保证系统栏标题/封面与播放严格同步，
    // 避免通知栏「声音已切换、标题/封面还停留在上一首」的延迟。
    _player.currentIndexStream.listen((_) {
      _syncCurrentMediaItem();
    });

    _player.sequenceStateStream.listen((_) {
      _syncCurrentMediaItem();
    });
  }

  void _syncCurrentMediaItem() {
    // 优先逻辑下标；播放器序列与逻辑队列等长时再回退到 just_audio 索引
    var index = _queueIndex;
    if (index < 0 || index >= _items.length) {
      final playerIndex = _player.currentIndex;
      if (playerIndex == null ||
          playerIndex < 0 ||
          playerIndex >= _items.length) {
        return;
      }
      index = playerIndex;
    }

    mediaItem.add(_items[index]);
  }

  /// 由 PlayerController 在 currentIndex 变化时调用。
  void setQueueIndex(int index) {
    if (index < 0) return;
    _queueIndex = index;
    _syncCurrentMediaItem();
  }

  /// 更新队列中某一首的展示信息（元数据补全后刷新通知栏）。
  void updateItemAt(int index, MediaItem item) {
    if (index < 0 || index >= _items.length) return;
    final list = List<MediaItem>.from(_items);
    list[index] = item;
    _items = List.unmodifiable(list);
    queue.add(_items);
    if (index == _queueIndex) {
      mediaItem.add(item);
    }
  }

  // =================================================================
  // 队列同步（由 PlayerController 在队列变化后调用）
  // =================================================================

  /// 整体替换队列（setPlaylist / 恢复播放器）。
  void syncQueue(List<MediaItem> items, {int? currentIndex}) {
    _items = List.unmodifiable(items);
    if (currentIndex != null && currentIndex >= 0) {
      _queueIndex = currentIndex;
    }
    queue.add(_items);
    _syncCurrentMediaItem();
  }

  /// 在指定索引插入（下一首播放）。
  void insertItem(int index, MediaItem item) {
    final list = List<MediaItem>.from(_items)..insert(index, item);
    _items = List.unmodifiable(list);
    queue.add(_items);
    _syncCurrentMediaItem();
  }

  /// 追加到队列末尾（加入播放队列）。
  void addItem(MediaItem item) {
    final list = List<MediaItem>.from(_items)..add(item);
    _items = List.unmodifiable(list);
    queue.add(_items);
  }

  /// 移除指定索引（从队列移除）。
  void removeItemAt(int index) {
    if (index < 0 || index >= _items.length) {
      return;
    }

    final list = List<MediaItem>.from(_items)..removeAt(index);
    _items = List.unmodifiable(list);
    queue.add(_items);
    _syncCurrentMediaItem();
  }

  // =================================================================
  // 系统播放栏按钮回调（转发给 PlayerController，没注入时兜底操作播放器）
  // =================================================================

  @override
  Future<void> play() async {
    final callback = onPlay;
    if (callback != null) {
      return callback();
    }
    return _player.play();
  }

  @override
  Future<void> pause() async {
    final callback = onPause;
    if (callback != null) {
      return callback();
    }
    return _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    final callback = onSeek;
    if (callback != null) {
      return callback(position);
    }
    return _player.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    final callback = onSkipToNext;
    if (callback != null) {
      return callback();
    }
    return _player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    final callback = onSkipToPrevious;
    if (callback != null) {
      return callback();
    }
    return _player.seekToPrevious();
  }

  @override
  Future<void> skipToQueueItem(int index) =>
      _player.seek(Duration.zero, index: index);

  @override
  Future<void> stop() async {
    await _player.stop();
    await _player.seek(Duration.zero);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
  }
}
