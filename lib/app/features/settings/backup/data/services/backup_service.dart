import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../../core/database/app_database.dart';
import '../../../../user/data/datasources/user_profile_database.dart';
import '../../../../user/data/models/user_profile.dart';

/// 本地备份核心服务。
///
/// 负责把应用数据打包成一个 zip 文件，以及从 zip 恢复数据。
///
/// zip 结构：
/// - music_app.db     SQLite 数据库文件
///                    （歌曲、歌单、收藏、统计、设置、用户资料等全部数据）
/// - manifest.json    备份清单（格式版本、创建时间、图片映射关系）
/// - user_images/     用户头像、卡片背景等本地图片文件
///
/// 注意：
/// 歌曲封面缓存（应用私有目录 covers/）是从音频文件提取的生成物，
/// 体积大且可通过「重建封面缓存」重新生成，不随备份迁移。
///
/// 本地文件备份（保存到用户自选目录）与 WebDAV 同步
/// 共用这一套打包/恢复逻辑。
class BackupService {
  BackupService._();

  /// SQLite 数据库文件头魔数，用于恢复前校验文件完整性
  static const String _sqliteMagic = 'SQLite format 3\u0000';

  /// 数据库在 zip 中的固定文件名
  static const String zipDbName = 'music_app.db';

  /// 备份清单在 zip 中的固定文件名
  static const String zipManifestName = 'manifest.json';

  /// 用户图片在 zip 中的目录名
  static const String zipImageDir = 'user_images';

  /// 恢复时用户图片解压到的应用私有目录名
  /// （getApplicationDocumentsDirectory()/user_images）
  static const String restoredImageDir = 'user_images';

  // ============================================================
  // 备份
  // ============================================================

  /// 打包备份 zip 并写入 [outputPath]。
  ///
  /// 流程：
  /// 1. 读取用户资料（头像、卡片背景路径）
  /// 2. 关闭数据库 → 读取数据库文件字节 → 重新打开数据库
  /// 3. 本地图片文件写入 zip 的 user_images/ 目录
  /// 4. 写入 manifest.json（记录图片在 zip 内的位置）
  /// 5. 编码为 zip 并写入 [outputPath]
  static Future<void> buildBackupZip({required String outputPath}) async {
    final archive = Archive();

    // 1. 用户资料（数据库处于打开状态时读取）
    final profile = await UserProfileDatabase().getProfile();

    // 2. 数据库文件字节
    //
    // 与原 WebDAV 备份逻辑保持一致：
    // 先关闭数据库再读取文件，保证读到完整一致的数据；
    // 无论读取成功与否都在 finally 里重新打开，避免影响其他功能。
    await AppDatabase.instance.close();

    Uint8List dbBytes;
    try {
      final dbFile = File(await AppDatabase.instance.databasePath);
      dbBytes = await dbFile.readAsBytes();
    } finally {
      await AppDatabase.instance.database;
    }

    archive.addFile(ArchiveFile(zipDbName, dbBytes.length, dbBytes));

    // 3. 用户图片（头像、卡片背景）
    final avatarEntry = await _addLocalImage(archive, profile.avatar, 'avatar');

    final cardBackgroundEntry = await _addLocalImage(
      archive,
      profile.cardBackground,
      'card_background',
    );

    // 4. 备份清单
    final manifest = <String, dynamic>{
      'app': 'kohane',
      'version': 1,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'avatar': avatarEntry,
      'cardBackground': cardBackgroundEntry,
    };

    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(
      ArchiveFile(zipManifestName, manifestBytes.length, manifestBytes),
    );

    // 5. 编码并写入目标路径
    final zipBytes = ZipEncoder().encode(archive);

    if (zipBytes == null) {
      throw StateError('zip 编码失败');
    }

    final outputFile = File(outputPath);
    await outputFile.writeAsBytes(zipBytes, flush: true);
  }

  /// 把字段值对应的本地图片文件加入 zip。
  ///
  /// 返回值（写入 manifest 的值）规则：
  /// - 空字符串：原样返回空
  /// - http(s) 网络地址：原样返回（不打包文件）
  /// - 本地文件存在：复制进 zip 的 user_images/，返回 zip 内路径
  /// - 本地文件已失效：原样返回原路径（保持备份前的行为不变）
  static Future<String> _addLocalImage(
    Archive archive,
    String value,
    String baseName,
  ) async {
    if (value.isEmpty) {
      return '';
    }

    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }

    final file = File(value);

    if (!await file.exists()) {
      return value;
    }

    final ext = p.extension(value);
    final zipPath = '$zipImageDir/$baseName${ext.isEmpty ? '.jpg' : ext}';

    final bytes = await file.readAsBytes();
    archive.addFile(ArchiveFile(zipPath, bytes.length, bytes));

