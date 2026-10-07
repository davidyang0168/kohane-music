import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';
import 'song_tile_style.dart';

/// 公共歌曲列表 Item。
///
/// 不同页面通过 [theme] 控制视觉风格：
///
/// black    : 黑色文字，适合普通歌曲列表。
/// white    : 白色文字，适合播放列表页 / 深色背景。
/// colorful : 使用歌曲自己的动态调色板。
///
/// 当前歌曲可以进一步区分：
///
/// isPlaying = true
///   正在播放
///
/// isPaused = true
///   当前歌曲，但已经暂停
class SongTile extends StatelessWidget {
  final SongModel song;

  /// 是否是当前正在播放的歌曲。
  final bool isPlaying;

  /// 是否是当前歌曲，但处于暂停状态。
  final bool isPaused;

  /// 点击歌曲。
  final VoidCallback? onTap;

  /// 点击右侧更多按钮。
  final VoidCallback? onMoreTap;

  /// 右侧更多按钮图标。
  final IconData? moreIcon;

  /// SongTile 的视觉主题。
  final SongTileTheme theme;

  /// 完整的颜色配置。
  ///
  /// 如果传入，则优先于 [theme]。
  final SongTileColors? colors;

  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
    this.isPaused = false,
    this.onTap,
    this.onMoreTap,
    this.moreIcon,
    this.theme = SongTileTheme.black,
    this.colors,
  });

  @override
  Widget build(BuildContext context) {
    // 如果外部提供完整 colors，则直接使用。
    // 否则根据 theme 自动生成颜色。
    final resolvedColors = colors ?? SongTileColors.fromTheme(theme, song);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: _buildSongTile(song, colors: resolvedColors),
    );
  }

  /// 构建单行歌曲 Item。
  Widget _buildSongTile(SongModel song, {required SongTileColors colors}) {
    // ------------------------------------------------------------
    // 歌曲名称
    // ------------------------------------------------------------

    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;

    // ------------------------------------------------------------
    // 歌手
    // ------------------------------------------------------------

    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';

    // ------------------------------------------------------------
    // 专辑
    // ------------------------------------------------------------

    final displayAlbum = song.album;

    // ------------------------------------------------------------
    // 封面
    // ------------------------------------------------------------

    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    // 当前歌曲是否处于某种播放状态。
    final hasPlaybackState = isPlaying || isPaused;

    return Container(
      color: hasPlaybackState ? colors.activeBackground : Colors.transparent,
      padding: EdgeInsets.only(left: 16.w, top: 8.w, bottom: 8.w, right: 6.w),
      child: Row(
        children: [
          // ============================================================
          // 封面
          // ============================================================
          ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: (coverPath != null && coverPath.isNotEmpty)
                ? Image.file(
                    File(coverPath),
                    width: 46.w,
                    height: 46.w,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return _buildPlaceholder(
                        backgroundColor: colors.placeholder,
                        iconColor: colors.placeholderIcon,
                      );
                    },
                  )
                : _buildPlaceholder(
                    backgroundColor: colors.placeholder,
                    iconColor: colors.placeholderIcon,
                  ),
          ),

          SizedBox(width: 12.w),

          // ============================================================
          // 歌曲信息
          // ============================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ------------------------------------------------------
                // 歌名
                // ------------------------------------------------------
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: hasPlaybackState ? colors.active : colors.title,
                  ),
                ),

                SizedBox(height: 8.w),

                // ------------------------------------------------------
                // 标签 + 播放状态 + 歌手 + 专辑
                // ------------------------------------------------------
                Row(
                  children: [
                    // --------------------------------------------------
                    // 格式标签
                    // --------------------------------------------------
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4.w,
                        vertical: 1.w,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tagBackground,
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        song.extension.toUpperCase(),
                        style: TextStyle(
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w600,
                          color: colors.tag,
                        ),
                      ),
                    ),

                    SizedBox(width: 6.w),

                    // --------------------------------------------------
                    // 播放状态 / 歌手 / 专辑
                    // --------------------------------------------------
                    Expanded(
                      child: _buildSecondaryInfo(
                        displayArtist: displayArtist,
                        displayAlbum: displayAlbum,
                        colors: colors,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ============================================================
          // 更多操作
          // ============================================================
          IconButton(
            onPressed: onMoreTap,
            icon: Icon(moreIcon ?? Icons.more_horiz, color: colors.moreIcon),
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  /// 构建：
  ///
  /// 播放状态
  /// 歌手
  /// 专辑
  ///
  /// 三者分别使用不同颜色。
  Widget _buildSecondaryInfo({
    required String displayArtist,
    required String? displayAlbum,
    required SongTileColors colors,
  }) {
    final hasAlbum = displayAlbum != null && displayAlbum.isNotEmpty;

    return ClipRect(
      child: Text.rich(
        TextSpan(
          children: [
            // ------------------------------------------------------------
            // 播放状态
            // ------------------------------------------------------------
            if (isPlaying || isPaused) ...[
              TextSpan(
                text: isPlaying ? '正在播放' : '已暂停',
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: colors.playbackState,
                ),
              ),

              TextSpan(
                text: ' · ',
                style: TextStyle(fontSize: 12.sp, color: colors.playbackState),
              ),
            ],

            // ------------------------------------------------------------
            // 歌手
            // ------------------------------------------------------------
            TextSpan(
              text: displayArtist,
              style: TextStyle(fontSize: 10.sp, color: colors.artist),
            ),

            // ------------------------------------------------------------
            // 专辑
            // ------------------------------------------------------------
            if (hasAlbum) ...[
              TextSpan(
                text: ' · ',
                style: TextStyle(fontSize: 10.sp, color: colors.album),
              ),
              TextSpan(
                text: displayAlbum,
                style: TextStyle(fontSize: 10.sp, color: colors.album),
              ),
            ],
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// 无封面时的占位图。
  Widget _buildPlaceholder({
    required Color backgroundColor,
    required Color iconColor,
  }) {
    return Container(
      width: 52.w,
      height: 52.w,
      color: backgroundColor,
      child: Icon(Icons.music_note, color: iconColor, size: 28.sp),
    );
  }
}
