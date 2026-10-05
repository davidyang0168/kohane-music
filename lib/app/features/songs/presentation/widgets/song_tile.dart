import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';

class SongTile extends StatelessWidget {
  final SongModel song;
  final bool isPlaying;
  final VoidCallback? onTap; // 点击回调

  /// 右侧更多操作按钮点击回调。
  final VoidCallback? onMoreTap;

  /// 右侧更多操作按钮图标。
  ///
  /// 如果不传，则默认使用 Icons.more_horiz。
  final IconData? moreIcon;

  /// 播放状态下的主题颜色。
  ///
  /// 如果不传，则使用 song.palette.primary。
  final Color? activeColor;

  /// 播放状态下的背景颜色。
  ///
  /// 如果不传，则使用 activeColor 的透明版本。
  final Color? activeBackgroundColor;

  /// 音质/格式标签文字颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? tagColor;

  /// 音质/格式标签背景颜色。
  ///
  /// 如果不传，则使用 tagColor 的透明版本。
  final Color? tagBackgroundColor;

  /// 歌手 / 专辑等辅助文字颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? secondaryTextColor;

  /// 歌曲之间的分割线颜色。
  ///
  /// 如果不传，则使用 song.palette.mesh1。
  final Color? dividerColor;

  /// 右侧更多操作按钮颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? iconColor;

  /// 无封面时的占位背景颜色。
  ///
  /// 如果不传，则使用 song.palette.background。
  final Color? placeholderColor;

  /// 无封面时的音乐图标颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? placeholderIconColor;

  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
    this.onTap,
    this.onMoreTap,
    this.moreIcon,
    this.activeColor,
    this.activeBackgroundColor,
    this.tagColor,
    this.tagBackgroundColor,
    this.secondaryTextColor,
    this.dividerColor,
    this.iconColor,
    this.placeholderColor,
    this.placeholderIconColor,
  });

  @override
  Widget build(BuildContext context) {
    // 当前歌曲自己的动态调色板。
    final palette = song.palette;

    // 如果外部传入颜色，则优先使用外部颜色。
    // 没有传入时，直接使用当前歌曲的 palette。
    final resolvedActiveColor = activeColor ?? palette.primary;

    final resolvedActiveBackgroundColor =
        activeBackgroundColor ?? resolvedActiveColor.withValues(alpha: 0.12);

    final resolvedTagColor = tagColor ?? palette.secondary;

    final resolvedTagBackgroundColor =
        tagBackgroundColor ?? resolvedTagColor.withValues(alpha: 0.12);

    final resolvedSecondaryTextColor = secondaryTextColor ?? palette.secondary;

    final resolvedDividerColor =
        dividerColor ?? palette.mesh1.withValues(alpha: 0.18);

    final resolvedIconColor =
        iconColor ?? palette.secondary.withValues(alpha: 0.65);

    final resolvedPlaceholderColor = placeholderColor ?? palette.background;

    final resolvedPlaceholderIconColor =
        placeholderIconColor ?? palette.secondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque, // 确保空白区域也能触发点击
      child: _buildSongTile(
        song,
        activeColor: resolvedActiveColor,
        activeBackgroundColor: resolvedActiveBackgroundColor,
        tagColor: resolvedTagColor,
        tagBackgroundColor: resolvedTagBackgroundColor,
        secondaryTextColor: resolvedSecondaryTextColor,
        dividerColor: resolvedDividerColor,
        iconColor: resolvedIconColor,
        placeholderColor: resolvedPlaceholderColor,
        placeholderIconColor: resolvedPlaceholderIconColor,
      ),
    );
  }

  // 构建单行歌曲 Item
  Widget _buildSongTile(
    SongModel song, {
    required Color activeColor,
    required Color activeBackgroundColor,
    required Color tagColor,
    required Color tagBackgroundColor,
    required Color secondaryTextColor,
    required Color dividerColor,
    required Color iconColor,
    required Color placeholderColor,
    required Color placeholderIconColor,
  }) {
    // 处理可空字段的默认展示逻辑
    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;
    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';
    final displayAlbum = song.album;

    // 优先取缩略图路径，无缩略图取原图路径
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    return Container(
      color: isPlaying ? activeBackgroundColor : Colors.transparent,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.w),
      child: Row(
        children: [
          // 封面图片 / 占位图
          ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: (coverPath != null && coverPath.isNotEmpty)
                ? Image.file(
                    File(coverPath),
                    width: 52.w,
                    height: 52.w,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildPlaceholder(
                          backgroundColor: placeholderColor,
                          iconColor: placeholderIconColor,
                        ),
                  )
                : _buildPlaceholder(
                    backgroundColor: placeholderColor,
                    iconColor: placeholderIconColor,
                  ),
          ),
          SizedBox(width: 12.w),

          // 歌曲信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 歌名
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: isPlaying ? activeColor : Colors.black87,
                  ),
                ),
                SizedBox(height: 4.w),

                // 标签 + 歌手/专辑
                Row(
                  children: [
                    // 音质/格式标签 (采用文件后缀展示)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4.w,
                        vertical: 1.w,
                      ),
                      decoration: BoxDecoration(
                        color: isPlaying
                            ? tagBackgroundColor
                            : tagColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        song.extension.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                          color: isPlaying ? tagColor : tagColor,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),

                    // 正在播放提示 或 歌手/专辑信息
                    Expanded(
                      child: Text(
                        isPlaying
                            ? '正在播放 · $displayArtist'
                            : '$displayArtist${(displayAlbum != null && displayAlbum.isNotEmpty) ? " · $displayAlbum" : ""}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: isPlaying
                              ? secondaryTextColor.withValues(alpha: 0.8)
                              : secondaryTextColor.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 右侧更多操作按钮 "..."
          IconButton(
            onPressed: onMoreTap,
            icon: Icon(moreIcon ?? Icons.more_horiz, color: iconColor),
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  // 默认封面占位图 (无封面时显示)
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
