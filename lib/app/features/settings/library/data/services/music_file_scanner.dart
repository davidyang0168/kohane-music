import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'remote_audio_cache_service.dart';

/// 音乐文件扫描配置。
class MusicScannerConfig {
  const MusicScannerConfig({
    this.rootPath = '/storage/emulated/0',
    this.rootPaths = const [],
    this.minDuration = const Duration(seconds: 30),
    this.minFileSize = 0,
    this.maxFileSize = 500 * 1024 * 1024,
    this.maxConcurrentParsers = 2,
    this.excludedDirectories = const {},
    this.includeHidden = false,
  }) : assert(maxConcurrentParsers > 0),
       assert(minFileSize >= 0),
       assert(maxFileSize > 0);

  /// 扫描根目录。
  ///
  /// 仅在 [rootPaths] 为空时生效。
  final String rootPath;

  /// 多个扫描根目录。
  ///
  /// 非空时优先于 [rootPath]，依次扫描每个目录并合并结果。
  /// 多目录模式下，个别目录不存在或不可访问时会自动跳过，
  /// 不影响其他目录。
  final List<String> rootPaths;

  /// 实际参与扫描的根目录列表。
  List<String> get effectiveRootPaths =>
      rootPaths.isNotEmpty ? List.unmodifiable(rootPaths) : [rootPath];

  /// 音乐最小时长。
  ///
  /// 只有严格大于这个时长的文件才会返回。
  final Duration minDuration;

  /// 单个文件允许的最小大小（字节）。
  ///
  /// 小于等于该值的文件直接跳过。
  /// 0 表示不限制下限。
  final int minFileSize;

  /// 单个文件允许的最大大小。
  ///
  /// 超过这个大小的文件直接跳过。
  ///
  /// 默认 500 MB。
  final int maxFileSize;

  /// 同时解析多少个音频文件。
  ///
  /// 手机性能有限时建议 1~2。
  final int maxConcurrentParsers;

  /// 需要排除的目录。
  ///
  /// 可以传多个。
  ///
  /// 例如：
  ///
  /// {
  ///   '/storage/emulated/0/Android',
  ///   '/storage/emulated/0/DCIM',
  ///   '/storage/emulated/0/Download/cache',
  /// }
  ///
  /// 也可以使用相对目录名：
  ///
  /// {
  ///   'Android',
  ///   'DCIM',
  /// }
  ///
  /// 使用绝对路径时，只排除指定目录及其子目录。
  final Set<String> excludedDirectories;

  /// 是否扫描隐藏文件和隐藏目录。
  final bool includeHidden;
}

/// 扫描到的音乐文件。
/// 扫描到的音乐文件。
class MusicFile {
  const MusicFile({
    required this.path,
    required this.fileName,
    required this.extension,
    required this.size,
    required this.duration,
    required this.modified,
  });

  /// 文件完整路径。
  final String path;

  /// 文件名。
  final String fileName;

  /// 文件扩展名。
  ///
  /// 例如 mp3、flac。
  final String extension;

  /// 文件大小，单位：字节。
  final int size;

  /// 音频时长，单位：毫秒。
  final int duration;

  /// 文件最后修改时间，单位：毫秒。
  ///
  /// 用于增量扫描时判断文件是否变更。
  final int modified;

  Duration get durationValue => Duration(milliseconds: duration);

  @override
  String toString() {
    return 'MusicFile('
        'path: $path, '
        'fileName: $fileName, '
        'extension: $extension, '
        'size: $size, '
        'duration: $duration, '
        'modified: $modified'
        ')';
  }
}

/// 扫描进度。
class MusicScanProgress {
  const MusicScanProgress({
    required this.scannedFiles,
    required this.parsedFiles,
    required this.matchedFiles,
    required this.skippedFiles,
    required this.currentPath,
    required this.isCancelled,
  });

  /// 已发现的音乐文件数量。
  final int scannedFiles;

