# 当前用户指令

“添加到歌单”的弹窗布局混乱。图1，2个歌单都没选中，歌单的上面出现空白。图2，选中“我的收藏”，“我的收藏”列表项消失。图3，两个都选中，跟图1一样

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
2026-10-09 03:36:21.043393

文件数量:
2

## 项目目录结构

```
lib/
│   app/
│   │   core/
│   │   features/
│   │   │   songs/
│   │   │   widget/
│   │   │   │   presentation/
│   │   │   │   │   widgets/
│   │   │   │   │   │   └── song_action_sheet.dart
│   │   │   │   └── kohane_action_sheet_item.dart
```

## 文件内容


### 文件：lib/app/features/songs/presentation/widgets/song_action_sheet.dart

```dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/widget/kohane_action_sheet_item.dart';
import '../../../../core/widget/kohane_toast.dart';
import '../../../favorite/data/repositories/favorite_repository.dart';
import '../../../favorite/presentation/providers/favorite_provider.dart';
import '../../../playlist/data/models/playlist_model.dart';
import '../../../playlist/data/repositories/playlist_repository.dart';
import '../../data/models/song_model.dart';
import '../../../player/models/playback_source.dart';

class SongActionSheet {
  SongActionSheet._();

  static Future<void> show({
    required BuildContext context,
    required SongModel song,
    required PlaybackSourceType sourceType,
  }) async {
    final isPlaylist = sourceType == PlaybackSourceType.playlist;
    final isLibrary = sourceType == PlaybackSourceType.library;
    final isFavoritePage = sourceType == PlaybackSourceType.favorites;
    final isSystemPlaylist =
        sourceType == PlaybackSourceType.systemRecentPlayed ||
        sourceType == PlaybackSourceType.systemRecentAdded ||
        sourceType == PlaybackSourceType.systemMostPlayed ||
        sourceType == PlaybackSourceType.systemLeastPlayed ||
        sourceType == PlaybackSourceType.systemRadar;

    final favoriteRepository = FavoriteRepository();
    final isFavorite = await favoriteRepository.isFavorite(song.id);

    if (!context.mounted) {
      return;
    }

    final items = <ActionSheetItem>[
      ActionSheetItem(
        id: 'play_next',
        icon: Icons.queue_play_next_rounded,
        title: '下一首播放',
        onTap: () {
          // UI-only：播放队列功能暂不处理。
        },
      ),
      ActionSheetItem(
        id: 'favorite',
        icon: isFavorite
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        title: isFavorite ? '取消收藏' : '收藏',
        onTap: () {
          unawaited(_toggleFavorite(context: context, song: song));
        },
      ),
      ActionSheetItem(
        id: 'add_to_queue',
        icon: Icons.playlist_play_rounded,
        title: '加入播放队列',
        onTap: () {
          // UI-only：播放队列功能暂不处理。
        },
      ),
      ActionSheetItem(
        id: 'add_to_playlist',
        icon: Icons.playlist_add_rounded,
        title: '添加到歌单',
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF9AA0A6),
        ),
        closeOnTap: false,
        onTap: () {
          unawaited(
            _showPlaylistSelectionSheet(
              context: context,
              song: song,
            ),
          );
        },
      ),
      ActionSheetItem(
        id: 'remove_from_playlist',
        icon: Icons.remove_circle_outline_rounded,
        title: '移除',
        isDestructive: true,
        onTap: () {
          // UI-only：暂不处理歌单移除。
        },
      ),
      if (isLibrary) ...[
        ActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除文件',
          isDestructive: true,
          onTap: () {
            // UI-only：暂不处理删除文件。
          },
        ),
      ],
    ];

    await CustomActionSheet.show(
      context: context,
      headerLeading: _buildSongCover(song),
      title: _songTitle(song),
      subtitle: _songArtist(song),
      items: items,
    );
  }

  static Future<void> _toggleFavorite({
    required BuildContext context,
    required SongModel song,
  }) async {
    final repository = FavoriteRepository();
    final isFavorite = await repository.isFavorite(song.id);

    if (isFavorite) {
      await repository.removeFavorite(song.id);
    } else {
      await repository.addFavorite(song.id);
    }

    if (!context.mounted) {
      return;
    }

    final container = ProviderScope.containerOf(context);

    container.invalidate(favoriteSongsProvider);
    container.invalidate(favoriteCountProvider);
    container.invalidate(favoriteStatusProvider(song.id));

    KohaneToast.favorite(
      context,
      isFavorite ? '已取消收藏' : '已添加到我的收藏',
      added: !isFavorite,
      position: KohaneToastPosition.bottom,
    );
  }

  static Future<void> _showPlaylistSelectionSheet({
    required BuildContext context,
    required SongModel song,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _PlaylistSelectionSheet(song: song);
      },
    );
  }

  static Widget _buildSongCover(SongModel song) {
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    return Container(
      width: 52.w,
      height: 52.w,
      decoration: BoxDecoration(
        color: const Color(0xFFE8EAF0),
        borderRadius: BorderRadius.circular(12.r),
      ),
      clipBehavior: Clip.antiAlias,
      child: coverPath != null && coverPath.isNotEmpty
          ? Image.file(
              File(coverPath),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const Center(
                  child: Icon(
                    Icons.music_note_rounded,
                    color: Color(0xFF9AA0A6),
                    size: 26,
                  ),
                );
              },
            )
          : const Center(
              child: Icon(
                Icons.music_note_rounded,
                color: Color(0xFF9AA0A6),
                size: 26,
              ),
            ),
    );
  }

  static String _songTitle(SongModel song) {
    final title = song.title?.trim();

    if (title != null && title.isNotEmpty) {
      return title;
    }

    return song.fileName;
  }

  static String _songArtist(SongModel song) {
    final artist = song.artist?.trim();

    if (artist != null && artist.isNotEmpty) {
      return artist;
    }

    return '未知歌手';
  }
}

// ============================================================================
// 添加到歌单
// ============================================================================

class _PlaylistSelectionSheet extends StatefulWidget {
  const _PlaylistSelectionSheet({required this.song});

  final SongModel song;

  @override
  State<_PlaylistSelectionSheet> createState() =>
      _PlaylistSelectionSheetState();
}

class _PlaylistSelectionSheetState extends State<_PlaylistSelectionSheet> {
  final FavoriteRepository _favoriteRepository = FavoriteRepository();

  final PlaylistRepository _playlistRepository = PlaylistRepository.instance;

  bool _loading = true;

  /// 保留原有状态。
  bool _favoriteSelected = false;

  List<PlaylistModel> _playlists = const [];

  /// 弹窗打开时，每个项目是否已经存在。
  ///
  /// 用于判断：
  /// - 原本已存在 → 灰色
  /// - 本次新增 → 蓝色
  final Map<String, bool> _initiallySelected = {};

  /// 当前实时选择状态。
  ///
  /// 只负责 Checkbox 状态。
  ///
  /// 注意：
  /// 不参与列表排序。
  final Set<String> _selectedKeys = {};

  /// ------------------------------------------------------------
  /// 列表顺序只在第一次数据加载完成时确定。
  ///
  /// 后续点击 Checkbox：
  /// 只修改 _selectedKeys
  /// 不修改 _sortedItems
  ///
  /// 因此点击之后项目位置完全不会改变。
  /// ------------------------------------------------------------
  List<_PlaylistSelectionItem> _sortedItems = const [];

  @override
  void initState() {
    super.initState();

    unawaited(_loadData());
  }

  Future<void> _loadData() async {
    final favoriteFuture = _favoriteRepository.isFavorite(widget.song.id);

    final playlistsFuture = _playlistRepository.getAllPlaylists();

    final favoriteSelected = await favoriteFuture;
    final playlists = await playlistsFuture;

    if (!mounted) {
      return;
    }

    final selectedKeys = <String>{};
    final initiallySelected = <String, bool>{};

    // ============================================================
    // 我的收藏
    // ============================================================

    initiallySelected['favorite'] = favoriteSelected;

    if (favoriteSelected) {
      selectedKeys.add('favorite');
    }

    // ============================================================
    // 歌单
    // ============================================================

    for (final playlist in playlists) {
      final songIds = await _playlistRepository.getPlaylistSongIds(
        playlist.id,
      );

      final contains = songIds.contains(widget.song.id);

      initiallySelected[playlist.id] = contains;

      if (contains) {
        selectedKeys.add(playlist.id);
      }
    }

    if (!mounted) {
      return;
    }

    // ============================================================
    // 第一次打开时确定列表顺序
    //
    // 已选择：
    //   放在前面
    //
    // 未选择：
    //   放在后面
    //
    // 注意：
    // 这里只执行一次。
    // ============================================================

    final allItems = <_PlaylistSelectionItem>[
      _PlaylistSelectionItem.favorite(
        isSelected: selectedKeys.contains('favorite'),
      ),
      ...playlists.map(
        (playlist) => _PlaylistSelectionItem.playlist(
          playlist: playlist,
          isSelected: selectedKeys.contains(playlist.id),
        ),
      ),
    ];

    final sortedItems = <_PlaylistSelectionItem>[
      ...allItems.where((item) => item.isSelected),
      ...allItems.where((item) => !item.isSelected),
    ];

    setState(() {
      _favoriteSelected = favoriteSelected;

      _playlists = playlists;

      _initiallySelected
        ..clear()
        ..addAll(initiallySelected);

      _selectedKeys
        ..clear()
        ..addAll(selectedKeys);

      _sortedItems = sortedItems;

      _loading = false;
    });
  }

  // ============================================================
  // 收藏
  // ============================================================

  Future<void> _toggleFavorite() async {
    final isSelected = _selectedKeys.contains('favorite');

    if (isSelected) {
      await _favoriteRepository.removeFavorite(widget.song.id);

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedKeys.remove('favorite');
        _favoriteSelected = false;
      });
    } else {
      await _favoriteRepository.addFavorite(widget.song.id);

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedKeys.add('favorite');
        _favoriteSelected = true;
      });
    }

    _invalidateFavoriteProviders();
  }

  // ============================================================
  // 歌单
  // ============================================================

  Future<void> _togglePlaylist(PlaylistModel playlist) async {
    final isSelected = _selectedKeys.contains(playlist.id);

    if (isSelected) {
      await _playlistRepository.removeSongFromPlaylist(
        playlistId: playlist.id,
        songId: widget.song.id,
      );

      if (!mounted) {
        return;
      }

      // ----------------------------------------------------------
      // 只改变选择状态。
      //
      // _sortedItems 完全不变。
      //
      // 所以当前歌单的位置完全不变。
      // ----------------------------------------------------------

      setState(() {
        _selectedKeys.remove(playlist.id);
      });
    } else {
      await _playlistRepository.addSongToPlaylist(
        playlistId: playlist.id,
        songId: widget.song.id,
      );

      if (!mounted) {
        return;
      }

      // ----------------------------------------------------------
      // 只改变选择状态。
      //
      // 不重新排序。
      // ----------------------------------------------------------

      setState(() {
        _selectedKeys.add(playlist.id);
      });
    }
  }

  // ============================================================
  // Provider 刷新
  // ============================================================

  void _invalidateFavoriteProviders() {
    if (!mounted) {
      return;
    }

    final container = ProviderScope.containerOf(context);

    container.invalidate(favoriteSongsProvider);
    container.invalidate(favoriteCountProvider);
    container.invalidate(favoriteStatusProvider(widget.song.id));
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return CustomActionSheet(
        headerLeading: SongActionSheet._buildSongCover(widget.song),
        title: '添加到歌单',
        subtitle: SongActionSheet._songTitle(widget.song),
        content: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.30,
            child: const Center(
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      );
    }

    final maxHeight = MediaQuery.of(context).size.height * 0.72;

    // ============================================================
    // 计算初始滚动位置
    //
    // 这里非常重要：
    //
    // 不再调用 scrollTo()
    //
    // 而是直接把 initialScrollIndex 交给
    // ScrollablePositionedList。
    //
    // 这样列表第一次创建的时候就是正确位置。
    //
    // 如果第一个未选项就是第 0 项：
    //   initialScrollIndex = 0
    //
    // 如果前面有已选项目：
    //   直接从第一个未选项目开始。
    // ============================================================

    final firstUnselectedIndex = _sortedItems.indexWhere(
      (item) => !item.isSelected,
    );

    final initialScrollIndex = firstUnselectedIndex == -1
        ? 0
        : firstUnselectedIndex;

    return CustomActionSheet(
      headerLeading: SongActionSheet._buildSongCover(widget.song),
      title: '添加到歌单',
      subtitle: SongActionSheet._songTitle(widget.song),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxHeight,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: ScrollablePositionedList.separated(
            // ------------------------------------------------------
            // 关键修改：
            //
            // 不再使用 ItemScrollController。
            //
            // 列表创建时直接定位。
            // 没有额外的 scrollTo 动画。
            // ------------------------------------------------------
            initialScrollIndex: initialScrollIndex,

            // ------------------------------------------------------
            // 让第一个未选项靠近顶部。
            //
            // 0.0 = 顶部
            // 0.5 = 中间
            // 1.0 = 底部
            // ------------------------------------------------------
            initialAlignment: 0.05,

            /// 内容不足最大高度时，按照实际内容收缩。
            shrinkWrap: true,

            padding: EdgeInsets.symmetric(
              horizontal: 8.w,
              vertical: 8.h,
            ),

            /// --------------------------------------------------
            /// 永远使用第一次加载完成后的 _sortedItems。
            ///
            /// 点击 Checkbox 后：
            ///
            /// _selectedKeys 改变
            /// ↓
            /// build()
            /// ↓
            /// _sortedItems 不变
            /// ↓
            /// 列表顺序不变
            /// --------------------------------------------------
            itemCount: _sortedItems.length,

            separatorBuilder: (_, __) {
              return Divider(
                height: 1,
                indent: 56.w,
                endIndent: 12.w,
                color: Colors.black.withOpacity(0.06),
              );
            },

            itemBuilder: (context, index) {
              final item = _sortedItems[index];

              return _buildPlaylistItem(item);
            },
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 歌单项目
  // ============================================================

  Widget _buildPlaylistItem(_PlaylistSelectionItem item) {
    final isSelected = _selectedKeys.contains(item.id);

    /// 打开弹窗时已经存在的项目。
    final wasInitiallySelected = _initiallySelected[item.id] ?? false;

    return Container(
      decoration: BoxDecoration(
        // --------------------------------------------------------
        // 选中：
        //   很浅的背景
        //
        // 未选中：
        //   透明
        //
        // 背景不会影响列表排序和位置。
        // --------------------------------------------------------
        color: isSelected
            ? const Color(0xFFF5F7FC)
            : Colors.transparent,
      ),
      child: ActionSheetItemRow(
        icon: item.isFavorite
            ? Icons.favorite_rounded
            : Icons.queue_music_rounded,
        title: item.title,
        subtitle: item.subtitle,

        /// 我的收藏：
        ///   始终红色
        ///
        /// 普通歌单：
        ///   选中 → 蓝色
        ///   未选中 → 灰色
        iconColor: item.isFavorite
            ? const Color(0xFFE53935)
            : isSelected
                ? const Color(0xFF4285F4)
                : const Color(0xFF70757A),

        /// 选中项文字稍微变浅。
        textColor: isSelected
            ? const Color(0xFF8A8F94)
            : Colors.black87,

        trailing: _buildCheckbox(
          isSelected: isSelected,
          wasInitiallySelected: wasInitiallySelected,
          onChanged: (_) {
            // Checkbox 是唯一操作入口。

            if (item.isFavorite) {
              unawaited(_toggleFavorite());
            } else {
              final playlist = item.playlist;

              if (playlist != null) {
                unawaited(_togglePlaylist(playlist));
              }
            }
          },
        ),
      ),
    );
  }

  // ============================================================
  // Checkbox
  // ============================================================

  Widget _buildCheckbox({
    required bool isSelected,
    required bool wasInitiallySelected,
    required ValueChanged<bool?> onChanged,
  }) {
    /// 打开弹窗时已经存在：
    /// 灰色
    ///
    /// 本次新添加：
    /// 蓝色
    final selectedColor = wasInitiallySelected
        ? const Color(0xFF9AA0A6)
        : const Color(0xFF4285F4);

    return Checkbox(
      value: isSelected,
      onChanged: onChanged,
      fillColor: MaterialStateProperty.resolveWith<Color?>(
        (states) {
          if (states.contains(MaterialState.selected)) {
            return selectedColor;
          }

          return Colors.transparent;
        },
      ),
      checkColor: Colors.white,
      side: const BorderSide(
        color: Color(0xFFB0B4BA),
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
      ),
    );
  }
}

// ============================================================================
// ActionSheetItemRow
// ============================================================================

class ActionSheetItemRow extends StatelessWidget {
  const ActionSheetItemRow({
    super.key,
    required this.icon,
    required this.title,
    required this.trailing,
    this.subtitle,
    this.iconColor,
    this.textColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final Color? iconColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 4,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: iconColor ?? Colors.black87,
              size: 22,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor ?? Colors.black87,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 歌单选择项目
// ============================================================================

class _PlaylistSelectionItem {
  const _PlaylistSelectionItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isFavorite,
    this.playlist,
  });

  final String id;
  final String title;
  final String? subtitle;

  /// --------------------------------------------------------------
  /// 只代表“打开弹窗时是否选中”。
  ///
  /// 只用于第一次排序和初始滚动位置。
  ///
  /// 当前 Checkbox 状态不能使用它判断。
  /// 当前状态统一从 _selectedKeys 获取。
  /// --------------------------------------------------------------
  final bool isSelected;

  final bool isFavorite;
  final PlaylistModel? playlist;

  factory _PlaylistSelectionItem.favorite({
    required bool isSelected,
  }) {
    return _PlaylistSelectionItem(
      id: 'favorite',
      title: '我的收藏',
      subtitle: null,
      isSelected: isSelected,
      isFavorite: true,
    );
  }

  factory _PlaylistSelectionItem.playlist({
    required PlaylistModel playlist,
    required bool isSelected,
  }) {
    return _PlaylistSelectionItem(
      id: playlist.id,
      title: playlist.name,
      subtitle: '${playlist.songCount} 首歌曲',
      isSelected: isSelected,
      isFavorite: false,
      playlist: playlist,
    );
  }
}

```



