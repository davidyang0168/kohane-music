import 'dart:io';
import 'dart:typed_data';

import 'package:taglib_dart/taglib_dart.dart';

import '../../../../core/music_file_scanner.dart';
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

    final bytes = await File(file.path).readAsBytes();

    final format = switch (file.extension.toLowerCase()) {
      'mp3' => Format.mp3,
      'flac' => Format.flac,
      _ => Format.unknow,
    };

    if (format == Format.unknow) {
      throw UnsupportedError('不支持的音频格式: ${file.extension}');
    }

    final audioFile = AudioFile(Uint8List.fromList(bytes), format);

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
}
