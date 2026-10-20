import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 封面保存结果（仅缩略图）。
class CoverStorageResult {
  const CoverStorageResult({
    this.thumbnailPath,

    /// 保存到磁盘的 thumbnail 原始 bytes。
    ///
    /// MusicRepository 可以直接使用它进行取色，
    /// 不需要再次从文件系统读取。
    this.thumbnailBytes,
  });

  final String? thumbnailPath;

  final Uint8List? thumbnailBytes;
}

/// 封面文件存储。
///
/// SQLite 不保存图片 BLOB。
/// 仅缓存缩略图到 App 私有目录；高清图播放时现解压。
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

  /// 封面缓存根目录（`.../covers`，含 thumbnail 等子目录）。
  Future<Directory> rootDirectory() => _getRootDirectory();

  /// 仅保存缩略图 JPEG。
  ///
  /// [original] 参数保留签名兼容，内容不落盘；
  /// 实际写入 [thumbnail]，缺省时用 [original]。
  Future<CoverStorageResult> save({
    required String songId,
    required Uint8List original,
    Uint8List? thumbnail,
  }) async {
    final bytesToSave = thumbnail ?? original;

    final root = await _getRootDirectory();
    final thumbnailDirectory = Directory(p.join(root.path, 'thumbnail'));
    await thumbnailDirectory.create(recursive: true);

    final thumbnailFile = File(
      p.join(thumbnailDirectory.path, '$songId.jpg'),
    );
    await thumbnailFile.writeAsBytes(bytesToSave, flush: true);

    return CoverStorageResult(
      thumbnailPath: thumbnailFile.path,
      thumbnailBytes: bytesToSave,
    );
  }


  /// 与本地扫盘一致：解码后缩略 JPEG（最大边 512，quality 60）。
  /// 解码失败则返回原始字节。
  static Uint8List prepareThumbnailJpeg(Uint8List raw) {
    if (raw.isEmpty) return raw;
    try {
      final image = img.decodeImage(raw);
      if (image == null) return raw;
      final thumbnailImage = img.copyResize(
        image,
        width: image.width >= image.height ? 512 : null,
        height: image.height > image.width ? 512 : null,
        interpolation: img.Interpolation.average,
      );
      return Uint8List.fromList(
        img.encodeJpg(thumbnailImage, quality: 60),
      );
    } catch (_) {
      return raw;
    }
  }

  /// 仅写入缩略图 JPEG。
  Future<CoverStorageResult> saveThumbnail({
    required String songId,
    required Uint8List thumbnail,
  }) async {
    return save(songId: songId, original: thumbnail, thumbnail: thumbnail);
  }

  /// 删除指定歌曲的封面缓存（缩略图 + 历史 original 残留）。
  Future<void> delete(String songId) async {
    final root = await _getRootDirectory();

    final originalDirectory = Directory(p.join(root.path, 'original'));
    final thumbnailDirectory = Directory(p.join(root.path, 'thumbnail'));

    // 清理历史大图缓存（若仍存在）。
    const extensions = ['jpg', 'png', 'gif', 'webp', 'bmp', 'tiff', 'bin'];
    for (final extension in extensions) {
      final file = File(p.join(originalDirectory.path, '$songId.$extension'));
      if (await file.exists()) {
        await file.delete();
      }
    }

    final thumbnailFile = File(p.join(thumbnailDirectory.path, '$songId.jpg'));
    if (await thumbnailFile.exists()) {
      await thumbnailFile.delete();
    }
  }

  /// 删除全部封面缓存。
  Future<void> clearAll() async {
    final root = await _getRootDirectory();

    if (await root.exists()) {
      await root.delete(recursive: true);
    }

    _rootDirectory = null;
  }
}
