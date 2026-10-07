/// 播放队列的来源类型。
enum PlaybackSourceType {
  library,
  playlist,
  album,
  artist,
  search,
  favorites,
  history,

  /// 首页“随心漫游”。
  systemRoaming,

  /// 首页“循环往复”。
  systemLoop,

  /// 首页“顺序畅听”。
  systemSequence,

  /// 首页“今日雷达”。
  systemRadar,

  /// 首页“常听精选”
  systemFavorite,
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
