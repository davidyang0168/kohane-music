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

  /// 首页“常听精选”。
  systemFavorite,

  /// 首页“最近播放”。
  systemRecentPlayed,

  /// 首页“最近添加”。
  systemRecentAdded,

  /// 首页“最常播放”。
  systemMostPlayed,

  /// 首页“最少播放”。
  systemLeastPlayed,
}

/// 描述当前播放队列是从哪里来的。
class PlaybackSource {
  /// 来源类型。
  final PlaybackSourceType type;

  /// 来源实体 ID。
  final String? id;

  /// 来源名称。
  final String? name;

  PlaybackSource({required this.type, this.id, this.name})
    : assert(_validateSource(type, id, name), _getErrorMessage(type, id, name));

  /// 校验规则逻辑。
  static bool _validateSource(
    PlaybackSourceType type,
    String? id,
    String? name,
  ) {
    switch (type) {
      // 需要 id 和 name 的类型。
      case PlaybackSourceType.playlist:
      case PlaybackSourceType.album:
      case PlaybackSourceType.artist:
        return (id != null && id.isNotEmpty) &&
            (name != null && name.isNotEmpty);

      // 搜索类型：不需要 id，但必须有搜索关键词 name。
      case PlaybackSourceType.search:
        return name != null && name.isNotEmpty;

      // 其他类型不需要强制校验 id 和 name。
      default:
        return true;
    }
  }

  /// 错误提示信息格式化。
  static String _getErrorMessage(
    PlaybackSourceType type,
    String? id,
    String? name,
  ) {
    if (type == PlaybackSourceType.search) {
      return '当 PlaybackSourceType 为 search 时，[name](搜索关键词) 不能为空！';
    }

    return '当 PlaybackSourceType 为 ${type.name} 时，[id] 和 [name] 均不能为空！'
        ' (当前 id: $id, name: $name)';
  }

  String get typeValue => type.name;

  factory PlaybackSource.fromMap(Map<String, dynamic> map) {
    return PlaybackSource(
      type: PlaybackSourceType.values.firstWhere(
        (e) => e.name == map['source_type'],
        orElse: () => PlaybackSourceType.library,
      ),
      id: map['source_id'] as String?,
      name: map['source_name'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {'source_type': type.name, 'source_id': id, 'source_name': name};
  }
}
