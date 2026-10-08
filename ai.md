# 当前用户指令



---

# AI 基础提示词

遇到不确定的事情，不要猜测，停下来询问我要相关资料。
修改代码时不要删除原有的功能。

---

# AI 项目上下文

## 项目信息


# 项目路径:
# /Users/kohane/Projects/kohane

更新时间:
2026-10-08 22:46:45.475945

文件数量:
3

## 项目目录结构

```
lib/
│   app/
│   │   features/
│   │   │   setting/
│   │   │   songs/
│   │   │   │   data/
│   │   │   │   │   models/
│   │   │   │   │   repositories/
│   │   │   │   │   │   └── music_repository.dart
│   │   │   │   │   │   └── song_model.dart
│   │   │   │   └── scan_file.dart
```

## 文件内容


### 文件：lib/app/features/setting/scan_file.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/music_file_scanner.dart';
import '../permission/full_disk_scan.dart';
import '../songs/data/repositories/music_repository.dart';
import '../songs/presentation/providers/song_list_provider.dart';

class ScanFile {
  static Future<void> handle(BuildContext context, WidgetRef ref) async {
    // 显示扫描进度窗口
    _showProgressDialog(context);

    try {
      // 1. 申请全盘扫描所需权限
      final hasPermission = await FullDiskScanPermission().handle(context);

      if (!hasPermission) {
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        return;
      }

      // 2. 扫描音乐文件
      _updateProgress(context, message: '正在扫描本地音乐文件...');

      final songLists = await _handleScanMusicFile();

      // 3. 保存到 SQLite + 缓存封面
      _updateProgress(context, message: '正在生成数据库和缓存，请勿关闭...');

      await MusicRepository().rebuildMusicLibrary(songLists);

      // 4. 通知UI更新信息
      _updateProgress(context, message: '页面信息更新中...');

      ref.invalidate(songsProvider);

      // 扫描完成
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('扫描完成，共找到 ${songLists.length} 首音乐')),
        );
      }
    } catch (e) {
      // 发生异常
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('扫描失败：$e')));
      }
    }
  }

  /// 扫描音乐文件。
  static Future<List<MusicFile>> _handleScanMusicFile() async {
    final scanner = MusicFileScanner();

    final result = await scanner.scan();

    return result.files;
  }

  /// 显示扫描进度窗口。
  static void _showProgressDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return const _ScanProgressDialog();
      },
    );
  }

  /// 更新进度文字。
  static void _updateProgress(BuildContext context, {required String message}) {
    _ScanProgressController.message.value = message;
  }
}

/// 扫描进度控制器。
class _ScanProgressController {
  static final message = ValueNotifier<String>('准备扫描...');
}

/// 扫描进度 Dialog（优化了圆角和主题色）
class _ScanProgressDialog extends StatelessWidget {
  const _ScanProgressDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        '扫描本地音乐',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: ValueListenableBuilder<String>(
        valueListenable: _ScanProgressController.message,
        builder: (context, message, child) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LinearProgressIndicator(
                color: Color(0xFF6C5CE7),
                backgroundColor: Color(0xFFF1F2F6),
              ),
              const SizedBox(height: 20),
              Text(
                message,
                style: const TextStyle(fontSize: 14, color: Color(0xFF2D3436)),
              ),
            ],
          );
        },
      ),
    );
  }
}

```



### 文件：lib/app/features/songs/data/repositories/music_repository.dart

```dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

import '../../../../core/music_file_scanner.dart';
import '../datasources/music_database.dart';
import '../models/song_model.dart';
import '../models/song_palette.dart';
import '../services/audio_metadata_reader.dart';
import '../services/cover_storage.dart';
import '../services/palette_service.dart';

/// 音乐仓库。
///
/// 负责：
/// 1. MusicFile -> SongModel
/// 2. 元数据读取
/// 3. 封面保存
/// 4. 封面取色
/// 5. SQLite 音乐库重建
/// 6. 查询歌曲
class MusicRepository {
  MusicRepository({
    MusicDatabase? database,
    AudioMetadataReader? metadataReader,
    CoverStorage? coverStorage,
    PaletteService? paletteService,
  }) : _database = database ?? MusicDatabase.instance,
       _metadataReader = metadataReader ?? const AudioMetadataReader(),
       _coverStorage = coverStorage ?? CoverStorage(),
       _paletteService = paletteService ?? const PaletteService();

  final MusicDatabase _database;

  final AudioMetadataReader _metadataReader;

  final CoverStorage _coverStorage;

  /// 专门负责封面取色。
  final PaletteService _paletteService;

  /// 根据文件路径生成稳定的歌曲 ID。
  ///
  /// 同一个路径永远生成同一个 ID。
  String createSongId(String path) {
    final normalizedPath = path.trim();

    return sha256.convert(utf8.encode(normalizedPath)).toString();
  }

