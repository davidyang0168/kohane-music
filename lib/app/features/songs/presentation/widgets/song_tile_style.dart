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
  /// 歌曲标题颜色。
  final Color title;

  /// 兼容旧代码的次要颜色。
  ///
  /// 新的 SongTile 已经分别使用：
  /// artist / album / playbackState。
  final Color secondary;

  /// 格式标签文字颜色。
  final Color tag;

  /// 格式标签背景颜色。
  final Color tagBackground;

  /// 当前歌曲标题颜色。
  final Color active;

  /// 当前歌曲背景颜色。
  final Color activeBackground;

  /// 播放状态颜色。
  final Color playbackState;

  /// 歌手颜色。
  final Color artist;

  /// 专辑颜色。
  final Color album;

  /// 右侧更多按钮颜色。
  final Color moreIcon;

  /// 兼容旧代码的图标颜色。
  final Color icon;

  /// 分割线颜色。
  final Color divider;

  /// 封面占位背景颜色。
  final Color placeholder;

  /// 封面占位图标颜色。
  final Color placeholderIcon;

  const SongTileColors({
    required this.title,
    required this.secondary,
    required this.tag,
    required this.tagBackground,
    required this.active,
    required this.activeBackground,
    required this.playbackState,
    required this.artist,
    required this.album,
    required this.moreIcon,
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
      playbackState = Colors.black87,
      artist = Colors.black54,
      album = Colors.black45,
      moreIcon = Colors.black54,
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
      playbackState = Colors.white,
      artist = Colors.white70,
      album = Colors.white54,
      moreIcon = Colors.white70,
      icon = Colors.white70,
      divider = const Color(0x26FFFFFF),
      placeholder = const Color(0x26FFFFFF),
      placeholderIcon = Colors.white70;

  /// 根据歌曲动态调色板生成颜色。
  ///
  /// [againstBackground] 为列表页面背景；相对该底色做明度校正，
  /// 保证标题在亮/暗主题下都有足够对比度，同时尽量保留色相。
  factory SongTileColors.colorful(
    SongModel song, {
    Color againstBackground = const Color(0xFFF7F9FC),
  }) {
    final palette = song.palette;

    final primary = _ensureContrast(palette.primary, againstBackground);
    final secondary = _ensureContrast(
      palette.secondary,
      againstBackground,
      minRatio: 3.0,
    );
    final mesh = _ensureContrast(
      palette.mesh1,
      againstBackground,
      minRatio: 2.5,
    );

    return SongTileColors(
      title: primary,
      secondary: secondary,

      // 格式标签
      tag: secondary,
      tagBackground: secondary.withValues(alpha: 0.28),

      // 当前歌曲
      active: primary,
      activeBackground: primary.withValues(alpha: 0.14),

      // 播放状态
      playbackState: primary,

      // 歌手
      artist: secondary.withValues(alpha: 0.85),

      // 专辑
      album: mesh.withValues(alpha: 0.8),

      // 右侧三个点
      moreIcon: secondary.withValues(alpha: 0.75),

      // 兼容旧字段
      icon: secondary.withValues(alpha: 0.75),

      divider: mesh.withValues(alpha: 0.22),
      placeholder: palette.background,
      placeholderIcon: secondary,
    );
  }

  /// 根据 SongTileTheme 获取对应颜色。
  ///
  /// [againstBackground] 仅对 [SongTileTheme.colorful] 生效。
  factory SongTileColors.fromTheme(
    SongTileTheme theme,
    SongModel song, {
    Color? againstBackground,
  }) {
    switch (theme) {
      case SongTileTheme.black:
        return const SongTileColors.black();

      case SongTileTheme.white:
        return const SongTileColors.white();

      case SongTileTheme.colorful:
        return SongTileColors.colorful(
          song,
          againstBackground: againstBackground ?? const Color(0xFFF7F9FC),
        );
    }
  }

  /// 相对背景保证对比度：保持色相，只调明度。
  static Color _ensureContrast(
    Color foreground,
    Color background, {
    double minRatio = 4.0,
  }) {
    if (_contrastRatio(foreground, background) >= minRatio) {
      return foreground;
    }

    final bgLum = background.computeLuminance();
    final hsl = HSLColor.fromColor(foreground);
    var lightness = hsl.lightness;
    // 深底抬亮，浅底压暗。
    final step = bgLum < 0.45 ? 0.04 : -0.04;

    for (var i = 0; i < 24; i++) {
      lightness = (lightness + step).clamp(0.0, 1.0);
      final candidate = hsl.withLightness(lightness).toColor();
      if (_contrastRatio(candidate, background) >= minRatio) {
        return candidate;
      }
    }

    // 仍不够则回退到高对比中性色（尽量少用，避免完全丢掉彩色）。
    return bgLum < 0.45 ? Colors.white : Colors.black87;
  }

  static double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = l1 > l2 ? l1 : l2;
    final darker = l1 > l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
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
    Color? playbackState,
    Color? artist,
    Color? album,
    Color? moreIcon,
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
      playbackState: playbackState ?? this.playbackState,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      moreIcon: moreIcon ?? this.moreIcon,
      icon: icon ?? this.icon,
      divider: divider ?? this.divider,
      placeholder: placeholder ?? this.placeholder,
      placeholderIcon: placeholderIcon ?? this.placeholderIcon,
    );
  }
}
