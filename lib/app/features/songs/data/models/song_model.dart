import 'package:flutter/material.dart';

import '../../../../features/settings/library/data/services/music_file_scanner.dart';
import 'audio_metadata.dart';
import 'song_palette.dart';

/// SQLite 中对应一首歌曲的数据模型。
///
/// 歌词不入库：播放时按外置配置实时解析（内嵌 / 同目录 / 配置目录）。
class SongModel {
  const SongModel({
    required this.id,
    required this.path,
    required this.fileName,
    required this.extension,
    required this.size,
    required this.duration,
    required this.addedAt,
    required this.sortOrder,
    this.sourceType = 'local',
    this.sourceId,
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.comment,
    this.genre,
    this.track,
    this.disc,
    this.year,
    this.encoder,
    this.coverThumbnailPath,
    this.lyrics,
    this.fileCreatedAt,
    this.modifiedTime,
    this.fileModified,

    /// 歌曲调色板。
    this.palette = const SongPalette(
      version: 1,
      primary: Color(ColorValue.primary),
      secondary: Color(ColorValue.secondary),
      background: Color(ColorValue.background),
      mesh1: Color(ColorValue.mesh1),
      mesh2: Color(ColorValue.mesh2),
      mesh3: Color(ColorValue.mesh3),
      mesh4: Color(ColorValue.mesh4),
      mesh5: Color(ColorValue.mesh5),
    ),
  });

  final String id;
  final String path;
  final String fileName;
  final String extension;
  final String size;
  final String duration;

  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? comment;
  final String? genre;
  final String? track;
  final String? disc;
  final String? year;
  final String? encoder;

  /// 低质量封面文件路径（App 私有目录缩略图）。
  final String? coverThumbnailPath;

  /// 解析后的歌词正文（表字段；播放优先使用）。
  final String? lyrics;

  /// 文件创建时间。
  final int? fileCreatedAt;

  /// App 第一次将歌曲加入音乐库的时间。
  final int addedAt;

  /// 歌曲在音乐库中的排序位置。
  final int sortOrder;

  /// 来源类型：local / openlist 等。
  final String sourceType;

  /// 远程来源时对应 media_sources.id。
  final String? sourceId;

  /// 是否为本地文件源。
  bool get isLocalSource => sourceType == 'local' || sourceType.isEmpty;

  /// 是否为 OpenList 远程源。
  bool get isOpenListSource => sourceType == 'openlist';

  /// 歌单/收藏中的失效占位（歌曲已从库中删除）。
  bool get isMissingFromLibrary =>
      sourceType == 'missing' || path.trim().isEmpty;

  /// 歌曲文件最后修改时间。(音乐元数据里提取)
  final int? modifiedTime;

  /// 文件系统层面的最后修改时间。
  final int? fileModified;

  /// 歌曲颜色主题。
  final SongPalette palette;

  factory SongModel.fromMusicFile({
    required String id,
    required MusicFile file,
    required AudioMetadata metadata,
    required int addedAt,
    int sortOrder = 0,
    int? fileCreatedAt,
    String? coverThumbnailPath,
    SongPalette? palette,
  }) {
    return SongModel(
      id: id,
      path: file.path,
      fileName: file.fileName,
      extension: file.extension,
      size: file.size.toString(),
      duration: file.duration.toString(),
      title: metadata.title,
      artist: metadata.artist,
      album: metadata.album,
      albumArtist: metadata.albumArtist,
      comment: metadata.comment,
      genre: metadata.genre,
      track: metadata.track,
      disc: metadata.disc,
      year: metadata.year,
      encoder: metadata.encoder,
      coverThumbnailPath: coverThumbnailPath,
      fileCreatedAt: fileCreatedAt,
      addedAt: addedAt,
      sortOrder: sortOrder,
      sourceType: 'local',
      sourceId: null,
      modifiedTime: metadata.modifiedTime,
      fileModified: file.modified,
      palette: palette ?? SongPalette.fallback(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'path': path,
      'file_name': fileName,
      'extension': extension,
      'size': size,
      'duration': duration,
      'title': title,
      'artist': artist,
      'album': album,
      'album_artist': albumArtist,
      'comment': comment,
      'genre': genre,
      'track': track,
      'disc': disc,
      'year': year,
      'encoder': encoder,
      'cover_thumbnail_path': coverThumbnailPath,
      'lyrics': lyrics,
      'file_created_at': fileCreatedAt,
      'added_at': addedAt,
      'modified_time': modifiedTime,
      'file_modified': fileModified,
      'sort_order': sortOrder,
      'source_type': sourceType,
      'source_id': sourceId,
      ...palette.toMap(),
    };
  }

  factory SongModel.fromMap(Map<String, Object?> map) {
    return SongModel(
      id: map['id'] as String,
      path: map['path'] as String,
      fileName: map['file_name'] as String,
      extension: map['extension'] as String,
      size: map['size'] as String,
      duration: map['duration'] as String,
      title: map['title'] as String?,
      artist: map['artist'] as String?,
      album: map['album'] as String?,
      albumArtist: map['album_artist'] as String?,
      comment: map['comment'] as String?,
      genre: map['genre'] as String?,
      track: map['track'] as String?,
      disc: map['disc'] as String?,
      year: map['year'] as String?,
      encoder: map['encoder'] as String?,
      coverThumbnailPath: map['cover_thumbnail_path'] as String?,
      lyrics: map['lyrics'] as String?,
      fileCreatedAt: map['file_created_at'] as int?,
      addedAt: (map['added_at'] as int?) ?? 0,
      modifiedTime: map['modified_time'] as int?,
      fileModified: map['file_modified'] as int?,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      sourceType: (map['source_type'] as String?) ?? 'local',
      sourceId: map['source_id'] as String?,
      palette: SongPalette.fromMap(map),
    );
  }
}

class ColorValue {
  static const int primary = 0xFF9E9E9E;
  static const int secondary = 0xFF616161;
  static const int background = 0xFF151515;
  static const int mesh1 = 0xFF151515;
  static const int mesh2 = 0xFF292929;
  static const int mesh3 = 0xFF3A3A3A;
  static const int mesh4 = 0xFF202020;
  static const int mesh5 = 0xFF101010;
}
