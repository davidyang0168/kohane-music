import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 封面保存结果。
class CoverStorageResult {
  const CoverStorageResult({
    this.originalPath,
    this.thumbnailPath,

    /// 保存到磁盘的 thumbnail 原始 bytes。
    ///
    /// MusicRepository 可以直接使用它进行取色，
    /// 不需要再次从文件系统读取。
    this.thumbnailBytes,
  });

  final String? originalPath;

  final String? thumbnailPath;

  final Uint8List? thumbnailBytes;
}

/// 封面文件存储。
///
/// SQLite 不保存图片 BLOB。
/// 图片本身保存到 App 私有目录。
class CoverStorage {
  Directory? _rootDirectory;

  Future<Directory> _getRootDirectory() async {
    if (_rootDirectory != null) {
      return _rootDirectory!;
    }

    final appDirectory = await getApplicationDocumentsDirectory();

    final directory = Directory(p.join(appDirectory.path, 'covers'));

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    _rootDirectory = directory;

    return directory;
  }

  /// 根据图片文件头判断图片格式。
  ///
  /// 支持：
  /// JPEG
  /// PNG
  /// GIF
  /// WEBP
  /// BMP
  /// TIFF
  ///
  /// 无法识别时返回 bin。
  String _getImageExtension(Uint8List bytes) {
    // JPEG
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }

    // PNG
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }

    // GIF
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'gif';
    }

    // WEBP
    //
    // RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }

    // BMP
    //
    // BM
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return 'bmp';
    }

    // TIFF - 小端
    //
    // II 2A 00
    if (bytes.length >= 4 &&
        bytes[0] == 0x49 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x2A &&
        bytes[3] == 0x00) {
      return 'tiff';
    }

    // TIFF - 大端
    //
    // MM 00 2A
    if (bytes.length >= 4 &&
        bytes[0] == 0x4D &&
        bytes[1] == 0x4D &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x2A) {
      return 'tiff';
    }

    return 'bin';
  }

  /// 保存一首歌曲的两份封面。
  ///
  /// original：
  /// 原始封面，保持原始图片格式。
  ///
  /// thumbnail：
  /// 低质量缩略图。
  ///
  /// 缩略图当前统一保存为 JPEG。
  Future<CoverStorageResult> save({
    required String songId,
    required Uint8List original,
    Uint8List? thumbnail,
  }) async {
    final root = await _getRootDirectory();

    final originalDirectory = Directory(p.join(root.path, 'original'));

    final thumbnailDirectory = Directory(p.join(root.path, 'thumbnail'));

    await originalDirectory.create(recursive: true);

    await thumbnailDirectory.create(recursive: true);

    // 判断原始封面的实际格式。
    final extension = _getImageExtension(original);

    final originalFile = File(
      p.join(originalDirectory.path, '$songId.$extension'),
    );

    await originalFile.writeAsBytes(original, flush: true);

    String? thumbnailPath;

    if (thumbnail != null) {
      // 缩略图固定保存为 JPEG。
      final thumbnailFile = File(
        p.join(thumbnailDirectory.path, '$songId.jpg'),
      );

      await thumbnailFile.writeAsBytes(thumbnail, flush: true);

      thumbnailPath = thumbnailFile.path;
    }

    return CoverStorageResult(
      originalPath: originalFile.path,
      thumbnailPath: thumbnailPath,

      // 直接把 thumbnail bytes 返回。
      //
      // 这样 PaletteService 不需要再次读磁盘。
      thumbnailBytes: thumbnail,
    );
  }

  /// 删除指定歌曲的封面缓存。
  ///
  /// 原图格式不固定，因此需要检查所有可能的后缀。
  Future<void> delete(String songId) async {
    final root = await _getRootDirectory();

    final originalDirectory = Directory(p.join(root.path, 'original'));

    final thumbnailDirectory = Directory(p.join(root.path, 'thumbnail'));

    const extensions = ['jpg', 'png', 'gif', 'webp', 'bmp', 'tiff', 'bin'];

    for (final extension in extensions) {
      final file = File(p.join(originalDirectory.path, '$songId.$extension'));

      if (await file.exists()) {
        await file.delete();
      }
    }

    // 缩略图固定是 JPEG。
    final thumbnailFile = File(p.join(thumbnailDirectory.path, '$songId.jpg'));

    if (await thumbnailFile.exists()) {
      await thumbnailFile.delete();
    }
  }

  /// 删除全部封面缓存。
  ///
  /// 用于「清理数据库」场景。
  ///
  /// 只删除 App 私有目录下的 covers 文件夹，
  /// 不影响用户音乐文件中的内嵌封面。
  Future<void> clearAll() async {
    final root = await _getRootDirectory();

    if (await root.exists()) {
      await root.delete(recursive: true);
    }

    // 置空缓存，下次 save 时会重新创建目录
    _rootDirectory = null;
  }
}
