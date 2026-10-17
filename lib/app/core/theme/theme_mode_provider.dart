import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/settings_database.dart';

/// 外观模式持久化 key（app_settings）。
const String kThemeModeSettingKey = 'theme_mode';

/// 当前主题模式。
///
/// 值：`system` / `light` / `dark`，默认 `system`。
final themeModeProvider =
    AsyncNotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends AsyncNotifier<ThemeMode> {
  static const String defaultValue = 'system';

  @override
  Future<ThemeMode> build() async {
    final raw = await SettingsDatabase().getSetting(kThemeModeSettingKey);
    return _parse(raw);
  }

  Future<void> setMode(ThemeMode mode) async {
    final value = _serialize(mode);
    final db = SettingsDatabase();
    final existing = await db.getSetting(kThemeModeSettingKey);
    if (existing == null) {
      // 旧库可能没有默认行，补插后再更新语义由 setSetting 覆盖。
      await db.setSetting(
        key: kThemeModeSettingKey,
        value: value,
        shortDescription: '外观模式',
        fullDescription:
            '应用亮暗主题：system 跟随系统，light 浅色，dark 深色。',
      );
    } else {
      await db.updateSettingValue(key: kThemeModeSettingKey, value: value);
    }
    state = AsyncData(mode);
  }

  static ThemeMode _parse(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String _serialize(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  /// 设置页展示用文案。
  static String labelOf(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return '浅色';
      case ThemeMode.dark:
        return '深色';
      case ThemeMode.system:
        return '跟随系统';
    }
  }
}
