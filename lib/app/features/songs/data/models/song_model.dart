
import 'package:flutter/material.dart';

import '../../../../core/music_file_scanner.dart';
import 'audio_metadata.dart';
import 'song_palette.dart';

/// SQLite 中对应一首歌曲的数据模型。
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
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.lyrics,
    this.comment,
    this.genre,
    this.track,
    this.disc,
    this.year,
    this.encoder,
    this.coverOriginalPath,
    this.coverThumbnailPath,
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
  final String? lyrics;
  final String? comment;
  final String? genre;
  final String? track;
  final String? disc;
  final String? year;
  final String? encoder;

  /// 原始封面文件路径。
  final String? coverOriginalPath;

  /// 低质量封面文件路径。
  final String? coverThumbnailPath;

  /// 文件创建时间。
  ///
  /// 当前扫描器无法可靠获取 Android 文件创建时间，
  /// 因此允许为 null。
  final int? fileCreatedAt;

  /// App 第一次将歌曲加入音乐库的时间。
  final int addedAt;

  /// 歌曲在音乐库中的排序位置。
  ///
  /// 数值越小越靠前。
  final int sortOrder;

  /// 歌曲文件最后修改时间。(音乐元数据里提取)
  final int? modifiedTime;

  /// 文件系统层面的最后修改时间。
  ///
  /// 与 [modifiedTime]（音频标签内的时间）不同，
  /// 该值来自文件系统 stat，用于增量扫描判断文件是否变更。
  final int? fileModified;

  /// 歌曲颜色主题。
  final SongPalette palette;

  /// 从扫描文件 + 音频元数据创建 SongModel。
  ///
  /// 新歌曲的 addedAt / sortOrder 由 MusicRepository
  /// 在扫描入库阶段决定。
  factory SongModel.fromMusicFile({
    required String id,
    required MusicFile file,
    required AudioMetadata metadata,
    required int addedAt,
    int sortOrder = 0,
    int? fileCreatedAt,
    String? coverOriginalPath,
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
      lyrics: metadata.lyrics,
      comment: metadata.comment,
      genre: metadata.genre,
      track: metadata.track,
      disc: metadata.disc,
      year: metadata.year,
      encoder: metadata.encoder,
      coverOriginalPath: coverOriginalPath,
      coverThumbnailPath: coverThumbnailPath,
      fileCreatedAt: fileCreatedAt,
      addedAt: addedAt,
      sortOrder: sortOrder,
      modifiedTime: metadata.modifiedTime,
      fileModified: file.modified,
      palette: palette ?? SongPalette.fallback(),
    );
  }


  /// 转换成 SQLite Map。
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
      'lyrics': lyrics,
      'comment': comment,
      'genre': genre,
      'track': track,
      'disc': disc,
      'year': year,
      'encoder': encoder,
      'cover_original_path': coverOriginalPath,
      'cover_thumbnail_path': coverThumbnailPath,
      'file_created_at': fileCreatedAt,
      'added_at': addedAt,
      'modified_time': modifiedTime,
      'file_modified': fileModified,
      'sort_order': sortOrder,
      ...palette.toMap(),
    };
  }

  /// 从 SQLite Map 创建 SongModel。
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
      lyrics: map['lyrics'] as String?,
      comment: map['comment'] as String?,
      genre: map['genre'] as String?,
      track: map['track'] as String?,
      disc: map['disc'] as String?,
      year: map['year'] as String?,
      encoder: map['encoder'] as String?,
      coverOriginalPath: map['cover_original_path'] as String?,
      coverThumbnailPath: map['cover_thumbnail_path'] as String?,
      fileCreatedAt: map['file_created_at'] as int?,
      addedAt: (map['added_at'] as int?) ?? 0,
      modifiedTime: map['modified_time'] as int?,
        fileModified: map['file_modified'] as int?,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      palette: SongPalette.fromMap(map),
    );
  }
}


/// SongModel 默认颜色常量。
///
/// 这里只是为了让 const SongModel 构造函数能够使用 const。
/// 正常情况下没有封面时也建议使用 SongPalette.fallback()。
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
