import 'song_model.dart';
import 'song_source.dart';

/// 乐库分组浏览类型：文件夹 / 专辑 / 歌手。
enum LibraryBrowseKind {
  folder,
  album,
  artist,
}

extension LibraryBrowseKindX on LibraryBrowseKind {
  String get pageTitle {
    switch (this) {
      case LibraryBrowseKind.folder:
        return '文件夹';
      case LibraryBrowseKind.album:
        return '专辑';
      case LibraryBrowseKind.artist:
        return '歌手';
    }
  }

  String get pageDescription {
    switch (this) {
      case LibraryBrowseKind.folder:
        return '按歌曲所在目录浏览';
      case LibraryBrowseKind.album:
        return '按专辑标签浏览';
      case LibraryBrowseKind.artist:
        return '按歌手标签浏览';
    }
  }

  SongSourceType get sourceType {
    switch (this) {
      case LibraryBrowseKind.folder:
        return SongSourceType.folder;
      case LibraryBrowseKind.album:
        return SongSourceType.album;
      case LibraryBrowseKind.artist:
        return SongSourceType.artist;
    }
  }
}

/// 一组同文件夹 / 专辑 / 歌手的歌曲。
class LibraryGroup {
  const LibraryGroup({
    required this.id,
    required this.title,
    required this.songs,
    this.subtitle,
    this.originSourceType,
    this.originSourceId,
    this.originMixed = false,
  });

  /// 分组键：文件夹为父路径，专辑/歌手为名称（未知用固定文案）。
  final String id;

  /// 展示标题。
  final String title;

  /// 副标题（如文件夹完整路径）。
  final String? subtitle;

  final List<SongModel> songs;

  /// 组内统一的媒体来源类型（local / openlist）；混合时为 null。
  final String? originSourceType;

  /// 远程来源时的 media_sources.id；混合或本地时为 null。
  final String? originSourceId;

  /// 组内同时含本地与远程（或多种远程）时为 true。
  final bool originMixed;

  int get songCount => songs.length;

  /// 组内第一首有封面的缩略图路径。
  String? get coverThumbnailPath {
    for (final s in songs) {
      final path = s.coverThumbnailPath;
      if (path != null && path.isNotEmpty) return path;
    }
    return null;
  }
}
