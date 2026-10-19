import '../services/external_media_settings.dart';
import 'dart:convert';
/// 远程文件名解析策略（仅当内嵌标签缺失时用于 title/artist）。
///
/// 默认 [none]：整段文件名（去扩展名）作为标题，不猜测艺人。
enum RemoteFilenameStyle {
  /// 不解析分隔符，title=去扩展名文件名，artist=null。
  none,

  /// 左侧艺人、右侧标题（`歌手 - 歌名`）。
  artistTitle,

  /// 左侧标题、右侧艺人（`歌名 - 歌手`）。
  titleArtist;

  String get storageValue {
    switch (this) {
      case RemoteFilenameStyle.none:
        return 'none';
      case RemoteFilenameStyle.artistTitle:
        return 'artist_title';
      case RemoteFilenameStyle.titleArtist:
        return 'title_artist';
    }
  }

  static RemoteFilenameStyle fromStorage(String? value) {
    switch (value) {
      case 'artist_title':
        return RemoteFilenameStyle.artistTitle;
      case 'title_artist':
        return RemoteFilenameStyle.titleArtist;
      default:
        return RemoteFilenameStyle.none;
    }
  }

  String get displayName {
    switch (this) {
      case RemoteFilenameStyle.none:
        return '不解析（整名作标题）';
      case RemoteFilenameStyle.artistTitle:
        return '歌手 - 歌名';
      case RemoteFilenameStyle.titleArtist:
        return '歌名 - 歌手';
    }
  }
}

/// 从文件名解析 title/artist（弱启发，可被内嵌标签覆盖）。
class RemoteFilenameParser {
  const RemoteFilenameParser._();

  static ({String title, String? artist}) parse(
    String fileName, {
    required RemoteFilenameStyle style,
  }) {
    var base = fileName;
    final i = base.lastIndexOf('.');
    if (i > 0) base = base.substring(0, i);
    base = base.trim();
    if (base.isEmpty) {
      return (title: fileName, artist: null);
    }
    if (style == RemoteFilenameStyle.none) {
      return (title: base, artist: null);
    }
    // 支持 " - " / "-" / " – "（en-dash）
    String? left;
    String? right;
    for (final sep in [' - ', ' – ', '-']) {
      final idx = base.indexOf(sep);
      if (idx > 0 && idx + sep.length < base.length) {
        left = base.substring(0, idx).trim();
        right = base.substring(idx + sep.length).trim();
        if (left.isNotEmpty && right.isNotEmpty) break;
        left = null;
        right = null;
      }
    }
    if (left == null || right == null) {
      return (title: base, artist: null);
    }
    switch (style) {
      case RemoteFilenameStyle.artistTitle:
        return (title: right, artist: left);
      case RemoteFilenameStyle.titleArtist:
        return (title: left, artist: right);
      case RemoteFilenameStyle.none:
        return (title: base, artist: null);
    }
  }
}

/// 媒体库远程来源类型。
///
/// 当前 MVP 仅支持 OpenList（兼容 Alist API）。
enum MediaSourceType {
  /// OpenList / Alist 兼容服务。
  openlist;

  String get storageValue => name;

  static MediaSourceType fromStorage(String? value) {
    if (value == null || value.isEmpty) {
      return MediaSourceType.openlist;
    }
    return MediaSourceType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MediaSourceType.openlist,
    );
  }

  String get displayName {
    switch (this) {
      case MediaSourceType.openlist:
        return 'OpenList';
    }
  }
}

