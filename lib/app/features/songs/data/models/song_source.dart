/// 播放队列的来源类型。
enum SongSourceType {
  /// 媒体库（全部歌曲）。
  library,

  /// 自定义歌单。
  playlist,

  /// 专辑。
  album,

  /// 歌手/艺术家。
  artist,

  /// 文件夹（按歌曲所在目录）。
  folder,

  /// 搜索结果。
  search,

  /// 我喜欢的歌曲。
  favorites,

  /// 播放历史。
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

  /// 首页“智能推荐”。
  systemSmartRecommend,

  /// 首页“最近播放”。
  systemRecentPlayed,

  /// 首页“最近添加”。
  systemRecentAdded,

  /// 首页“最多播放”。
  systemMostPlayed,

  /// 首页“最少播放”。
  systemLeastPlayed;

  // =========================================================
  // 类型快捷判断 Getter
  // =========================================================

  bool get isFromLibrary => this == SongSourceType.library;
  bool get isFromPlaylist => this == SongSourceType.playlist;
  bool get isFromAlbum => this == SongSourceType.album;
  bool get isFromArtist => this == SongSourceType.artist;
  bool get isFromFolder => this == SongSourceType.folder;
  bool get isFromSearch => this == SongSourceType.search;
  bool get isFromFavorites => this == SongSourceType.favorites;
  bool get isFromHistory => this == SongSourceType.history;

  /// 是否来自于系统推荐/首页卡片类型
  bool get isFromSystem =>
      this == SongSourceType.systemRoaming ||
      this == SongSourceType.systemLoop ||
      this == SongSourceType.systemSequence ||
      this == SongSourceType.systemRadar ||
      this == SongSourceType.systemFavorite ||
      this == SongSourceType.systemSmartRecommend ||
      this == SongSourceType.systemRecentPlayed ||
      this == SongSourceType.systemRecentAdded ||
      this == SongSourceType.systemMostPlayed ||
      this == SongSourceType.systemLeastPlayed;
}

/// 描述当前播放队列是从哪里来的。
/// 涉及播放来源的场景统一使用此类。
class SongSource {
  /// 来源类型。
  final SongSourceType type;

  /// 来源实体 ID（如歌单 ID、专辑 ID、歌手 ID 等）。
  final String? id;

  /// 来源名称（如歌单名称、专辑名、歌手名或搜索关键词等）。
  final String? name;

  SongSource({required this.type, this.id, String? name})
    : name = name ?? _getDefaultName(type),
      assert(
        _validateSource(type, id, name ?? _getDefaultName(type)),
        _getErrorMessage(type, id, name ?? _getDefaultName(type)),
      );

  // =========================================================
  // 类型快捷判断 Getter（直接透传 `type` 的状态）
  // =========================================================

  bool get isFromLibrary => type.isFromLibrary;
  bool get isFromPlaylist => type.isFromPlaylist;
  bool get isFromAlbum => type.isFromAlbum;
  bool get isFromArtist => type.isFromArtist;
  bool get isFromFolder => type.isFromFolder;
  bool get isFromSearch => type.isFromSearch;
  bool get isFromFavorites => type.isFromFavorites;
  bool get isFromHistory => type.isFromHistory;
  bool get isFromSystem => type.isFromSystem;

  /// 根据 [SongSourceType] 获取默认的来源名称。
  static String? _getDefaultName(SongSourceType type) {
    switch (type) {
      case SongSourceType.library:
        return '音乐库';
      case SongSourceType.favorites:
        return '我的收藏';
      case SongSourceType.history:
        return '播放历史';
      case SongSourceType.systemRoaming:
        return '随心漫游';
      case SongSourceType.systemLoop:
        return '循环往复';
      case SongSourceType.systemSequence:
        return '顺序畅听';
      case SongSourceType.systemRadar:
        return '今日雷达';
      case SongSourceType.systemFavorite:
        return '常听精选';
      case SongSourceType.systemSmartRecommend:
        return '智能推荐';
      case SongSourceType.systemRecentPlayed:
        return '最近播放';
      case SongSourceType.systemRecentAdded:
        return '最近添加';
      case SongSourceType.systemMostPlayed:
        return '最多播放';
      case SongSourceType.systemLeastPlayed:
        return '最少播放';
      case SongSourceType.playlist:
      case SongSourceType.album:
      case SongSourceType.artist:
      case SongSourceType.folder:
      case SongSourceType.search:
        return null;
    }
  }

  /// 校验规则逻辑。
  static bool _validateSource(SongSourceType type, String? id, String? name) {
    switch (type) {
      // 需要 id 和 name 的类型。
      case SongSourceType.playlist:
      case SongSourceType.album:
      case SongSourceType.artist:
      case SongSourceType.folder:
        return (id != null && id.isNotEmpty) &&
            (name != null && name.isNotEmpty);

      // 搜索类型：不需要 id，但必须有搜索关键词 name。
      case SongSourceType.search:
        return name != null && name.isNotEmpty;

      // 其他类型不需要强制校验 id 和 name。
      default:
        return true;
    }
  }

  /// 错误提示信息格式化。
  static String _getErrorMessage(
    SongSourceType type,
    String? id,
    String? name,
  ) {
    if (type == SongSourceType.search) {
      return '当 SongSourceType 为 search 时，[name](搜索关键词) 不能为空！';
    }

    return '当 SongSourceType 为 ${type.name} 时，[id] 和 [name] 均不能为空！'
        ' (当前 id: $id, name:$name)';
  }

  String get typeValue => type.name;

  factory SongSource.fromMap(Map<String, dynamic> map) {
    return SongSource(
      type: SongSourceType.values.firstWhere(
        (e) => e.name == map['source_type'],
        orElse: () => SongSourceType.library,
      ),
      id: map['source_id'] as String?,
      name: map['source_name'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {'source_type': type.name, 'source_id': id, 'source_name': name};
  }
}
