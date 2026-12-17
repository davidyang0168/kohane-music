import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/hide_status_bar_provider.dart';
import '../../../player/presentation/pages/lyrics_page.dart';
import '../../../shell/presentation/providers/nav_config_provider.dart';
import '../../data/settings_database.dart';
import '../../lyrics/presentation/pages/lyric_settings_page.dart';

/// 设置页「传统模式 / 简约模式」预设。
enum UiPresetMode {
  /// 传统：全功能导航、多行横屏歌词、开网格、关横滑切页、显示状态栏。
  traditional,

  /// 简约：仅乐库 + 圆盘偏左下、单行横屏歌词、关网格、开横滑切页、藏状态栏。
  simple,
}

extension UiPresetModeX on UiPresetMode {
  String get id => switch (this) {
        UiPresetMode.traditional => 'traditional',
        UiPresetMode.simple => 'simple',
      };

  String get label => switch (this) {
        UiPresetMode.traditional => '传统模式',
        UiPresetMode.simple => '简约模式',
      };

  static UiPresetMode? fromId(String? id) {
    if (id == 'traditional') return UiPresetMode.traditional;
    if (id == 'simple') return UiPresetMode.simple;
    return null;
  }
}

/// 当前选中的界面预设（用户点选的预设 id）。
final uiPresetModeProvider =
    AsyncNotifierProvider<UiPresetModeNotifier, UiPresetMode?>(
  UiPresetModeNotifier.new,
);

class UiPresetModeNotifier extends AsyncNotifier<UiPresetMode?> {
  static const String _key = 'ui_preset_mode';

  @override
  Future<UiPresetMode?> build() async {
    final raw = await SettingsDatabase().getSetting(_key);
    return UiPresetModeX.fromId(raw);
  }

  Future<void> select(UiPresetMode mode) async {
    state = AsyncData(mode);
    // setSetting：记录不存在时会 insert（带描述），避免仅 update 静默无效
    await SettingsDatabase().setSetting(
      key: _key,
      value: mode.id,
      shortDescription: '界面预设模式',
      fullDescription:
          'traditional=传统模式，simple=简约模式；点选后会同步状态栏/歌词网格/横屏模式/横滑切页/导航栏等设置。',
    );
  }
}

/// 应用某一界面预设：写各独立设置并即时生效（与外观/歌词/导航栏联动）。
Future<void> applyUiPreset(WidgetRef ref, UiPresetMode mode) async {
  await ref.read(uiPresetModeProvider.notifier).select(mode);

  switch (mode) {
    case UiPresetMode.traditional:
      // 隐藏系统状态栏：关
      await ref.read(hideStatusBarProvider.notifier).setEnabled(false);
      // 横向滑动切换页面：关
      await ref.read(pageSwipeToSwitchProvider.notifier).setEnabled(false);
      // 导航栏：全部显示
      await ref
          .read(bottomNavConfigProvider.notifier)
          .save(BottomNavConfigNotifier.defaultConfig);
      // 圆盘恢复默认位置（居中）
      await ref.read(bottomNavDiscPositionProvider.notifier).save(null);
      await ref
          .read(bottomNavDiscEdgeRatioProvider.notifier)
          .save(BottomNavDiscEdgeRatioNotifier.defaultRatio);
      // 歌词：开网格 + 横屏多行
      await _patchLyricSettings(
        disableMeshAnimation: false,
        landscapeDisplayMode: LandscapeLyricDisplayMode.multiLine,
      );
      break;

    case UiPresetMode.simple:
      // 隐藏系统状态栏：开
      await ref.read(hideStatusBarProvider.notifier).setEnabled(true);
      // 横向滑动切换页面：开
      await ref.read(pageSwipeToSwitchProvider.notifier).setEnabled(true);
      // 导航栏：只显示乐库（纯圆盘）
      await ref.read(bottomNavConfigProvider.notifier).save(const ['song_list']);
      // 吸边露出一半：圆心贴左缘（edgeRatio=0.5）
      await ref.read(bottomNavDiscEdgeRatioProvider.notifier).save(0.5);
      // 偏左下；底栏磁力吸附会贴到左边（半圆外露）
      await ref
          .read(bottomNavDiscPositionProvider.notifier)
          .save(const Offset(0, 1e6));
      // 歌词：关网格 + 横屏单行
      await _patchLyricSettings(
        disableMeshAnimation: true,
        landscapeDisplayMode: LandscapeLyricDisplayMode.singleLine,
      );
      break;
  }

  // 歌词配置被直接写库，通知播放器侧重读
  ref.invalidate(lyricSettingsProvider);
}

/// 只改歌词配置里与预设相关的字段，其余保持用户原有自定义。
Future<void> _patchLyricSettings({
  required bool disableMeshAnimation,
  required LandscapeLyricDisplayMode landscapeDisplayMode,
}) async {
  final db = SettingsDatabase();
  final existing = await db.getSettingJson(LyricSettingsCodec.storageKey);

  final portrait = <String, dynamic>{};
  final landscape = <String, dynamic>{};

  if (existing != null) {
    final p = existing['portrait'];
    if (p is Map) {
      portrait.addAll(Map<String, dynamic>.from(p));
    }
    final l = existing['landscape'];
    if (l is Map) {
      landscape.addAll(Map<String, dynamic>.from(l));
    }
  }

  // 未保存过时用默认 JSON 打底，避免只写局部字段
  if (portrait.isEmpty) {
    portrait.addAll(
      LyricSettingsCodec.defaultPortraitJson(const LyricStyleConfig()),
    );
  }
  if (landscape.isEmpty) {
    landscape.addAll(
      LyricSettingsCodec.defaultLandscapeJson(const LandscapeLyricStyleConfig()),
    );
  }

  portrait['disableMeshAnimation'] = disableMeshAnimation;
  landscape['disableMeshAnimation'] = disableMeshAnimation;
  landscape['displayMode'] = landscapeDisplayMode.name;

  await db.updateSettingJson(
    key: LyricSettingsCodec.storageKey,
    value: <String, dynamic>{
      'portrait': portrait,
      'landscape': landscape,
    },
  );
}
