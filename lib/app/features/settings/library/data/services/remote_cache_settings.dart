import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../data/settings_database.dart';

/// 远程音频边播边缓存配置（仅影响 OpenList 等远程曲，不入库为本地歌曲）。
class RemoteCacheConfig {
  const RemoteCacheConfig({
    this.enabled = true,
    this.wifiOnly = true,
    this.cacheWhilePlaying = true,
    this.prefetchNext = false,
    this.maxSizeMb = 2048,
    this.maxFiles = 200,
    this.keepPartial = true,
    this.startDelaySec = 15,
    this.maxSpeedKBps = 0,
  });

  /// 总开关：关闭后不读写缓存，始终走直链。
  final bool enabled;

  /// 仅在非蜂窝场景缓存（无 connectivity 插件时仍尊重用户意图：默认开启）。
  /// 实际是否可判断网络类型取决于平台；无法判断时若为 true 仍允许缓存（避免完全不可用）。
  final bool wifiOnly;

  /// 播放远程曲时后台把当前曲写入缓存。
  final bool cacheWhilePlaying;

  /// 是否预缓存队列中下一首（完整下载，流量更大）。
  final bool prefetchNext;

  /// 缓存目录总容量上限（MB）。0 = 不限制。
  final int maxSizeMb;

  /// 完整缓存文件数量上限。0 = 不限制。
  final int maxFiles;

  /// 切歌时是否保留未下完的临时文件以便断点续传。
  final bool keepPartial;

  /// 开始播放后再延迟多久启动缓存（秒）。
  final int startDelaySec;

  /// 缓存下载限速（KB/s）。0 = 不额外限速。
  final int maxSpeedKBps;

  static Future<RemoteCacheConfig> load() async {
    final db = SettingsDatabase();
    final enabled = await db.getSetting(RemoteCacheSettingsKeys.enabled);
    final wifiOnly = await db.getSetting(RemoteCacheSettingsKeys.wifiOnly);
    final whilePlaying =
        await db.getSetting(RemoteCacheSettingsKeys.cacheWhilePlaying);
    final prefetch =
        await db.getSetting(RemoteCacheSettingsKeys.prefetchNext);
    final maxMb = await db.getSetting(RemoteCacheSettingsKeys.maxSizeMb);
    final maxFiles = await db.getSetting(RemoteCacheSettingsKeys.maxFiles);
    final keepPartial =
        await db.getSetting(RemoteCacheSettingsKeys.keepPartial);
    final startDelay =
        await db.getSetting(RemoteCacheSettingsKeys.startDelaySec);
    final maxSpeed =
        await db.getSetting(RemoteCacheSettingsKeys.maxSpeedKBps);

    return RemoteCacheConfig(
      enabled: enabled != '0',
      wifiOnly: wifiOnly != '0',
      cacheWhilePlaying: whilePlaying != '0',
      prefetchNext: prefetch == '1',
      maxSizeMb: int.tryParse(maxMb ?? '') ?? 2048,
      maxFiles: int.tryParse(maxFiles ?? '') ?? 200,
      keepPartial: keepPartial != '0',
      startDelaySec: int.tryParse(startDelay ?? '') ?? 15,
      maxSpeedKBps: int.tryParse(maxSpeed ?? '') ?? 0,
    );
  }

  RemoteCacheConfig copyWith({
    bool? enabled,
    bool? wifiOnly,
    bool? cacheWhilePlaying,
    bool? prefetchNext,
    int? maxSizeMb,
    int? maxFiles,
    bool? keepPartial,
    int? startDelaySec,
    int? maxSpeedKBps,
  }) {
    return RemoteCacheConfig(
      enabled: enabled ?? this.enabled,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      cacheWhilePlaying: cacheWhilePlaying ?? this.cacheWhilePlaying,
      prefetchNext: prefetchNext ?? this.prefetchNext,
      maxSizeMb: maxSizeMb ?? this.maxSizeMb,
      maxFiles: maxFiles ?? this.maxFiles,
      keepPartial: keepPartial ?? this.keepPartial,
      startDelaySec: startDelaySec ?? this.startDelaySec,
      maxSpeedKBps: maxSpeedKBps ?? this.maxSpeedKBps,
    );
  }
}

/// 配置 key（app_settings）。
abstract final class RemoteCacheSettingsKeys {
  static const enabled = 'remote_cache_enabled';
  static const wifiOnly = 'remote_cache_wifi_only';
  static const cacheWhilePlaying = 'remote_cache_while_playing';
  static const prefetchNext = 'remote_cache_prefetch_next';
  static const maxSizeMb = 'remote_cache_max_size_mb';
  static const maxFiles = 'remote_cache_max_files';
  static const keepPartial = 'remote_cache_keep_partial';
  static const startDelaySec = 'remote_cache_start_delay_sec';
  static const maxSpeedKBps = 'remote_cache_max_speed_kbps';

  /// 缓存根目录文件夹名（位于 ApplicationSupport，不会出现在默认扫描目录）。
  static const cacheFolderName = 'kohane_remote_audio_cache';
}

final remoteCacheConfigProvider =
    AsyncNotifierProvider<RemoteCacheConfigNotifier, RemoteCacheConfig>(
  RemoteCacheConfigNotifier.new,
);

