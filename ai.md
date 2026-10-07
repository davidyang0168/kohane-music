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
2026-10-07 21:43:04.837881

文件数量:
5


## 文件内容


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



### 文件：lib/app/features/playlist/playlist_screen.dart

```dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widget/kohane_action_sheet_item.dart';
import '../../core/widget/kohane_custom_input_dialog.dart';

class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({Key? key}) : super(key: key);

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  bool _isBatchMode = false;
  final Set<String> _selectedPlaylistIds = {};

  List<Map<String, dynamic>> playlists = [
    {
      'id': '1',
      'title': '落日微醺 R&B',
      'subtitle': '24 首歌曲 · 最近更新',
      'cover': 'https://picsum.photos/200/200?random=1',
      'cardGradient': const [Color(0xFFFFF0F5), Color(0xFFFFE4E1)],
      'gradient': const [Color(0xFFFF9A9E), Color(0xFFFECFEF)],
    },
    {
      'id': '2',
      'title': '深夜电子 & 脉冲',
      'subtitle': '18 首歌曲',
      'cover': 'https://picsum.photos/200/200?random=2',
      'cardGradient': const [Color(0xFFF0F8FF), Color(0xEBF0F8FF)],
      'gradient': const [Color(0xFFA1C4FD), Color(0xFFC2E9FB)],
    },
    {
      'id': '3',
      'title': '古典与民谣小调',
      'subtitle': '35 首歌曲',
      'cover': 'https://picsum.photos/200/200?random=3',
      'cardGradient': const [Color(0xFFF8F0FE), Color(0xFFF3E8FF)],
      'gradient': const [Color(0xFFE0C3FC), Color(0xFF8EC5FC)],
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '歌单广场',
          style: TextStyle(
            color: Color(0xFF2D3436),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (!_isBatchMode)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFF6C5CE7).withOpacity(0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                onPressed: () => _showCreatePlaylistDialog(context),
                icon: const Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: Color(0xFF6C5CE7),
                ),
                label: const Text(
                  '新建歌单',
                  style: TextStyle(
                    color: Color(0xFF6C5CE7),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          // 歌单列表 Header 与 批量操作按钮
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '我的歌单 (${playlists.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2D3436),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _isBatchMode = !_isBatchMode;
                        _selectedPlaylistIds.clear();
                      });
                    },
                    icon: Icon(
                      _isBatchMode
                          ? Icons.close
                          : Icons.library_add_check_outlined,
                      size: 18,
                      color: const Color(0xFF6C5CE7),
                    ),
                    label: Text(
                      _isBatchMode ? '完成' : '批量管理',
                      style: const TextStyle(
                        color: Color(0xFF6C5CE7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 歌单列表内容
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = playlists[index];
                final isSelected = _selectedPlaylistIds.contains(item['id']);
                return _buildPlaylistItemCard(item, isSelected);
              }, childCount: playlists.length),
            ),
          ),

          // 页面内容整体距离底部预留 100 像素
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      bottomSheet: _isBatchMode ? _buildBatchBottomBar() : null,
    );
  }

  /// 单个歌单卡片（背景渐变样式）
  Widget _buildPlaylistItemCard(Map<String, dynamic> item, bool isSelected) {
    final List<Color> cardGradientColors = item['cardGradient'] != null
        ? (item['cardGradient'] as List<Color>)
        : [const Color(0xFFFFFFFF), const Color(0xFFF0F0F0)];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: cardGradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                item['cover'] ?? '',
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors:
                            (item['gradient'] as List<Color>?) ??
                            [const Color(0xFF6C5CE7), const Color(0xFFA29BFE)],
                      ),
                    ),
                    child: const Icon(
                      Icons.music_note_rounded,
                      color: Colors.white,
                    ),
                  );
                },
              ),
            ),
            if (_isBatchMode)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Checkbox(
                    value: isSelected,
                    activeColor: const Color(0xFF6C5CE7),
                    shape: const CircleBorder(),
                    onChanged: (val) {
                      setState(() {
                        if (val == true) {
                          _selectedPlaylistIds.add(item['id']);
                        } else {
                          _selectedPlaylistIds.remove(item['id']);
                        }
                      });
                    },
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          item['title'],
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: Color(0xFF2D3436),
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            item['subtitle'],
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        trailing: _isBatchMode
            ? null
            : IconButton(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.grey),
                onPressed: () => _showPlaylistMenu(item),
              ),
        onTap: () {
          if (_isBatchMode) {
            setState(() {
              if (isSelected) {
                _selectedPlaylistIds.remove(item['id']);
              } else {
                _selectedPlaylistIds.add(item['id']);
              }
            });
          }
          
          context.push('/playlist/detail/${item['id']}');
        },
      ),
    );
  }

  /// 弹出通用 CustomActionSheet
  void _showPlaylistMenu(Map<String, dynamic> item) {
    CustomActionSheet.show(
      context: context,
      headerLeading: Image.network(
        item['cover'] ?? '',
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: const Color(0xFF6C5CE7),
          child: const Icon(Icons.music_note, color: Colors.white),
        ),
      ),
      title: item['title'],
      subtitle: item['subtitle'],
      items: [
        ActionSheetItem(
          id: 'next_play',
          icon: Icons.skip_next_rounded,
          title: '下一首播放',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'favorite',
          icon: Icons.favorite_outline_rounded,
          title: '收藏',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'add_queue',
          icon: Icons.queue_music_rounded,
          title: '加入播放队列',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'add_to_playlist',
          icon: Icons.playlist_add_rounded,
          title: '添加到歌单',
          trailing: const Icon(
            Icons.chevron_right,
            color: Colors.grey,
            size: 20,
          ),
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'rename',
          icon: Icons.edit_outlined,
          title: '重命名歌单',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'remove',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除歌单',
          isDestructive: true,
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除本地文件',
          isDestructive: true,
          onTap: () {},
        ),
      ],
    );
  }

  /// 使用新的 CustomInputDialog 展示新建歌单弹窗
  void _showCreatePlaylistDialog(BuildContext context) {
    CustomInputDialog.show(
      context: context,
      topIcon: Icons.playlist_add_rounded,
      title: '新建歌单',
      subtitle: '给自建歌单起个名字',
      inputHint: '请输入歌单名称',
      showCoverPicker: true,
      coverHint: '选择封面（可选）',
      onCoverTap: () {
        // 选择封面的业务逻辑
      },
      infoText: '注册用户封面仅本机显示',
      actionLinkText: '开通赞助',
      onActionLinkTap: () {
        // 跳转赞助页面逻辑
      },
      confirmText: '创建',
      cancelText: '取消',
      onConfirm: (playlistName) {
        if (playlistName.isNotEmpty) {
          // 创建歌单逻辑
        }
      },
    );
  }

  /// 底部批量操作栏
  Widget _buildBatchBottomBar() {
    return Container(
      margin: const EdgeInsets.only(bottom: 100),
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () {
              setState(() {
                if (_selectedPlaylistIds.length == playlists.length) {
                  _selectedPlaylistIds.clear();
                } else {
                  _selectedPlaylistIds.addAll(
                    playlists.map((e) => e['id'] as String),
                  );
                }
              });
            },
            icon: Icon(
              _selectedPlaylistIds.length == playlists.length
                  ? Icons.select_all_rounded
                  : Icons.deselect_rounded,
              color: const Color(0xFF6C5CE7),
            ),
            label: Text(
              _selectedPlaylistIds.length == playlists.length ? '取消全选' : '全选',
              style: const TextStyle(color: Color(0xFF6C5CE7)),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF758C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              elevation: 0,
            ),
            onPressed: _selectedPlaylistIds.isEmpty ? null : () {},
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 18,
            ),
            label: Text(
              '删除 (${_selectedPlaylistIds.length})',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

```



