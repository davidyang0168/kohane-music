import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/sync_config.dart';
import '../presentation/providers/sync_provider.dart';

/// 应用根 ProviderContainer。
///
/// 由 [ensureAppRootContainer] 在首次构建 MyApp 时创建，
/// 供启动同步检查等 runApp 之外的场景读写全局状态。
ProviderContainer? _appRootContainer;

/// 获取应用根 ProviderContainer。
///
/// 首次调用时会异步调度一次启动同步检查（不阻塞启动）：
/// - 恢复"最后同步时间"显示
/// - 已配置 WebDAV 时检测服务器（通=绿点，不通=红点）
/// - 服务器可用时，按用户配置的频率自动备份数据库
ProviderContainer ensureAppRootContainer() {
  final existing = _appRootContainer;

  if (existing != null) {
    return existing;
  }

  final container = ProviderContainer();
  _appRootContainer = container;

  scheduleMicrotask(() => startupSyncCheck(container));

  return container;
}

/// 启动同步检查。
Future<void> startupSyncCheck(ProviderContainer container) async {
  try {
    await container.read(lastBackupProvider.notifier).refresh();

    final status = await container.read(syncRepositoryProvider).startupCheck();

    container.read(serverStatusProvider.notifier).state = status;

    if (status == SyncServerStatus.online) {
      await container.read(lastBackupProvider.notifier).refresh();
    }
  } catch (_) {
    // 启动检查失败不影响应用启动，静默忽略
  }
}
