import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_dev/sqflite_dev.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const String _databaseName = 'music_app.db';

  /// 当前数据库版本。
  ///
  /// v1：完整最终结构（历史 v2~v7 的表结构与默认配置已全部合并到本版本）。
  /// - songs：无 cover_original_path、无 lyrics（歌词播放时实时解析）
  /// - 全部 app_settings 默认记录在 [_onCreate] 一次性写入
  /// - 不再做增量 onUpgrade；开发机旧库走 [_onDowngrade] 空操作兼容
  ///
  /// v2：媒体库远程来源
  /// - media_sources：OpenList 等服务器配置
  /// - app_settings.library_media_source_filter：乐库换源过滤
  ///
  /// v3：songs 增加 source_type / source_id，支持远程曲目入库与播放
  ///
  /// v4：media_sources.filename_style 文件名解析策略（通用，默认不解析）
  ///
  /// v5：songs.lyrics；media_sources.lyrics_priority（每服务器独立，与本地设置分离）
  ///
  /// v6：media_sources 封面优先级 + 外置目录模式/路径（与本地外置媒体逻辑对齐，数据独立）
  /// v7：media_sources.enable_deep_scan（保存后深扫，默认关闭）
  /// v8：远程音频边播边缓存 app_settings 默认项
  /// v9：缓存启动延迟与限速默认项
  /// v10：隐藏系统状态栏默认项（默认开启）
  /// v11：顶级页横向滑动打开侧边栏默认项（默认关闭，已废弃）
  /// v12：横向滑动切换页面 + 灵敏度
  static const int _databaseVersion = 12;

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
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onDowngrade: _onDowngrade,
    );

    // 仅在 Debug 模式下开启网页工作台
    // 配合：adb forward tcp:7777 tcp:7777
    // 然后在电脑浏览器访问 localhost:7777
    if (!kReleaseMode) {
      _db?.enableWorkbench(
        webDebug: true,
        webDebugPort: 7777, // 默认端口
      );
    }

    return _db!;
  }

  /// 创建数据库。
  ///
  /// 所有表的 CREATE TABLE 都统一放在这里。
  ///
  /// 这里是最终完整结构，包含历史全部迭代内容。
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
        comment TEXT,
        genre TEXT,

        track TEXT,
        disc TEXT,
        year TEXT,
        encoder TEXT,

        cover_thumbnail_path TEXT,

        -- 解析后的歌词正文（本地/远程统一落库；播放优先读此字段）
        lyrics TEXT,

        file_created_at INTEGER,

        added_at INTEGER NOT NULL,

        modified_time INTEGER,

        file_modified INTEGER,

        sort_order INTEGER NOT NULL DEFAULT 0,

        -- local：本地文件；openlist：OpenList 远程
        source_type TEXT NOT NULL DEFAULT 'local',

        -- 远程来源时对应 media_sources.id；本地可为空
        source_id TEXT,

        palette_version INTEGER NOT NULL DEFAULT 1,

        palette_primary INTEGER NOT NULL DEFAULT 0xFF9E9E9E,

        palette_secondary INTEGER NOT NULL DEFAULT 0xFF616161,

        palette_background INTEGER NOT NULL DEFAULT 0xFF151515,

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

        name TEXT NOT NULL,

        description TEXT NOT NULL DEFAULT '',

        created_at INTEGER NOT NULL,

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

        sort_order INTEGER NOT NULL,

        added_at INTEGER NOT NULL,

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

        hour_timestamp INTEGER NOT NULL,

        hourly_count INTEGER NOT NULL DEFAULT 0,

        last_played_at INTEGER NOT NULL,

        PRIMARY KEY (song_id, hour_timestamp)
      )
    ''');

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

    // ============================================================
    // 收藏歌曲
    // ============================================================

    await db.execute('''
      CREATE TABLE favorite_songs (
        song_id TEXT PRIMARY KEY,

        -- 收藏时间。
        added_at INTEGER NOT NULL,

        -- 收藏列表排序。
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // ============================================================
    // 用户资料
    //
    // 单行数据（id 固定为 1），存昵称、头像、卡片背景。
    // ============================================================

    await db.execute('''
      CREATE TABLE user_profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),

        nickname TEXT NOT NULL DEFAULT 'Kohane Music',

        -- 头像：本地文件路径或 http(s) 网络地址，空字符串表示默认头像
        avatar TEXT NOT NULL DEFAULT '',

        -- 卡片背景
        card_background TEXT NOT NULL DEFAULT '',

        updated_at INTEGER NOT NULL
      )
    ''');

    // ============================================================
    // 默认播放统计阈值
    // ============================================================

    await db.insert('app_settings', {
      'key': 'play_count_threshold',
      'value': '0.5',
      'short_description': '有效播放判定阈值',
      'full_description': '单曲播放进度达到该比例（如0.5表示50%）时，将被计入有效播放历史与统计中。取值范围0-1，支持小数',
    });

    // ============================================================
    // 首页系统歌单默认配置
    // ============================================================

    await db.insert('app_settings', {
      'key': 'home_roaming_rule_shuffle',
      'value': 'smartRecommend',
      'short_description': '随机模式推荐规则',
      'full_description': '首页随机播放模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });

    await db.insert('app_settings', {
      'key': 'home_roaming_rule_loop',
      'value': 'smartRecommend',
      'short_description': '列表循环推荐规则',
      'full_description': '首页列表循环模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });

    await db.insert('app_settings', {
      'key': 'home_roaming_rule_sequence',
      'value': 'smartRecommend',
      'short_description': '顺序播放推荐规则',
      'full_description': '首页顺序播放模式下推荐卡片的生成规则，默认优先推荐最近添加的歌曲。',
    });

    await db.insert('app_settings', {
      'key': 'home_count_smartRecommend',
      'value': '20',
      'short_description': '智能推荐展示数量',
      'full_description': '首页系统歌单中“智能推荐”规则允许生成的最大歌曲数量。',
    });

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
      'short_description': '最多播放展示数量',
      'full_description': '首页系统歌单中“最多播放”规则允许生成的最大歌曲数量。',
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

    // ============================================================
    // 底部导航栏配置
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // BottomNavConfigNotifier.save 只负责更新 value。
    // 值为分支 id 的 JSON 数组，顺序即底部导航从左到右的顺序，
    // 数量支持 1 ~ 4 个（配置页实时生效，编辑过程允许 3 个的
    // 中间状态），非法时读取侧回退默认配置。
    // ============================================================

    await _insertBottomNavItemsDefault(db);

    // ============================================================
    // 圆盘外观与纯圆盘模式配置
    //
    // - bottom_nav_disc_position：纯圆盘模式圆盘中心坐标（JSON，'{}' 未设置）
    // - bottom_nav_disc_edge_ratio：纯圆盘模式吸边露出比例
    // - bottom_nav_disc_size：圆盘直径（逻辑像素）
    // - bottom_nav_disc_center_offset：多 Tab 时圆盘相对导航条顶部的垂直偏移
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // 对应 Notifier 只负责更新 value。
    // ============================================================

    await _insertBottomNavDiscDefaults(db);

    // ============================================================
    // 导航条外观配置（高度 / 毛玻璃 / 边距 / 指示器 / 切换时长）
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // 对应 Notifier 只负责更新 value。
    // ============================================================

    await _insertBottomNavBarDefaults(db);

    // ============================================================
    // 外置歌词 / 封面目录配置
    // ============================================================

    await _insertExternalMediaDefaults(db);

    await _insertRemoteCacheDefaults(db);


    // 媒体库远程来源（OpenList 等）
    await _createMediaSourcesTable(db);
    await _insertLibrarySourceFilterDefault(db);

    // ============================================================
    // 默认扫描目录
    // ============================================================

    await db.insert('app_settings', {
      'key': 'scan_directories',
      'value': '["/storage/emulated/0/Music","/storage/emulated/0/Download"]',
      'short_description': '默认扫描目录',
      'full_description': '开始扫描时查找音乐文件的目录列表，JSON 数组格式。默认目录不可删除，可添加自定义目录。',
    });

    // 扫描时排除过小文件（KB）。0 = 不限制。
    await db.insert('app_settings', {
      'key': 'scan_min_file_size_kb',
      'value': '100',
      'short_description': '扫描最小文件大小',
      'full_description':
          '扫描时跳过小于该大小的音频文件，单位 KB。默认 100；填 0 表示不限制。',
    });

    // 外观：跟随系统 / 浅色 / 深色。
    await db.insert('app_settings', {
      'key': 'theme_mode',
      'value': 'system',
      'short_description': '外观模式',
      'full_description':
          '应用亮暗主题：system 跟随系统，light 浅色，dark 深色。',
    });

    // 歌曲列表配色：简洁 / 封面色。
    await db.insert('app_settings', {
      'key': 'song_list_style',
      'value': 'colorful',
      'short_description': '歌曲列表配色',
      'full_description':
          '歌曲列表文字配色：simple 简洁统一字色；colorful 封面色并相对背景校正对比度。',
    });

    // 隐藏系统状态栏（默认开启）；用户下滑唤出后约 2 秒内会再次隐藏。
    await db.insert('app_settings', {
      'key': 'hide_status_bar',
      'value': 'true',
      'short_description': '隐藏系统状态栏',
      'full_description':
          '为 true 时全应用隐藏系统状态栏（保留底部导航条区域）；'
          ' 用户手动下滑唤出后约 2 秒会再次自动隐藏。横屏歌词页有独立逻辑。',
    });

    // 顶级页横向滑动切换页面（默认开启）。
    await db.insert('app_settings', {
      'key': 'page_swipe_to_switch',
      'value': 'true',
      'short_description': '横向滑动切换页面',
      'full_description':
          '为 true 时，在首页 / 歌单 / 乐库 / 设置等顶级页可左右滑动切换相邻页面；'
          ' 为 false 时仅能通过底部导航切换。',
    });
    await db.insert('app_settings', {
      'key': 'page_swipe_sensitivity',
      'value': '0.5',
      'short_description': '横向滑动切换灵敏度',
      'full_description':
          '0.0 ~ 1.0，越大越容易触发页面横向滑动切换（所需拖动距离更短）。默认 0.5。',
    });

    //保存歌单的排序规则。
    await db.insert('app_settings', {
      'key': 'playlist_sort_rule',
      'value': '{}',
      'short_description': '歌单排序规则',
      'full_description':
          '每个歌单各自记忆的歌曲排序规则。JSON 对象：键为歌单 ID，值为排序规则 ID（default / name_asc / name_desc / last_played_asc / last_played_desc / added_asc / added_desc / most_played_asc / most_played_desc）。',
    });

    //保存全部歌曲（songs表）的排序规则
    await db.insert('app_settings', {
      'key': 'library_sort_rule',
      'value': 'default',
      'short_description': '全部歌曲排序规则',
      'full_description':
          '「全部歌曲」页面记忆的歌曲排序规则。值为排序规则 ID（default / name_asc / name_desc / last_played_asc / last_played_desc / added_asc / added_desc / most_played_asc / most_played_desc）。',
    });

    // ============================================================
    // 播放模式
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // PlayerDatabase.savePlayMode 只负责更新 value。
    // ============================================================

    await db.insert('app_settings', {
      'key': 'play_mode',
      'value': 'sequence',
      'short_description': '播放模式',
      'full_description':
          '用户在播放器页面手动选择的播放模式'
          '（sequence 顺序播放 / shuffle 随机播放 /'
          ' singleLoop 单曲循环 / loop 列表循环）。'
          ' App 启动时自动恢复。',
    });

    // ============================================================
    // 歌词样式配置
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // LyricSettingsPage._save 只负责更新 value。
    // 值为 {} 表示未自定义，读取侧使用内置默认值。
    // ============================================================

    await db.insert('app_settings', {
      'key': 'lyric_style_config',
      'value': '{}',
      'short_description': '歌词样式配置',
      'full_description':
          '歌词页竖屏/横屏样式、解析过滤与行为配置（JSON）。'
          '值为 {} 表示未自定义，使用内置默认值。',
    });

    // ============================================================
    // 同步配置
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // SyncRepository.saveConfig 只负责更新 value。
    // 值为 {} 表示未配置（SyncRepository.loadConfig 视为 null）。
    // ============================================================

    await db.insert('app_settings', {
      'key': 'sync_config',
      'value': '{}',
      'short_description': '同步配置',
      'full_description':
          '数据同步（当前仅 WebDAV）的服务器地址、账号、密码、'
          '远端目录与自动备份频率配置，JSON 格式。'
          '值为 {} 表示未配置。',
    });

    // ============================================================
    // 最后备份时间
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // SyncRepository 只负责更新 value。
    // 0 表示从未备份。
    // ============================================================

    await db.insert('app_settings', {
      'key': 'sync_last_backup_at',
      'value': '0',
      'short_description': '最后备份时间',
      'full_description':
          '最近一次成功备份本地数据库到远端服务器的时间戳（毫秒），'
          '0 表示从未备份。',
    });

    // ============================================================
    // 记住 WebDAV 信息
    //
    // 记录的初始化统一放在这里（AppDatabase），
    // WebdavProfileStore.setRememberEnabled 只负责更新 value。
    // ============================================================

    await db.insert('app_settings', {
      'key': 'sync_remember_webdav',
      'value': '1',
      'short_description': '记住 WebDAV 信息',
      'full_description':
          '是否将 WebDAV 服务器地址、用户名、远端目录持久化到'
          '系统 Music 目录的 .kohane_music.json 隐藏文件中，'
          '默认开启。',
    });
  }

  /// 增量升级。
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createMediaSourcesTable(db);
      await _insertLibrarySourceFilterDefault(db);
    }
    if (oldVersion < 3) {
      await _migrateSongsSourceColumns(db);
    }
    if (oldVersion < 4) {
      try {
        await db.execute(
          "ALTER TABLE media_sources ADD COLUMN filename_style TEXT NOT NULL DEFAULT 'none'",
        );
      } catch (_) {
        // 列已存在时忽略
      }
    }
    if (oldVersion < 5) {
      try {
        await db.execute('ALTER TABLE songs ADD COLUMN lyrics TEXT');
      } catch (_) {}
      try {
        await db.execute(
          """ALTER TABLE media_sources ADD COLUMN lyrics_priority TEXT NOT NULL DEFAULT '["embedded","same_dir","config_dir"]'""",
        );
      } catch (_) {}
    }
    if (oldVersion < 6) {
      for (final sql in [
        """ALTER TABLE media_sources ADD COLUMN cover_priority TEXT NOT NULL DEFAULT '["embedded","same_dir","config_dir"]'""",
        "ALTER TABLE media_sources ADD COLUMN external_media_mode TEXT NOT NULL DEFAULT 'shared'",
        "ALTER TABLE media_sources ADD COLUMN lyrics_dir TEXT NOT NULL DEFAULT ''",
        "ALTER TABLE media_sources ADD COLUMN cover_dir TEXT NOT NULL DEFAULT ''",
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
    }
    if (oldVersion < 7) {
      try {
        await db.execute(
          'ALTER TABLE media_sources ADD COLUMN enable_deep_scan INTEGER NOT NULL DEFAULT 0',
        );
      } catch (_) {}
    }
    if (oldVersion < 8) {
      await _insertRemoteCacheDefaults(db);
    }
    if (oldVersion < 9) {
      await _insertRemoteCacheDefaults(db);
    }
    if (oldVersion < 10) {
      await _insertHideStatusBarDefault(db);
    }
    if (oldVersion < 11) {
      await _insertPageSwipeToOpenSidebarDefault(db);
    }
    if (oldVersion < 12) {
      await _insertPageSwipeToSwitchDefaults(db);
    }
  }

  /// 插入 hide_status_bar 默认记录（已存在则跳过）。
  Future<void> _insertHideStatusBarDefault(Database db) async {
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['hide_status_bar'],
      limit: 1,
    );
    if (rows.isNotEmpty) return;
    await db.insert('app_settings', {
      'key': 'hide_status_bar',
      'value': 'true',
      'short_description': '隐藏系统状态栏',
      'full_description':
          '为 true 时全应用隐藏系统状态栏（保留底部导航条区域）；'
          ' 用户手动下滑唤出后约 2 秒会再次自动隐藏。横屏歌词页有独立逻辑。',
    });
  }

  /// 插入 page_swipe_to_open_sidebar 默认记录（已存在则跳过，历史兼容）。
  Future<void> _insertPageSwipeToOpenSidebarDefault(Database db) async {
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['page_swipe_to_open_sidebar'],
      limit: 1,
    );
    if (rows.isNotEmpty) return;
    await db.insert('app_settings', {
      'key': 'page_swipe_to_open_sidebar',
      'value': 'false',
      'short_description': '横向滑动打开侧边栏',
      'full_description':
          '为 true 时，在首页 / 歌单 / 乐库 / 设置等顶级页可通过边缘（及纯圆盘模式下页面区）横向滑动打开侧边栏；'
          ' 为 false 时滑动不打开（仍可通过返回手势、导航按钮等打开）。',
    });
  }

  /// 插入横向滑动切换页面相关默认记录（已存在则跳过）。
  Future<void> _insertPageSwipeToSwitchDefaults(Database db) async {
    Future<void> put(String key, String value, String short, String full) async {
      final rows = await db.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (rows.isNotEmpty) return;
      await db.insert('app_settings', {
        'key': key,
        'value': value,
        'short_description': short,
        'full_description': full,
      });
    }

    await put(
      'page_swipe_to_switch',
      'true',
      '横向滑动切换页面',
      '为 true 时，在首页 / 歌单 / 乐库 / 设置等顶级页可左右滑动切换相邻页面；'
          ' 为 false 时仅能通过底部导航切换。',
    );
    await put(
      'page_swipe_sensitivity',
      '0.5',
      '横向滑动切换灵敏度',
      '0.0 ~ 1.0，越大越容易触发页面横向滑动切换（所需拖动距离更短）。默认 0.5。',
    );
  }

  /// songs 表增加来源字段（已有行视为本地）。
  Future<void> _migrateSongsSourceColumns(Database db) async {
    try {
      await db.execute(
        "ALTER TABLE songs ADD COLUMN source_type TEXT NOT NULL DEFAULT 'local'",
      );
    } catch (_) {
      // 列已存在时忽略
    }
    try {
      await db.execute('ALTER TABLE songs ADD COLUMN source_id TEXT');
    } catch (_) {
      // 列已存在时忽略
    }
  }

  /// 媒体来源服务器配置表（OpenList 等）。
  Future<void> _createMediaSourcesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS media_sources (
        id TEXT PRIMARY KEY,

        name TEXT NOT NULL,

        type TEXT NOT NULL,

        base_url TEXT NOT NULL,

        username TEXT NOT NULL DEFAULT '',

        password TEXT NOT NULL DEFAULT '',

        token TEXT NOT NULL DEFAULT '',

        root_path TEXT NOT NULL DEFAULT '/',

        enabled INTEGER NOT NULL DEFAULT 1,

        filename_style TEXT NOT NULL DEFAULT 'none',

        -- JSON 数组，如 ["embedded","same_dir","config_dir"]；与本地 app_settings 分离
        lyrics_priority TEXT NOT NULL DEFAULT '["embedded","same_dir","config_dir"]',

        cover_priority TEXT NOT NULL DEFAULT '["embedded","same_dir","config_dir"]',

        -- shared | separate（本服务器外置目录模式）
        external_media_mode TEXT NOT NULL DEFAULT 'shared',

        -- 本服务器配置的外置歌词/封面目录（本机路径；空则回退全局设置）
        lyrics_dir TEXT NOT NULL DEFAULT '',

        cover_dir TEXT NOT NULL DEFAULT '',

        -- 保存后是否深扫内嵌元数据（0/1）
        enable_deep_scan INTEGER NOT NULL DEFAULT 0,

        created_at INTEGER NOT NULL,

        updated_at INTEGER NOT NULL
      )
    ''');
  }

  /// 乐库「当前来源过滤」默认值。
  Future<void> _insertLibrarySourceFilterDefault(Database db) async {
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['library_media_source_filter'],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return;
    }
    await db.insert('app_settings', {
      'key': 'library_media_source_filter',
      'value': 'local',
      'short_description': '乐库来源过滤',
      'full_description':
          '全部歌曲页当前选中的媒体来源：local 仅本地；all 全部；'
          'source:{id} 指定 media_sources 中的服务器。',
    });
  }

  /// 插入外置歌词/封面默认配置。

  Future<void> _insertRemoteCacheDefaults(Database db) async {
    const entries = <Map<String, String>>[
      {
        'key': 'remote_cache_enabled',
        'value': '1',
        'short_description': '启用远程音频缓存',
        'full_description': 'OpenList 等远程曲是否允许边播边缓存到应用私有目录。',
      },
      {
        'key': 'remote_cache_wifi_only',
        'value': '1',
        'short_description': '仅 Wi-Fi 缓存',
        'full_description': '建议仅在非蜂窝网络下写入远程音频缓存。',
      },
      {
        'key': 'remote_cache_while_playing',
        'value': '1',
        'short_description': '播放时缓存',
        'full_description': '流式播放远程曲时后台分块下载完整文件。',
      },
      {
        'key': 'remote_cache_prefetch_next',
        'value': '0',
        'short_description': '预缓存下一首',
        'full_description': '是否后台预缓存播放队列中的下一首远程曲。',
      },
      {
        'key': 'remote_cache_max_size_mb',
        'value': '2048',
        'short_description': '缓存容量上限 MB',
        'full_description': '远程音频缓存总容量上限，单位 MB；0 表示不限制。',
      },
      {
        'key': 'remote_cache_max_files',
        'value': '200',
        'short_description': '缓存文件数上限',
        'full_description': '完整缓存文件数量上限；0 表示不限制。',
      },
      {
        'key': 'remote_cache_keep_partial',
        'value': '1',
        'short_description': '保留未完成缓存',
        'full_description': '切歌后是否保留未下完的临时文件以便断点续传。',
      },
      {
        'key': 'remote_cache_start_delay_sec',
        'value': '15',
        'short_description': '缓存启动延迟秒',
        'full_description': '开始播放后延迟若干秒再启动后台缓存，优先保证播放缓冲。',
      },
      {
        'key': 'remote_cache_max_speed_kbps',
        'value': '0',
        'short_description': '缓存限速 KB/s',
        'full_description': '后台缓存下载限速，降低与播放/封面请求的带宽竞争；0 表示不额外限速。',
      },
    ];
    for (final e in entries) {
      final rows = await db.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: [e['key']],
        limit: 1,
      );
      if (rows.isNotEmpty) continue;
      await db.insert('app_settings', e);
    }
  }

  Future<void> _insertExternalMediaDefaults(Database db) async {
    const keys = [
      'external_media_mode',
      'external_lyrics_dir',
      'external_cover_dir',
      'lyrics_source_priority',
    ];
    final rows = await db.query(
      'app_settings',
      where: 'key IN (?, ?, ?, ?)',
      whereArgs: keys,
    );
    final existing = rows.map((e) => e['key'] as String).toSet();

    Future<void> put(String key, String value, String short, String full) async {
      if (existing.contains(key)) {
        return;
      }
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': key,
        'value': value,
        'short_description': short,
        'full_description': full,
      });
    }

    await put(
      'external_media_mode',
      'shared',
      '外置歌词封面模式',
      'shared：歌词与封面同一文件夹；separate：分别指定歌词文件夹与封面文件夹。',
    );
    await put(
      'external_lyrics_dir',
      '',
      '外置歌词文件夹',
      '按歌词优先级需要配置目录时，在此目录按歌曲主文件名查找 .lrc；'
          ' 始终占用一个配置路径。',
    );
    await put(
      'external_cover_dir',
      '',
      '外置封面文件夹',
      'separate 模式下，元数据无封面时在此目录查找同名或 cover/folder/album 图片；'
          ' shared 模式忽略本项，改用歌词文件夹。',
    );
    await put(
      'lyrics_source_priority',
      '["embedded","same_dir","config_dir"]',
      '歌词来源优先级',
      'JSON 数组，从前到后依次尝试：embedded 内嵌、same_dir 歌曲同目录、'
          ' config_dir 外置歌词文件夹。播放时按此顺序实时解析，不入库。',
    );
  }

  /// 插入 bottom_nav_items 默认记录。
  ///
  /// [_onCreate] 写入默认记录；已存在 key 时跳过。
  Future<void> _insertBottomNavItemsDefault(Database db) async {
    await db.insert('app_settings', {
      'key': 'bottom_nav_items',
      'value': '["home","playlists","song_list","settings"]',
      'short_description': '底部导航栏配置',
      'full_description':
          '底部导航栏显示的分支列表（JSON 数组，值为 home / playlists /'
          ' song_list / settingss），顺序即底部导航从左到右的顺序，'
          ' 数量支持 1 ~ 4 个（1 个时只显示中央圆盘），'
          ' 非法时读取侧回退默认配置。',
    });
  }

  /// 插入圆盘相关默认记录。
  ///
  /// 已存在的 key 不覆盖（用户数据优先），
  /// [_onCreate] 写入默认记录；已存在 key 时跳过。
  Future<void> _insertBottomNavDiscDefaults(Database db) async {
    // 四条圆盘配置的 key（位置 / 吸边 / 尺寸 / 垂直偏移）。
    const discKeys = [
      'bottom_nav_disc_position',
      'bottom_nav_disc_edge_ratio',
      'bottom_nav_disc_size',
      'bottom_nav_disc_center_offset',
    ];

    final rows = await db.query(
      'app_settings',
      where: 'key IN (?, ?, ?, ?)',
      whereArgs: discKeys,
    );

    final existing = rows.map((e) => e['key'] as String).toSet();

    if (!existing.contains('bottom_nav_disc_position')) {
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': 'bottom_nav_disc_position',
        'value': '{}',
        'short_description': '圆盘位置',
        'full_description':
            '纯圆盘模式（导航只配置 1 个页面）下中央圆盘的中心坐标'
            ' （JSON：{"x":..,"y":..}，逻辑像素，'
            ' 相对导航条区域左上角），'
            ' 由用户长按拖动、吸边后写入，'
            " '{}' 表示未设置（使用默认位置）。",
      });
    }

    if (!existing.contains('bottom_nav_disc_edge_ratio')) {
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': 'bottom_nav_disc_edge_ratio',
        'value': '0.5',
        'short_description': '圆盘吸边露出比例',
        'full_description':
            '纯圆盘模式下圆盘拖到屏幕边缘吸附后露出的比例'
            ' （0.1 ~ 0.9），0.5 表示圆心正好在屏幕边缘、'
            ' 圆盘露出一半；越大露出越多，越小藏的越多。',
      });
    }

    if (!existing.contains('bottom_nav_disc_size')) {
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': 'bottom_nav_disc_size',
        'value': '70',
        'short_description': '圆盘尺寸',
        'full_description':
            '底部导航中央圆盘的直径（逻辑像素），默认 70，'
            ' 建议范围 50 ~ 100；多 Tab 与纯圆盘模式共用。',
      });
    }

    if (!existing.contains('bottom_nav_disc_center_offset')) {
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': 'bottom_nav_disc_center_offset',
        'value': '-4',
        'short_description': '圆盘垂直偏移',
        'full_description':
            '多 Tab 模式下中央圆盘相对导航条顶部的垂直偏移（逻辑像素），'
            ' 负值向上凸出（默认 -4），正值向下压进导航条；'
            ' 纯圆盘模式未拖动时也作为默认垂直参考。',
      });
    }
  }

  /// 插入导航条外观默认记录。
  ///
  /// 已存在的 key 不覆盖（用户数据优先），
  /// [_onCreate] 写入默认记录；已存在 key 时跳过。
  Future<void> _insertBottomNavBarDefaults(Database db) async {
    const keys = [
      'bottom_nav_bar_height',
      'bottom_nav_bar_blur',
      'bottom_nav_bar_margin_h',
      'bottom_nav_bar_margin_b',
      'bottom_nav_indicator_max_width',
      'bottom_nav_indicator_expand',
      'bottom_nav_icon_expand',
      'bottom_nav_slide_duration_ms',
    ];

    final rows = await db.query(
      'app_settings',
      where:
          'key IN (?, ?, ?, ?, ?, ?, ?, ?)',
      whereArgs: keys,
    );
    final existing = rows.map((e) => e['key'] as String).toSet();

    Future<void> put(
      String key,
      String value,
      String short,
      String full,
    ) async {
      if (existing.contains(key)) {
        return;
      }
      // short_description / full_description 为 app_settings 必填说明字段。
      await db.insert('app_settings', {
        'key': key,
        'value': value,
        'short_description': short,
        'full_description': full,
      });
    }

    await put(
      'bottom_nav_bar_height',
      '64',
      '导航条高度',
      '底部导航胶囊区域的高度（逻辑像素），默认 64，建议范围 48 ~ 80。',
    );
    await put(
      'bottom_nav_bar_blur',
      '12',
      '导航条毛玻璃模糊度',
      '底部导航胶囊背景 BackdropFilter 的 sigma（X/Y 共用），'
          ' 默认 12，建议范围 0 ~ 24；0 表示无模糊。',
    );
    await put(
      'bottom_nav_bar_margin_h',
      '16',
      '导航条左右边距',
      '底部导航胶囊相对屏幕左右边缘的外边距（逻辑像素），'
          ' 默认 16，建议范围 0 ~ 32；纯圆盘模式下外边距为 0。',
    );
    await put(
      'bottom_nav_bar_margin_b',
      '12',
      '导航条底边距',
      '底部导航胶囊相对屏幕底边的外边距（逻辑像素），'
          ' 默认 12，建议范围 0 ~ 32；纯圆盘模式下外边距为 0。',
    );
    await put(
      'bottom_nav_indicator_max_width',
      '56',
      '选中指示器宽度',
      '底部导航选中指示器基础宽度（逻辑像素），默认 56，'
          ' 建议范围 40 ~ 72；实际宽度会限制在 Tab 等分宽度内。',
    );
    await put(
      'bottom_nav_indicator_expand',
      '8',
      '指示器纵向鼓出',
      '选中指示器呼吸动画时纵向鼓出的高度增量（逻辑像素），'
          ' 默认 8，建议范围 0 ~ 24。',
    );
    await put(
      'bottom_nav_icon_expand',
      '10',
      '选中图标放大增量',
      '选中 Tab 图标随呼吸动画放大的尺寸增量（逻辑像素），'
          ' 默认 10，建议范围 0 ~ 16。',
    );
    await put(
      'bottom_nav_slide_duration_ms',
      '320',
      '指示器滑动时长',
      '选中指示器从旧 Tab 滑到新 Tab 的动画时长（毫秒），'
          ' 默认 320，建议范围 150 ~ 600。',
    );
  }

  /// 数据库降级（空操作）。
  ///
  /// 开发过程中库版本曾高于 1；整合回 v1 后走本回调。
  /// 旧文件可能仍带多余列（如 lyrics、cover_original_path），
  /// 读写已不再使用这些列，保留无害。
  ///
  /// 不提供本回调时，sqflite 在检测到库文件版本高于
  /// 请求版本会直接抛异常。
  Future<void> _onDowngrade(Database db, int oldVersion, int newVersion) async {
    // 空操作：旧文件可继续使用。
  }

  /// 获取数据库文件路径（用于同步备份复制数据库文件）。
  Future<String> get databasePath async {
    final databasesPath = await getDatabasesPath();
    return join(databasesPath, _databaseName);
  }

  /// 关闭数据库。
  Future<void> close() async {
    await _db?.close();

    _db = null;
  }
}
