/// 同步服务器连接状态。
enum SyncServerStatus {
  /// 尚未检查
  unknown,

  /// 正在检查
  checking,

  /// 未配置同步
  notConfigured,

  /// 服务器可用
  online,

  /// 服务器不可用
  offline,
}

/// 同步配置模型。
///
/// 当前仅支持 WebDAV，scheme 字段为以后扩展其他方案预留。
class SyncConfig {
  /// 同步方案：WebDAV
  static const String schemeWebdav = 'webdav';

  // ============================================================
  // 自动备份频率选项
  // ============================================================

  /// 每次启动都备份
  static const String autoBackupAlways = 'always';

  /// 每天最多备份一次
  static const String autoBackupDaily = 'daily';

  /// 每周最多备份一次
  static const String autoBackupWeekly = 'weekly';

  /// 关闭自动备份
  static const String autoBackupOff = 'off';

  /// 自动备份频率可选项（值 -> 显示文案）
  static const List<MapEntry<String, String>> frequencyOptions = [
    MapEntry(autoBackupAlways, '每次启动'),
    MapEntry(autoBackupDaily, '每天一次'),
    MapEntry(autoBackupWeekly, '每周一次'),
    MapEntry(autoBackupOff, '关闭自动备份'),
  ];

  /// 远端默认备份目录（用户留空时使用）
  static const String defaultRemotePath = 'kohane_music';

  /// 同步方案，当前固定为 [schemeWebdav]
  final String scheme;

  /// 服务器地址，如 https://example.com:5005/webdav
  final String serverUrl;

  final String username;
  final String password;

  /// 远端备份目录，留空时使用 [defaultRemotePath]
  final String remotePath;

  /// 自动备份频率：always / daily / weekly / off
  final String autoBackup;

  const SyncConfig({
    required this.scheme,
    required this.serverUrl,
    required this.username,
    required this.password,
    this.remotePath = '',
    this.autoBackup = autoBackupDaily,
  });

  /// 实际生效的远端目录（去掉首尾斜杠，空则用默认目录）
  String get effectiveRemotePath {
    final p = remotePath.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    return p.isEmpty ? defaultRemotePath : p;
  }

  factory SyncConfig.fromJson(Map<String, dynamic> json) {
    return SyncConfig(
      scheme: json['scheme'] as String? ?? schemeWebdav,
      serverUrl: json['serverUrl'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      remotePath: json['remotePath'] as String? ?? '',
      autoBackup: json['autoBackup'] as String? ?? autoBackupDaily,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'scheme': scheme,
      'serverUrl': serverUrl,
      'username': username,
      'password': password,
      'remotePath': remotePath,
      'autoBackup': autoBackup,
    };
  }

  SyncConfig copyWith({
    String? scheme,
    String? serverUrl,
    String? username,
    String? password,
    String? remotePath,
    String? autoBackup,
  }) {
    return SyncConfig(
      scheme: scheme ?? this.scheme,
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      remotePath: remotePath ?? this.remotePath,
      autoBackup: autoBackup ?? this.autoBackup,
    );
  }
}
