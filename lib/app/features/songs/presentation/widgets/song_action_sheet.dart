import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_action_sheet_item.dart';
import '../../data/models/song_model.dart';
import '../../../player/models/playback_source.dart';

/// 歌曲更多操作菜单。
///
/// 当前只负责前端 UI。
///
/// 后续接入后端时，只需要把各个操作对应的回调接出去，
/// 不需要重新修改 ActionSheet 的 UI。
class SongActionSheet {
  SongActionSheet._();

  /// 显示歌曲操作菜单。
  ///
  /// [sourceType]
  /// 用于区分：
  /// - 音乐库
  /// - 歌单
  ///
  /// 当前仅实现这两种来源的 UI。
  static Future<void> show({
    required BuildContext context,
    required SongModel song,
    required PlaybackSourceType sourceType,
  }) async {
    final isPlaylist = sourceType == PlaybackSourceType.playlist;
    final isLibrary = sourceType == PlaybackSourceType.library;

    // 当前需求只处理：
    // 1. 歌单
    // 2. 音乐库
    //
    // 其他来源暂时不显示操作菜单。
    if (!isPlaylist && !isLibrary) {
      return;
    }

    final items = <ActionSheetItem>[
      ActionSheetItem(
        id: 'play_next',
        icon: Icons.queue_play_next_rounded,
        title: '下一首播放',
        onTap: () {
          // UI-only：暂不处理后端逻辑。
        },
      ),

      ActionSheetItem(
        id: 'favorite',
        icon: Icons.favorite_border_rounded,
        title: '收藏',
        onTap: () {
          // UI-only：暂不处理后端逻辑。
        },
      ),

      ActionSheetItem(
        id: 'add_to_queue',
        icon: Icons.playlist_play_rounded,
        title: '加入播放队列',
        onTap: () {
          // UI-only：暂不处理后端逻辑。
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
        onTap: () {
          // 第一层关闭后，再打开第二层。
          _showPlaylistSelectionSheet(context: context, song: song);
        },
      ),

      if (isPlaylist)
        ActionSheetItem(
          id: 'remove_from_playlist',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            // UI-only：暂不处理后端逻辑。
          },
        ),

      if (isLibrary) ...[
        ActionSheetItem(
          id: 'remove_from_library',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除',
          isDestructive: true,
          onTap: () {
            // UI-only：暂不处理后端逻辑。
          },
        ),

        ActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除文件',
          isDestructive: true,
          onTap: () {
            // UI-only：暂不处理后端逻辑。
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
