import 'dart:typed_data';

/// 从音频文件中读取出来的元数据。
///
/// 这里只表示音频文件本身的信息，
/// 不负责 SQLite，也不负责文件扫描。
class AudioMetadata {
  const AudioMetadata({
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.lyrics,
    this.comment,
    this.genre,
    this.cover,
    this.track,
    this.disc,
    this.year,
    this.encoder,
    this.modifiedTime,
  });

  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? lyrics;
  final String? comment;
  final String? genre;

  /// 原始专辑封面。
  final Uint8List? cover;

  final String? track;
  final String? disc;
  final String? year;
  final String? encoder;
  final int? modifiedTime;
}
