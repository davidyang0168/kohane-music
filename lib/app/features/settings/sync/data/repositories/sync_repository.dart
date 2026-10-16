import 'dart:io';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

import '../../../backup/data/services/backup_service.dart';
import '../../../data/settings_database.dart';
import '../models/sync_config.dart';
import '../services/webdav_service.dart';

/// 同步仓库。
///
/// 负责：
/// - 同步配置的读写（app_settings 表，记录由 AppDatabase 初始化，这里只更新）
/// - 备份/恢复（打包/解包逻辑统一由 [BackupService] 处理，
///   这里只负责上传/下载 zip 文件）
/// - 启动时服务器检查与自动备份
class SyncRepository {
  SyncRepository({SettingsDatabase? settingsDatabase})
    : _settingsDatabase = settingsDatabase ?? SettingsDatabase();

  final SettingsDatabase _settingsDatabase;

  // ============================================================
  // app_settings 中的 key
  // ============================================================

  static const String _syncConfigKey = 'sync_config';
  static const String _lastBackupKey = 'sync_last_backup_at';

  /// 远端最多保留的备份份数
  static const int _maxRemoteBackups = 5;

  // ============================================================
  // 配置读写
  // ============================================================

  /// 读取同步配置。
  ///
  /// 以下情况都返回 null（按未配置处理）：
  /// - 记录不存在
  /// - JSON 损坏
  /// - 记录为种子值 {}（服务器地址为空，即从未配置过）
  Future<SyncConfig?> loadConfig() async {
    final json = await _settingsDatabase.getSettingJson(_syncConfigKey);

    if (json == null) {
      return null;
    }

    try {
      final config = SyncConfig.fromJson(json);

      // 种子值 {} 会被解析成全默认（空服务器地址），
      // 视为"未配置"
      if (config.serverUrl.trim().isEmpty) {
        return null;
      }

      return config;
    } catch (_) {
      return null;
    }
  }

  /// 保存同步配置（只更新 value，记录由 AppDatabase 初始化）。
  Future<void> saveConfig(SyncConfig config) {
    return _settingsDatabase.updateSettingJson(
      key: _syncConfigKey,
      value: config.toJson(),
    );
  }

  /// 最后备份时间戳（毫秒）。
  ///
  /// 从未备份过（记录不存在或为种子值 0）时返回 null。
  Future<int?> getLastBackupAt() async {
    final raw = await _settingsDatabase.getSetting(_lastBackupKey);

    if (raw == null) {
      return null;
    }

    final parsed = int.tryParse(raw);

    if (parsed == null || parsed <= 0) {
      return null;
    }

    return parsed;
  }

  /// 记录最后备份时间（只更新 value，记录由 AppDatabase 初始化）。
  Future<void> _setLastBackupAt(int timestamp) {
    return _settingsDatabase.updateSettingValue(
      key: _lastBackupKey,
      value: timestamp.toString(),
    );
  }

  // ============================================================
  // 备份
  // ============================================================

  /// 生成带时间戳的备份文件名，如 kohane_backup_20261013_164000.zip
  String _buildBackupFileName(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'kohane_backup_${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}.zip';
  }

