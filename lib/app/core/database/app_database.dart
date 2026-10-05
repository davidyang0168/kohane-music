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
