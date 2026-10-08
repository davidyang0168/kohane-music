import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../songs/data/models/song_model.dart';
import '../songs/presentation/providers/song_list_provider.dart';
import '../songs/presentation/widgets/song_list_screen.dart';
import '../player/models/playback_source.dart';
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

              // 歌单页面才提供排序。
              onSortPressed: () {
                _showSortMenu(context, ref, playlist, songList);
              },

              // 歌单页面支持移除歌曲。
              onRemoveSong: (song) async {
                await _removeSong(context, ref, playlist, song);
              },

              // 歌单页面支持添加歌曲。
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
  // 添加歌曲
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

    final selectedIds = <String>{...existingIds};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.8,
              decoration: const BoxDecoration(
                color: Color(0xFFF7F9FC),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '添加歌曲',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2D3436),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                          },
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: allSongs.isEmpty
                        ? const Center(child: Text('音乐库暂无歌曲'))
                        : ListView.builder(
                            itemCount: allSongs.length,
                            itemBuilder: (context, index) {
                              final song = allSongs[index];
                              final isAdded = existingIds.contains(song.id);

                              final isSelected = selectedIds.contains(song.id);

                              return ListTile(
                                leading: _buildSongCover(song),
                                title: Text(
                                  song.title?.isNotEmpty == true
                                      ? song.title!
                                      : song.fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  song.artist?.isNotEmpty == true
                                      ? song.artist!
                                      : '未知歌手',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: isAdded
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: Color(0xFF6C5CE7),
                                      )
                                    : Checkbox(
                                        value: isSelected,
                                        activeColor: const Color(0xFF6C5CE7),
                                        onChanged: (value) {
                                          setState(() {
                                            if (value == true) {
                                              selectedIds.add(song.id);
                                            } else {
                                              selectedIds.remove(song.id);
                                            }
                                          });
                                        },
                                      ),
                                onTap: isAdded
                                    ? null
                                    : () {
                                        setState(() {
                                          if (selectedIds.contains(song.id)) {
                                            selectedIds.remove(song.id);
                                          } else {
                                            selectedIds.add(song.id);
                                          }
                                        });
                                      },
                              );
                            },
                          ),
                  ),

                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6C5CE7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () async {
                                  final newSongIds = selectedIds
                                      .difference(existingIds)
                                      .toList();

                                  if (newSongIds.isNotEmpty) {
                                    await repository.addSongsToPlaylist(
                                      playlistId: playlist.id,
                                      songIds: newSongIds,
                                    );
                                  }

                                  ref.invalidate(playlistProvider(playlist.id));

                                  ref.invalidate(
                                    playlistSongsProvider(playlist.id),
                                  );

                                  ref.invalidate(
                                    playlistSongIdsProvider(playlist.id),
                                  );

                                  ref.invalidate(playlistsProvider);

                                  if (sheetContext.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                },
                          child: Text(
                            selectedIds.isEmpty
                                ? '选择歌曲'
                                : '添加 ${selectedIds.length} 首歌曲',
                            style: const TextStyle(
                              color: Colors.white,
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
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  '歌曲排序',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.arrow_upward_rounded),
                title: const Text('按歌曲名称升序'),
                onTap: () async {
                  Navigator.pop(context);

                  final sorted = [...songList]
                    ..sort((a, b) => _songName(a).compareTo(_songName(b)));

                  await _saveOrder(ref, playlist, sorted);
                },
              ),
              ListTile(
                leading: const Icon(Icons.arrow_downward_rounded),
                title: const Text('按歌曲名称降序'),
                onTap: () async {
                  Navigator.pop(context);

                  final sorted = [...songList]
                    ..sort((a, b) => _songName(b).compareTo(_songName(a)));

                  await _saveOrder(ref, playlist, sorted);
                },
              ),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('恢复加入顺序'),
                onTap: () {
                  Navigator.pop(context);

                  ref.invalidate(playlistSongsProvider(playlist.id));
                },
              ),
            ],
          ),
        );
      },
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

  Widget _buildSongCover(SongModel song) {
    final coverPath = song.coverThumbnailPath;

    if (coverPath == null || coverPath.isEmpty) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: const Color(0xFF6C5CE7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.music_note_rounded, color: Colors.white),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset(
        coverPath,
        width: 48,
        height: 48,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          return Container(
            width: 48,
            height: 48,
            color: const Color(0xFF6C5CE7),
            child: const Icon(Icons.music_note_rounded, color: Colors.white),
          );
        },
      ),
    );
  }
}
