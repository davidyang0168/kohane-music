import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/data/settings_database.dart';

/// 底部导航栏分支元数据：
/// 分支 id → 图标与标题。
const Map<String, ({IconData icon, IconData activeIcon, String label})>
kBottomNavBranchMeta = {
  'home': (
    icon: Icons.home_outlined,
    activeIcon: Icons.home_rounded,
    label: '首页',
  ),
  'playlists': (
    icon: Icons.queue_music_outlined,
    activeIcon: Icons.queue_music_rounded,
    label: '歌单',
  ),
  'song_list': (
    icon: Icons.library_music_outlined,
    activeIcon: Icons.library_music_rounded,
    label: '乐库',
  ),
  'settings': (
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
    label: '设置',
  ),
};

/// 四个分支的固定顺序下标：
/// 与 StatefulShellRoute 的 branches 顺序一致，
/// 用于在「分支下标」和「分支 id」之间转换。
const List<String> kBottomNavBranchOrder = [
  'home',
  'playlists',
  'song_list',
  'settings',
];

/// 底部导航栏配置 Provider。
///
/// 配置内容：分支 id 列表，顺序即底部导航从左到右的顺序，
/// 数量支持 1 ~ 4 个（配置页实时生效，编辑过程中会出现 3 个的
/// 中间状态，导航栏本身对任意数量都能正确布局）：
/// - 1 个：底部栏只显示中央圆盘（Tab 图标与胶囊不渲染）
/// - 2 个：胶囊收缩为内容宽度
/// - 3 个及以上：胶囊占满整行
///
/// 持久化在 app_settings 表的 bottom_nav_items 字段（JSON 数组）。
/// 配置非法（数量越界 / 含未知分支）时回退默认配置。
final bottomNavConfigProvider =
    AsyncNotifierProvider<BottomNavConfigNotifier, List<String>>(
      BottomNavConfigNotifier.new,
    );

class BottomNavConfigNotifier extends AsyncNotifier<List<String>> {
  static const String _key = 'bottom_nav_items';

  /// 默认配置：四个分支全部显示。
  static const List<String> defaultConfig = [
    'home',
    'playlists',
    'song_list',
    'settings',
  ];

  @override
  Future<List<String>> build() async {
    final raw = await SettingsDatabase().getSetting(_key);

    return _validate(_parse(raw) ?? const []);
  }

  /// 保存新配置。
  ///
  /// [config] 会先经过与读取时相同的校验，
  /// 非法时回退默认配置后再持久化。
  Future<void> save(List<String> config) async {
    final validated = _validate(_parse(jsonEncode(config)) ?? const []);

    state = AsyncData(validated);

    await SettingsDatabase().updateSettingValue(
      key: _key,
      value: jsonEncode(validated),
    );
  }

  /// 把 JSON 字符串解析为分支 id 列表，解析失败返回 null。
  List<String>? _parse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return null;
      }

      return decoded.whereType<String>().toList();
    } catch (_) {
      return null;
    }
  }

  /// 校验配置：
  /// - 只保留已知的分支 id
  /// - 去重
  /// - 数量 1 ~ 4 个，否则回退默认配置
  List<String> _validate(List<String> config) {
    final known = <String>[];

    for (final id in config) {
      if (kBottomNavBranchMeta.containsKey(id) && !known.contains(id)) {
        known.add(id);
      }
    }

    if (known.length >= 1 && known.length <= 4) {
      return known;
    }

    return List.of(defaultConfig);
  }
}

/// 圆盘位置配置 Provider（纯圆盘模式：导航只配置 1 个页面时）。
///
/// 值为圆盘中心坐标（逻辑像素，相对导航条区域左上角），
/// null 表示未自定义（底部导航栏使用默认位置）。
///
/// 持久化在 app_settings 表的 bottom_nav_disc_position 字段
/// （JSON：{"x":..,"y":..}，'{}' 表示未设置）。
/// 记录的初始化在 AppDatabase，本类只负责更新 value。
final bottomNavDiscPositionProvider =
    AsyncNotifierProvider<BottomNavDiscPositionNotifier, Offset?>(
      BottomNavDiscPositionNotifier.new,
    );