  /// 已经尝试解析的音乐文件数量。
  final int parsedFiles;

  /// 最终符合条件的音乐数量。
  final int matchedFiles;

  /// 因为错误、文件过大、时长不足等原因跳过的文件数量。
  final int skippedFiles;

  /// 当前正在处理的文件。
  final String? currentPath;

  /// 是否已经取消。
  final bool isCancelled;
}

/// 音乐扫描结果。
class MusicScanResult {
  const MusicScanResult({
    required this.files,
    required this.scannedFiles,
    required this.parsedFiles,
    required this.skippedFiles,
    required this.isCancelled,
  });

  /// 符合条件的音乐。
  final List<MusicFile> files;

  /// 发现的音乐文件数量。
  final int scannedFiles;

  /// 尝试解析的文件数量。
  final int parsedFiles;

  /// 跳过的文件数量。
  final int skippedFiles;

  /// 是否被用户取消。
  final bool isCancelled;
}

/// Android 本地音乐文件扫描器。
class MusicFileScanner {
  MusicFileScanner({
    MusicScannerConfig config = const MusicScannerConfig(),
    this.onProgress,
  }) : config = config,
       _pool = _AsyncPool(config.maxConcurrentParsers);

  final MusicScannerConfig config;

  /// 扫描进度回调。
  final void Function(MusicScanProgress progress)? onProgress;

  final _AsyncPool _pool;

  bool _cancelled = false;

  bool _running = false;

  /// 是否正在扫描。
  bool get isScanning => _running;

  /// 是否已经取消。
  bool get isCancelled => _cancelled;

  /// 取消扫描。
  void cancel() {
    _cancelled = true;
  }

  /// 扫描音乐文件。
  Future<MusicScanResult> scan() async {
    if (_running) {
      throw StateError('MusicFileScanner 当前已经在扫描。');
    }

    _running = true;
    _cancelled = false;

    final result = <MusicFile>[];

    var scannedFiles = 0;
    var parsedFiles = 0;
    var skippedFiles = 0;

    try {
      final roots = config.effectiveRootPaths;
      final isMultiRoot = roots.length > 1;

      for (final rootPath in roots) {
        if (_cancelled) {
          break;
        }

        final root = Directory(rootPath);

        try {
          if (!await root.exists()) {
            if (isMultiRoot) {
              // 多目录模式下，单个目录不存在直接跳过，不影响其他目录
              continue;
            }

            throw FileSystemException('扫描目录不存在', rootPath);
          }
        } catch (e) {
          if (e is FileSystemException) rethrow;

          if (isMultiRoot) {
            continue;
          }

          throw FileSystemException('无法访问根目录或缺乏权限', rootPath);
        }

        await for (final entity in _listFiles(root)) {
          if (_cancelled) {
            break;
          }

          if (entity is! File) {
            continue;
          }

          if (!_isMusicFile(entity.path)) {
            continue;
          }

          scannedFiles++;

          _emitProgress(
            scannedFiles: scannedFiles,
            parsedFiles: parsedFiles,
            matchedFiles: result.length,
            skippedFiles: skippedFiles,
            currentPath: entity.path,
          );

          // 限制并发数量
          final future = _pool.run(() async {
            if (_cancelled) {
              return null;
            }

            final music = await _parseFile(entity);

            if (music == null) {
              skippedFiles++;
              return null;
            }

            if (music.duration <= config.minDuration.inMilliseconds) {
              skippedFiles++;
              return null;
            }

            return music;
          });

          future.then((music) {
            parsedFiles++;

            if (music != null) {
              result.add(music);
            }

            _emitProgress(
              scannedFiles: scannedFiles,
              parsedFiles: parsedFiles,
              matchedFiles: result.length,
              skippedFiles: skippedFiles,
              currentPath: null,
            );
          });
        }
      }

      // 等待并发队列完成
      await _pool.waitForIdle();

      return MusicScanResult(
        files: List.unmodifiable(result),
        scannedFiles: scannedFiles,
        parsedFiles: parsedFiles,
        skippedFiles: skippedFiles,
        isCancelled: _cancelled,
      );
    } finally {
      _running = false;
    }
  }

