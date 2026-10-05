import 'package:flutter/material.dart';

/// 一首歌曲对应的颜色主题。
///
/// SQLite 中保存的是 Color 的 ARGB32 整数值。
///
/// 设计上分成两组：
///
/// 1. UI 颜色
///    - primary
///    - secondary
///    - background
///
/// 2. MeshGradient 颜色
///    - mesh1 ~ mesh5
///
/// PaletteGenerator 只是生成阶段使用，
/// App 最终只保存这里定义的语义化颜色。
class SongPalette {
  const SongPalette({
    required this.version,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.mesh1,
    required this.mesh2,
    required this.mesh3,
    required this.mesh4,
    required this.mesh5,
  });

  /// 调色板算法版本。
  ///
  /// 将来修改取色算法时可以递增。
  final int version;

  /// UI 主色。
  final Color primary;

  /// UI 辅助色。
  final Color secondary;

  /// 页面背景色。
  final Color background;

  /// MeshGradient 第 1 个颜色。
  final Color mesh1;

  /// MeshGradient 第 2 个颜色。
  final Color mesh2;

  /// MeshGradient 第 3 个颜色。
  final Color mesh3;

  /// MeshGradient 第 4 个颜色。
  final Color mesh4;

  /// MeshGradient 第 5 个颜色。
  final Color mesh5;

  /// 默认调色板。
  ///
  /// 用于：
  /// - 没有封面的歌曲
  /// - 封面损坏
  /// - 图片无法解析
  /// - 取色失败
  static SongPalette fallback() {
    const background = Color(0xFF151515);
    const primary = Color(0xFF9E9E9E);
    const secondary = Color(0xFF616161);

    return const SongPalette(
      version: 1,
      primary: primary,
      secondary: secondary,
      background: background,
      mesh1: Color(0xFF151515),
      mesh2: Color(0xFF292929),
      mesh3: Color(0xFF3A3A3A),
      mesh4: Color(0xFF202020),
      mesh5: Color(0xFF101010),
    );
  }

  /// 转换成 SQLite Map。
  Map<String, Object?> toMap() {
    return {
      'palette_version': version,
      'palette_primary': primary.toARGB32(),
      'palette_secondary': secondary.toARGB32(),
      'palette_background': background.toARGB32(),
      'palette_mesh_1': mesh1.toARGB32(),
      'palette_mesh_2': mesh2.toARGB32(),
      'palette_mesh_3': mesh3.toARGB32(),
      'palette_mesh_4': mesh4.toARGB32(),
      'palette_mesh_5': mesh5.toARGB32(),
    };
  }

  /// 从 SQLite Map 创建 SongPalette。
  ///
  /// 如果旧数据库还没有这些字段，使用 fallback。
  factory SongPalette.fromMap(Map<String, Object?> map) {
    final version = map['palette_version'];

    final primary = map['palette_primary'];
    final secondary = map['palette_secondary'];
    final background = map['palette_background'];
    final mesh1 = map['palette_mesh_1'];
    final mesh2 = map['palette_mesh_2'];
    final mesh3 = map['palette_mesh_3'];
    final mesh4 = map['palette_mesh_4'];
    final mesh5 = map['palette_mesh_5'];

    if (version is! int ||
        primary is! int ||
        secondary is! int ||
        background is! int ||
        mesh1 is! int ||
        mesh2 is! int ||
        mesh3 is! int ||
        mesh4 is! int ||
        mesh5 is! int) {
      return SongPalette.fallback();
    }

    return SongPalette(
      version: version,
      primary: Color(primary),
      secondary: Color(secondary),
      background: Color(background),
      mesh1: Color(mesh1),
      mesh2: Color(mesh2),
      mesh3: Color(mesh3),
      mesh4: Color(mesh4),
      mesh5: Color(mesh5),
    );
  }

  /// 所有 MeshGradient 颜色。
  List<Color> get meshColors {
    return [mesh1, mesh2, mesh3, mesh4, mesh5];
  }
}