  /// 立即备份：打包 zip（数据库 + 用户图片）→ 上传远端。
  ///
  /// 返回备份成功的时间戳（毫秒），失败时抛出异常。
  Future<int> backupNow() async {
    final config = await loadConfig();

    if (config == null) {
      throw StateError('尚未配置同步服务器');
    }

    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now();
    final backupFileName = _buildBackupFileName(stamp);
    final localZipPath = join(tempDir.path, backupFileName);

    try {
      // 1. 打包 zip（数据库 + 用户头像/卡片背景，
      //    内部会关闭并重新打开数据库，保证数据一致）
      await BackupService.buildBackupZip(outputPath: localZipPath);

      // 2. 确保远端目录存在并上传
      final service = WebdavService(config);

      await service.ensureRemoteDir();
      await service.uploadFile(localZipPath, backupFileName);

      // 3. 清理旧备份，只保留最新 N 份。
      //
      // 只统计 zip 格式的新备份：
      // 列表里的旧格式 .db 备份不参与计数、也不删除，
      // 由用户在服务器上自行处理。
      try {
        final backups = (await service.listBackups())
            .where((b) => !b.isLegacy)
            .toList();

        for (var i = _maxRemoteBackups; i < backups.length; i++) {
          await service.deleteBackup(backups[i].name);
        }
      } catch (_) {}

      // 4. 记录最后备份时间
      final timestamp = stamp.millisecondsSinceEpoch;
      await _setLastBackupAt(timestamp);

      return timestamp;
    } finally {
      // 5. 清理本地临时文件
      try {
        final tempFile = File(localZipPath);

        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
    }
  }

  // ============================================================
  // 恢复
  // ============================================================

  /// 从远端备份恢复：下载 zip → 校验并恢复
  /// （替换数据库文件 + 解压用户图片 + 重定向图片路径）。
  ///
  /// 旧格式（仅数据库 .db）备份不支持恢复。
  ///
  /// 下载的文件不是有效备份包时抛 StateError。
  /// 恢复完成后需要重启应用，所有数据才会重新加载。
  Future<void> restoreBackup(RemoteBackup backup) async {
    // 旧格式（仅数据库 .db）备份不支持恢复
    if (backup.isLegacy) {
      throw StateError('该备份为旧格式（仅数据库），不支持恢复');
    }

    final config = await loadConfig();

    if (config == null) {
      throw StateError('尚未配置同步服务器');
    }

    final tempDir = await getTemporaryDirectory();
    final tempPath = join(tempDir.path, 'restore_${backup.name}');

    try {
      final service = WebdavService(config);
      await service.downloadFile(backup.name, tempPath);

      // 下载的 zip 交给 BackupService 统一校验与恢复：
      // 不是有效备份包（缺 manifest/缺数据库/魔数不对）时
      // 抛 StateError，不会动本地数据库
      await BackupService.restoreFromZip(tempPath);
    } finally {
      // 清理下载的临时文件
      try {
        final tempFile = File(tempPath);

        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
    }
  }

  // ============================================================
  // 启动检查与自动备份
  // ============================================================

  /// 启动时检查服务器状态，并按配置决定是否自动备份。
  ///
  /// 返回检查结果：notConfigured / online / offline
  Future<SyncServerStatus> startupCheck() async {
    final config = await loadConfig();

    if (config == null) {
      return SyncServerStatus.notConfigured;
    }

    final service = WebdavService(config);

    try {
      await service.ping();
    } catch (_) {
      return SyncServerStatus.offline;
    }

    // 服务器可用，按频率配置决定是否自动备份
    if (await shouldAutoBackup()) {
      try {
        await backupNow();
      } catch (_) {
        // 自动备份失败不打断启动，仅本次跳过
      }
    }

    return SyncServerStatus.online;
  }

  /// 根据配置与最后备份时间，判断现在是否应该自动备份
  Future<bool> shouldAutoBackup() async {
    final config = await loadConfig();

    if (config == null) {
      return false;
    }

    final now = DateTime.now().millisecondsSinceEpoch;

    switch (config.autoBackup) {
      case SyncConfig.autoBackupAlways:
        return true;

      case SyncConfig.autoBackupOff:
        return false;

      case SyncConfig.autoBackupWeekly:
        final last = await getLastBackupAt();
        if (last == null) {
          return true;
        }
        return now - last > const Duration(days: 7).inMilliseconds;

      case SyncConfig.autoBackupDaily:
      default:
        final last = await getLastBackupAt();
        if (last == null) {
          return true;
        }
        return now - last > const Duration(days: 1).inMilliseconds;
    }
  }
}