  /// 只收集音乐文件路径，不做任何解析。
  ///
  /// 用于「修复索引」等只需要知道
  /// "哪些路径存在"的场景。
  Future<List<String>> scanPaths() async {
    if (_running) {
      throw StateError('MusicFileScanner 当前已经在扫描。');
    }

    _running = true;
    _cancelled = false;

    final paths = <String>[];

    try {
      final roots = config.effectiveRootPaths;
      final isMultiRoot = roots.length > 1;

      for (final rootPath in roots) {
        if (_cancelled) {
          break;
        }

        final root = Directory(rootPath);

        try {
          if (!await root.exists()) {
            if (isMultiRoot) {
              // 多目录模式下，单个目录不存在直接跳过，不影响其他目录
              continue;
            }

            throw FileSystemException('扫描目录不存在', rootPath);
          }
        } catch (e) {
          if (e is FileSystemException) rethrow;

          if (isMultiRoot) {
            continue;
          }

          throw FileSystemException('无法访问根目录或缺乏权限', rootPath);
        }

        await for (final entity in _listFiles(root)) {
          if (_cancelled) {
            break;
          }

          if (entity is! File) {
            continue;
          }

          if (!_isMusicFile(entity.path)) {
            continue;
          }

          paths.add(entity.path);
        }
      }

      return List.unmodifiable(paths);
    } finally {
      _running = false;
    }
  }

  /// 递归遍历文件。
  ///
  /// 增加对没有权限的目录的异常捕获与自动跳过。
  Stream<FileSystemEntity> _listFiles(Directory directory) async* {
    if (_cancelled) {
      return;
    }

    if (_isExcludedDirectory(directory.path)) {
      return;
    }

    Stream<FileSystemEntity> stream;

    try {
      stream = directory.list(recursive: false, followLinks: false).handleError(
        (Object error) {
          // 捕捉流推送过程中的权限不足等异常（如 Permission denied），静默捕获并忽略
        },
      );
    } catch (_) {
      // 捕获创建流时的同步异常，自动跳过此目录
      return;
    }

    await for (final entity in stream) {
      if (_cancelled) {
        return;
      }

      final name = _fileName(entity.path);

      // 是否跳过隐藏文件/目录
      if (!config.includeHidden && name.startsWith('.')) {
        continue;
      }

      if (entity is Directory) {
        if (_isExcludedDirectory(entity.path)) {
          continue;
        }

        // 递归扫描子目录，如果子目录没权限会被内部 try-catch 和 handleError 捕捉并跳过
        yield* _listFiles(entity);
      } else if (entity is File) {
        if (RemoteAudioCacheService.isUnderRemoteCachePath(entity.path)) {
          continue;
        }
        yield entity;
      }
    }
  }

  /// 判断目录是否需要排除。
  bool _isExcludedDirectory(String path) {
    final normalizedPath = _normalizePath(path);
    if (RemoteAudioCacheService.isUnderRemoteCachePath(normalizedPath)) {
      return true;
    }

    for (final excluded in config.excludedDirectories) {
      final normalizedExcluded = _normalizePath(excluded);

      if (!_isAbsolutePath(normalizedExcluded)) {
        final name = _fileName(normalizedPath);

        if (name == normalizedExcluded) {
          return true;
        }

        continue;
      }

      if (normalizedPath == normalizedExcluded) {
        return true;
      }

      if (normalizedPath.startsWith('$normalizedExcluded/')) {
        return true;
      }
    }

    return false;
  }

  bool _isAbsolutePath(String path) {
    return path.startsWith('/');
  }

