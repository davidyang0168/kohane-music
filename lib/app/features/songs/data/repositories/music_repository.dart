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
