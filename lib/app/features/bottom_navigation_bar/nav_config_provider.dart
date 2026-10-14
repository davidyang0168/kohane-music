import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../setting/data/settings_database.dart';

/// 底部导航栏分支元数据：
/// 分支 id → 图标与标题。
const Map<String, ({IconData icon, IconData activeIcon, String label})>
kBottomNavBranchMeta = {
  'home': (
    icon: Icons.home_outlined,
    activeIcon: Icons.home_rounded,
    label: '首页',
  ),
  'playlist': (
    icon: Icons.queue_music_outlined,
    activeIcon: Icons.queue_music_rounded,
    label: '歌单',
  ),
  'song_list': (
    icon: Icons.library_music_outlined,
    activeIcon: Icons.library_music_rounded,
    label: '乐库',
  ),
  'setting': (
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
    label: '我的',
  ),
};

/// 四个分支的固定顺序下标：
/// 与 StatefulShellRoute 的 branches 顺序一致，
/// 用于在「分支下标」和「分支 id」之间转换。
const List<String> kBottomNavBranchOrder = [
  'home',
  'playlist',
  'song_list',
  'setting',
];

/// 底部导航栏配置 Provider。
///
/// 配置内容：分支 id 列表，顺序即底部导航从左到右的顺序，
/// 数量只能为 1、2 或 4：
/// - 1 个：底部栏只显示中央圆盘（Tab 图标与胶囊不渲染）
/// - 2 个：胶囊收缩为内容宽度
/// - 4 个：胶囊占满整行
///
/// 持久化在 app_settings 表的 bottom_nav_items 字段（JSON 数组）。
/// 配置非法（数量不对 / 含未知分支）时回退默认配置。
final bottomNavConfigProvider =
    AsyncNotifierProvider<BottomNavConfigNotifier, List<String>>(
      BottomNavConfigNotifier.new,
    );

class BottomNavConfigNotifier extends AsyncNotifier<List<String>> {
  static const String _key = 'bottom_nav_items';

  /// 默认配置：四个分支全部显示。
  static const List<String> defaultConfig = [
    'home',
    'playlist',
    'song_list',
    'setting',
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
  /// - 数量为 1、2 或 4，否则回退默认配置
  List<String> _validate(List<String> config) {
    final known = <String>[];

    for (final id in config) {
      if (kBottomNavBranchMeta.containsKey(id) && !known.contains(id)) {
        known.add(id);
      }
    }

    if (known.length == 1 || known.length == 2 || known.length == 4) {
      return known;
    }

    return List.of(defaultConfig);
  }
}
