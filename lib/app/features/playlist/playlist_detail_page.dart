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
import 'data/repositories/playlist_repository.dart';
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
            backgroundColor: const Color(0xFFF7F9FC),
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
    final existingIds = (await repository.getPlaylistSongIds(
      playlist.id,
    )).toSet();

    if (!context.mounted) return;

    final selectedIds = <String>{...existingIds};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            void toggleSelection(String songId) {
              setState(() {
                if (selectedIds.contains(songId)) {
                  selectedIds.remove(songId);
                } else {
                  selectedIds.add(songId);
                }
              });
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.8,
              decoration: const BoxDecoration(
                color: Color(0xFFF7F9FC),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // 顶部标题栏
                  Padding(
                    padding: EdgeInsets.fromLTRB(20.w, 16.h, 12.w, 12.h),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '添加歌曲',
                            style: TextStyle(
                              fontSize: 20.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2D3436),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),

                  // 歌曲列表区域
                  Expanded(
                    child: allSongs.isEmpty
                        ? const Center(child: Text('音乐库暂无歌曲'))
                        : ListView.builder(
                            padding: EdgeInsets.symmetric(horizontal: 16.w),
                            itemCount: allSongs.length,
                            itemBuilder: (context, index) {
                              final song = allSongs[index];
                              final isExisting = existingIds.contains(song.id);
                              final isSelected = selectedIds.contains(song.id);

                              return InkWell(
                                onTap: () => toggleSelection(song.id),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 4.w),
                                  child: Row(
                                    children: [
                                      // 左侧歌曲信息
                                      Expanded(
                                        child: SongTile(
                                          song: song,
                                          theme: SongTileTheme.colorful,
                                          isShowMoreIcon: false,
                                          onTap: () => toggleSelection(song.id),
                                        ),
                                      ),
                                      // 右侧勾选状态指示器
                                      SizedBox(
                                        width: 32.w,
                                        height: 32.w,
                                        child: Center(
                                          child: isSelected
                                              ? (isExisting
                                                    ? GestureDetector(
                                                        onTap: () =>
                                                            toggleSelection(
                                                              song.id,
                                                            ),
                                                        child: Icon(
                                                          Icons
                                                              .check_circle_rounded,
                                                          color: const Color(
                                                            0xFFB2BEC3,
                                                          ), // 原有歌曲显示灰色圆圈勾选
                                                          size: 22.sp,
                                                        ),
                                                      )
                                                    : Checkbox(
                                                        value: true,
                                                        activeColor:
                                                            const Color(
                                                              0xFF6C5CE7,
                                                            ), // 新选中的显示主色
                                                        checkColor:
                                                            Colors.white,
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                4.r,
                                                              ),
                                                        ),
                                                        onChanged: (_) =>
                                                            toggleSelection(
                                                              song.id,
                                                            ),
                                                      ))
                                              : Checkbox(
                                                  value: false,
                                                  side: BorderSide(
                                                    color: const Color(
                                                      0xFFB2BEC3,
                                                    ),
                                                    width: 1.5.w,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4.r,
                                                        ),
                                                  ),
                                                  onChanged: (_) =>
                                                      toggleSelection(song.id),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),

                  // 底部确认按钮
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 16.h),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48.h,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6C5CE7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24.r),
                            ),
                          ),
                          onPressed: () async {
                            final songsToAdd = selectedIds
                                .difference(existingIds)
                                .toList();
                            final songsToRemove = existingIds
                                .difference(selectedIds)
                                .toList();

                            // 执行添加新增歌曲
                            if (songsToAdd.isNotEmpty) {
                              await repository.addSongsToPlaylist(
                                playlistId: playlist.id,
                                songIds: songsToAdd,
                              );
                            }

                            // 执行移除取消选择的已有歌曲
                            for (final songId in songsToRemove) {
                              await repository.removeSongFromPlaylist(
                                playlistId: playlist.id,
                                songId: songId,
                              );
                            }

                            ref.invalidate(playlistProvider(playlist.id));
                            ref.invalidate(playlistSongsProvider(playlist.id));
                            ref.invalidate(
                              playlistSongIdsProvider(playlist.id),
                            );
                            ref.invalidate(playlistsProvider);

                            if (sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          },
                          child: Text(
                            '完成更改',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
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
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('移除', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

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
  // 排序（使用 CustomActionSheet 样式）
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
