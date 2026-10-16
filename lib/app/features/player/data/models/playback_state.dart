import '../../../songs/data/models/song_source.dart';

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
  final SongSource source;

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
    SongSource? source,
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