### 文件：lib/app/core/widget/kohane_action_sheet_item.dart

```dart
import 'package:flutter/material.dart';

/// 菜单项配置模型。
class ActionSheetItem {
  final String id;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;
  final Color? textColor;
  final bool isDestructive;

  /// 点击菜单项后是否关闭当前 ActionSheet。
  ///
  /// 默认 true，保持原来的行为。
  final bool closeOnTap;

  final VoidCallback? onTap;

  const ActionSheetItem({
    required this.id,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.textColor,
    this.isDestructive = false,
    this.closeOnTap = true,
    this.onTap,
  });
}

class CustomActionSheet extends StatelessWidget {
  final Widget? headerLeading;
  final String title;
  final String? subtitle;

  /// 普通 ActionSheet 菜单项。
  final List<ActionSheetItem> items;

  /// 自定义内容。
  ///
  /// 用于需要在 CustomActionSheet UI 中放入复杂内容的场景，
  /// 例如歌曲列表、搜索结果、设置项等。
  ///
  /// 如果 content 不为空，则显示 content，
  /// 不显示 items 列表。
  final Widget? content;

  final bool showCloseButton;
  final VoidCallback? onCloseTap;
  final Color backgroundColor;
  final Color cardBackgroundColor;

  const CustomActionSheet({
    Key? key,
    this.headerLeading,
    required this.title,
    this.subtitle,
    this.items = const [],
    this.content,
    this.showCloseButton = true,
    this.onCloseTap,
    this.backgroundColor = const Color(0xFFF0F0F0),
    this.cardBackgroundColor = Colors.white,
  }) : super(key: key);

  static Future<T?> show<T>({
    required BuildContext context,
    Widget? headerLeading,
    required String title,
    String? subtitle,
    List<ActionSheetItem> items = const [],
    Widget? content,
    bool showCloseButton = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CustomActionSheet(
        headerLeading: headerLeading,
        title: title,
        subtitle: subtitle,
        items: items,
        content: content,
        showCloseButton: showCloseButton,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destructiveColor = Theme.of(context).colorScheme.error;

    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 25,
      ),
      decoration: BoxDecoration(
        color: backgroundColor.withOpacity(0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeaderCard(context),
          const SizedBox(height: 12),

          if (content != null)
            content!
          else
            _buildItemsCard(context, destructiveColor),
        ],
      ),
    );
  }

  Widget _buildItemsCard(BuildContext context, Color destructiveColor) {
    return Container(
      decoration: BoxDecoration(
        color: cardBackgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: items.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          indent: 56,
          endIndent: 16,
          color: Colors.grey.withOpacity(0.12),
        ),
        itemBuilder: (context, index) {
          final item = items[index];

          final effectiveIconColor =
              item.iconColor ??
              (item.isDestructive ? destructiveColor : Colors.black87);

          final effectiveTextColor =
              item.textColor ??
              (item.isDestructive ? destructiveColor : Colors.black87);

          return InkWell(
            onTap: item.onTap == null
                ? null
                : () {
                    if (item.closeOnTap) {
                      Navigator.pop(context);
                    }

                    item.onTap!.call();
                  },
            borderRadius: BorderRadius.vertical(
              top: index == 0 ? const Radius.circular(20) : Radius.zero,
              bottom: index == items.length - 1
                  ? const Radius.circular(20)
                  : Radius.zero,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(item.icon, color: effectiveIconColor, size: 22),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: TextStyle(
                            color: effectiveTextColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (item.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle!,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (item.trailing != null) item.trailing!,
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeaderCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBackgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          if (headerLeading != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 44, height: 44, child: headerLeading),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ],
            ),
          ),
          if (showCloseButton)
            GestureDetector(
              onTap: onCloseTap ?? () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(4),
                child: const Icon(Icons.close, size: 20, color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }
}

```

