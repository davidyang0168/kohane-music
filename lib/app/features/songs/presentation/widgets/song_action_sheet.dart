import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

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

    if (!isPlaylist && !isLibrary && !isFavoritePage) {
      return;
    }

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

        // 关键：
        // 点击「添加到歌单」时不要关闭当前歌曲操作弹窗。
        // 第二层弹窗关闭后，可以自然返回第一层。
        closeOnTap: false,

        onTap: () {
          unawaited(_showPlaylistSelectionSheet(context: context, song: song));
        },
      ),
      if (isPlaylist)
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
          id: 'remove_from_library',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            // UI-only：暂不处理音乐库移除。
          },
        ),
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

  // ============================================================
  // 收藏
  // ============================================================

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

  // ============================================================
  // 添加到歌单
  // ============================================================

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

  // ============================================================
  // 歌曲封面
  // ============================================================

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

// ================================================================
// 歌单选择 Sheet
// ================================================================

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

  bool _favoriteSelected = false;

  List<PlaylistModel> _playlists = const [];

  /// 保存每个歌单最初的状态。
  ///
  /// true：
  /// 进入这个页面时歌曲已经存在。
  ///
  /// false：
  /// 进入这个页面时歌曲不存在。
  final Map<String, bool> _initiallySelected = {};

  /// 当前选中状态。
  final Set<String> _selectedKeys = {};

  @override
  void initState() {
    super.initState();

    unawaited(_loadData());
  }

  // ============================================================
  // 加载真实歌单数据
  // ============================================================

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

    // ----------------------------------------------------------
    // 我的收藏
    // ----------------------------------------------------------

    initiallySelected['favorite'] = favoriteSelected;

    if (favoriteSelected) {
      selectedKeys.add('favorite');
    }

    // ----------------------------------------------------------
    // 自定义歌单
    // ----------------------------------------------------------

    for (final playlist in playlists) {
      final contains = await _playlistRepository
          .getPlaylistSongIds(playlist.id)
          .then((songIds) => songIds.contains(widget.song.id));

      initiallySelected[playlist.id] = contains;

      if (contains) {
        selectedKeys.add(playlist.id);
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _favoriteSelected = favoriteSelected;
      _playlists = playlists;

      _initiallySelected
        ..clear()
        ..addAll(initiallySelected);

      _selectedKeys
        ..clear()
        ..addAll(selectedKeys);

      _loading = false;
    });
  }

  // ============================================================
  // 我的收藏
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
  // 自定义歌单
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

      setState(() {
        _selectedKeys.add(playlist.id);
      });
    }
  }

  // ============================================================
  // 收藏 Provider 刷新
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
  // 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final items = _buildItems();

    return CustomActionSheet(
      headerLeading: SongActionSheet._buildSongCover(widget.song),
      title: '添加到歌单',
      subtitle: SongActionSheet._songTitle(widget.song),
      items: items,
    );
  }

  // ============================================================
  // 菜单项
  // ============================================================

  List<ActionSheetItem> _buildItems() {
    if (_loading) {
      return const [
        ActionSheetItem(
          id: 'loading',
          icon: Icons.hourglass_empty_rounded,
          title: '正在加载歌单...',
        ),
      ];
    }

    final items = <ActionSheetItem>[];

    // ----------------------------------------------------------
    // 我的收藏
    // ----------------------------------------------------------

    final favoriteSelected = _selectedKeys.contains('favorite');

    items.add(
      ActionSheetItem(
        id: 'favorite',
        icon: favoriteSelected
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        title: '我的收藏',
        trailing: _buildCheckbox(
          isSelected: favoriteSelected,
          wasInitiallySelected: _initiallySelected['favorite'] ?? false,
          onChanged: (_) {
            unawaited(_toggleFavorite());
          },
        ),

        // 这里故意不设置 onTap。
        //
        // 所以：
        // 点击「我的收藏」文字
        // 点击左侧图标
        // 点击整行其它区域
        //
        // 都不会改变状态。
        onTap: null,
      ),
    );

    // ----------------------------------------------------------
    // 自定义歌单
    // ----------------------------------------------------------

    for (final playlist in _playlists) {
      final isSelected = _selectedKeys.contains(playlist.id);

      final wasInitiallySelected = _initiallySelected[playlist.id] ?? false;

      items.add(
        ActionSheetItem(
          id: playlist.id,
          icon: Icons.queue_music_rounded,
          title: playlist.name,
          subtitle: '${playlist.songCount} 首歌曲',
          trailing: _buildCheckbox(
            isSelected: isSelected,
            wasInitiallySelected: wasInitiallySelected,
            onChanged: (_) {
              unawaited(_togglePlaylist(playlist));
            },
          ),

          // 只有 Checkbox 可以操作。
          onTap: null,
        ),
      );
    }

    return items;
  }

  // ============================================================
  // 复选框
  // ============================================================

  Widget _buildCheckbox({
    required bool isSelected,
    required bool wasInitiallySelected,
    required ValueChanged<bool?> onChanged,
  }) {
    final selectedColor = wasInitiallySelected
        ? const Color(0xFF9AA0A6)
        : const Color(0xFF4285F4);

    return Checkbox(
      value: isSelected,
      onChanged: onChanged,
      fillColor: MaterialStateProperty.resolveWith<Color?>((states) {
        if (states.contains(MaterialState.selected)) {
          return selectedColor;
        }

        return Colors.transparent;
      }),
      checkColor: Colors.white,
      side: const BorderSide(color: Color(0xFFB0B4BA), width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    );
  }
}
