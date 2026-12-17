import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../favorites/data/repositories/favorite_repository.dart';
import '../../../favorites/presentation/providers/favorite_provider.dart';
import '../../../player/data/models/play_mode.dart';
import '../../../player/presentation/providers/player_provider.dart';
import '../../../playlists/data/models/playlist_model.dart';
import '../../../playlists/data/repositories/playlist_repository.dart';
import '../../../playlists/presentation/providers/playlist_provider.dart';
import '../../data/models/song_model.dart';
import '../../data/models/song_source.dart';
import '../../data/repositories/music_repository.dart';
import '../../data/services/lyrico_editor_service.dart';
import '../providers/song_list_provider.dart';
import '../../../../core/theme/app_colors.dart';

///点击更多的弹窗
class SongActionSheet {
  SongActionSheet._();

  static Future<void> show({
    required BuildContext context,
    required SongModel song,
    required SongSource source,
  }) async {
    final favoriteRepository = FavoriteRepository();
    final isFavorite = await favoriteRepository.isFavorite(song.id);

    if (!context.mounted) {
      return;
    }

    final items = <KohaneActionSheetItem>[
      KohaneActionSheetItem(
        id: 'play_next',
        icon: Icons.queue_play_next_rounded,
        title: '下一首播放',
        onTap: () {
          unawaited(_playNext(context: context, song: song, source: source));
        },
      ),
      KohaneActionSheetItem(
        id: 'favorite',
        icon: isFavorite
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        title: isFavorite ? '取消收藏' : '收藏',
        onTap: () {
          unawaited(_toggleFavorite(context: context, song: song));
        },
      ),
      KohaneActionSheetItem(
        id: 'add_to_queue',
        icon: Icons.playlist_play_rounded,
        title: '加入播放队列',
        onTap: () {
          unawaited(_addToQueue(context: context, song: song, source: source));
        },
      ),
      KohaneActionSheetItem(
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
            _showPlaylistSelectionSheet(context: context, songs: [song]),
          );
        },
      ),
      // 💡 复制：二级菜单（歌名 / 歌手 / 歌名+歌手 / 歌词 / 专辑）
      KohaneActionSheetItem(
        id: 'copy',
        icon: Icons.copy_rounded,
        title: '复制',
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF9AA0A6),
        ),
        closeOnTap: false,
        onTap: () {
          unawaited(_showCopySheet(context: context, song: song));
        },
      ),
      // ============================================================
      // Lyrico 外部编辑接入
      //
      // 打开 Lyrico 编辑该歌曲的标签 / 歌词 / 封面。
      // 保存成功后返回会自动刷新音乐库数据。
      // ============================================================
      KohaneActionSheetItem(
        id: 'edit_tags_lyrico',
        icon: Icons.edit_note_rounded,
        title: '编辑标签（Lyrico）',
        onTap: () {
          unawaited(_openLyricoEditor(context: context, song: song));
        },
      ),
      if (source.isFromPlaylist)
        KohaneActionSheetItem(
          id: 'remove_from_playlist',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            unawaited(
              _removeFromPlaylist(context: context, song: song, source: source),
            );
          },
        ),
      if (source.isFromLibrary) ...[
        KohaneActionSheetItem(
          id: 'remove_from_library',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) {
                return;
              }

              unawaited(
                _confirmRemoveFromLibrary(context: context, song: song),
              );
            });
          },
        ),
        KohaneActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除文件',
          isDestructive: true,
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) {
                return;
              }

              unawaited(
                _confirmDeleteLibraryFile(context: context, song: song),
              );
            });
          },
        ),
      ],
    ];

    await KohaneActionSheet.show(
      context: context,
      headerLeading: _buildSongCover(song),
      title: _songTitle(song),
      subtitle: _songArtist(song),
      items: items,
    );
  }

  // ============================================================
  // 批量操作入口（批量编辑模式）
  //
  // 功能与单个歌曲的「三个点」菜单基本一致，
  // 但不支持「编辑标签（Lyrico）」。
  //
  // 内部实现复用同一批业务方法（批量版本），
  // 不单独维护第二套业务逻辑。
  // ============================================================

  static Future<void> showBatch({
    required BuildContext context,
    required List<SongModel> songs,
    required SongSource source,

    /// 任意一个批量操作真正执行后回调。
    ///
    /// 用于区分：
    /// - 点击空白区域关闭弹窗（不回调）
    /// - 点击某个操作项并真正执行（回调）
    VoidCallback? onActionExecuted,
  }) async {
    final items = <KohaneActionSheetItem>[
      KohaneActionSheetItem(
        id: 'play_next',
        icon: Icons.queue_play_next_rounded,
        title: '下一首播放',
        onTap: () {
          onActionExecuted?.call();
          unawaited(
            _playNextSongs(context: context, songs: songs, source: source),
          );
        },
      ),
      KohaneActionSheetItem(
        id: 'favorite',
        icon: Icons.favorite_border_rounded,
        title: '收藏',
        onTap: () {
          onActionExecuted?.call();
          unawaited(_toggleFavorites(context: context, songs: songs));
        },
      ),
      KohaneActionSheetItem(
        id: 'add_to_queue',
        icon: Icons.playlist_play_rounded,
        title: '加入播放队列',
        onTap: () {
          onActionExecuted?.call();
          unawaited(
            _addSongsToQueue(context: context, songs: songs, source: source),
          );
        },
      ),
      KohaneActionSheetItem(
        id: 'add_to_playlist',
        icon: Icons.playlist_add_rounded,
        title: '添加到歌单',
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF9AA0A6),
        ),
        closeOnTap: false,
        onTap: () {
          onActionExecuted?.call();
          unawaited(
            _showPlaylistSelectionSheet(context: context, songs: songs),
          );
        },
      ),
      if (source.isFromPlaylist)
        KohaneActionSheetItem(
          id: 'remove_from_playlist',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            onActionExecuted?.call();
            unawaited(
              _removeSongsFromPlaylist(
                context: context,
                songs: songs,
                source: source,
              ),
            );
          },
        ),
      if (source.isFromLibrary) ...[
        KohaneActionSheetItem(
          id: 'remove_from_library',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) {
                return;
              }

              unawaited(
                _confirmRemoveSongsFromLibrary(
                  context: context,
                  songs: songs,
                ).then((executed) {
                  // 只有用户在确认框里点了「移除」才算真正执行。
                  if (executed) {
                    onActionExecuted?.call();
                  }
                }),
              );
            });
          },
        ),
        KohaneActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除文件',
          isDestructive: true,
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) {
                return;
              }

              unawaited(
                _confirmDeleteSongsFiles(context: context, songs: songs).then((
                  executed,
                ) {
                  // 只有用户在确认框里点了「删除」才算真正执行。
                  if (executed) {
                    onActionExecuted?.call();
                  }
                }),
              );
            });
          },
        ),
      ],
    ];

    await KohaneActionSheet.show(
      context: context,
      headerLeading: _buildBatchHeaderIcon(songs.length),
      title: '批量操作',
      subtitle: '已选 ${songs.length} 首歌曲',
      items: items,
    );
  }
  
  /// 批量操作弹窗的头部图标（替代单首歌曲封面）。
  static Widget _buildBatchHeaderIcon(int count) {
    return Container(
      width: 52.w,
      height: 52.w,
      decoration: BoxDecoration(
        color: const Color(0xFFE8EAF0),
        borderRadius: BorderRadius.circular(12.r),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Center(
            child: Icon(
              Icons.library_music_rounded,
              color: Color(0xFF9AA0A6),
              size: 26,
            ),
          ),
          Positioned(
            right: 3,
            bottom: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF6C5CE7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 收藏
  //
  // 单首方法只是批量方法的薄封装（[song] 转调），
  // 批量与单条跑的是同一份业务代码。
  //
  // 批量语义（复用单条语义）：
  //   全部已收藏 → 全部取消；
  //   否则把未收藏的全部加入（不逐首翻转）。
  // ============================================================

  static Future<void> _toggleFavorite({
    required BuildContext context,
    required SongModel song,
  }) {
    return _toggleFavorites(context: context, songs: [song]);
  }

  static Future<void> _toggleFavorites({
    required BuildContext context,
    required List<SongModel> songs,
  }) async {
    final repository = FavoriteRepository();

    final statuses = await Future.wait(
      songs.map((e) => repository.isFavorite(e.id)),
    );

    final allFavorite = statuses.every((e) => e);

    if (allFavorite) {
      for (final song in songs) {
        await repository.removeFavorite(song.id);
      }
    } else {
      for (var i = 0; i < songs.length; i++) {
        if (!statuses[i]) {
          await repository.addFavorite(songs[i].id);
        }
      }
    }

    if (!context.mounted) {
      return;
    }

    final container = ProviderScope.containerOf(context);

    container.invalidate(favoriteSongsProvider);
    container.invalidate(favoriteCountProvider);

    for (final song in songs) {
      container.invalidate(favoriteStatusProvider(song.id));
    }

    // 单首时保持原有文案不变；批量时提示数量。
    final String message;
    if (songs.length == 1) {
      message = allFavorite ? '已取消收藏' : '已添加到我的收藏';
    } else {
      message = allFavorite
          ? '已取消收藏 ${songs.length} 首歌曲'
          : '已收藏 ${songs.length} 首歌曲';
    }

    KohaneToast.favorite(
      context,
      message,
      added: !allFavorite,
      position: KohaneToastPosition.bottom,
    );
  }

  // ============================================================
  // 下一首播放 / 加入播放队列
  //
  // 批量时按列表顺序逐首调用，与单首逻辑完全一致。
  // ============================================================

  static Future<void> _playNext({
    required BuildContext context,
    required SongModel song,
    required SongSource source,
  }) {
    return _playNextSongs(context: context, songs: [song], source: source);
  }

  static Future<void> _playNextSongs({
    required BuildContext context,
    required List<SongModel> songs,
    required SongSource source,
  }) async {
    final container = ProviderScope.containerOf(context);
    final controller = container.read(playerControllerProvider.notifier);
    final mode = container.read(playModeProvider);
    final hadQueue =
        container.read(playerControllerProvider)?.queue.isNotEmpty ?? false;

    try {
      for (final song in songs) {
        await controller.playNext(songId: song.id, source: source);
      }

      if (!context.mounted) {
        return;
      }

      // 仅在「可能不立刻按下一首生效」时提醒
      if (hadQueue &&
          (mode == PlayMode.singleLoop || mode == PlayMode.shuffle)) {
        final message = mode == PlayMode.singleLoop
            ? '单曲循环中，需手动切歌后生效'
            : '随机模式中，不保证立刻播放';

        KohaneToast.warning(
          context,
          duration: Duration(seconds: 4),
          message,
          position: KohaneToastPosition.bottom,
        );
      } else {
        // 单首时保持原有文案不变；批量时提示数量。
        final message = songs.length == 1
            ? '已加入下一首播放'
            : '已将 ${songs.length} 首歌曲加入下一首播放';

        KohaneToast.success(
          context,
          message,
          position: KohaneToastPosition.bottom,
        );
      }
    } catch (_) {
      if (!context.mounted) {
        return;
      }

      KohaneToast.error(context, '操作失败', position: KohaneToastPosition.bottom);
    }
  }

  static Future<void> _addToQueue({
    required BuildContext context,
    required SongModel song,
    required SongSource source,
  }) {
    return _addSongsToQueue(context: context, songs: [song], source: source);
  }

  static Future<void> _addSongsToQueue({
    required BuildContext context,
    required List<SongModel> songs,
    required SongSource source,
  }) async {
    final container = ProviderScope.containerOf(context);
    final controller = container.read(playerControllerProvider.notifier);

    try {
      for (final song in songs) {
        await controller.addToQueue(songId: song.id, source: source);
      }

      if (!context.mounted) {
        return;
      }

      // 单首时保持原有文案不变；批量时提示数量。
      final message = songs.length == 1
          ? '已加入播放队列'
          : '已将 ${songs.length} 首歌曲加入播放队列';

      KohaneToast.success(
        context,
        message,
        position: KohaneToastPosition.bottom,
      );
    } catch (_) {
      if (!context.mounted) {
        return;
      }

      KohaneToast.error(context, '操作失败', position: KohaneToastPosition.bottom);
    }
  }

  // ============================================================
  // 从歌单移除
  //
  // 批量时循环调用同一 repository 方法。
  // ============================================================

  ///移除歌单中的歌曲
  static Future<void> _removeFromPlaylist({
    required BuildContext context,
    required SongModel song,
    required SongSource source,
  }) {
    return _removeSongsFromPlaylist(
      context: context,
      songs: [song],
      source: source,
    );
  }

  static Future<void> _removeSongsFromPlaylist({
    required BuildContext context,
    required List<SongModel> songs,
    required SongSource source,
  }) async {
    final playlistId = source.id;

    if (playlistId == null || playlistId.isEmpty) {
      return;
    }

    for (final song in songs) {
      await PlaylistRepository.instance.removeSongFromPlaylist(
        playlistId: playlistId,
        songId: song.id,
      );
    }

    if (!context.mounted) {
      return;
    }

    final container = ProviderScope.containerOf(context);

    container.invalidate(playlistsProvider);
    container.invalidate(playlistProvider(playlistId));
    container.invalidate(playlistSongsProvider(playlistId));
    container.invalidate(playlistSongIdsProvider(playlistId));

    // 单首时保持原有文案不变；批量时提示数量。
    final message = songs.length == 1 ? '已从歌单移除' : '已从歌单移除 ${songs.length} 首歌曲';

    KohaneToast.success(context, message, position: KohaneToastPosition.bottom);
  }

  /// 使用 Lyrico 编辑歌曲的标签 / 歌词 / 封面。
  ///
  /// Lyrico 保存成功并返回后，
  /// 自动重新读取该歌曲并刷新相关 Provider。
  static Future<void> _openLyricoEditor({
    required BuildContext context,
    required SongModel song,
  }) async {
    if (!context.mounted) {
      return;
    }

    final result = await LyricoEditorService.instance.openEditor(
      filePath: song.path,
      songId: song.id,
      onReturnRefresh: () {
        unawaited(_refreshSongAfterEdit(context: context, songId: song.id));
      },
    );

    if (!context.mounted) {
      return;
    }

    switch (result) {
      case LyricoEditResult.launched:
        // 已拉起 Lyrico。
        //
        // 不做任何提示，
        // 保存返回后由 onReturnRefresh 统一刷新并提示。
        break;

      case LyricoEditResult.notInstalled:
        KohaneToast.warning(
          context,
          '未安装 Lyrico，请先安装后再编辑标签',
          position: KohaneToastPosition.bottom,
        );

      case LyricoEditResult.error:
        KohaneToast.error(
          context,
          LyricoEditorService.instance.lastError ?? '无法打开 Lyrico',
          position: KohaneToastPosition.bottom,
        );
    }
  }

  /// Lyrico 返回后刷新歌曲数据。
  static Future<void> _refreshSongAfterEdit({
    required BuildContext context,
    required String songId,
  }) async {
    final repository = MusicRepository();

    try {
      await repository.refreshSong(songId);
    } catch (_) {
      if (!context.mounted) {
        return;
      }

      KohaneToast.error(
        context,
        '刷新歌曲信息失败',
        position: KohaneToastPosition.bottom,
      );
      return;
    }

    if (!context.mounted) {
      return;
    }

    _invalidateLibraryProviders(context, songId);

    KohaneToast.success(
      context,
      '歌曲信息已更新',
      position: KohaneToastPosition.bottom,
    );
  }

  // ============================================================
  // 从音乐库移除 / 删除文件
  //
  // 确认框只弹一次（文案带数量），
  // 通过后循环调用同一 repository 方法。
  // ============================================================

  static Future<bool> _confirmRemoveFromLibrary({
    required BuildContext context,
    required SongModel song,
  }) {
    return _confirmRemoveSongsFromLibrary(context: context, songs: [song]);
  }

  static Future<bool> _confirmRemoveSongsFromLibrary({
    required BuildContext context,
    required List<SongModel> songs,
  }) async {
    final subtitle = songs.length == 1
        ? '将移除「${_songTitle(songs.first)}」，并删除封面和关联数据。音频文件会保留。'
        : '将移除选中的 ${songs.length} 首歌曲，并删除封面和关联数据。音频文件会保留。';

    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '从音乐库移除',
      subtitle: subtitle,
      topIcon: Icons.remove_circle_outline_rounded,
      confirmText: '移除',
      isDestructive: true,
    );

    if (!confirmed || !context.mounted) {
      return false;
    }

    final repository = MusicRepository();

    try {
      for (final song in songs) {
        await repository.removeFromLibrary(song);
      }
    } catch (_) {
      if (!context.mounted) {
        return false;
      }

      KohaneToast.error(context, '移除失败', position: KohaneToastPosition.bottom);
      return false;
    }

    if (!context.mounted) {
      return false;
    }

    _invalidateLibraryProvidersForSongs(
      context,
      songs.map((e) => e.id).toList(),
    );

    // 单首时保持原有文案不变；批量时提示数量。
    final message = songs.length == 1
        ? '已从音乐库移除'
        : '已从音乐库移除 ${songs.length} 首歌曲';

    KohaneToast.success(context, message, position: KohaneToastPosition.bottom);

    return true;
  }

  static Future<bool> _confirmDeleteLibraryFile({
    required BuildContext context,
    required SongModel song,
  }) {
    return _confirmDeleteSongsFiles(context: context, songs: [song]);
  }

  static Future<bool> _confirmDeleteSongsFiles({
    required BuildContext context,
    required List<SongModel> songs,
  }) async {
    final subtitle = songs.length == 1
        ? '将删除「${_songTitle(songs.first)}」的音频文件，并移除音乐库记录、封面和关联数据。'
        : '将删除选中的 ${songs.length} 首歌曲的音频文件，并移除音乐库记录、封面和关联数据。';

    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '⚠️ 删除文件',
      subtitle: subtitle,
      topIcon: Icons.delete_outline_rounded,
      confirmText: '删除',
      isDestructive: true,
    );

    if (!confirmed || !context.mounted) {
      return false;
    }

    final repository = MusicRepository();

    /// 删除失败的文件数量。
    var failedFileCount = 0;

    try {
      for (final song in songs) {
        final fileDeleted = await repository.deleteSongFile(song);

        if (!fileDeleted) {
          failedFileCount++;
        }
      }
    } catch (_) {
      if (!context.mounted) {
        return false;
      }

      KohaneToast.error(context, '删除失败', position: KohaneToastPosition.bottom);
      return false;
    }

    if (!context.mounted) {
      return false;
    }

    _invalidateLibraryProvidersForSongs(
      context,
      songs.map((e) => e.id).toList(),
    );

    if (failedFileCount > 0) {
      // 单首时保持原有文案不变；批量时提示数量。
      final message = songs.length == 1
          ? '音乐库已移除，但音频文件删除失败'
          : '音乐库已移除，但有 $failedFileCount 个音频文件删除失败';

      KohaneToast.error(context, message, position: KohaneToastPosition.bottom);
      return true;
    }

    // 单首时保持原有文案不变；批量时提示数量。
    final message = songs.length == 1 ? '已删除文件' : '已删除 ${songs.length} 个文件';

    KohaneToast.success(context, message, position: KohaneToastPosition.bottom);

    return true;
  }

  static void _invalidateLibraryProviders(BuildContext context, String songId) {
    _invalidateLibraryProvidersForSongs(context, [songId]);
  }

  static void _invalidateLibraryProvidersForSongs(
    BuildContext context,
    List<String> songIds,
  ) {
    final container = ProviderScope.containerOf(context);

    container.invalidate(songsProvider);
    container.invalidate(favoriteSongsProvider);
    container.invalidate(favoriteCountProvider);

    for (final songId in songIds) {
      container.invalidate(favoriteStatusProvider(songId));
    }

    container.invalidate(playlistsProvider);
    container.invalidate(playlistProvider);
    container.invalidate(playlistSongsProvider);
    container.invalidate(playlistSongIdsProvider);
  }

  // ============================================================
  // 添加到歌单
  //
  // 批量语义（复用单条语义）：
  //   勾选状态 = 选中的所有歌曲都在歌单里；
  //   点击时：不是全部在里面 → 把缺失的加入；
  //           已全部在里面 → 全部移除。
  // ============================================================

  static Future<void> _showPlaylistSelectionSheet({
    required BuildContext context,
    required List<SongModel> songs,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _PlaylistSelectionSheet(songs: songs);
      },
    );
  }

  // ============================================================
  // 复制（二级菜单，交互参考「添加到歌单」）
  // ============================================================

  static Future<void> _showCopySheet({
    required BuildContext context,
    required SongModel song,
  }) async {
    if (!context.mounted) return;

    final title = _songTitle(song);
    final artist = _songArtist(song);
    final album = song.album?.trim();
    final albumText =
        (album != null && album.isNotEmpty) ? album : '未知专辑';
    final lyricsRaw = song.lyrics?.trim() ?? '';

    await KohaneActionSheet.show(
      context: context,
      headerLeading: _buildSongCover(song),
      title: '复制',
      subtitle: title,
      items: [
        KohaneActionSheetItem(
          id: 'copy_title',
          icon: Icons.title_rounded,
          title: '复制歌名',
          onTap: () {
            unawaited(_copyText(context, title, '已复制歌名'));
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_artist',
          icon: Icons.person_rounded,
          title: '复制歌手',
          onTap: () {
            unawaited(_copyText(context, artist, '已复制歌手'));
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_title_artist',
          icon: Icons.library_music_rounded,
          title: '复制歌名和歌手',
          onTap: () {
            unawaited(
              _copyText(context, '$title - $artist', '已复制歌名和歌手'),
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_lyrics',
          icon: Icons.lyrics_rounded,
          title: '复制歌词',
          onTap: () {
            if (lyricsRaw.isEmpty) {
              if (context.mounted) {
                KohaneToast.warning(
                  context,
                  '暂无歌词',
                  position: KohaneToastPosition.bottom,
                );
              }
              return;
            }
            unawaited(_copyText(context, lyricsRaw, '已复制歌词'));
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_album',
          icon: Icons.album_rounded,
          title: '复制专辑',
          onTap: () {
            unawaited(_copyText(context, albumText, '已复制专辑'));
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_file_name',
          icon: Icons.insert_drive_file_outlined,
          title: '复制歌曲文件名',
          onTap: () {
            // 优先用库里的 fileName；若无后缀则补上 extension
            final name = _songFileName(song);
            unawaited(_copyText(context, name, '已复制文件名'));
          },
        ),
        KohaneActionSheetItem(
          id: 'copy_file_path',
          icon: Icons.folder_outlined,
          title: '复制歌曲路径',
          onTap: () {
            // 绝对路径 + 文件名 + 后缀（即完整 path）
            final path = song.path.trim();
            if (path.isEmpty) {
              if (context.mounted) {
                KohaneToast.warning(
                  context,
                  '暂无文件路径',
                  position: KohaneToastPosition.bottom,
                );
              }
              return;
            }
            unawaited(_copyText(context, path, '已复制路径'));
          },
        ),
      ],
    );
  }

  /// 展示用文件名（含后缀）。
  static String _songFileName(SongModel song) {
    final name = song.fileName.trim();
    if (name.isEmpty) {
      final path = song.path.trim();
      if (path.isEmpty) return '';
      return path.split(RegExp(r'[/\\]')).last;
    }
    final ext = song.extension.trim();
    if (ext.isEmpty) return name;
    final lower = name.toLowerCase();
    final extWithDot = ext.startsWith('.') ? ext : '.$ext';
    if (lower.endsWith(extWithDot.toLowerCase())) return name;
    return '$name$extWithDot';
  }

  static Future<void> _copyText(
    BuildContext context,
    String text,
    String successMessage,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    KohaneToast.success(
      context,
      successMessage,
      position: KohaneToastPosition.bottom,
    );
  }

  static Widget _buildSongCover(SongModel song) {
    final coverPath = song.coverThumbnailPath;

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
  const _PlaylistSelectionSheet({required this.songs});

  /// 要添加的歌曲。
  ///
  /// 单首操作时传 [song]，
  /// 批量操作时传选中的全部歌曲。
  final List<SongModel> songs;

  @override
  State<_PlaylistSelectionSheet> createState() =>
      _PlaylistSelectionSheetState();
}

class _PlaylistSelectionSheetState extends State<_PlaylistSelectionSheet> {
  final FavoriteRepository _favoriteRepository = FavoriteRepository();

  final PlaylistRepository _playlistRepository = PlaylistRepository.instance;

  bool _loading = true;

  /// 保留原有状态。
  ///
  /// 语义：全部歌曲都已收藏。
  bool _favoriteSelected = false;

  List<PlaylistModel> _playlists = const [];

  /// 弹窗打开时，每个项目是否已经存在。
  ///
  /// 用于判断：
  /// - 原本已存在 → 灰色
  /// - 本次新增 → 蓝色
  ///
  /// 语义：选中的所有歌曲都已在里面。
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
    // ============================================================
    // 我的收藏
    //
    // 勾选状态 = 选中的所有歌曲都已收藏。
    // ============================================================

    final favoriteStatuses = await Future.wait(
      widget.songs.map((s) => _favoriteRepository.isFavorite(s.id)),
    );

    final allFavorite = favoriteStatuses.every((v) => v);

    final playlistsFuture = _playlistRepository.getAllPlaylists();

    final playlists = await playlistsFuture;

    if (!mounted) {
      return;
    }

    final selectedKeys = <String>{};
    final initiallySelected = <String, bool>{};

    initiallySelected['favorite'] = allFavorite;

    if (allFavorite) {
      selectedKeys.add('favorite');
    }

    // ============================================================
    // 歌单
    //
    // 勾选状态 = 选中的所有歌曲都在该歌单里。
    // ============================================================

    for (final playlist in playlists) {
      final songIds = await _playlistRepository.getPlaylistSongIds(playlist.id);

      final contains = widget.songs.every((s) => songIds.contains(s.id));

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
      _favoriteSelected = allFavorite;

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
  //
  // 批量语义（复用单条语义）：
  //   全部已收藏 → 全部取消；
  //   否则把未收藏的全部加入。
  // ============================================================

  Future<void> _toggleFavorite() async {
    final isSelected = _selectedKeys.contains('favorite');

    if (isSelected) {
      for (final song in widget.songs) {
        await _favoriteRepository.removeFavorite(song.id);
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedKeys.remove('favorite');
        _favoriteSelected = false;
      });
    } else {
      for (final song in widget.songs) {
        final isFavorite = await _favoriteRepository.isFavorite(song.id);

        if (!isFavorite) {
          await _favoriteRepository.addFavorite(song.id);
        }
      }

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
  //
  // 批量语义（复用单条语义）：
  //   全部歌曲都在歌单里 → 全部移除；
  //   否则把缺失的歌曲加入（已在里面的保持不变）。
  // ============================================================

  Future<void> _togglePlaylist(PlaylistModel playlist) async {
    final isSelected = _selectedKeys.contains(playlist.id);

    if (isSelected) {
      for (final song in widget.songs) {
        await _playlistRepository.removeSongFromPlaylist(
          playlistId: playlist.id,
          songId: song.id,
        );
      }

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
      final songIds = await _playlistRepository.getPlaylistSongIds(playlist.id);

      for (final song in widget.songs) {
        if (!songIds.contains(song.id)) {
          await _playlistRepository.addSongToPlaylist(
            playlistId: playlist.id,
            songId: song.id,
          );
        }
      }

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

    for (final song in widget.songs) {
      container.invalidate(favoriteStatusProvider(song.id));
    }
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    // 单首时保持原有副标题（歌曲名）不变；批量时显示数量。
    final subtitle = widget.songs.length == 1
        ? SongActionSheet._songTitle(widget.songs.first)
        : '已选 ${widget.songs.length} 首歌曲';

    if (_loading) {
      return KohaneActionSheet(
        headerLeading: widget.songs.length == 1
            ? SongActionSheet._buildSongCover(widget.songs.first)
            : SongActionSheet._buildBatchHeaderIcon(widget.songs.length),
        title: '添加到歌单',
        subtitle: subtitle,
        content: Container(
          decoration: BoxDecoration(
            color: context.appColors.cardBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.30,
            child: const Center(child: CircularProgressIndicator()),
          ),
        ),
      );
    }

    final maxHeight = MediaQuery.of(context).size.height * 0.72;

    return KohaneActionSheet(
      headerLeading: widget.songs.length == 1
          ? SongActionSheet._buildSongCover(widget.songs.first)
          : SongActionSheet._buildBatchHeaderIcon(widget.songs.length),
      title: '添加到歌单',
      subtitle: subtitle,
      content: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: context.appColors.cardBg,
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: ScrollablePositionedList.separated(
            /// 内容不足最大高度时，按照实际内容收缩。
            shrinkWrap: true,

            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),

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
        color: isSelected ? const Color(0xFFF5F7FC) : Colors.transparent,
      ),
      child: KohaneActionSheetItemRow(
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
        textColor: isSelected ? const Color(0xFF8A8F94) : Colors.black87,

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

// ============================================================================
// KohaneActionSheetItemRow
// ============================================================================

class KohaneActionSheetItemRow extends StatelessWidget {
  const KohaneActionSheetItemRow({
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Icon(icon, color: iconColor ?? Colors.black87, size: 22),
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
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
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

  factory _PlaylistSelectionItem.favorite({required bool isSelected}) {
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
    final countText = '${playlist.songCount} 首歌曲';
    final description = playlist.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;

    return _PlaylistSelectionItem(
      id: playlist.id,
      title: playlist.name,
      // 如果有歌单描述，拼接在“X 首歌曲”后面
      subtitle: hasDescription ? '$countText · $description' : countText,
      isSelected: isSelected,
      isFavorite: false,
      playlist: playlist,
    );
  }
}
