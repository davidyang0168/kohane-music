# 当前用户指令



---

# AI 基础提示词

遇到不确定的事情，不要猜测，停下来询问我要相关资料。
修改代码时不要删除原有的功能。

---

# AI 项目上下文

## 项目信息


项目路径:
/Users/kohane/Projects/kohane

更新时间:
2026-10-05 23:06:42.210943

文件数量:
3

## 项目目录结构

```
lib/
│   app/
│   │   core/
│   │   features/
│   │   │   database/
│   │   │   player/
│   │   │   songs/
│   │   │   │   data/
│   │   │   │   pages/
│   │   │   │   │   repositories/
│   │   │   │   │   │   └── music_repository.dart
│   │   │   │   │   └── player_main_page.dart
│   │   │   │   └── app_database.dart
```

## 文件内容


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



### 文件：lib/app/features/player/pages/player_main_page.dart

```dart
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../songs/data/models/song_model.dart';
import '../../songs/presentation/providers/song_list_provider.dart';
import '../player_provider.dart';
import 'lyrics_page.dart';
import 'music_player_page.dart';
import 'playlist_page.dart';

class PlayerMainPage extends ConsumerStatefulWidget {
  const PlayerMainPage({super.key});

  @override
  ConsumerState<PlayerMainPage> createState() => _PlayerMainPageState();
}

class _PlayerMainPageState extends ConsumerState<PlayerMainPage> {
  late final PageController _pageController;

  // 记录歌词页是否处于锁定状态
  bool _isLyricsLocked = false;

  // 记录当前 PageView 的索引
  int _currentPageIndex = 1;

  @override
  void initState() {
    super.initState();
    // 默认初始页为 1 (中间的播放主页)
    _pageController = PageController(initialPage: 1);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 💡 只有当处于歌词页(Index 2)且状态为锁定(_isLyricsLocked)时，才禁止系统侧滑/按键返回
    final bool canPop = !(_currentPageIndex == 2 && _isLyricsLocked);

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: PageView(
          controller: _pageController,
          onPageChanged: (index) {
            setState(() {
              _currentPageIndex = index;
            });
          },
          physics: _isLyricsLocked
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),
          children: [
            // Index 0: 左侧歌单页
            const PlayListPage(),

            // Index 1: 中间播放主页
           const MusicPlayerPage( ),

            // Index 2: 右侧歌词页
            // LyricsPage(
            //   onLockChanged: (isLocked) {
            //     setState(() {
            //       _isLyricsLocked = isLocked;
            //     });
            //   },
            // ),
          ],
        ),
      ),
    );
  }

}

```



### 文件：lib/app/core/database/app_database.dart

```dart
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const String _databaseName = 'music_app.db';

  /// 当前数据库版本。
  ///
  /// 以后修改数据库结构时：
  ///
  /// 1. version + 1
  /// 2. 在 onUpgrade 中增加迁移代码
  static const int _databaseVersion = 2;

  Database? _db;

  /// 获取数据库实例。
  Future<Database> get database async {
    if (_db != null) {
      return _db!;
    }

    final databasesPath = await getDatabasesPath();

    final path = join(databasesPath, _databaseName);

    _db = await openDatabase(
      path,

      // 数据库版本。
      version: _databaseVersion,

      // 第一次创建数据库。
      onCreate: _onCreate,

      // 已存在数据库升级。
      onUpgrade: _onUpgrade,
    );

    return _db!;
  }

  /// 创建数据库。
  ///
  /// 所有表的 CREATE TABLE 都统一放在这里。
  Future<void> _onCreate(Database db, int version) async {
    // ============================================================
    // 音乐库
    // ============================================================

    await db.execute('''
      CREATE TABLE songs (
        id TEXT PRIMARY KEY,

        path TEXT NOT NULL,
        file_name TEXT NOT NULL,
        extension TEXT NOT NULL,
        size TEXT NOT NULL,
        duration TEXT NOT NULL,

        title TEXT,
        artist TEXT,
        album TEXT,
        album_artist TEXT,
        lyrics TEXT,
        comment TEXT,
        genre TEXT,

        track TEXT,
        disc TEXT,
        year TEXT,
        encoder TEXT,

        cover_original_path TEXT,
        cover_thumbnail_path TEXT,
        modified_time INTEGER,

        -- ========================================================
        -- 歌曲调色板
        -- ========================================================

        -- 调色板算法版本。
        --
        -- 将来修改取色算法时，可以通过这个字段判断
        -- 当前歌曲是否需要重新生成调色板。
        palette_version INTEGER NOT NULL DEFAULT 1,

        -- UI 主色。
        palette_primary INTEGER NOT NULL DEFAULT 0xFF9E9E9E,

        -- UI 辅助色。
        palette_secondary INTEGER NOT NULL DEFAULT 0xFF616161,

        -- 页面背景色。
        palette_background INTEGER NOT NULL DEFAULT 0xFF151515,

        -- MeshGradient 颜色。
        palette_mesh_1 INTEGER NOT NULL DEFAULT 0xFF151515,
        palette_mesh_2 INTEGER NOT NULL DEFAULT 0xFF292929,
        palette_mesh_3 INTEGER NOT NULL DEFAULT 0xFF3A3A3A,
        palette_mesh_4 INTEGER NOT NULL DEFAULT 0xFF202020,
        palette_mesh_5 INTEGER NOT NULL DEFAULT 0xFF101010
      )
    ''');

    // ============================================================
    // 播放器状态
    // ============================================================

    await db.execute('''
      CREATE TABLE playback_state (
        id INTEGER PRIMARY KEY,

        current_song_id TEXT,
        current_index INTEGER NOT NULL,

        position_ms INTEGER NOT NULL DEFAULT 0,

        is_playing INTEGER NOT NULL DEFAULT 0,

        source_type TEXT NOT NULL,
        source_id INTEGER,
        source_name TEXT,

        updated_at INTEGER NOT NULL
      )
    ''');

    // ============================================================
    // 播放队列
    // ============================================================

    await db.execute('''
      CREATE TABLE playback_queue (
        queue_index INTEGER PRIMARY KEY,
        song_id TEXT NOT NULL
      )
    ''');
  }

  /// 数据库升级。
  ///
  /// 当前：
  ///
  /// v1
  /// ↓
  /// v2
  ///
  /// 新增歌曲调色板字段。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // ============================================================
    // v1 -> v2
    // ============================================================

    if (oldVersion < 2) {
      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_version INTEGER NOT NULL DEFAULT 1
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_primary INTEGER NOT NULL DEFAULT 0xFF9E9E9E
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_secondary INTEGER NOT NULL DEFAULT 0xFF616161
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_background INTEGER NOT NULL DEFAULT 0xFF151515
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_mesh_1 INTEGER NOT NULL DEFAULT 0xFF151515
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_mesh_2 INTEGER NOT NULL DEFAULT 0xFF292929
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_mesh_3 INTEGER NOT NULL DEFAULT 0xFF3A3A3A
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_mesh_4 INTEGER NOT NULL DEFAULT 0xFF202020
      ''');

      await db.execute('''
        ALTER TABLE songs
        ADD COLUMN palette_mesh_5 INTEGER NOT NULL DEFAULT 0xFF101010
      ''');
    }
  }

  /// 关闭数据库。
  Future<void> close() async {
    await _db?.close();

    _db = null;
  }
}

```

