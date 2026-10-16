import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/settings_database.dart';

/// 外置歌词 / 封面目录模式。
///
/// - [shared]：歌词与封面同一文件夹（只用歌词路径）
/// - [separate]：分别指定歌词文件夹与封面文件夹
enum ExternalMediaMode {
  shared,
  separate,
}

/// 歌词来源。
enum LyricsSource {
  /// 音频内嵌元数据
  embedded,

  /// 歌曲所在目录同名 .lrc
  sameDir,

  /// 用户配置的外置歌词目录
  configDir,
}

extension LyricsSourceX on LyricsSource {
  String get storageKey => switch (this) {
        LyricsSource.embedded => 'embedded',
        LyricsSource.sameDir => 'same_dir',
        LyricsSource.configDir => 'config_dir',
      };

  String get label => switch (this) {
        LyricsSource.embedded => '内嵌歌词',
        LyricsSource.sameDir => '歌曲同目录',
        LyricsSource.configDir => '配置目录',
      };

  String get description => switch (this) {
        LyricsSource.embedded => '音频文件元数据中的歌词',
        LyricsSource.sameDir => '与歌曲同主文件名的 .lrc',
        LyricsSource.configDir => '外置歌词文件夹中的同名 .lrc',
      };

  static LyricsSource? fromStorage(String raw) {
    return switch (raw) {
      'embedded' => LyricsSource.embedded,
      'same_dir' => LyricsSource.sameDir,
      'config_dir' => LyricsSource.configDir,
      _ => null,
    };
  }
}

/// 默认歌词优先级：内嵌 → 同目录 → 配置目录。
const List<LyricsSource> kDefaultLyricsPriority = [
  LyricsSource.embedded,
  LyricsSource.sameDir,
  LyricsSource.configDir,
];

/// 外置媒体路径配置。
class ExternalMediaConfig {
  const ExternalMediaConfig({
    this.mode = ExternalMediaMode.shared,
    this.lyricsDir = '',
    this.coverDir = '',
    this.lyricsPriority = kDefaultLyricsPriority,
  });

  final ExternalMediaMode mode;

  /// 歌词文件夹路径（始终占用一个配置位）。
  final String lyricsDir;

  /// 封面文件夹路径（[ExternalMediaMode.separate] 时使用）。
  final String coverDir;

  /// 歌词获取优先级（从前到后依次尝试）。
  final List<LyricsSource> lyricsPriority;

  /// 解析歌词时应搜索的额外目录（不含歌曲所在目录）。
  List<String> get lyricsSearchDirs {
    final dir = lyricsDir.trim();
    if (dir.isEmpty) {
      return const [];
    }
    return [dir];
  }

  /// 解析封面时应搜索的额外目录（不含歌曲所在目录）。
  List<String> get coverSearchDirs {
    if (mode == ExternalMediaMode.shared) {
      final dir = lyricsDir.trim();
      if (dir.isEmpty) {
        return const [];
      }
      return [dir];
    }
    final dir = coverDir.trim();
    if (dir.isEmpty) {
      return const [];
    }
    return [dir];
  }

  ExternalMediaConfig copyWith({
    ExternalMediaMode? mode,
    String? lyricsDir,
    String? coverDir,
    List<LyricsSource>? lyricsPriority,
  }) {
    return ExternalMediaConfig(
      mode: mode ?? this.mode,
      lyricsDir: lyricsDir ?? this.lyricsDir,
      coverDir: coverDir ?? this.coverDir,
      lyricsPriority: lyricsPriority ?? this.lyricsPriority,
    );
  }

  /// 解析并校验优先级列表，缺项补全、去重。
  static List<LyricsSource> normalizePriority(List<LyricsSource> raw) {
    final result = <LyricsSource>[];
    for (final s in raw) {
      if (!result.contains(s)) {
        result.add(s);
      }
    }
    for (final s in kDefaultLyricsPriority) {
      if (!result.contains(s)) {
        result.add(s);
      }
    }
    return result;
  }

