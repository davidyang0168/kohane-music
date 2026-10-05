import 'package:flutter/material.dart';

import '../../data/models/song_model.dart';

/// SongTile 的视觉主题。
///
/// black    : 黑色文字，适合普通歌曲列表。
/// white    : 白色文字，适合播放列表页 / 深色背景。
/// colorful : 使用歌曲自己的动态调色板。
enum SongTileTheme { black, white, colorful }

/// SongTile 的颜色配置。
///
/// 将 SongTile 所有颜色集中到这里，避免在 SongTile 中出现大量
/// Color? 参数，也方便不同页面复用统一的视觉风格。
class SongTileColors {
  final Color title;
  final Color secondary;
  final Color tag;
  final Color tagBackground;
  final Color active;
  final Color activeBackground;
  final Color icon;
  final Color divider;
  final Color placeholder;
  final Color placeholderIcon;

  const SongTileColors({
    required this.title,
    required this.secondary,
    required this.tag,
    required this.tagBackground,
    required this.active,
    required this.activeBackground,
    required this.icon,
    required this.divider,
    required this.placeholder,
    required this.placeholderIcon,
  });

  /// 黑色歌曲列表。
  ///
  /// 适合白色 / 浅色背景。
  const SongTileColors.black()
    : title = Colors.black87,
      secondary = Colors.black54,
      tag = Colors.black87,
      tagBackground = const Color(0x14000000),
      active = Colors.black87,
      activeBackground = const Color(0x0F000000),
      icon = Colors.black54,
      divider = const Color(0x18000000),
      placeholder = const Color(0x12000000),
      placeholderIcon = Colors.black45;

  /// 白色歌曲列表。
  ///
  /// 适合深色、图片或播放页背景。
  const SongTileColors.white()
    : title = Colors.white,
      secondary = Colors.white70,
      tag = Colors.white,
      tagBackground = const Color(0x1FFFFFFF),
      active = Colors.white,
      activeBackground = const Color(0x1AFFFFFF),
      icon = Colors.white70,
      divider = const Color(0x26FFFFFF),
      placeholder = const Color(0x26FFFFFF),
      placeholderIcon = Colors.white70;

  /// 根据歌曲动态调色板生成颜色。
  factory SongTileColors.colorful(SongModel song) {
    final palette = song.palette;

    final primary = palette.primary;
    final secondary = palette.secondary;

    return SongTileColors(
      title: primary,
      secondary: secondary,
      tag: secondary,
      tagBackground: secondary.withValues(alpha: 0.12),
      active: primary,
      activeBackground: primary.withValues(alpha: 0.12),
      icon: secondary.withValues(alpha: 0.65),
      divider: palette.mesh1.withValues(alpha: 0.18),
      placeholder: palette.background,
      placeholderIcon: secondary,
    );
  }

  /// 根据 SongTileTheme 获取对应颜色。
  factory SongTileColors.fromTheme(SongTileTheme theme, SongModel song) {
    switch (theme) {
      case SongTileTheme.black:
        return const SongTileColors.black();

      case SongTileTheme.white:
        return const SongTileColors.white();

      case SongTileTheme.colorful:
        return SongTileColors.colorful(song);
    }
  }

  /// 根据外部传入的颜色进行覆盖。
  ///
  /// 用于极少数特殊场景。
  SongTileColors copyWith({
    Color? title,
    Color? secondary,
    Color? tag,
    Color? tagBackground,
    Color? active,
    Color? activeBackground,
    Color? icon,
    Color? divider,
    Color? placeholder,
    Color? placeholderIcon,
  }) {
    return SongTileColors(
      title: title ?? this.title,
      secondary: secondary ?? this.secondary,
      tag: tag ?? this.tag,
      tagBackground: tagBackground ?? this.tagBackground,
      active: active ?? this.active,
      activeBackground: activeBackground ?? this.activeBackground,
      icon: icon ?? this.icon,
      divider: divider ?? this.divider,
      placeholder: placeholder ?? this.placeholder,
      placeholderIcon: placeholderIcon ?? this.placeholderIcon,
    );
  }
}