class RemoteCacheConfigNotifier extends AsyncNotifier<RemoteCacheConfig> {
  SettingsDatabase get _db => SettingsDatabase();

  @override
  Future<RemoteCacheConfig> build() => _load();

  Future<RemoteCacheConfig> _load() async {
    final enabled = await _db.getSetting(RemoteCacheSettingsKeys.enabled);
    final wifiOnly = await _db.getSetting(RemoteCacheSettingsKeys.wifiOnly);
    final whilePlaying =
        await _db.getSetting(RemoteCacheSettingsKeys.cacheWhilePlaying);
    final prefetch =
        await _db.getSetting(RemoteCacheSettingsKeys.prefetchNext);
    final maxMb = await _db.getSetting(RemoteCacheSettingsKeys.maxSizeMb);
    final maxFiles = await _db.getSetting(RemoteCacheSettingsKeys.maxFiles);
    final keepPartial =
        await _db.getSetting(RemoteCacheSettingsKeys.keepPartial);
    final startDelay =
        await _db.getSetting(RemoteCacheSettingsKeys.startDelaySec);
    final maxSpeed =
        await _db.getSetting(RemoteCacheSettingsKeys.maxSpeedKBps);

    return RemoteCacheConfig(
      enabled: enabled != '0',
      wifiOnly: wifiOnly != '0',
      cacheWhilePlaying: whilePlaying != '0',
      prefetchNext: prefetch == '1',
      maxSizeMb: int.tryParse(maxMb ?? '') ?? 2048,
      maxFiles: int.tryParse(maxFiles ?? '') ?? 200,
      keepPartial: keepPartial != '0',
      startDelaySec: int.tryParse(startDelay ?? '') ?? 15,
      maxSpeedKBps: int.tryParse(maxSpeed ?? '') ?? 0,
    );
  }

  Future<void> _put(String key, String value) async {
    await _db.setSetting(
      key: key,
      value: value,
      shortDescription: _short(key),
      fullDescription: _full(key),
    );
  }

  String _short(String key) {
    switch (key) {
      case RemoteCacheSettingsKeys.enabled:
        return '启用远程音频缓存';
      case RemoteCacheSettingsKeys.wifiOnly:
        return '仅 Wi-Fi 缓存';
      case RemoteCacheSettingsKeys.cacheWhilePlaying:
        return '播放时缓存';
      case RemoteCacheSettingsKeys.prefetchNext:
        return '预缓存下一首';
      case RemoteCacheSettingsKeys.maxSizeMb:
        return '缓存容量上限 MB';
      case RemoteCacheSettingsKeys.maxFiles:
        return '缓存文件数上限';
      case RemoteCacheSettingsKeys.keepPartial:
        return '保留未完成缓存';
      case RemoteCacheSettingsKeys.startDelaySec:
        return '缓存启动延迟秒';
      case RemoteCacheSettingsKeys.maxSpeedKBps:
        return '缓存限速 KB/s';
      default:
        return '远程缓存设置';
    }
  }

  String _full(String key) {
    return 'OpenList 等远程曲边播边缓存相关配置：$key';
  }

  Future<void> setEnabled(bool v) async {
    await _put(RemoteCacheSettingsKeys.enabled, v ? '1' : '0');
    state = AsyncData((state.value ?? const RemoteCacheConfig()).copyWith(enabled: v));
  }

  Future<void> setWifiOnly(bool v) async {
    await _put(RemoteCacheSettingsKeys.wifiOnly, v ? '1' : '0');
    state = AsyncData((state.value ?? const RemoteCacheConfig()).copyWith(wifiOnly: v));
  }

  Future<void> setCacheWhilePlaying(bool v) async {
    await _put(RemoteCacheSettingsKeys.cacheWhilePlaying, v ? '1' : '0');
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(cacheWhilePlaying: v),
    );
  }

  Future<void> setPrefetchNext(bool v) async {
    await _put(RemoteCacheSettingsKeys.prefetchNext, v ? '1' : '0');
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(prefetchNext: v),
    );
  }

  Future<void> setMaxSizeMb(int v) async {
    final n = v < 0 ? 0 : v;
    await _put(RemoteCacheSettingsKeys.maxSizeMb, n.toString());
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(maxSizeMb: n),
    );
  }

  Future<void> setMaxFiles(int v) async {
    final n = v < 0 ? 0 : v;
    await _put(RemoteCacheSettingsKeys.maxFiles, n.toString());
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(maxFiles: n),
    );
  }

  Future<void> setKeepPartial(bool v) async {
    await _put(RemoteCacheSettingsKeys.keepPartial, v ? '1' : '0');
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(keepPartial: v),
    );
  }

  Future<void> setStartDelaySec(int v) async {
    final n = v < 0 ? 0 : (v > 120 ? 120 : v);
    await _put(RemoteCacheSettingsKeys.startDelaySec, n.toString());
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(startDelaySec: n),
    );
  }

  Future<void> setMaxSpeedKBps(int v) async {
    final n = v < 0 ? 0 : v;
    await _put(RemoteCacheSettingsKeys.maxSpeedKBps, n.toString());
    state = AsyncData(
      (state.value ?? const RemoteCacheConfig()).copyWith(maxSpeedKBps: n),
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(await _load());
  }
}