class BottomNavDiscPositionNotifier extends AsyncNotifier<Offset?> {
  static const String _key = 'bottom_nav_disc_position';

  @override
  Future<Offset?> build() async {
    final raw = await SettingsDatabase().getSetting(_key);

    return _parse(raw);
  }

  /// 保存圆盘位置。
  ///
  /// [position] 为 null 时写回 '{}'（恢复默认位置）。
  Future<void> save(Offset? position) async {
    state = AsyncData(position);

    final value = position == null
        ? '{}'
        : jsonEncode({'x': position.dx, 'y': position.dy});

    await SettingsDatabase().updateSettingValue(key: _key, value: value);
  }

  Offset? _parse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! Map) {
        return null;
      }

      final x = (decoded['x'] as num?)?.toDouble();
      final y = (decoded['y'] as num?)?.toDouble();

      if (x == null || y == null) {
        return null;
      }

      return Offset(x, y);
    } catch (_) {
      return null;
    }
  }
}

/// 圆盘吸边露出比例 Provider（纯圆盘模式）。
///
/// 0.5 = 吸边后圆盘露出一半（圆心正好在屏幕边缘），
/// 取值范围 0.1 ~ 0.9，非法值回退默认 0.5。
///
/// 持久化在 app_settings 表的 bottom_nav_disc_edge_ratio 字段。
/// 记录的初始化在 AppDatabase，本类只负责更新 value。
final bottomNavDiscEdgeRatioProvider =
    AsyncNotifierProvider<BottomNavDiscEdgeRatioNotifier, double>(
      BottomNavDiscEdgeRatioNotifier.new,
    );

class BottomNavDiscEdgeRatioNotifier extends AsyncNotifier<double> {
  static const String _key = 'bottom_nav_disc_edge_ratio';

  /// 默认露出比例：吸边后圆盘露出一半。
  static const double defaultRatio = 0.5;

  @override
  Future<double> build() async {
    final raw = await SettingsDatabase().getSetting(_key);

    final value = double.tryParse(raw ?? '') ?? defaultRatio;

    return value.clamp(0.1, 0.9);
  }

  Future<void> save(double ratio) async {
    final validated = ratio.clamp(0.1, 0.9);

    state = AsyncData(validated);

    await SettingsDatabase().updateSettingValue(key: _key, value: '$validated');
  }
}

/// 圆盘直径 Provider。
///
/// 默认 70，合法范围 50 ~ 100。
/// 持久化在 app_settings 的 bottom_nav_disc_size。
/// 记录初始化在 AppDatabase，本类只更新 value。
final bottomNavDiscSizeProvider =
    AsyncNotifierProvider<BottomNavDiscSizeNotifier, double>(
      BottomNavDiscSizeNotifier.new,
    );

class BottomNavDiscSizeNotifier extends AsyncNotifier<double> {
  static const String _key = 'bottom_nav_disc_size';

  static const double defaultSize = 70.0;
  static const double minSize = 50.0;
  static const double maxSize = 100.0;

  @override
  Future<double> build() async {
    final raw = await SettingsDatabase().getSetting(_key);
    final value = double.tryParse(raw ?? '') ?? defaultSize;
    return value.clamp(minSize, maxSize);
  }

  Future<void> save(double size) async {
    final validated = size.clamp(minSize, maxSize);
    state = AsyncData(validated);
    await SettingsDatabase().updateSettingValue(key: _key, value: '$validated');
  }
}

