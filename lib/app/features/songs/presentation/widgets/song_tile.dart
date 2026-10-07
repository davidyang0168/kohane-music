import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';
import 'song_tile_style.dart';

/// 公共歌曲列表 Item。
class SongTile extends StatelessWidget {
  final SongModel song;
  final bool isPlaying;
  final bool isPaused;
  final VoidCallback? onTap;
  final VoidCallback? onMoreTap;
  final IconData? moreIcon;
  final SongTileTheme theme;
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
    final resolvedColors = colors ?? SongTileColors.fromTheme(theme, song);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: resolvedColors.active.withOpacity(0.06),
        highlightColor: resolvedColors.active.withOpacity(0.03),
        child: _buildSongTile(song, colors: resolvedColors),
      ),
    );
  }

  /// 构建单行歌曲 Item。
  Widget _buildSongTile(SongModel song, {required SongTileColors colors}) {
    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;

    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';

    final displayAlbum = song.album;
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;
    final hasPlaybackState = isPlaying || isPaused;

    return Container(
      decoration: BoxDecoration(
        color: hasPlaybackState ? colors.activeBackground : Colors.transparent,
      ),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      child: Row(
        children: [
          // ============================================================
          // 封面
          // ============================================================
          Container(
            width: 48.w,
            height: 48.w,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10.r),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10.r),
              child: (coverPath != null && coverPath.isNotEmpty)
                  ? Image.file(
                      File(coverPath),
                      width: 48.w,
                      height: 48.w,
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
          ),

          SizedBox(width: 12.w),

          // ============================================================
          // 歌曲信息
          // ============================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 歌名
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: hasPlaybackState
                        ? FontWeight.bold
                        : FontWeight.w600,
                    color: hasPlaybackState ? colors.active : colors.title,
                    letterSpacing: -0.2,
                  ),
                ),

                SizedBox(height: 5.h),

                // 标签 + 播放状态 + 歌手 + 专辑
                Row(
                  children: [
                    // 格式标签
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 5.w,
                        vertical: 1.5.h,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tagBackground,
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        song.extension.toUpperCase(),
                        style: TextStyle(
                          fontSize: 9.sp,
                          fontWeight: FontWeight.bold,
                          color: colors.tag,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),

                    SizedBox(width: 6.w),

                    // 播放状态 / 歌手 / 专辑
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

          SizedBox(width: 8.w),

          // ============================================================
          // 更多操作按钮
          // ============================================================
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20.r),
              onTap: onMoreTap,
              child: Padding(
                padding: EdgeInsets.all(6.w),
                child: Icon(
                  moreIcon ?? Icons.more_horiz_rounded,
                  color: colors.moreIcon,
                  size: 20.sp,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建副标题信息
  Widget _buildSecondaryInfo({
    required String displayArtist,
    required String? displayAlbum,
    required SongTileColors colors,
  }) {
    final hasAlbum = displayAlbum != null && displayAlbum.trim().isNotEmpty;

    return ClipRect(
      child: Text.rich(
        TextSpan(
          children: [
            if (isPlaying || isPaused) ...[
              TextSpan(
                text: isPlaying ? '正在播放' : '已暂停',
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.bold,
                  color: colors.playbackState,
                ),
              ),
              TextSpan(
                text: ' · ',
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.bold,
                  color: colors.playbackState,
                ),
              ),
            ],
            TextSpan(
              text: displayArtist,
              style: TextStyle(
                fontSize: 11.sp,
                color: colors.artist,
                fontWeight: FontWeight.w400,
              ),
            ),
            if (hasAlbum) ...[
              TextSpan(
                text: ' · ',
                style: TextStyle(fontSize: 11.sp, color: colors.album),
              ),
              TextSpan(
                text: displayAlbum,
                style: TextStyle(fontSize: 11.sp, color: colors.album),
              ),
            ],
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// 无封面时的占位图
  Widget _buildPlaceholder({
    required Color backgroundColor,
    required Color iconColor,
  }) {
    return Container(
      width: 48.w,
      height: 48.w,
      color: backgroundColor,
      child: Icon(Icons.music_note_rounded, color: iconColor, size: 24.sp),
    );
  }
}
