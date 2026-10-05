import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';

import '../models/song_palette.dart';

/// 歌曲封面取色服务。
///
/// 职责只有一个：
///
/// 封面图片
///   ↓
/// PaletteGenerator
///   ↓
/// SongPalette
///
/// 这里不负责 SQLite。
/// 也不负责保存图片。
class PaletteService {
  const PaletteService();

  /// PaletteGenerator 最大候选颜色数量。
  ///
  /// 注意：
  /// 16 不是最终保存 16 个颜色。
  ///
  /// 它表示取色阶段最多分析/保留 16 个候选颜色，
  /// 然后我们从中提取语义化颜色。
  static const int _maximumColorCount = 16;

  /// 根据封面缩略图生成歌曲调色板。
  ///
  /// [imageBytes] 建议直接使用已经生成的 thumbnail。
  ///
  /// 这样不需要再次处理原始大尺寸封面。
  Future<SongPalette> generate(Uint8List imageBytes) async {
    if (imageBytes.isEmpty) {
      return SongPalette.fallback();
    }

    try {
      final palette = await PaletteGenerator.fromImageProvider(
        MemoryImage(imageBytes),
        maximumColorCount: _maximumColorCount,
      );

      return _buildPalette(palette);
    } catch (_) {
      // 单张图片取色失败不能影响整个音乐库扫描。
      return SongPalette.fallback();
    }
  }

  /// 根据 PaletteGenerator 的结果构造最终调色板。
  SongPalette _buildPalette(PaletteGenerator palette) {
    final dominant = palette.dominantColor?.color;

    final vibrant = palette.vibrantColor?.color;

    final darkVibrant = palette.darkVibrantColor?.color;

    final lightVibrant = palette.lightVibrantColor?.color;

    final muted = palette.mutedColor?.color;

    final darkMuted = palette.darkMutedColor?.color;

    final lightMuted = palette.lightMutedColor?.color;

    // ------------------------------------------------------------
    // 1. UI 主色
    // ------------------------------------------------------------

    final primarySource =
        vibrant ??
        dominant ??
        lightVibrant ??
        muted ??
        darkVibrant ??
        const Color(0xFF9E9E9E);

    final primary = _adjustPrimaryColor(primarySource);

    // ------------------------------------------------------------
    // 2. UI 辅助色
    // ------------------------------------------------------------

    final secondarySource =
        lightVibrant ??
        muted ??
        darkVibrant ??
        lightMuted ??
        dominant ??
        primary;

    final secondary = _adjustSecondaryColor(secondarySource, primary);

    // ------------------------------------------------------------
    // 3. 页面背景
    // ------------------------------------------------------------

    final backgroundSource = darkVibrant ?? darkMuted ?? dominant ?? primary;

    final background = _createBackgroundColor(backgroundSource);

    // ------------------------------------------------------------
    // 4. MeshGradient
    // ------------------------------------------------------------

    final mesh1 = _createMeshColor(
      darkVibrant ?? darkMuted ?? background,
      targetLightness: 0.16,
      saturationFactor: 0.95,
    );

    final mesh2 = _createMeshColor(
      vibrant ?? primary,
      targetLightness: 0.30,
      saturationFactor: 0.90,
    );

    final mesh3 = _createMeshColor(
      lightVibrant ?? secondary,
      targetLightness: 0.40,
      saturationFactor: 0.85,
    );

    final mesh4 = _createMeshColor(
      muted ?? dominant ?? primary,
      targetLightness: 0.24,
      saturationFactor: 0.75,
    );

    final mesh5 = _createMeshColor(
      darkMuted ?? background,
      targetLightness: 0.10,
      saturationFactor: 0.80,
    );

    return SongPalette(
      version: 1,
      primary: primary,
      secondary: secondary,
      background: background,
      mesh1: mesh1,
      mesh2: mesh2,
      mesh3: mesh3,
      mesh4: mesh4,
      mesh5: mesh5,
    );
  }

  /// 调整 UI 主色。
  ///
  /// 目的：
  /// 不直接把极端的 vibrantColor 原样作为 UI 主色。
  Color _adjustPrimaryColor(Color color) {
    final hsl = HSLColor.fromColor(color);

    final saturation = hsl.saturation.clamp(0.30, 0.85).toDouble();

    final lightness = hsl.lightness.clamp(0.35, 0.72).toDouble();

    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  /// 调整 UI 辅助色。
  Color _adjustSecondaryColor(Color color, Color primary) {
    final hsl = HSLColor.fromColor(color);

    final primaryHsl = HSLColor.fromColor(primary);

    double hue = hsl.hue;

    // 如果两个颜色太接近，让辅助色产生一点色相偏移。
    final hueDifference = (hue - primaryHsl.hue).abs();

    if (hueDifference < 15) {
      hue = (hue + 25) % 360;
    }

    final saturation = hsl.saturation.clamp(0.20, 0.75).toDouble();

    final lightness = hsl.lightness.clamp(0.30, 0.68).toDouble();

    return hsl
        .withHue(hue)
        .withSaturation(saturation)
        .withLightness(lightness)
        .toColor();
  }

  /// 创建页面背景色。
  ///
  /// 背景不能直接使用 vibrantColor。
  ///
  /// 否则某些专辑封面会产生非常刺眼的背景。
  Color _createBackgroundColor(Color color) {
    final hsl = HSLColor.fromColor(color);

    final saturation = hsl.saturation.clamp(0.15, 0.65).toDouble();

    final lightness = hsl.lightness.clamp(0.08, 0.22).toDouble();

    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  /// 创建 MeshGradient 使用的颜色。
  ///
  /// MeshGradient 不需要严格遵循 UI 颜色规则，
  /// 但也不能太亮，否则会影响歌词文字阅读。
  Color _createMeshColor(
    Color color, {
    required double targetLightness,
    required double saturationFactor,
  }) {
    final hsl = HSLColor.fromColor(color);

    final saturation = (hsl.saturation * saturationFactor)
        .clamp(0.08, 0.90)
        .toDouble();

    final lightness = targetLightness.clamp(0.05, 0.55).toDouble();

    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }
}