  String _normalizePath(String path) {
    var result = path.replaceAll('\\', '/');

    while (result.contains('//')) {
      result = result.replaceAll('//', '/');
    }

    if (result.length > 1 && result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }

    return result;
  }

  bool _isMusicFile(String path) {
    final lower = path.toLowerCase();

    return lower.endsWith('.mp3') || lower.endsWith('.flac');
  }

  Future<MusicFile?> _parseFile(File file) async {
    try {
      final stat = await file.stat();

      if (stat.size > config.maxFileSize) {
        return null;
      }

      if (stat.size <= 0) {
        return null;
      }

      // 排除过小文件（用户可在扫描页配置，单位字节）。
      if (config.minFileSize > 0 && stat.size < config.minFileSize) {
        return null;
      }

      final extension = _extension(file.path);

      int? duration;

      switch (extension) {
        case 'mp3':
          duration = await _Mp3DurationParser.parse(file);
          break;

        case 'flac':
          duration = await _FlacDurationParser.parse(file);
          break;

        default:
          return null;
      }

      if (duration == null || duration <= 0) {
        return null;
      }

      return MusicFile(
        path: file.path,
        fileName: _fileName(file.path),
        extension: extension,
        size: stat.size,
        duration: duration,
        modified: stat.modified.millisecondsSinceEpoch,
      );
    } catch (_) {
      // 单个文件无权限访问、损坏或格式异常，跳过该文件
      return null;
    }
  }

  String _extension(String path) {
    final name = _fileName(path);
    final index = name.lastIndexOf('.');

    if (index <= 0 || index == name.length - 1) {
      return '';
    }

    return name.substring(index + 1).toLowerCase();
  }

  String _fileName(String path) {
    final normalized = path.replaceAll('\\', '/');

    final index = normalized.lastIndexOf('/');

    if (index == -1) {
      return normalized;
    }

    return normalized.substring(index + 1);
  }

  void _emitProgress({
    required int scannedFiles,
    required int parsedFiles,
    required int matchedFiles,
    required int skippedFiles,
    required String? currentPath,
  }) {
    onProgress?.call(
      MusicScanProgress(
        scannedFiles: scannedFiles,
        parsedFiles: parsedFiles,
        matchedFiles: matchedFiles,
        skippedFiles: skippedFiles,
        currentPath: currentPath,
        isCancelled: _cancelled,
      ),
    );
  }
}

/// 一个简单的异步并发池。
class _AsyncPool {
  _AsyncPool(this.maxConcurrent);

  final int maxConcurrent;

  int _running = 0;

  final List<Completer<void>> _waiters = [];

  final Set<Future<void>> _tasks = {};

  Future<T> run<T>(Future<T> Function() task) async {
    await _acquire();

    late Future<T> future;

    try {
      future = task();

      final tracked = future.then<void>((_) {}, onError: (_, __) {});

      _tasks.add(tracked);

      tracked.whenComplete(() {
        _tasks.remove(tracked);
      });

      return await future;
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_running < maxConcurrent) {
      _running++;
      return;
    }

    final completer = Completer<void>();

    _waiters.add(completer);

    await completer.future;

    _running++;
  }

  void _release() {
    _running--;

    if (_waiters.isNotEmpty) {
      final waiter = _waiters.removeAt(0);

      if (!waiter.isCompleted) {
        waiter.complete();
      }
    }
  }

