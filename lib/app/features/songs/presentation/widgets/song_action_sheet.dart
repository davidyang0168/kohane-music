import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_action_sheet_item.dart';
import '../../../../core/widget/kohane_toast.dart';
import '../../../favorite/data/repositories/favorite_repository.dart';
import '../../../favorite/presentation/providers/favorite_provider.dart';
import '../../data/models/song_model.dart';
import '../../../player/models/playback_source.dart';

/// 歌曲更多操作菜单。
///
/// 支持：
/// - 音乐库
/// - 歌单
/// - 我的收藏
///
/// 收藏逻辑统一由 favorite 模块负责。
class SongActionSheet {
  SongActionSheet._();

  /// 显示歌曲操作菜单。
  static Future<void> show({
    required BuildContext context,
    required SongModel song,
    required PlaybackSourceType sourceType,
  }) async {
    final isPlaylist = sourceType == PlaybackSourceType.playlist;
    final isLibrary = sourceType == PlaybackSourceType.library;
    final isFavoritePage = sourceType == PlaybackSourceType.favorites;

    // 当前支持：
    // 1. 音乐库
    // 2. 歌单
    // 3. 我的收藏
    if (!isPlaylist && !isLibrary && !isFavoritePage) {
      return;
    }

    // ============================================================
    // 查询当前收藏状态
    // ============================================================

    final favoriteRepository = FavoriteRepository();

    final isFavorite = await favoriteRepository.isFavorite(song.id);

    final items = <ActionSheetItem>[
      // ============================================================
      // 下一首播放
      // ============================================================
      ActionSheetItem(
        id: 'play_next',
        icon: Icons.queue_play_next_rounded,
        title: '下一首播放',
        onTap: () {
          // UI-only：播放队列功能暂不处理。
        },
      ),

      // ============================================================
      // 收藏
      // ============================================================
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

      // ============================================================
      // 加入播放队列
      // ============================================================
      ActionSheetItem(
        id: 'add_to_queue',
        icon: Icons.playlist_play_rounded,
        title: '加入播放队列',
        onTap: () {
          // UI-only：播放队列功能暂不处理。
        },
      ),

      // ============================================================
      // 添加到歌单
      // ============================================================
      ActionSheetItem(
        id: 'add_to_playlist',
        icon: Icons.playlist_add_rounded,
        title: '添加到歌单',
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF9AA0A6),
        ),
        onTap: () {
          _showPlaylistSelectionSheet(context: context, song: song);
        },
      ),

      // ============================================================
      // 歌单：移除
      // ============================================================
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

      // ============================================================
      // 音乐库：移除 + 删除文件
      // ============================================================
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

      // ============================================================
      // 收藏页面
      //
      // 收藏页面不显示“移除”。
      // 点击收藏按钮本身就是取消收藏。
      // ============================================================
    ];

    await CustomActionSheet.show(
      context: context,
      headerLeading: _buildSongCover(song),
      title: _songTitle(song),
      subtitle: _songArtist(song),
      items: items,
    );
  }

  /// 收藏 / 取消收藏。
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

    // ============================================================
    // 刷新收藏相关 Provider
    // ============================================================

    final container = ProviderScope.containerOf(context);

    container.invalidate(favoriteSongsProvider);
    container.invalidate(favoriteCountProvider);
    container.invalidate(favoriteStatusProvider(song.id));

    // ============================================================
    // 显示操作结果
    // ============================================================

    KohaneToast.favorite(
      context,
      isFavorite ? '已取消收藏' : '已添加到我的收藏',
      added: !isFavorite,
      position: KohaneToastPosition.bottom,
    );
  }

  /// 第二层：选择添加到哪个歌单。
  ///
  /// 当前为纯 UI 模拟数据。
  static Future<void> _showPlaylistSelectionSheet({
    required BuildContext context,
    required SongModel song,
  }) async {
    const mockPlaylists = <String>['我喜欢的音乐', '通勤歌单', '夜晚循环', '运动歌单', '收藏精选'];

    final items = mockPlaylists.map((playlistName) {
      return ActionSheetItem(
        id: playlistName,
        icon: Icons.queue_music_rounded,
        title: playlistName,
        onTap: () {
          // UI-only：暂不处理添加歌曲。
        },
      );
    }).toList();

    await CustomActionSheet.show(
      context: context,
      headerLeading: _buildSongCover(song),
      title: '添加到歌单',
      subtitle: _songTitle(song),
      items: items,
    );
  }

  /// 歌曲封面。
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

  /// 歌曲标题。
  static String _songTitle(SongModel song) {
    final title = song.title?.trim();

    if (title != null && title.isNotEmpty) {
      return title;
    }

    return song.fileName;
  }

  /// 歌手。
  static String _songArtist(SongModel song) {
    final artist = song.artist?.trim();

    if (artist != null && artist.isNotEmpty) {
      return artist;
    }

    return '未知歌手';
  }
}
