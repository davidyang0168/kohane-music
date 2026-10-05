import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';
import 'song_tile_style.dart';

/// 公共歌曲列表 Item。
///
/// 不同页面通过 [theme] 控制视觉风格：
///
/// ```dart
/// // 黑色歌曲列表
/// SongTile(
///   song: song,
///   theme: SongTileTheme.black,
/// );
///
/// // 白色播放列表
/// SongTile(
///   song: song,
///   theme: SongTileTheme.white,
/// );
///
/// // 动态彩色
/// SongTile(
///   song: song,
///   theme: SongTileTheme.colorful,
/// );
/// ```
///
/// 如果需要特殊颜色，可以通过 [colors] 完整覆盖。
class SongTile extends StatelessWidget {
  final SongModel song;

  /// 是否是当前正在播放的歌曲。
  final bool isPlaying;

  /// 点击歌曲。
  final VoidCallback? onTap;

  /// 点击右侧更多按钮。
  final VoidCallback? onMoreTap;

  /// 右侧更多按钮图标。
  final IconData? moreIcon;

  /// SongTile 的视觉主题。
  ///
  /// 默认使用黑色主题。
  final SongTileTheme theme;

  /// 完整的颜色配置。
  ///
  /// 如果传入，则优先于 [theme]。
  final SongTileColors? colors;

  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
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
    // 处理歌曲名称。
    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;

    // 处理歌手。
    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';

    // 专辑。
    final displayAlbum = song.album;

    // 优先使用缩略图，没有缩略图则使用原图。
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    return Container(
      color: isPlaying ? colors.activeBackground : Colors.transparent,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.w),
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
                    width: 52.w,
                    height: 52.w,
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
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: isPlaying ? colors.active : colors.title,
                  ),
                ),

                SizedBox(height: 4.w),

                // ------------------------------------------------------
                // 标签 + 歌手 / 专辑
                // ------------------------------------------------------
                Row(
                  children: [
                    // 音质 / 格式标签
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
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                          color: colors.tag,
                        ),
                      ),
                    ),

                    SizedBox(width: 6.w),

                    // --------------------------------------------------
                    // 正在播放 / 歌手 + 专辑
                    // --------------------------------------------------
                    Expanded(
                      child: Text(
                        isPlaying
                            ? '正在播放 · $displayArtist'
                            : '$displayArtist'
                                  '${(displayAlbum != null && displayAlbum.isNotEmpty) ? " · $displayAlbum" : ""}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: colors.secondary,
                        ),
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
            icon: Icon(moreIcon ?? Icons.more_horiz, color: colors.icon),
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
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
