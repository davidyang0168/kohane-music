import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';
import 'song_tile_style.dart';

///每项歌曲列表
class SongTile extends StatelessWidget {
  final SongModel song;

  /// 来源小字（本地 / 服务器名 / 已失效）。
  final String? sourceBadge;
  final int? index;
  final bool isPlaying;
  final bool isPaused;
  final VoidCallback? onTap;
  final VoidCallback? onMoreTap;
  final IconData? moreIcon;
  final bool isShowMoreIcon;
  final SongTileTheme theme;
  final SongTileColors? colors;

  /// 批量编辑模式：为 true 时左侧序号 / 播放图标替换为复选框。
  final bool showCheckbox;

  /// 批量编辑模式：当前项是否选中。
  final bool isSelected;

  /// 批量编辑模式：复选框变化回调。
  final ValueChanged<bool?>? onCheckboxChanged;

  /// 封面外层 Key，供封面飞行动画读取起点矩形。
  final Key? coverKey;

  /// 不可用（失效 / 服务器离线且无缓存）：灰显。
  final bool isUnavailable;

  const SongTile({
    super.key,
    required this.song,
    this.sourceBadge,
    this.index,
    this.isPlaying = false,
    this.isPaused = false,
    this.onTap,
    this.onMoreTap,
    this.moreIcon,
    this.isShowMoreIcon = true,
    this.theme = SongTileTheme.black,
    this.colors,
    this.showCheckbox = false,
    this.isSelected = false,
    this.onCheckboxChanged,
    this.coverKey,
    this.isUnavailable = false,
  });

  @override
  Widget build(BuildContext context) {
    // colorful 相对当前列表/脚手架背景校正对比度（亮暗主题都可读）。
    final against = Theme.of(context).scaffoldBackgroundColor;
    final resolvedColors =
        colors ??
        SongTileColors.fromTheme(theme, song, againstBackground: against);
    final hasPlaybackState = isPlaying || isPaused;

    // 批量编辑模式下虽然没有「三个点」，
    // 仍保留合适的右侧 padding，
    // 避免歌曲文字顶到列表右边缘。
    final paddingRight = isShowMoreIcon ? 16.w : 12.w;

    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: resolvedColors.active.withOpacity(0.06),
        highlightColor: resolvedColors.active.withOpacity(0.03),
        child: Container(
          decoration: BoxDecoration(
            color: hasPlaybackState
                ? resolvedColors.activeBackground
                : Colors.transparent,
          ),

          padding: EdgeInsets.only(
            left: 6.w,
            right: paddingRight,
            top: 16.w,
            bottom: 16.w,
          ),
          child: Row(
            children: [
              // 1. 左侧：批量编辑模式显示复选框，否则显示数字序号 / 播放动画图标
              if (showCheckbox) ...[
                SizedBox(
                  width: 28.w,
                  child: Center(
                    child: SizedBox(
                      width: 22.w,
                      height: 22.w,
                      child: Checkbox(
                        value: isSelected,
                        onChanged: onCheckboxChanged,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        activeColor: resolvedColors.active,
                        checkColor: Colors.white,
                        side: BorderSide(
                          color: resolvedColors.secondary.withValues(
                            alpha: 0.5,
                          ),
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5.r),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 6.w),
              ] else if (index != null) ...[
                SizedBox(
                  width: 28.w,
                  child: Center(
                    child: hasPlaybackState
                        ? Icon(
                            isPlaying
                                ? Icons.volume_up_rounded
                                : Icons.pause_rounded,
                            size: 28.sp,
                            color: isPlaying
                                ? resolvedColors.secondary
                                : resolvedColors.playbackState,
                          )
                        : Text(
                            '${index! + 1}'.padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              color: resolvedColors.secondary.withValues(
                                alpha: 0.35,
                              ),
                            ),
                          ),
                  ),
                ),
                SizedBox(width: 6.w),
              ],

              // 2. 封面图片
              _buildCover(resolvedColors),

              SizedBox(width: 12.w),

              // 3. 歌曲信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 歌名
                    Text(
                      (song.title != null && song.title!.trim().isNotEmpty)
                          ? song.title!
                          : song.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: hasPlaybackState
                            ? resolvedColors.active
                            : resolvedColors.title,
                      ),
                    ),

                    SizedBox(height: 3.h),

                    // 副标题 (来源标识 + 歌手 + 专辑；原 extension 标签位)
                    Row(
                      children: [
                        if (_resolvedSourceLabel.isNotEmpty) ...[
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 4.w,
                              vertical: 1.h,
                            ),
                            decoration: BoxDecoration(
                              color: resolvedColors.tagBackground,
                              borderRadius: BorderRadius.circular(4.r),
                            ),
                            child: Text(
                              _resolvedSourceLabel,
                              style: TextStyle(
                                fontSize: 8.5.sp,
                                fontWeight: FontWeight.bold,
                                color: resolvedColors.tag,
                                letterSpacing: 0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SizedBox(width: 6.w),
                        ],
                        Expanded(child: _buildSecondaryInfo(resolvedColors)),
                      ],
                    ),
                  ],
                ),
              ),

              if (isShowMoreIcon) SizedBox(width: 8.w),

              // 4. 更多按钮
              if (isShowMoreIcon)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20.r),
                    onTap: onMoreTap,
                    child: Padding(
                      padding: EdgeInsets.all(6.w),
                      child: Icon(
                        moreIcon ?? Icons.more_vert_rounded,
                        color: resolvedColors.moreIcon,
                        size: 20.sp,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (isUnavailable || song.isMissingFromLibrary) {
      return Opacity(opacity: 0.42, child: tile);
    }
    return tile;
  }

  /// 标签位显示来源；未传 [sourceBadge] 时按 song 推断。
  String get _resolvedSourceLabel {
    final b = sourceBadge?.trim();
    if (b != null && b.isNotEmpty) return b;
    if (song.isMissingFromLibrary) return '已失效';
    if (song.isLocalSource) return '本地';
    if (song.isOpenListSource) return 'OpenList';
    return '';
  }

  Widget _buildCover(SongTileColors colors) {
    final coverPath = song.coverThumbnailPath;

    // coverKey 挂在封面外层，供列表点击后封面飞到中央圆盘读取起点。
    return KeyedSubtree(
      key: coverKey,
      child: Container(
        width: 40.w,
        height: 40.w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12.r),
          color: colors.placeholder,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12.r),
          child: (coverPath != null && coverPath.isNotEmpty)
              ? Image.file(
                  File(coverPath),
                  key: ValueKey<String>(coverPath),
                  width: 48.w,
                  height: 48.w,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) =>
                      _buildPlaceholderIcon(colors),
                )
              : _buildPlaceholderIcon(colors),
        ),
      ),
    );
  }

  Widget _buildPlaceholderIcon(SongTileColors colors) {
    return Center(
      child: Icon(
        Icons.music_note_rounded,
        color: colors.placeholderIcon,
        size: 22.sp,
      ),
    );
  }

  Widget _buildSecondaryInfo(SongTileColors colors) {
    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';
    final displayAlbum = song.album;
    final hasAlbum = displayAlbum != null && displayAlbum.trim().isNotEmpty;

    return Text.rich(
      TextSpan(
        children: [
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
    );
  }
}