  static List<LyricsSource> priorityFromJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return List.of(kDefaultLyricsPriority);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return List.of(kDefaultLyricsPriority);
      }
      final list = <LyricsSource>[];
      for (final item in decoded) {
        final s = LyricsSourceX.fromStorage('$item');
        if (s != null) {
          list.add(s);
        }
      }
      return normalizePriority(list);
    } catch (_) {
      return List.of(kDefaultLyricsPriority);
    }
  }

  static String priorityToJson(List<LyricsSource> priority) {
    return jsonEncode(
      normalizePriority(priority).map((e) => e.storageKey).toList(),
    );
  }
}

/// 外置歌词/封面配置 Provider。
final externalMediaConfigProvider =
    AsyncNotifierProvider<ExternalMediaConfigNotifier, ExternalMediaConfig>(
      ExternalMediaConfigNotifier.new,
    );

class ExternalMediaConfigNotifier extends AsyncNotifier<ExternalMediaConfig> {
  static const modeKey = 'external_media_mode';
  static const lyricsDirKey = 'external_lyrics_dir';
  static const coverDirKey = 'external_cover_dir';
  static const lyricsPriorityKey = 'lyrics_source_priority';

  @override
  Future<ExternalMediaConfig> build() async {
    final db = SettingsDatabase();
    final modeRaw = await db.getSetting(modeKey);
    final lyricsDir = await db.getSetting(lyricsDirKey) ?? '';
    final coverDir = await db.getSetting(coverDirKey) ?? '';
    final priorityRaw = await db.getSetting(lyricsPriorityKey);

    final mode = modeRaw == 'separate'
        ? ExternalMediaMode.separate
        : ExternalMediaMode.shared;

    return ExternalMediaConfig(
      mode: mode,
      lyricsDir: lyricsDir,
      coverDir: coverDir,
      lyricsPriority: ExternalMediaConfig.priorityFromJson(priorityRaw),
    );
  }

  Future<void> setMode(ExternalMediaMode mode) async {
    final current = state.value ?? const ExternalMediaConfig();
    final next = current.copyWith(mode: mode);
    state = AsyncData(next);
    await SettingsDatabase().updateSettingValue(
      key: modeKey,
      value: mode == ExternalMediaMode.separate ? 'separate' : 'shared',
    );
  }

  Future<void> setLyricsDir(String path) async {
    final current = state.value ?? const ExternalMediaConfig();
    final next = current.copyWith(lyricsDir: path);
    state = AsyncData(next);
    await SettingsDatabase().updateSettingValue(
      key: lyricsDirKey,
      value: path,
    );
  }

  Future<void> setCoverDir(String path) async {
    final current = state.value ?? const ExternalMediaConfig();
    final next = current.copyWith(coverDir: path);
    state = AsyncData(next);
    await SettingsDatabase().updateSettingValue(
      key: coverDirKey,
      value: path,
    );
  }

  /// 调整歌词优先级：将 [index] 与相邻项交换。
  Future<void> moveLyricsPriority(int index, {required bool up}) async {
    final current = state.value ?? const ExternalMediaConfig();
    final list = List<LyricsSource>.of(
      ExternalMediaConfig.normalizePriority(current.lyricsPriority),
    );
    final target = up ? index - 1 : index + 1;
    if (index < 0 || index >= list.length || target < 0 || target >= list.length) {
      return;
    }
    final tmp = list[index];
    list[index] = list[target];
    list[target] = tmp;
    await setLyricsPriority(list);
  }

  Future<void> setLyricsPriority(List<LyricsSource> priority) async {
    final normalized = ExternalMediaConfig.normalizePriority(priority);
    final current = state.value ?? const ExternalMediaConfig();
    final next = current.copyWith(lyricsPriority: normalized);
    state = AsyncData(next);
    await SettingsDatabase().updateSettingValue(
      key: lyricsPriorityKey,
      value: ExternalMediaConfig.priorityToJson(normalized),
    );
  }

  Future<void> clearLyricsDir() => setLyricsDir('');

  Future<void> clearCoverDir() => setCoverDir('');
}
