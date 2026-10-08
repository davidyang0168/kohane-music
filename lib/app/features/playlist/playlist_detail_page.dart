import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../core/widget/kohane_action_sheet_item.dart';
import '../player/models/playback_source.dart';
import '../songs/data/models/song_model.dart';
import '../songs/presentation/providers/song_list_provider.dart';
import '../songs/presentation/widgets/song_list_screen.dart';
import '../songs/presentation/widgets/song_tile.dart';
import '../songs/presentation/widgets/song_tile_style.dart';
import 'data/models/playlist_model.dart';
import 'playlist_provider.dart';

class PlaylistDetailPage extends ConsumerWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistAsync = ref.watch(playlistProvider(playlistId));

    final songsAsync = ref.watch(playlistSongsProvider(playlistId));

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
      data: (playlist) {
        if (playlist == null) {
          return const Scaffold(
            backgroundColor: Color(0xFFF7F9FC),
            body: Center(child: Text('歌单不存在')),
          );
        }

        return songsAsync.when(
          loading: () => const Scaffold(
            backgroundColor: Color(0xFFF7F9FC),
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (error, stack) => Scaffold(
            backgroundColor: Color(0xFFF7F9FC),
            body: Center(
              child: Text(
                '歌曲加载失败：$error',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: const Color(0xFF636E72),
                ),
              ),
            ),
          ),
          data: (songList) {
            return SongListScreen(
              title: playlist.name,
              description: playlist.description,
              sourceType: PlaybackSourceType.playlist,
              sourceId: playlist.id,
              sourceName: playlist.name,
              songList: songList,
              showBackButton: true,
              headerIcon: Icons.queue_music_rounded,

              // 歌单页面提供排序
              onSortPressed: () {
                _showSortMenu(context, ref, playlist, songList);
              },

              // 歌单页面支持移除歌曲
              onRemoveSong: (song) async {
                await _removeSong(context, ref, playlist, song);
              },

              // 歌单页面支持添加歌曲
              onAddSongPressed: () {
                _showAddSongsSheet(context, ref, playlist);
              },
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 添加歌曲弹窗
  // ============================================================

  Future<void> _showAddSongsSheet(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
  ) async {
    final allSongs = await ref.read(songsProvider.future);

    final repository = ref.read(playlistRepositoryProvider);

    final existingIds = await repository.getPlaylistSongIds(playlist.id);

    if (!context.mounted) {
      return;
    }

    await CustomActionSheet.show<void>(
      context: context,
      title: '添加歌曲',
      subtitle: '选择要添加到“${playlist.name}”的歌曲',
      content: _AddSongsSheetContent(
        allSongs: allSongs,
        existingIds: existingIds,
        playlist: playlist,
        ref: ref,
      ),
    );
  }

  // ============================================================
  // 移除歌曲
  // ============================================================

  Future<void> _removeSong(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
    SongModel song,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final songName = song.title?.isNotEmpty == true
            ? song.title!
            : song.fileName;

        return AlertDialog(
          title: const Text('移除歌曲'),
          content: Text('确定要将“$songName”从歌单“${playlist.name}”中移除吗？'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('移除', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    final repository = ref.read(playlistRepositoryProvider);

    await repository.removeSongFromPlaylist(
      playlistId: playlist.id,
      songId: song.id,
    );

    ref.invalidate(playlistProvider(playlist.id));

    ref.invalidate(playlistSongsProvider(playlist.id));

    ref.invalidate(playlistSongIdsProvider(playlist.id));

    ref.invalidate(playlistsProvider);
  }

  // ============================================================
  // 排序
  // ============================================================

  Future<void> _showSortMenu(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
    List<SongModel> songList,
  ) async {
    await CustomActionSheet.show<void>(
      context: context,
      title: '歌曲排序',
      subtitle: '调整“${playlist.name}”歌单内的播放顺序',
      items: [
        ActionSheetItem(
          id: 'sort_asc',
          icon: Icons.arrow_upward_rounded,
          title: '按歌曲名称升序',
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _songName(a).compareTo(_songName(b)));

            await _saveOrder(ref, playlist, sorted);
          },
        ),
        ActionSheetItem(
          id: 'sort_desc',
          icon: Icons.arrow_downward_rounded,
          title: '按歌曲名称降序',
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _songName(b).compareTo(_songName(a)));

            await _saveOrder(ref, playlist, sorted);
          },
        ),
        ActionSheetItem(
          id: 'restore_order',
          icon: Icons.restore_rounded,
          title: '恢复加入顺序',
          onTap: () async {
            final repository = ref.read(playlistRepositoryProvider);

            await repository.restorePlaylistOrder(playlist.id);

            ref.invalidate(playlistProvider(playlist.id));

            ref.invalidate(playlistSongsProvider(playlist.id));

            ref.invalidate(playlistsProvider);
          },
        ),
      ],
    );
  }

  Future<void> _saveOrder(
    WidgetRef ref,
    PlaylistModel playlist,
    List<SongModel> songs,
  ) async {
    final repository = ref.read(playlistRepositoryProvider);

    await repository.reorderSongs(
      playlistId: playlist.id,
      songIds: songs.map((e) => e.id).toList(),
    );

    ref.invalidate(playlistProvider(playlist.id));

    ref.invalidate(playlistSongsProvider(playlist.id));

    ref.invalidate(playlistsProvider);
  }

  String _songName(SongModel song) {
    if (song.title?.isNotEmpty == true) {
      return song.title!;
    }

    return song.fileName;
  }
}

// ================================================================
// 添加歌曲 Sheet 内容
// ================================================================

class _AddSongsSheetContent extends StatefulWidget {
  const _AddSongsSheetContent({
    required this.allSongs,
    required this.existingIds,
    required this.playlist,
    required this.ref,
  });

  final List<SongModel> allSongs;
  final Set<String> existingIds;
  final PlaylistModel playlist;
  final WidgetRef ref;

  @override
  State<_AddSongsSheetContent> createState() => _AddSongsSheetContentState();
}

class _AddSongsSheetContentState extends State<_AddSongsSheetContent> {
  late final Set<String> _selectedIds;

  final ScrollController _scrollController = ScrollController();

  bool _saving = false;

  /// 是否已经执行过首次自动滚动。
  bool _initialAutoScrollDone = false;

  @override
  void initState() {
    super.initState();

    // 初始状态就是当前歌单已经存在的歌曲。
    _selectedIds = <String>{...widget.existingIds};

    // 等 ListView 完成第一次布局以后再自动滚动。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToFirstUnselected();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // ============================================================
  // 自动滚动到第一个未选中的歌曲
  // ============================================================

  void _scrollToFirstUnselected() {
    if (!mounted) {
      return;
    }

    // 只在打开 Sheet 时执行一次。
    if (_initialAutoScrollDone) {
      return;
    }

    _initialAutoScrollDone = true;

    if (!_scrollController.hasClients) {
      return;
    }

    // ------------------------------------------------------------
    // 先按照当前页面的排序规则生成列表。
    //
    // 已选：
    // A
    // B
    // C
    //
    // 未选：
    // D
    // E
    // F
    //
    // 我们需要定位 D。
    // ------------------------------------------------------------
    final sortedSongs = <SongModel>[
      ...widget.allSongs.where((song) => _selectedIds.contains(song.id)),
      ...widget.allSongs.where((song) => !_selectedIds.contains(song.id)),
    ];

    if (sortedSongs.isEmpty) {
      return;
    }

    // 找到第一个未选中的歌曲。
    final firstUnselectedIndex = sortedSongs.indexWhere(
      (song) => !_selectedIds.contains(song.id),
    );

    // 全部已经选中。
    if (firstUnselectedIndex == -1) {
      return;
    }

    // ------------------------------------------------------------
    // SongTile 的高度计算
    //
    // SongTile 内部：
    //
    //   cover:       40.w
    //   top padding: 16.w
    //   bottom:      16.w
    //
    // 所以主要高度：
    //
    //   40.w + 16.w + 16.w = 72.w
    //
    // 外层还有：
    //
    //   Padding vertical: 2.h * 2 = 4.h
    //
    // 因此一个列表 item 大约：
    //
    //   72.w + 4.h
    //
    // ListView.separated 每两个 item 之间：
    //
    //   Divider height = 1
    //
    // 因此每个 item 的滚动步长：
    //
    //   72.w + 4.h + 1
    // ------------------------------------------------------------
    final itemHeight = 72.w + 4.h;
    final separatorHeight = 1.0;

    // ListView 顶部 padding。
    final topPadding = 8.h;

    // 计算目标歌曲在 ScrollView 中的位置。
    final targetOffset =
        topPadding + firstUnselectedIndex * (itemHeight + separatorHeight);

    // 不允许超过最大滚动范围。
    final maxScrollExtent = _scrollController.position.maxScrollExtent;

    final safeOffset = targetOffset.clamp(0.0, maxScrollExtent);

    // 使用动画滚动，让打开弹窗时的定位更加自然。
    _scrollController.animateTo(
      safeOffset,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  // ============================================================
  // 切换歌曲
  // ============================================================

  Future<void> _toggleSelection(String songId) async {
    final repository = widget.ref.read(playlistRepositoryProvider);

    final isSelected = _selectedIds.contains(songId);

    try {
      if (isSelected) {
        await repository.removeSongFromPlaylist(
          playlistId: widget.playlist.id,
          songId: songId,
        );
      } else {
        await repository.addSongToPlaylist(
          playlistId: widget.playlist.id,
          songId: songId,
        );
      }

      if (!mounted) {
        return;
      }

      setState(() {
        if (isSelected) {
          _selectedIds.remove(songId);
        } else {
          _selectedIds.add(songId);
        }
      });

      // 立即刷新歌单相关 Provider。
      widget.ref.invalidate(playlistProvider(widget.playlist.id));

      widget.ref.invalidate(playlistSongsProvider(widget.playlist.id));

      widget.ref.invalidate(playlistSongIdsProvider(widget.playlist.id));

      widget.ref.invalidate(playlistsProvider);
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isSelected ? '移除歌曲失败：$error' : '添加歌曲失败：$error')),
      );
    }
  }

  // ============================================================
  // Checkbox
  // ============================================================

  Widget _buildCheckbox({
    required SongModel song,
    required bool isSelected,
    required bool isExisting,
  }) {
    final selectedColor = isExisting
        ? const Color(0xFFB2BEC3)
        : const Color(0xFF4285F4);

    return SizedBox(
      width: 40.w,
      height: 40.w,
      child: Center(
        child: Checkbox(
          value: isSelected,
          onChanged: _saving
              ? null
              : (_) {
                  unawaited(_toggleSelection(song.id));
                },
          fillColor: MaterialStateProperty.resolveWith<Color?>((states) {
            if (states.contains(MaterialState.selected)) {
              return selectedColor;
            }

            return Colors.transparent;
          }),
          checkColor: Colors.white,
          side: BorderSide(color: const Color(0xFFB2BEC3), width: 1.5.w),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5.r),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: widget.allSongs.isEmpty
                ? const Center(child: Text('音乐库暂无歌曲'))
                : Builder(
                    builder: (context) {
                      // ============================================================
                      // 排序规则：
                      //
                      // 1. 已选中的歌曲放最上面
                      // 2. 未选中的歌曲放下面
                      // 3. 两组内部保持原来的音乐库顺序
                      // ============================================================
                      final sortedSongs = <SongModel>[
                        ...widget.allSongs.where(
                          (song) => _selectedIds.contains(song.id),
                        ),
                        ...widget.allSongs.where(
                          (song) => !_selectedIds.contains(song.id),
                        ),
                      ];

                      return ListView.separated(
                        controller: _scrollController,
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 8.h,
                        ),
                        itemCount: sortedSongs.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          indent: 72.w,
                          endIndent: 12.w,
                          color: Colors.black.withOpacity(0.06),
                        ),
                        itemBuilder: (context, index) {
                          final song = sortedSongs[index];

                          final isExisting = widget.existingIds.contains(
                            song.id,
                          );

                          final isSelected = _selectedIds.contains(song.id);

                          return Padding(
                            padding: EdgeInsets.symmetric(vertical: 2.h),
                            child: Row(
                              children: [
                                // ------------------------------------------------
                                // 歌曲信息
                                //
                                // 不绑定 onTap。
                                // 点击歌曲本身不会改变选择状态。
                                // ------------------------------------------------
                                Expanded(
                                  child: SongTile(
                                    song: song,
                                    theme: SongTileTheme.colorful,
                                    isShowMoreIcon: false,
                                    onTap: null,
                                  ),
                                ),

                                // ------------------------------------------------
                                // 只有 Checkbox 可以操作
                                // ------------------------------------------------
                                _buildCheckbox(
                                  song: song,
                                  isSelected: isSelected,
                                  isExisting: isExisting,
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