### 文件：lib/app/features/playlist/playlist_detail_page.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kohane/app/features/songs/data/models/song_model.dart';

import '../player/models/playback_source.dart';
import '../songs/presentation/providers/song_list_provider.dart';
import '../songs/presentation/widgets/song_list_screen.dart';

// 1. 临时声明的 Mock Provider
final playlistProvider = FutureProvider.family<List<SongModel>, String>((
  ref,
  playlistId,
) async {
  // 模拟网络或数据库延迟
  await Future.delayed(const Duration(milliseconds: 300));

  // 借用本地音乐的数据
  final allSongs = await ref.watch(songsProvider.future);
  return allSongs.take(10).toList(); // 暂用全部歌曲充当歌单歌曲
});

// 2. 将 StatefulWidget 改为 ConsumerWidget
class PlaylistDetailPage extends ConsumerWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听歌单数据异步状态
    final playlistAsync = ref.watch(playlistProvider(playlistId));

    return playlistAsync.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFFF7F9FC),
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        body: Center(
          child: Text(
            '歌单加载失败：$error',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF636E72)),
          ),
        ),
      ),
      data: (songList) {
        return SongListScreen(
          title: '流行精选辑 Vol.1',
          description: '包含精选的本地高品质音源与热门收藏',
          sourceType: PlaybackSourceType.playlist, // 歌单来源类型
          sourceId: playlistId, // 传入歌单 ID
          sourceName: '流行精选辑 Vol.1', // 传入歌单名称
          songList: songList,
          showBackButton: true, // 歌单详情页显示返回按钮
          headerIcon: Icons.queue_music_rounded,
        );
      },
    );
  }
}

