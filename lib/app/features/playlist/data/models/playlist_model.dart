import 'package:flutter/material.dart';

import '../../../songs/data/models/song_palette.dart';

/// 自定义歌单模型。
class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.name,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
    required this.songCount,
    this.firstSongCoverThumbnailPath,
    this.firstSongPalette,
  });

  final String id;

  final String name;

  final String description;

  final int createdAt;

  final int updatedAt;

  final int songCount;

  /// 歌单中第一首有封面的歌曲缩略图。
  final String? firstSongCoverThumbnailPath;

  /// 第一首有封面歌曲的调色板。
  final SongPalette? firstSongPalette;

  factory PlaylistModel.fromMap(Map<String, dynamic> map) {
    SongPalette? palette;

    final paletteVersion = map['first_song_palette_version'];
    final palettePrimary = map['first_song_palette_primary'];
    final paletteSecondary = map['first_song_palette_secondary'];
    final paletteBackground = map['first_song_palette_background'];
    final paletteMesh1 = map['first_song_palette_mesh_1'];
    final paletteMesh2 = map['first_song_palette_mesh_2'];
    final paletteMesh3 = map['first_song_palette_mesh_3'];
    final paletteMesh4 = map['first_song_palette_mesh_4'];
    final paletteMesh5 = map['first_song_palette_mesh_5'];

    if (paletteVersion is int &&
        palettePrimary is int &&
        paletteSecondary is int &&
        paletteBackground is int &&
        paletteMesh1 is int &&
        paletteMesh2 is int &&
        paletteMesh3 is int &&
        paletteMesh4 is int &&
        paletteMesh5 is int) {
      palette = SongPalette(
        version: paletteVersion,
        primary: Color(palettePrimary),
        secondary: Color(paletteSecondary),
        background: Color(paletteBackground),
        mesh1: Color(paletteMesh1),
        mesh2: Color(paletteMesh2),
        mesh3: Color(paletteMesh3),
        mesh4: Color(paletteMesh4),
        mesh5: Color(paletteMesh5),
      );
    }

    return PlaylistModel(
      id: map['id'] as String,
      name: map['name'] as String,
      description: (map['description'] as String?) ?? '',
      createdAt: map['created_at'] as int,
      updatedAt: map['updated_at'] as int,
      songCount: (map['song_count'] as int?) ?? 0,
      firstSongCoverThumbnailPath:
          map['first_song_cover_thumbnail_path'] as String?,
      firstSongPalette: palette,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
