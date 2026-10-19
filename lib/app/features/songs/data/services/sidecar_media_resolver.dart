import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../settings/data/settings_database.dart';
import '../../../settings/library/data/services/external_media_settings.dart';
import 'audio_metadata_reader.dart';

/// 外部封面 / 歌词解析。
///
/// 封面优先级（固定）：
/// 1. 歌曲同目录（同主名 / 常见 cover 名）
/// 2. 用户配置的外置目录
///
/// 歌词优先级：由 [ExternalMediaConfig.lyricsPriority] 决定
/// （内嵌 / 同目录 / 配置目录）。
class SidecarMediaResolver {
  SidecarMediaResolver._();

  static const _coverExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  static const _coverFallbackStems = ['cover', 'folder', 'album'];

  /// 读取外部封面字节；找不到返回 null。
  static Future<Uint8List?> readCoverBytes(String audioPath) async {
    final stem = p.basenameWithoutExtension(audioPath);
    final dirs = <String>[p.dirname(audioPath)];

    final config = await _loadConfig();
    dirs.addAll(config.coverSearchDirs);

    final candidates = <String>[
      for (final ext in _coverExtensions) '${stem.toLowerCase()}.$ext',
      for (final name in _coverFallbackStems)
        for (final ext in _coverExtensions) '$name.$ext',
    ];

    for (final dir in _uniqueDirs(dirs)) {
      final file = await _findFileByLowerNames(dir, candidates);
      if (file == null) {
        continue;
      }
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          return bytes;
        }
      } catch (_) {}
    }

    return null;
  }

  /// 按用户配置的优先级解析歌词。
  ///
  /// [embeddedLyrics]：调用方已有的内嵌歌词（扫盘时传入）。
  /// [extension]：若提供，需要「内嵌」时会重新从音频读取，
  /// 保证设置变更后实时生效。
  static Future<String?> resolveLyrics({
    required String audioPath,
    String? embeddedLyrics,
    String? extension,
    bool skipEmbedded = false,
  }) async {
    final config = await _loadConfig();
    final priority = ExternalMediaConfig.normalizePriority(
      config.lyricsPriority,
    );
    final stem = p.basenameWithoutExtension(audioPath);

    String? resolvedEmbedded;
    var embeddedLoaded = false;

    Future<String?> loadEmbedded() async {
      if (!embeddedLoaded) {
        embeddedLoaded = true;
        // 有 extension：只信文件内嵌（实时解析，避免库内旧外部歌词被当成内嵌）。
        // 无 extension：扫盘场景，使用调用方传入的 metadata.lyrics。
        if (extension != null && extension.isNotEmpty) {
          try {
            resolvedEmbedded = await const AudioMetadataReader()
                .readEmbeddedLyrics(path: audioPath, extension: extension);
          } catch (_) {
            resolvedEmbedded = null;
          }
        } else {
          final fallback = embeddedLyrics?.trim();
          resolvedEmbedded =
              (fallback != null && fallback.isNotEmpty) ? fallback : null;
        }
      }
      return resolvedEmbedded;
    }

    for (final source in priority) {
      switch (source) {
        case LyricsSource.embedded:
          if (skipEmbedded) {
            break;
          }
          final text = await loadEmbedded();
          if (text != null) {
            return text;
          }
        case LyricsSource.sameDir:
          final text = await _readLrcInDir(p.dirname(audioPath), stem);
          if (text != null) {
            return text;
          }
        case LyricsSource.configDir:
          for (final dir in config.lyricsSearchDirs) {
            final text = await _readLrcInDir(dir, stem);
            if (text != null) {
              return text;
            }
          }
      }
    }

    return null;
  }

  /// 仅读外部 .lrc（同目录 + 配置目录），不含内嵌。
  ///
  /// 保留给不需要内嵌参与的调用方；一般请用 [resolveLyrics]。
  static Future<String?> readLyrics(String audioPath) async {
    return resolveLyrics(audioPath: audioPath, embeddedLyrics: null);
  }

  /// 供 [SongLyricsResolver] 等读取外置目录配置（本地设置）。
  static Future<ExternalMediaConfig> loadConfigForResolver() => _loadConfig();

  static Future<String?> _readLrcInDir(String dir, String stem) async {
    final candidates = ['${stem.toLowerCase()}.lrc'];
    final file = await _findFileByLowerNames(dir, candidates);
    if (file == null) {
      return null;
    }
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return null;
      }
      final text = _decodeLyricsBytes(bytes);
      if (text != null && text.trim().isNotEmpty) {
        return text;
      }
    } catch (_) {}
    return null;
  }

  static Future<ExternalMediaConfig> _loadConfig() async {
    try {
      final db = SettingsDatabase();
      final modeRaw = await db.getSetting(ExternalMediaConfigNotifier.modeKey);
      final lyricsDir =
          await db.getSetting(ExternalMediaConfigNotifier.lyricsDirKey) ?? '';
      final coverDir =
          await db.getSetting(ExternalMediaConfigNotifier.coverDirKey) ?? '';
      final priorityRaw =
          await db.getSetting(ExternalMediaConfigNotifier.lyricsPriorityKey);
      final mode = modeRaw == 'separate'
          ? ExternalMediaMode.separate
          : ExternalMediaMode.shared;
      return ExternalMediaConfig(
        mode: mode,
        lyricsDir: lyricsDir,
        coverDir: coverDir,
        lyricsPriority: ExternalMediaConfig.priorityFromJson(priorityRaw),
      );
    } catch (_) {
      return const ExternalMediaConfig();
    }
  }

  static Iterable<String> _uniqueDirs(List<String> dirs) {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in dirs) {
      final d = raw.trim();
      if (d.isEmpty) {
        continue;
      }
      final key = d.replaceAll('\\', '/').toLowerCase();
      if (seen.add(key)) {
        result.add(d);
      }
    }
    return result;
  }

  static Future<File?> _findFileByLowerNames(
    String dir,
    List<String> lowerNames,
  ) async {
    final wanted = lowerNames.toSet();
    final directory = Directory(dir);

    try {
      if (!await directory.exists()) {
        return null;
      }

      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = p.basename(entity.path).toLowerCase();
        if (wanted.contains(name)) {
          return entity;
        }
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  static String? _decodeLyricsBytes(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      try {
        return utf8.decode(bytes.sublist(3));
      } catch (_) {}
    }

    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      try {
        return _decodeUtf16(bytes.sublist(2), littleEndian: true);
      } catch (_) {}
    }

    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      try {
        return _decodeUtf16(bytes.sublist(2), littleEndian: false);
      } catch (_) {}
    }

    try {
      return utf8.decode(bytes);
    } catch (_) {}

    try {
      return latin1.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    final codeUnits = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      final unit = littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1];
      codeUnits.add(unit);
    }
    return String.fromCharCodes(codeUnits);
  }
}