```



### 文件：lib/app/features/playlist/playlist_provider.dart

```dart
// // 1. 临时声明一个 Mock Provider
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:kohane/app/features/songs/data/models/song_model.dart';

// import '../songs/presentation/providers/song_list_provider.dart';

// final playlistProvider =
//     FutureProvider.family<List<SongModel>, String>((ref, playlistId) async {
//       // 模拟网络或数据库延迟
//       await Future.delayed(const Duration(milliseconds: 300));

//       // 可以直接借用本地音乐的数据，或者返回一个假列表
//       final allSongs = await ref.watch(songsProvider.future);
//       return allSongs; // 暂用全部歌曲充当歌单歌曲
//     });

```



### 文件：lib/app/features/songs/presentation/widgets/song_list_screen.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_track_scrollbar.dart';
import '../../../player/models/play_request.dart';
import '../../../player/models/playback_source.dart';
import '../../../player/player_provider.dart';
import '../../data/models/song_model.dart';
import '../widgets/song_tile.dart';
import '../widgets/song_tile_style.dart';

class SongListScreen extends ConsumerStatefulWidget {
  /// 顶部 Card 标题（如："全部歌曲" 或 "流行精选辑 Vol.1"）
  final String title;

  /// 顶部 Card 副标题/描述
  final String description;

  /// 歌曲列表数据
  final List<SongModel> songList;

  /// 播放来源类型（必传，如 PlaybackSourceType.library, PlaybackSourceType.playlist 等）
  final PlaybackSourceType sourceType;

  /// 播放来源实体 ID（如歌单 ID、专辑 ID，library 可为空）
  final String? sourceId;

  /// 播放来源名称（如歌单名称、专辑名称）
  final String? sourceName;

  /// 是否显示返回按钮（歌单页为 true，Tab 首页为 false）
  final bool showBackButton;

  /// 封面图标（默认使用音乐库图标）
  final IconData headerIcon;

  /// 点击排序或其他操作的回调
  final VoidCallback? onSortPressed;

  const SongListScreen({
    super.key,
    required this.title,
    required this.description,
    required this.songList,
    required this.sourceType,
    this.sourceId,
    this.sourceName,
    this.showBackButton = false,
    this.headerIcon = Icons.library_music_rounded,
    this.onSortPressed,
  });

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentSongId = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId),
    );

    final currentPlayIndex = widget.songList.indexWhere(
      (s) => s.id == currentSongId,
    );

    final currentSong = currentPlayIndex != -1
        ? widget.songList[currentPlayIndex]
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: KohaneTrackScrollbar(
        controller: _scrollController,
        themeColor: currentSong?.palette.primary,
        secondaryColor: currentSong?.palette.secondary,
        totalCount: widget.songList.length,
        playingIndex: currentPlayIndex,
        child: CustomScrollView(
          controller: _scrollController,
          cacheExtent: 300,
          slivers: [
            // 1. 沉浸式 SliverAppBar 向上滚动动画 Header
            _buildSliverAppBar(),

            // 2. 操作工具栏
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
                child: _buildOperationHeader(),
              ),
            ),

            // 3. 歌曲列表
            if (widget.songList.isEmpty)
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 60.h),
                  alignment: Alignment.center,
                  child: Text(
                    '暂无歌曲',
                    style: TextStyle(
                      color: const Color(0xFFB2BEC3),
                      fontSize: 14.sp,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverList.builder(
                      itemCount: widget.songList.length,
                      itemBuilder: (context, index) {
                        final isFirst = index == 0;
                        final isLast = index == widget.songList.length - 1;

                        return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: isFirst
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                              bottom: isLast
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SongTileAdapter(
                                index: index,
                                song: widget.songList[index],
                                onTap: () => _songTileOnTap(index: index),
                              ),
                              if (!isLast)
                                Divider(
                                  height: 1.h,
                                  thickness: 0.5,
                                  indent: 12.w,
                                  endIndent: 12.w,
                                  color: const Color(0xFFF1F2F6),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

            // 4. 底部播放器留白
            SliverToBoxAdapter(child: SizedBox(height: 100.h)),
          ],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 180.h,
      pinned: false,
      elevation: 0,
      backgroundColor: const Color(0xFFF7F9FC),
      automaticallyImplyLeading: false,
      leading: widget.showBackButton
          ? IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 20.sp,
              ),
              onPressed: () => Navigator.maybePop(context),
            )
          : null,
      flexibleSpace: FlexibleSpaceBar(
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 4.h),
            child: Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6C5CE7).withOpacity(0.3),
                    blurRadius: 12.r,
                    offset: Offset(0, 4.h),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 80.w,
                    height: 80.w,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16.r),
                      color: Colors.white.withOpacity(0.2),
                    ),
                    child: Center(
                      child: Icon(
                        widget.headerIcon,
                        size: 40.sp,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  SizedBox(width: 16.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          widget.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.sp,
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Text(
                            '${widget.songList.length} 首歌曲',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOperationHeader() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Row(
        children: [
          Icon(
            Icons.music_note_rounded,
            color: const Color(0xFF6C5CE7),
            size: 20.sp,
          ),
          SizedBox(width: 8.w),
          Text(
            '歌曲列表',
            style: TextStyle(
              fontSize: 15.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF2D3436),
            ),
          ),
          SizedBox(width: 6.w),
          Text(
            '(${widget.songList.length})',
            style: TextStyle(fontSize: 13.sp, color: const Color(0xFF636E72)),
          ),
          const Spacer(),
          IconButton(
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.sort_rounded,
              color: const Color(0xFF636E72),
              size: 20.sp,
            ),
            onPressed: widget.onSortPressed,
          ),
        ],
      ),
    );
  }

  void _songTileOnTap({required int index}) async {
    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);
    final clickedSong = widget.songList[index];

    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }
      return;
    }

    // 使用传入的 sourceType, sourceId, sourceName 动态构建 PlaybackSource
    await controller.play(
      PlayRequest(
        source: PlaybackSource(
          type: widget.sourceType,
          id: widget.sourceId,
          name: widget.sourceName,
        ),
        songIds: widget.songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}

class _SongTileAdapter extends ConsumerWidget {
  final int index;
  final SongModel song;
  final VoidCallback onTap;

  const _SongTileAdapter({
    required this.index,
    required this.song,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrentSong = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId == song.id),
    );
    final isPlayingState = ref.watch(
      playerControllerProvider.select((s) => s?.isPlaying ?? false),
    );

    final isPlaying = isCurrentSong && isPlayingState;
    final isPaused = isCurrentSong && !isPlayingState;

    return SongTile(
      index: index,
      song: song,
      isPlaying: isPlaying,
      isPaused: isPaused,
      theme: SongTileTheme.colorful,
      onTap: onTap,
    );
  }
}

```

