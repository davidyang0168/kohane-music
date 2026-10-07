# 当前用户指令

如果没有不确定的直接可以开始了。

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
2026-10-07 23:21:37.510951

文件数量:
2

## 项目目录结构

```
lib/
│   app/
│   │   core/
│   │   features/
│   │   │   database/
│   │   │   songs/
│   │   │   │   data/
│   │   │   │   │   models/
│   │   │   │   │   │   └── song_palette.dart
│   │   │   │   └── app_database.dart
```

## 文件内容


### 文件：lib/app/features/songs/data/models/song_palette.dart

```dart
import 'package:flutter/material.dart';

/// 一首歌曲对应的颜色主题。
///
/// SQLite 中保存的是 Color 的 ARGB32 整数值。
///
/// 设计上分成两组：
///
/// 1. UI 颜色
///    - primary
///    - secondary
///    - background
///
/// 2. MeshGradient 颜色
///    - mesh1 ~ mesh5
///
/// PaletteGenerator 只是生成阶段使用，
/// App 最终只保存这里定义的语义化颜色。
class SongPalette {
  const SongPalette({
    required this.version,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.mesh1,
    required this.mesh2,
    required this.mesh3,
    required this.mesh4,
    required this.mesh5,
  });

  /// 调色板算法版本。
  ///
  /// 将来修改取色算法时可以递增。
  final int version;

  /// UI 主色。
  final Color primary;

  /// UI 辅助色。
  final Color secondary;

  /// 页面背景色。
  final Color background;

  /// MeshGradient 第 1 个颜色。
  final Color mesh1;

  /// MeshGradient 第 2 个颜色。
  final Color mesh2;

  /// MeshGradient 第 3 个颜色。
  final Color mesh3;

  /// MeshGradient 第 4 个颜色。
  final Color mesh4;

  /// MeshGradient 第 5 个颜色。
  final Color mesh5;

  /// 默认调色板。
  ///
  /// 用于：
  /// - 没有封面的歌曲
  /// - 封面损坏
  /// - 图片无法解析
  /// - 取色失败
  static SongPalette fallback() {
    const background = Color(0xFF151515);
    const primary = Color(0xFF9E9E9E);
    const secondary = Color(0xFF616161);

    return const SongPalette(
      version: 1,
      primary: primary,
      secondary: secondary,
      background: background,
      mesh1: Color(0xFF151515),
      mesh2: Color(0xFF292929),
      mesh3: Color(0xFF3A3A3A),
      mesh4: Color(0xFF202020),
      mesh5: Color(0xFF101010),
    );
  }

  /// 转换成 SQLite Map。
  Map<String, Object?> toMap() {
    return {
      'palette_version': version,
      'palette_primary': primary.toARGB32(),
      'palette_secondary': secondary.toARGB32(),
      'palette_background': background.toARGB32(),
      'palette_mesh_1': mesh1.toARGB32(),
      'palette_mesh_2': mesh2.toARGB32(),
      'palette_mesh_3': mesh3.toARGB32(),
      'palette_mesh_4': mesh4.toARGB32(),
      'palette_mesh_5': mesh5.toARGB32(),
    };
  }

  /// 从 SQLite Map 创建 SongPalette。
  ///
  /// 如果旧数据库还没有这些字段，使用 fallback。
  factory SongPalette.fromMap(Map<String, Object?> map) {
    final version = map['palette_version'];

    final primary = map['palette_primary'];
    final secondary = map['palette_secondary'];
    final background = map['palette_background'];
    final mesh1 = map['palette_mesh_1'];
    final mesh2 = map['palette_mesh_2'];
    final mesh3 = map['palette_mesh_3'];
    final mesh4 = map['palette_mesh_4'];
    final mesh5 = map['palette_mesh_5'];

    if (version is! int ||
        primary is! int ||
        secondary is! int ||
        background is! int ||
        mesh1 is! int ||
        mesh2 is! int ||
        mesh3 is! int ||
        mesh4 is! int ||
        mesh5 is! int) {
      return SongPalette.fallback();
    }

    return SongPalette(
      version: version,
      primary: Color(primary),
      secondary: Color(secondary),
      background: Color(background),
      mesh1: Color(mesh1),
      mesh2: Color(mesh2),
      mesh3: Color(mesh3),
      mesh4: Color(mesh4),
      mesh5: Color(mesh5),
    );
  }

  /// 所有 MeshGradient 颜色。
  List<Color> get meshColors {
    return [mesh1, mesh2, mesh3, mesh4, mesh5];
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
  static const int _databaseVersion = 1;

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
    // 自定义歌单
    // ============================================================

    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,

        -- 歌单名称。
        name TEXT NOT NULL,

        -- 创建时间。
        created_at INTEGER NOT NULL,

        -- 最后修改时间。
        --
        -- 创建歌单、重命名、添加歌曲、移除歌曲、
        -- 调整歌曲顺序都会更新这个时间。
        updated_at INTEGER NOT NULL
      )
    ''');

    // ============================================================
    // 歌单歌曲关系
    // ============================================================

    await db.execute('''
      CREATE TABLE playlist_songs (
        playlist_id TEXT NOT NULL,
        song_id TEXT NOT NULL,

        -- 歌曲在歌单中的顺序。
        sort_order INTEGER NOT NULL,

        -- 加入歌单的时间。
        added_at INTEGER NOT NULL,

        -- 同一首歌曲不能重复出现在同一个歌单。
        PRIMARY KEY (playlist_id, song_id)
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_playlist_songs_playlist
      ON playlist_songs(playlist_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_playlist_songs_song
      ON playlist_songs(song_id)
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

    // ============================================================
    // 每小时播放统计
    // ============================================================

    await db.execute('''
      CREATE TABLE play_hourly_stats (
        song_id TEXT NOT NULL,

        -- 当前小时的开始时间。
        --
        -- 例如：
        -- 2026-10-07 15:00:00
        --
        -- 使用 Unix 时间戳保存，而不是保存字符串，
        -- 方便以后进行排序、范围查询和统计。
        hour_timestamp INTEGER NOT NULL,

        -- 当前歌曲在这个小时内的播放次数。
        hourly_count INTEGER NOT NULL DEFAULT 0,

        -- 最近一次达到播放阈值的时间。
        last_played_at INTEGER NOT NULL,

        PRIMARY KEY (song_id, hour_timestamp)
      )
    ''');

    // 按小时查询统计时使用。
    await db.execute('''
      CREATE INDEX idx_hourly_stats_time
      ON play_hourly_stats(hour_timestamp)
    ''');

    // ============================================================
    // App 设置
    // ============================================================

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        short_description TEXT,
        full_description TEXT
      )
    ''');

    // ============================================================
    // 播放历史
    // ============================================================

    // 保存每一次“有效播放”的时间线。
    //
    // play_hourly_stats 是聚合统计表，
    // 这里保存原始播放事件，用于：
    // - 最近播放
    // - 常听精选
    // - 以后扩展播放历史页面
    await db.execute('''
      CREATE TABLE play_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        song_id TEXT NOT NULL,
        played_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_play_history_time
      ON play_history(played_at)
    ''');

    await db.execute('''
      CREATE INDEX idx_play_history_song
      ON play_history(song_id)
    ''');

    // 默认播放统计阈值。
    //
    // 0.5 = 50%
    //
    // 后续可以通过 PlayStatisticsService 动态修改。
    await db.insert('app_settings', {
      'key': 'play_count_threshold',
      'value': '0.5',
      'short_description': '有效播放判定阈值',
      'full_description': '单曲播放进度达到该比例（如0.5表示50%）时，将被计入有效播放历史与统计中。取值范围0-1，支持小数',
    });

    // ============================================================
    // 首页系统歌单默认配置
    // ============================================================

    // 三张轮播卡片各自独立保存规则。
    await db.insert('app_settings', {
      'key': 'home_roaming_rule_shuffle',
      'value': 'recentAdded',
      'short_description': '随机模式推荐规则',
      'full_description': '首页随机播放模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });
    await db.insert('app_settings', {
      'key': 'home_roaming_rule_loop',
      'value': 'recentAdded',
      'short_description': '列表循环推荐规则',
      'full_description': '首页列表循环模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });
    await db.insert('app_settings', {
      'key': 'home_roaming_rule_sequence',
      'value': 'recentAdded',
      'short_description': '顺序播放推荐规则',
      'full_description': '首页顺序播放模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });

    // 每种规则独立保存数量，默认 20。
await db.insert('app_settings', {
      'key': 'home_count_recentPlayed',
      'value': '20',
      'short_description': '最近播放展示数量',
      'full_description': '首页系统歌单中“最近播放”规则允许生成的最大歌曲数量。',
    });
await db.insert('app_settings', {
      'key': 'home_count_recentAdded',
      'value': '20',
      'short_description': '最近添加展示数量',
      'full_description': '首页系统歌单中“最近添加”规则允许生成的最大歌曲数量。',
    });
await db.insert('app_settings', {
      'key': 'home_count_mostPlayed',
      'value': '20',
      'short_description': '最常播放展示数量',
      'full_description': '首页系统歌单中“最常播放”规则允许生成的最大歌曲数量。',
    });
await db.insert('app_settings', {
      'key': 'home_count_leastPlayed',
      'value': '20',
      'short_description': '最少播放展示数量',
      'full_description': '首页系统歌单中“最少播放”规则允许生成的最大歌曲数量。',
    });
    // ============================================================
    // 首页 - 今日雷达
    // ============================================================
    await db.insert('app_settings', {
      'key': 'home_todayRadar_count',
      'value': '20',
      'short_description': '今日雷达歌曲数量',
      'full_description': '首页“今日雷达”系统推荐歌曲的候选数量。实际页面最多展示3首，但播放按钮会加载这里配置的完整歌曲数量。',
    });
  }

  /// 数据库升级。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // 当前为初始版本 1，暂无升级逻辑。
  }

  /// 关闭数据库。
  Future<void> close() async {
    await _db?.close();

    _db = null;
  }
}

```