/// 圆盘垂直偏移 Provider（多 Tab 时相对导航条顶部）。
///
/// 默认 -4（向上凸出），合法范围 -40 ~ 10。
/// 持久化在 app_settings 的 bottom_nav_disc_center_offset。
/// 记录初始化在 AppDatabase，本类只更新 value。
final bottomNavDiscCenterOffsetProvider =
    AsyncNotifierProvider<BottomNavDiscCenterOffsetNotifier, double>(
      BottomNavDiscCenterOffsetNotifier.new,
    );

class BottomNavDiscCenterOffsetNotifier extends AsyncNotifier<double> {
  static const String _key = 'bottom_nav_disc_center_offset';

  static const double defaultOffset = -4.0;
  static const double minOffset = -40.0;
  static const double maxOffset = 10.0;

  @override
  Future<double> build() async {
    final raw = await SettingsDatabase().getSetting(_key);
    final value = double.tryParse(raw ?? '') ?? defaultOffset;
    return value.clamp(minOffset, maxOffset);
  }

  Future<void> save(double offset) async {
    final validated = offset.clamp(minOffset, maxOffset);
    state = AsyncData(validated);
    await SettingsDatabase().updateSettingValue(key: _key, value: '$validated');
  }
}

// ---------------------------------------------------------------------------
// 导航条外观配置（高度 / 毛玻璃 / 边距 / 指示器 / 切换时长）
// ---------------------------------------------------------------------------

/// 通用：从 app_settings 读 double 并 clamp。
Future<double> _loadClampedDouble(
  String key,
  double fallback,
  double min,
  double max,
) async {
  final raw = await SettingsDatabase().getSetting(key);
  final value = double.tryParse(raw ?? '') ?? fallback;
  return value.clamp(min, max);
}

Future<void> _saveClampedDouble(
  String key,
  double value,
  double min,
  double max,
) async {
  final validated = value.clamp(min, max);
  await SettingsDatabase().updateSettingValue(key: key, value: '$validated');
}

/// 导航条高度。默认 64，范围 48 ~ 80。
final bottomNavBarHeightProvider =
    AsyncNotifierProvider<BottomNavBarHeightNotifier, double>(
      BottomNavBarHeightNotifier.new,
    );

class BottomNavBarHeightNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_bar_height';
  static const defaultValue = 64.0;
  static const min = 48.0;
  static const max = 80.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 导航条毛玻璃 sigma。默认 12，范围 0 ~ 24。
final bottomNavBarBlurProvider =
    AsyncNotifierProvider<BottomNavBarBlurNotifier, double>(
      BottomNavBarBlurNotifier.new,
    );

class BottomNavBarBlurNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_bar_blur';
  static const defaultValue = 12.0;
  static const min = 0.0;
  static const max = 24.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 导航条左右边距。默认 16，范围 0 ~ 32。
final bottomNavBarMarginHProvider =
    AsyncNotifierProvider<BottomNavBarMarginHNotifier, double>(
      BottomNavBarMarginHNotifier.new,
    );

class BottomNavBarMarginHNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_bar_margin_h';
  static const defaultValue = 16.0;
  static const min = 0.0;
  static const max = 32.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 导航条底边距。默认 12，范围 0 ~ 32。
final bottomNavBarMarginBProvider =
    AsyncNotifierProvider<BottomNavBarMarginBNotifier, double>(
      BottomNavBarMarginBNotifier.new,
    );

class BottomNavBarMarginBNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_bar_margin_b';
  static const defaultValue = 12.0;
  static const min = 0.0;
  static const max = 32.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 选中指示器最大宽度。默认 56，范围 40 ~ 72。
final bottomNavIndicatorMaxWidthProvider =
    AsyncNotifierProvider<BottomNavIndicatorMaxWidthNotifier, double>(
      BottomNavIndicatorMaxWidthNotifier.new,
    );

class BottomNavIndicatorMaxWidthNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_indicator_max_width';
  static const defaultValue = 56.0;
  static const min = 40.0;
  static const max = 72.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 指示器纵向鼓出高度。默认 8，范围 0 ~ 24。