  Future<void> waitForIdle() async {
    while (_tasks.isNotEmpty || _running > 0 || _waiters.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
}

/// FLAC 时长解析器。
class _FlacDurationParser {
  static Future<int?> parse(File file) async {
    RandomAccessFile? raf;

    try {
      raf = await file.open();

      final signature = await raf.read(4);

      if (signature.length != 4 ||
          signature[0] != 0x66 ||
          signature[1] != 0x4C ||
          signature[2] != 0x61 ||
          signature[3] != 0x43) {
        return null;
      }

      while (true) {
        final header = await raf.read(4);

        if (header.length != 4) {
          return null;
        }

        final isLast = (header[0] & 0x80) != 0;
        final blockType = header[0] & 0x7F;

        final length = (header[1] << 16) | (header[2] << 8) | header[3];

        if (blockType == 0) {
          if (length < 34) {
            return null;
          }

          final data = await raf.read(length);

          if (data.length < 34) {
            return null;
          }

          final sampleRate =
              (data[10] << 12) | (data[11] << 4) | (data[12] >> 4);

          final totalSamples =
              ((data[13] & 0x0F) << 32) |
              (data[14] << 24) |
              (data[15] << 16) |
              (data[16] << 8) |
              data[17];

          if (sampleRate <= 0 || totalSamples <= 0) {
            return null;
          }

          return (totalSamples * 1000) ~/ sampleRate;
        }

        final current = await raf.position();

        await raf.setPosition(current + length);

        if (isLast) {
          return null;
        }
      }
    } catch (_) {
      return null;
    } finally {
      await raf?.close();
    }
  }
}

/// MP3 时长解析器。
class _Mp3DurationParser {
  static const _bitratesMpeg1Layer3 = [
    0,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    160,
    192,
    224,
    256,
    320,
  ];

  static const _bitratesMpeg2Layer3 = [
    0,
    8,
    16,
    24,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    144,
    160,
  ];

  static const _sampleRates = [
    [44100, 48000, 32000],
    [22050, 24000, 16000],
    [11025, 12000, 8000],
  ];

  static Future<int?> parse(File file) async {
    RandomAccessFile? raf;

    try {
      raf = await file.open();

      final stat = await file.stat();

      if (stat.size < 4) {
        return null;
      }

      final start = await _findAudioStart(raf, stat.size);

      if (start == null || start >= stat.size) {
        return null;
      }

      await raf.setPosition(start);

      final header = await raf.read(4);

      if (header.length != 4) {
        return null;
      }

      final frame = _parseFrameHeader(header);

      if (frame == null) {
        return null;
      }

      final vbrDuration = await _readVbrDuration(raf, start, frame);

      if (vbrDuration != null) {
        return vbrDuration;
      }

      return _scanFrames(raf, start, stat.size);
    } catch (_) {
      return null;
    } finally {
      await raf?.close();
    }
  }

  static Future<int?> _findAudioStart(
    RandomAccessFile raf,
    int fileSize,
  ) async {
    await raf.setPosition(0);

    final header = await raf.read(10);

    if (header.length < 10) {
      return null;
    }

    final isId3 = header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33;

    if (!isId3) {
      return 0;
    }

    final size =
        ((header[6] & 0x7F) << 21) |
        ((header[7] & 0x7F) << 14) |
        ((header[8] & 0x7F) << 7) |
        (header[9] & 0x7F);

    final start = 10 + size;

    if (start >= fileSize) {
      return null;
    }

    return start;
  }

  static _Mp3Frame? _parseFrameHeader(List<int> h) {
    if (h.length < 4) {
      return null;
    }

    if (h[0] != 0xFF || (h[1] & 0xE0) != 0xE0) {
      return null;
    }

    final versionBits = (h[1] >> 3) & 0x03;

    final layerBits = (h[1] >> 1) & 0x03;

    if (versionBits == 1) {
      return null;
    }

    if (layerBits != 1) {
      return null;
    }

    final bitrateIndex = (h[2] >> 4) & 0x0F;

    final sampleRateIndex = (h[2] >> 2) & 0x03;

    final padding = (h[2] >> 1) & 0x01;

    if (bitrateIndex == 0 || bitrateIndex == 15) {
      return null;
    }

    if (sampleRateIndex == 3) {
      return null;
    }

    int version;

    if (versionBits == 3) {
      version = 1;
    } else if (versionBits == 2) {
      version = 2;
    } else {
      version = 25;
    }

    final rateGroup = version == 1
        ? 0
        : version == 2
        ? 1
        : 2;

    final sampleRate = _sampleRates[rateGroup][sampleRateIndex];

    final bitrate = version == 1
        ? _bitratesMpeg1Layer3[bitrateIndex]
        : _bitratesMpeg2Layer3[bitrateIndex];

    if (sampleRate <= 0 || bitrate <= 0) {
      return null;
    }

    final samplesPerFrame = version == 1 ? 1152 : 576;

    final frameLength = version == 1
        ? ((144000 * bitrate * 1000) ~/ sampleRate) + padding
        : ((72000 * bitrate * 1000) ~/ sampleRate) + padding;

    if (frameLength <= 0) {
      return null;
    }

    return _Mp3Frame(
      version: version,
      sampleRate: sampleRate,
      bitrate: bitrate,
      samplesPerFrame: samplesPerFrame,
      frameLength: frameLength,
    );
  }

  static Future<int?> _readVbrDuration(
    RandomAccessFile raf,
    int start,
    _Mp3Frame frame,
  ) async {
    final offset = frame.version == 1 ? 36 : 21;

    await raf.setPosition(start + offset);

    final data = await raf.read(120);

    if (data.length < 16) {
      return null;
    }

    final text = ascii.decode(data, allowInvalid: true);

    final xingIndex = text.indexOf('Xing');

    final infoIndex = text.indexOf('Info');

    final index = xingIndex >= 0 ? xingIndex : infoIndex;

    if (index >= 0 && index + 12 <= data.length) {
      final flags = _readUint32(data, index + 4);

      if ((flags & 0x01) != 0) {
        final frames = _readUint32(data, index + 8);

        if (frames > 0) {
          final samples = frames * frame.samplesPerFrame;

          return (samples * 1000) ~/ frame.sampleRate;
        }
      }
    }

    await raf.setPosition(start + 36);

    final vbri = await raf.read(64);

    if (vbri.length >= 18) {
      final isVbri =
          vbri[0] == 0x56 &&
          vbri[1] == 0x42 &&
          vbri[2] == 0x52 &&
          vbri[3] == 0x49;

      if (isVbri) {
        final frames = _readUint32(vbri, 14);

        if (frames > 0) {
          final samples = frames * frame.samplesPerFrame;

          return (samples * 1000) ~/ frame.sampleRate;
        }
      }
    }

    return null;
  }

  static Future<int?> _scanFrames(
    RandomAccessFile raf,
    int start,
    int fileSize,
  ) async {
    var position = start;
    var totalSamples = 0;
    var frameCount = 0;

    while (position + 4 <= fileSize) {
      await raf.setPosition(position);

      final header = await raf.read(4);

      if (header.length != 4) {
        break;
      }

      final frame = _parseFrameHeader(header);

      if (frame == null) {
        position++;
        continue;
      }

      totalSamples += frame.samplesPerFrame;

      frameCount++;

      position += frame.frameLength;

      if (frameCount > 10000000) {
        return null;
      }
    }

    if (totalSamples <= 0) {
      return null;
    }

    final sampleRate = await _findSampleRate(raf, start);

    if (sampleRate == null || sampleRate <= 0) {
      return null;
    }

    return (totalSamples * 1000) ~/ sampleRate;
  }

  static Future<int?> _findSampleRate(RandomAccessFile raf, int start) async {
    await raf.setPosition(start);

    final header = await raf.read(4);

    if (header.length != 4) {
      return null;
    }

    return _parseFrameHeader(header)?.sampleRate;
  }

  static int _readUint32(List<int> bytes, int offset) {
    return (bytes[offset] << 24) |
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
  }
}

class _Mp3Frame {
  const _Mp3Frame({
    required this.version,
    required this.sampleRate,
    required this.bitrate,
    required this.samplesPerFrame,
    required this.frameLength,
  });

  final int version;
  final int sampleRate;
  final int bitrate;
  final int samplesPerFrame;
  final int frameLength;
}
