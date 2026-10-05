import 'package:just_audio/just_audio.dart';

/// just_audio 播放服务。
///
/// 只负责真正的音频播放。
///
/// 不负责：
/// - 播放队列
/// - SongModel
/// - SQLite
/// - Riverpod
/// - UI
///
/// 这些职责由 PlayerController 负责。
class AudioPlayerService {
  AudioPlayerService() : _player = AudioPlayer();

  final AudioPlayer _player;

  /// 当前播放位置。
  Duration get position => _player.position;

  /// 当前是否正在播放。
  bool get playing => _player.playing;

  /// 当前播放器状态。
  PlayerState get playerState => _player.playerState;

  /// 当前歌曲时长。
  Duration? get duration => _player.duration;

  /// 播放位置流。
  ///
  /// just_audio 会持续发送播放位置。
  ///
  /// 用于：
  /// - 播放进度条
  /// - 歌词同步
  /// - 播放位置显示
  Stream<Duration> get positionStream => _player.positionStream;

  /// 播放器状态流。
  ///
  /// 包含：
  /// - playing
  /// - processingState
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  /// 播放器错误流。
  Stream<PlayerException> get errorStream => _player.errorStream;

  /// 加载本地音频文件并播放。
  ///
  /// [filePath]
  ///     本地音乐文件路径。
  ///
  /// [initialPosition]
  ///     开始播放的位置。
  ///
  /// 一般：
  /// 新歌曲 -> Duration.zero
  /// 恢复播放 -> SQLite 保存的位置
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

  /// 播放。
  Future<void> play() async {
    // just_audio 在歌曲播放完成后仍可能处于 completed。
    //
    // 这种情况下直接 play() 不适合我们的“重新播放当前歌曲”逻辑，
    // 所以先回到歌曲开头。
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }

    await _player.play();
  }

  /// 暂停。
  Future<void> pause() {
    return _player.pause();
  }

  /// 跳转播放位置。
  Future<void> seek(Duration position) {
    return _player.seek(position);
  }

  /// 停止播放器。
  Future<void> stop() {
    return _player.stop();
  }

  /// 释放播放器。
  Future<void> dispose() {
    return _player.dispose();
  }
}
