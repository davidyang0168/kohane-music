import 'dart:io';
import 'dart:typed_data';

import 'package:taglib_dart/taglib_dart.dart';

import '../../../../features/settings/library/data/services/music_file_scanner.dart';
import '../models/audio_metadata.dart';

/// 音频元数据读取器。
///
/// 负责：
/// MusicFile -> 读取文件 -> AudioFile -> AudioMetadata
class AudioMetadataReader {
  const AudioMetadataReader();

  Future<AudioMetadata> read(MusicFile file) async {
    // 获取文件信息。
    final fileStat = await File(file.path).stat();

    // 文件最后修改时间。
    final modifiedTime = fileStat.modified.millisecondsSinceEpoch;

    final audioFile = await _openAudioFile(file.path, file.extension);

    return AudioMetadata(
      title: audioFile.getTitle(),
      artist: audioFile.getArtist(),
      album: audioFile.getAlbum(),
      albumArtist: audioFile.getAlbumArtist(),
      lyrics: audioFile.getLyric(),
      comment: audioFile.getComment(),
      genre: audioFile.getGenre(),
      cover: audioFile.getCover(),
      track: audioFile.getTrack(),
      disc: audioFile.getCD(),
      year: audioFile.getYear(),
      encoder: audioFile.getEncoder(),
      modifiedTime: modifiedTime,
    );
  }

  /// 仅读取内嵌封面（播放器高清现解压用）。
  ///
  /// 失败或不支持格式时返回 null。
  Future<Uint8List?> readEmbeddedCover({
    required String path,
    required String extension,
  }) async {
    try {
      final audioFile = await _openAudioFile(path, extension);
      final cover = audioFile.getCover();
      if (cover == null || cover.isEmpty) {
        return null;
      }
      return cover;
    } catch (_) {
      return null;
    }
  }

  /// 仅读取内嵌歌词（播放时按优先级实时解析用）。
  Future<String?> readEmbeddedLyrics({
    required String path,
    required String extension,
  }) async {
    try {
      final audioFile = await _openAudioFile(path, extension);
      final lyrics = audioFile.getLyric()?.trim();
      if (lyrics == null || lyrics.isEmpty) {
        return null;
      }
      return lyrics;
    } catch (_) {
      return null;
    }
  }

  /// 从已有字节解析标签（远程 Range 读头后的前缀）。
  Future<AudioMetadata> readFromBytes({
    required Uint8List bytes,
    required String extension,
    int? modifiedTime,
  }) async {
    final format = switch (extension.toLowerCase()) {
      'mp3' => Format.mp3,
      'flac' => Format.flac,
      _ => Format.unknow,
    };

    if (format == Format.unknow) {
      throw UnsupportedError('不支持的音频格式: $extension');
    }

    final audioFile = AudioFile(bytes, format);
    return AudioMetadata(
      title: audioFile.getTitle(),
      artist: audioFile.getArtist(),
      album: audioFile.getAlbum(),
      albumArtist: audioFile.getAlbumArtist(),
      lyrics: audioFile.getLyric(),
      comment: audioFile.getComment(),
      genre: audioFile.getGenre(),
      cover: audioFile.getCover(),
      track: audioFile.getTrack(),
      disc: audioFile.getCD(),
      year: audioFile.getYear(),
      encoder: audioFile.getEncoder(),
      modifiedTime: modifiedTime,
    );
  }

  Future<AudioFile> _openAudioFile(String path, String extension) async {
    final bytes = await File(path).readAsBytes();

    final format = switch (extension.toLowerCase()) {
      'mp3' => Format.mp3,
      'flac' => Format.flac,
      _ => Format.unknow,
    };

    if (format == Format.unknow) {
      throw UnsupportedError('不支持的音频格式: $extension');
    }

    return AudioFile(Uint8List.fromList(bytes), format);
  }
}