    return zipPath;
  }

  // ============================================================
  // 恢复
  // ============================================================

  /// 从 zip 备份恢复数据。
  ///
  /// 流程：
  /// 1. 解包并校验：必须包含 manifest.json 与 music_app.db，
  ///    且数据库文件头为 SQLite 魔数，否则抛 StateError
  /// 2. 解压 user_images/ 到应用私有目录
  /// 3. 关闭数据库 → 清理 WAL/SHM/journal 残留 →
  ///    替换数据库文件 → 重新打开数据库
  /// 4. 按清单把 user_profile 的头像/卡片背景重定向到解压后的新路径
  ///
  /// 恢复完成后需要重启应用，所有数据才会重新加载。
  static Future<void> restoreFromZip(String zipPath) async {
    final zipFile = File(zipPath);

    if (!await zipFile.exists()) {
      throw StateError('备份文件不存在');
    }

    final bytes = await zipFile.readAsBytes();

    // 损坏的 zip 会在这里抛 FormatException，统一转成可读的 StateError
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw StateError('不是有效的 Kohane 备份文件（zip 无法解析）');
    }

    final manifestFile = archive.findFile(zipManifestName);
    if (manifestFile == null) {
      throw StateError('不是有效的 Kohane 备份文件（缺少 manifest.json）');
    }

    final dbFile = archive.findFile(zipDbName);
    if (dbFile == null) {
      throw StateError('备份包中缺少数据库文件');
    }

    final dbBytes = _contentOf(dbFile);

    // 校验数据库文件头，防止把普通 zip 当备份恢复
    final header = String.fromCharCodes(dbBytes.take(_sqliteMagic.length));
    if (header != _sqliteMagic) {
      throw StateError('备份文件校验失败，数据库文件可能已损坏');
    }

    // 解析清单（清单损坏同样视为无效备份）
    final Map<String, dynamic> manifest;
    try {
      manifest =
          jsonDecode(utf8.decode(_contentOf(manifestFile)))
              as Map<String, dynamic>;
    } catch (_) {
      throw StateError('备份清单解析失败，文件可能已损坏');
    }

    // 1. 解压用户图片到应用私有目录（先清空旧文件，避免残留）
    final appDir = await getApplicationDocumentsDirectory();
    final imageDir = Directory(p.join(appDir.path, restoredImageDir));

    if (await imageDir.exists()) {
      await imageDir.delete(recursive: true);
    }
    await imageDir.create(recursive: true);

    // 2. 替换数据库文件
    await AppDatabase.instance.close();

    try {
      final dbTargetPath = await AppDatabase.instance.databasePath;

      // 先删除可能残留的旧 WAL / SHM / journal 文件，
      // 否则旧日志可能被应用到新恢复的数据库上，
      // 造成数据回滚或表结构错乱
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final leftover = File('$dbTargetPath$suffix');

        if (await leftover.exists()) {
          await leftover.delete();
        }
      }

      await File(dbTargetPath).writeAsBytes(dbBytes, flush: true);
    } finally {
      await AppDatabase.instance.database;
    }

    // 3. 按清单把头像/卡片背景重定向到解压后的新路径
    final profileDb = UserProfileDatabase();
    final profile = await profileDb.getProfile();

    final newAvatar = _resolveImageEntry(
      manifest['avatar'],
      profile.avatar,
      archive,
      imageDir,
    );

    final newCardBackground = _resolveImageEntry(
      manifest['cardBackground'],
      profile.cardBackground,
      archive,
      imageDir,
    );

    await profileDb.saveProfile(
      profile.copyWith(avatar: newAvatar, cardBackground: newCardBackground),
    );
  }

  /// 解析清单中的图片字段，返回恢复后应写入数据库的路径。
  ///
  /// - 清单值为 null（字段缺失）：保留 [fallback]（恢复出的数据库原值）
  /// - 空字符串：返回空
  /// - http(s)：原样返回
  /// - user_images/ 开头的 zip 内路径：解压到 [imageDir]，返回本地新路径
  /// - 其他：原样返回
  static String _resolveImageEntry(
    dynamic entry,
    String fallback,
    Archive archive,
    Directory imageDir,
  ) {
    if (entry == null) {
      return fallback;
    }

    final value = entry.toString();

    if (value.isEmpty) {
      return '';
    }

    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }

    if (value.startsWith('$zipImageDir/')) {
      final imageFile = archive.findFile(value);

      if (imageFile == null) {
        // 清单声明了图片但 zip 里缺失，回退为空，
        // 避免数据库指向不存在的路径
        return '';
      }

      final target = File(p.join(imageDir.path, p.basename(value)));
      target.writeAsBytesSync(_contentOf(imageFile), flush: true);

      return target.path;
    }

    return value;
  }

  /// 取出 ArchiveFile 的内容字节。
  static Uint8List _contentOf(ArchiveFile file) {
    final content = file.content;

    if (content is Uint8List) {
      return content;
    }

    if (content is List<int>) {
      return Uint8List.fromList(content);
    }

    throw StateError('备份文件内容读取失败');
  }
}
