import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/data/settings_database.dart';
import '../widgets/song_tile_style.dart';

/// 歌曲列表配色：简洁（统一字色）/ 封面色（调色板 + 对比度校正）。
enum SongListStyle {
  /// 统一中性字色，不跟封面色。
  simple,

  /// 使用歌曲封面调色板，并相对列表背景校正对比度。
  colorful,
}

/// 列表页根据配色设置与当前亮度选择 [SongTileTheme]。
///
/// 不用于播放器内队列（播放器仍自行指定 white 等）。
SongTileTheme songTileThemeForListStyle(
  SongListStyle style,
  Brightness brightness,
) {
  switch (style) {
    case SongListStyle.simple:
      return brightness == Brightness.dark
          ? SongTileTheme.white
          : SongTileTheme.black;
    case SongListStyle.colorful:
      return SongTileTheme.colorful;
  }
}

const String kSongListStyleSettingKey = 'song_list_style';

final songListStyleProvider =
    AsyncNotifierProvider<SongListStyleNotifier, SongListStyle>(
      SongListStyleNotifier.new,
    );

class SongListStyleNotifier extends AsyncNotifier<SongListStyle> {
  static const String defaultValue = 'colorful';

  @override
  Future<SongListStyle> build() async {
    final raw = await SettingsDatabase().getSetting(kSongListStyleSettingKey);
    return _parse(raw);
  }

  Future<void> setStyle(SongListStyle style) async {
    final value = _serialize(style);
    final db = SettingsDatabase();
    final existing = await db.getSetting(kSongListStyleSettingKey);
    if (existing == null) {
      await db.setSetting(
        key: kSongListStyleSettingKey,
        value: value,
        shortDescription: '歌曲列表配色',
        fullDescription:
            '歌曲列表文字配色：simple 简洁统一字色；colorful 封面色并相对背景校正对比度。',
      );
    } else {
      await db.updateSettingValue(key: kSongListStyleSettingKey, value: value);
    }
    state = AsyncData(style);
  }

  static SongListStyle _parse(String? raw) {
    switch (raw) {
      case 'simple':
        return SongListStyle.simple;
      case 'colorful':
      default:
        return SongListStyle.colorful;
    }
  }

  static String _serialize(SongListStyle style) {
    switch (style) {
      case SongListStyle.simple:
        return 'simple';
      case SongListStyle.colorful:
        return 'colorful';
    }
  }

  static String labelOf(SongListStyle style) {
    switch (style) {
      case SongListStyle.simple:
        return '简洁';
      case SongListStyle.colorful:
        return '封面色';
    }
  }
}
