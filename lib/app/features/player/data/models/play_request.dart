import '../../../songs/data/models/song_source.dart';

/// 用户从某个页面点击歌曲后产生的播放请求。
///
/// 注意：
/// PlayRequest 是一次性的“播放命令”。
/// 真正长期存在的是 PlaybackState。
class PlayRequest {
  /// 本次播放来自哪里。
  final SongSource source;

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