/// 媒体库远程服务器配置（入库模型）。
///
/// 与备份用的 WebDAV [SyncConfig] 分开：本表只服务「乐库来源」。
class MediaSourceModel {
  const MediaSourceModel({
    required this.id,
    required this.name,
    required this.type,
    required this.baseUrl,
    this.username = '',
    this.password = '',
    this.token = '',
    this.rootPath = '/',
    this.enabled = true,
    this.filenameStyle = RemoteFilenameStyle.none,
    this.lyricsPriority = kDefaultLyricsPriority,
    this.externalMediaMode = ExternalMediaMode.shared,
    this.lyricsDir = '',
    this.coverDir = '',
    this.enableDeepScan = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// 用户可见名称。
  final String name;

  final MediaSourceType type;

  /// 服务根地址，如 https://example.com（不要带末尾路径 /api）。
  final String baseUrl;

  final String username;
  final String password;

  /// 登录后缓存的 JWT；可为空，使用时再登录刷新。
  final String token;

  /// 乐库在远端的根目录，默认 `/`。
  final String rootPath;

  final bool enabled;

  /// 文件名解析策略，默认不解析。
  final RemoteFilenameStyle filenameStyle;

  /// 本服务器「歌词+封面」共用优先级（内嵌 / 同目录 / 配置目录）。
  ///
  /// 与本地 app_settings 完全独立；封面与歌词使用同一顺序。
  final List<LyricsSource> lyricsPriority;

  /// 与 [lyricsPriority] 相同（兼容旧调用方命名）。
  List<LyricsSource> get coverPriority => lyricsPriority;

  /// 本服务器外置目录模式：同一文件夹 / 分别指定。
  final ExternalMediaMode externalMediaMode;

  /// 本服务器外置歌词目录（本机路径；空则回退全局设置）。
  final String lyricsDir;

  /// 本服务器外置封面目录（separate 时用；空则回退全局）。
  final String coverDir;

  /// 保存/同步时是否深扫内嵌元数据（Range 读头）。默认 false。
  final bool enableDeepScan;

  final int createdAt;
  final int updatedAt;

  /// 规范化后的 baseUrl（去末尾斜杠）。
  String get normalizedBaseUrl {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  MediaSourceModel copyWith({
    String? id,
    String? name,
    MediaSourceType? type,
    String? baseUrl,
    String? username,
    String? password,
    String? token,
    String? rootPath,
    bool? enabled,
    RemoteFilenameStyle? filenameStyle,
    List<LyricsSource>? lyricsPriority,
    ExternalMediaMode? externalMediaMode,
    String? lyricsDir,
    String? coverDir,
    bool? enableDeepScan,
    int? createdAt,
    int? updatedAt,
  }) {
    return MediaSourceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      baseUrl: baseUrl ?? this.baseUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      token: token ?? this.token,
      rootPath: rootPath ?? this.rootPath,
      enabled: enabled ?? this.enabled,
      filenameStyle: filenameStyle ?? this.filenameStyle,
      lyricsPriority: lyricsPriority ?? this.lyricsPriority,
      externalMediaMode: externalMediaMode ?? this.externalMediaMode,
      lyricsDir: lyricsDir ?? this.lyricsDir,
      coverDir: coverDir ?? this.coverDir,
      enableDeepScan: enableDeepScan ?? this.enableDeepScan,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'type': type.storageValue,
      'base_url': baseUrl,
      'username': username,
      'password': password,
      'token': token,
      'root_path': rootPath,
      'enabled': enabled ? 1 : 0,
      'filename_style': filenameStyle.storageValue,
      'lyrics_priority': ExternalMediaConfig.priorityToJson(lyricsPriority),
      // 与 lyrics_priority 同步写入，历史列保留；封面/歌词共用一套顺序
      'cover_priority': ExternalMediaConfig.priorityToJson(lyricsPriority),
      'external_media_mode':
          externalMediaMode == ExternalMediaMode.separate ? 'separate' : 'shared',
      'lyrics_dir': lyricsDir,
      'cover_dir': coverDir,
      'enable_deep_scan': enableDeepScan ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory MediaSourceModel.fromMap(Map<String, Object?> map) {
    return MediaSourceModel(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      type: MediaSourceType.fromStorage(map['type'] as String?),
      baseUrl: map['base_url'] as String? ?? '',
      username: map['username'] as String? ?? '',
      password: map['password'] as String? ?? '',
      token: map['token'] as String? ?? '',
      rootPath: map['root_path'] as String? ?? '/',
      enabled: (map['enabled'] as int?) != 0,
      filenameStyle: RemoteFilenameStyle.fromStorage(
        map['filename_style'] as String?,
      ),
      lyricsPriority: ExternalMediaConfig.priorityFromJson(
        map['lyrics_priority'] as String?,
      ),
      externalMediaMode: (map['external_media_mode'] as String?) == 'separate'
          ? ExternalMediaMode.separate
          : ExternalMediaMode.shared,
      lyricsDir: map['lyrics_dir'] as String? ?? '',
      coverDir: map['cover_dir'] as String? ?? '',
      enableDeepScan: (map['enable_deep_scan'] as int?) == 1,
      createdAt: (map['created_at'] as int?) ?? 0,
      updatedAt: (map['updated_at'] as int?) ?? 0,
    );
  }
}

/// 乐库当前选中的「来源过滤」。
///
/// - [all]：全部（MVP 下等同本地，因远程曲目尚未入库）
/// - [local]：仅本地
/// - 具体服务器：过滤该 source_id（远程同步后才有数据）
class LibrarySourceFilter {
  const LibrarySourceFilter._(this.value);

  /// 存储在 app_settings 的原始值。
  final String value;

  static const LibrarySourceFilter all = LibrarySourceFilter._('all');
  static const LibrarySourceFilter local = LibrarySourceFilter._('local');

  static LibrarySourceFilter source(String sourceId) =>
      LibrarySourceFilter._('source:$sourceId');

  bool get isAll => value == 'all';
  bool get isLocal => value == 'local';

  String? get sourceId {
    if (value.startsWith('source:')) {
      return value.substring('source:'.length);
    }
    return null;
  }

  factory LibrarySourceFilter.fromStorage(String? raw) {
    if (raw == null || raw.isEmpty) {
      return LibrarySourceFilter.local;
    }
    if (raw == 'all') return LibrarySourceFilter.all;
    if (raw == 'local') return LibrarySourceFilter.local;
    if (raw.startsWith('source:')) {
      return LibrarySourceFilter._(raw);
    }
    return LibrarySourceFilter.local;
  }

  @override
  bool operator ==(Object other) =>
      other is LibrarySourceFilter && other.value == value;

  @override
  int get hashCode => value.hashCode;
}
