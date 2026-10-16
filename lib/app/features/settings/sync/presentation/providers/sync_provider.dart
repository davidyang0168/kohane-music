import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/sync_config.dart';
import '../../data/repositories/sync_repository.dart';
import '../../data/services/webdav_service.dart';

final syncRepositoryProvider = Provider<SyncRepository>(
  (ref) => SyncRepository(),
);

/// 服务器连接状态（绿点/红点/灰点）
final serverStatusProvider =
    NotifierProvider<ServerStatusNotifier, SyncServerStatus>(
      ServerStatusNotifier.new,
    );

class ServerStatusNotifier extends Notifier<SyncServerStatus> {
  @override
  SyncServerStatus build() => SyncServerStatus.unknown;

  /// 用当前已保存的配置检测服务器连通性，并更新状态
  Future<bool> check() async {
    final repository = ref.read(syncRepositoryProvider);
    final config = await repository.loadConfig();

    if (config == null) {
      state = SyncServerStatus.notConfigured;
      return false;
    }

    state = SyncServerStatus.checking;

    try {
      await WebdavService(config).ping();
      state = SyncServerStatus.online;
      return true;
    } catch (_) {
      state = SyncServerStatus.offline;
      return false;
    }
  }
}

/// 同步配置
final syncConfigProvider =
    AsyncNotifierProvider<SyncConfigNotifier, SyncConfig?>(
      SyncConfigNotifier.new,
    );

class SyncConfigNotifier extends AsyncNotifier<SyncConfig?> {
  @override
  Future<SyncConfig?> build() {
    return ref.read(syncRepositoryProvider).loadConfig();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(syncRepositoryProvider).loadConfig(),
    );
  }

  /// 保存配置并刷新状态
  Future<void> save(SyncConfig config) async {
    await ref.read(syncRepositoryProvider).saveConfig(config);
    state = AsyncData(config);
  }
}

/// 最后备份时间戳（毫秒），null 表示未备份过
final lastBackupProvider = NotifierProvider<LastBackupNotifier, int?>(
  LastBackupNotifier.new,
);

class LastBackupNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  Future<void> refresh() async {
    state = await ref.read(syncRepositoryProvider).getLastBackupAt();
  }

  void update(int timestamp) {
    state = timestamp;
  }
}

/// 远端备份列表，null 表示尚未加载
final remoteBackupsProvider =
    AsyncNotifierProvider<RemoteBackupsNotifier, List<RemoteBackup>?>(
      RemoteBackupsNotifier.new,
    );

class RemoteBackupsNotifier extends AsyncNotifier<List<RemoteBackup>?> {
  @override
  Future<List<RemoteBackup>?> build() async => null;

  Future<void> refresh() async {
    state = const AsyncLoading();

    state = await AsyncValue.guard(() async {
      final config = await ref.read(syncRepositoryProvider).loadConfig();

      if (config == null) {
        return null;
      }

      return WebdavService(config).listBackups();
    });
  }
}