  /// 根据扫描结果重新建立整个音乐库。
  ///
  /// 流程：
  ///
  /// MusicFile
  ///   ↓
  /// 读取元数据
  ///   ↓
  /// 保存封面
  ///   ↓
  /// 缩略图取色
  ///   ↓
  /// SongPalette
  ///   ↓
  /// SongModel
  ///   ↓
  /// SQLite
  Future<void> rebuildMusicLibrary(List<MusicFile> musicFiles) async {
    final songs = <SongModel>[];

    for (final file in musicFiles) {
      try {
        final song = await _buildSong(file);

        songs.add(song);
      } catch (e) {
        // 单个文件损坏时，不影响其他歌曲。
        //
        // 正式项目这里可以换成 logger。
        print('读取音乐失败: ${file.path}\n$e');
      }
    }

    final db = await _database.database;

    // 使用事务。
    //
    // 如果写入过程中发生异常：
    // 整个 songs 表恢复到事务开始前的状态。
    await db.transaction((txn) async {
      await _database.deleteAllSongs(txn);

      await _database.insertSongs(txn, songs);
    });
  }

  /// MusicFile -> SongModel。
  Future<SongModel> _buildSong(MusicFile file) async {
    // ------------------------------------------------------------
    // 1. 读取音频元数据
    // ------------------------------------------------------------

    final metadata = await _metadataReader.read(file);

    // ------------------------------------------------------------
    // 2. 创建歌曲 ID
    // ------------------------------------------------------------

    final songId = createSongId(file.path);

    // ------------------------------------------------------------
    // 3. 默认调色板
    // ------------------------------------------------------------

    var palette = SongPalette.fallback();

    String? originalCoverPath;

    String? thumbnailCoverPath;

    // ------------------------------------------------------------
    // 4. 保存封面 + 生成调色板
    // ------------------------------------------------------------

    final cover = metadata.cover;

    if (cover != null && cover.isNotEmpty) {
      final result = await _saveCover(songId: songId, cover: cover);

      originalCoverPath = result.originalPath;

      thumbnailCoverPath = result.thumbnailPath;

      // ----------------------------------------------------------
      // 5. 使用 thumbnail 进行取色
      //
      // 不再使用原始大尺寸封面。
      //
      // _saveCover 已经生成：
      //
      // 512px JPEG
      // ----------------------------------------------------------

      if (result.thumbnailBytes != null) {
        palette = await _paletteService.generate(result.thumbnailBytes!);
      }
    }

    // ------------------------------------------------------------
    // 6. 创建 SongModel
    // ------------------------------------------------------------

    return SongModel.fromMusicFile(
      id: songId,
      file: file,
      metadata: metadata,
      coverOriginalPath: originalCoverPath,
      coverThumbnailPath: thumbnailCoverPath,
      palette: palette,
    );
  }

  /// 保存封面。
  ///
  /// 原图：
  /// 保持原始图片格式。
  ///
  /// thumbnail：
  /// 512px JPEG。
  ///
  /// 同时把 thumbnail bytes 返回给调用者，
  /// 避免保存完成后再次从磁盘读取图片。
  Future<CoverStorageResult> _saveCover({
    required String songId,
    required Uint8List cover,
  }) async {
    // 解码原始封面。
    final image = img.decodeImage(cover);

    // 图片无法解析时：
    //
    // 原图仍然保存。
    // thumbnail 直接使用原图。
    if (image == null) {
      return _coverStorage.save(
        songId: songId,
        original: cover,
        thumbnail: cover,
      );
    }

    // ------------------------------------------------------------
    // 缩放成最长边 512px。
    //
    // copyResize 会保持比例。
    // ------------------------------------------------------------

    final thumbnailImage = img.copyResize(
      image,
      width: image.width >= image.height ? 512 : null,
      height: image.height > image.width ? 512 : null,
      interpolation: img.Interpolation.average,
    );

    // ------------------------------------------------------------
    // 编码成 JPEG。
    //
    // quality 60：
    // 足够用于：
    // - 播放器背景
    // - 调色
    // - MeshGradient
    //
    // 同时比原始封面小很多。
    // ------------------------------------------------------------

    final thumbnail = Uint8List.fromList(
      img.encodeJpg(thumbnailImage, quality: 60),
    );

    return _coverStorage.save(
      songId: songId,
      original: cover,
      thumbnail: thumbnail,
    );
  }

  /// 从 SQLite 获取音乐列表。
  Future<List<SongModel>> getSongs() {
    return _database.getAllSongs();
  }

  /// 根据歌曲 ID 获取歌曲。
  ///
  /// 这是播放器根据 currentSongId 获取完整 SongModel 的入口。
  Future<SongModel?> getSongById(String id) {
    return _database.getSongById(id);
  }
}

```



### 文件：lib/app/features/songs/data/models/song_model.dart

```dart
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
    this.modifiedTime,

    /// 歌曲调色板。
    ///
    /// 如果没有传入，则使用默认调色板。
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
  final int? modifiedTime;

  /// 原始封面文件路径。
  final String? coverOriginalPath;

  /// 低质量封面文件路径。
  ///
  /// 用于：
  /// - 播放器背景
  /// - 调色
  /// - MeshGradient
  final String? coverThumbnailPath;

  /// 歌曲颜色主题。
  final SongPalette palette;

  /// 从扫描文件 + 音频元数据创建 SongModel。
  factory SongModel.fromMusicFile({
    required String id,
    required MusicFile file,
    required AudioMetadata metadata,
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
      modifiedTime: metadata.modifiedTime,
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
      'modified_time': modifiedTime,

      // 调色板字段。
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
      modifiedTime: map['modified_time'] as int?,

      // 从 SQLite 恢复颜色。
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

```