final bottomNavIndicatorExpandProvider =
    AsyncNotifierProvider<BottomNavIndicatorExpandNotifier, double>(
      BottomNavIndicatorExpandNotifier.new,
    );

class BottomNavIndicatorExpandNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_indicator_expand';
  static const defaultValue = 8.0;
  static const min = 0.0;
  static const max = 24.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 选中图标放大增量。默认 10，范围 0 ~ 16。
final bottomNavIconExpandProvider =
    AsyncNotifierProvider<BottomNavIconExpandNotifier, double>(
      BottomNavIconExpandNotifier.new,
    );

class BottomNavIconExpandNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_icon_expand';
  static const defaultValue = 10.0;
  static const min = 0.0;
  static const max = 16.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 指示器滑动动画时长（毫秒）。默认 320，范围 150 ~ 600。
final bottomNavSlideDurationMsProvider =
    AsyncNotifierProvider<BottomNavSlideDurationMsNotifier, double>(
      BottomNavSlideDurationMsNotifier.new,
    );

class BottomNavSlideDurationMsNotifier extends AsyncNotifier<double> {
  static const key = 'bottom_nav_slide_duration_ms';
  static const defaultValue = 320.0;
  static const min = 150.0;
  static const max = 600.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    await _saveClampedDouble(key, c, min, max);
  }
}

/// 顶级页面横向滑动切换 Tab。默认开启。
final pageSwipeToSwitchProvider =
    AsyncNotifierProvider<PageSwipeToSwitchNotifier, bool>(
      PageSwipeToSwitchNotifier.new,
    );

class PageSwipeToSwitchNotifier extends AsyncNotifier<bool> {
  static const key = 'page_swipe_to_switch';
  static const defaultValue = true;

  @override
  Future<bool> build() async {
    final raw = await SettingsDatabase().getSetting(key);
    return _parse(raw);
  }

  Future<void> setEnabled(bool enabled) async {
    final value = enabled ? 'true' : 'false';
    final db = SettingsDatabase();
    final existing = await db.getSetting(key);
    if (existing == null) {
      await db.setSetting(
        key: key,
        value: value,
        shortDescription: '横向滑动切换页面',
        fullDescription:
            '为 true 时，在首页 / 歌单 / 乐库 / 设置等顶级页可左右滑动切换相邻页面；'
            ' 为 false 时仅能通过底部导航切换。',
      );
    } else {
      await db.updateSettingValue(key: key, value: value);
    }
    state = AsyncData(enabled);
  }

  static bool _parse(String? raw) {
    if (raw == null || raw.isEmpty) return defaultValue;
    switch (raw.toLowerCase()) {
      case 'false':
      case '0':
      case 'off':
        return false;
      default:
        return true;
    }
  }
}

/// 横向滑动切换页面的灵敏度 0.0 ~ 1.0，默认 0.5。
///
/// 越大越容易触发（所需拖动距离更短）。
final pageSwipeSensitivityProvider =
    AsyncNotifierProvider<PageSwipeSensitivityNotifier, double>(
      PageSwipeSensitivityNotifier.new,
    );

class PageSwipeSensitivityNotifier extends AsyncNotifier<double> {
  static const key = 'page_swipe_sensitivity';
  static const defaultValue = 0.5;
  static const min = 0.0;
  static const max = 1.0;

  @override
  Future<double> build() => _loadClampedDouble(key, defaultValue, min, max);

  Future<void> save(double v) async {
    final c = v.clamp(min, max);
    state = AsyncData(c);
    final db = SettingsDatabase();
    final existing = await db.getSetting(key);
    if (existing == null) {
      await db.setSetting(
        key: key,
        value: '$c',
        shortDescription: '横向滑动切换灵敏度',
        fullDescription:
            '0.0 ~ 1.0，越大越容易触发页面横向滑动切换（所需拖动距离更短）。默认 0.5。',
      );
    } else {
      await _saveClampedDouble(key, c, min, max);
    }
  }
}
