import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/settings_database.dart';

/// 隐藏系统状态栏持久化 key（app_settings）。
const String kHideStatusBarSettingKey = 'hide_status_bar';

/// 是否隐藏系统状态栏。
///
/// 默认 `true`（隐藏）。开启后全应用隐藏状态栏，
/// 并每 2 秒重放一次隐藏命令（用户下滑唤出后会再藏）。
final hideStatusBarProvider =
    AsyncNotifierProvider<HideStatusBarNotifier, bool>(
      HideStatusBarNotifier.new,
    );

class HideStatusBarNotifier extends AsyncNotifier<bool> {
  /// 用户手动唤出状态栏后，再次隐藏的间隔。
  static const Duration keepHiddenInterval = Duration(seconds: 2);

  Timer? _keepHiddenTimer;

  @override
  Future<bool> build() async {
    ref.onDispose(() {
      _keepHiddenTimer?.cancel();
      _keepHiddenTimer = null;
    });

    final raw = await SettingsDatabase().getSetting(kHideStatusBarSettingKey);
    final enabled = _parse(raw);
    // 加载完成后立即同步系统栏。
    _syncSystemUi(enabled);
    return enabled;
  }

  Future<void> setEnabled(bool enabled) async {
    final value = enabled ? 'true' : 'false';
    final db = SettingsDatabase();
    final existing = await db.getSetting(kHideStatusBarSettingKey);
    if (existing == null) {
      await db.setSetting(
        key: kHideStatusBarSettingKey,
        value: value,
        shortDescription: '隐藏系统状态栏',
        fullDescription:
            '为 true 时全应用隐藏系统状态栏（保留底部导航条区域）；'
            ' 用户手动下滑唤出后约 2 秒会再次自动隐藏。横屏歌词页有独立逻辑。',
      );
    } else {
      await db.updateSettingValue(key: kHideStatusBarSettingKey, value: value);
    }
    state = AsyncData(enabled);
    _syncSystemUi(enabled);
  }

  void _syncSystemUi(bool hide) {
    _keepHiddenTimer?.cancel();
    _keepHiddenTimer = null;

    if (hide) {
      _applyHideStatusBar();
      _keepHiddenTimer = Timer.periodic(keepHiddenInterval, (_) {
        _applyHideStatusBar();
      });
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  static void _applyHideStatusBar() {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: const [SystemUiOverlay.bottom],
    );
  }

  /// 未写入或非法时默认隐藏。
  static bool _parse(String? raw) {
    if (raw == null || raw.isEmpty) return true;
    switch (raw.toLowerCase()) {
      case 'false':
      case '0':
      case 'off':
        return false;
      default:
        return true;
    }
  }

  /// 设置页展示用文案。
  static String labelOf(bool enabled) => enabled ? '隐藏' : '显示';
}
