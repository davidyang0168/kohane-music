import 'package:webdav_client/webdav_client.dart' as webdav;

import '../models/sync_config.dart';

/// 远端备份文件信息。
class RemoteBackup {
  final String name;
  final int size;
  final DateTime? mTime;

  const RemoteBackup({required this.name, required this.size, this.mTime});
}

/// WebDAV 底层操作封装。
///
/// 依赖 webdav_client 包：
/// - newClient(url, user, password) 创建客户端（自动处理认证）
/// - ping / mkdirAll / readDir / writeFromFile / read2File / remove
class WebdavService {
  WebdavService(this._config);

  final SyncConfig _config;

  /// 连接超时（毫秒）
  static const int _connectTimeout = 10000;

  /// 传输超时（毫秒），数据库文件较大时给足时间
  static const int _transferTimeout = 60000;

  /// ping 重试间隔
  static const Duration _retryDelay = Duration(seconds: 1);

  webdav.Client _createClient() {
    final client = webdav.newClient(
      _normalizeUrl(_config.serverUrl),
      user: _config.username,
      password: _config.password,
    );

    client.setHeaders({'accept-charset': 'utf-8'});
    client.setConnectTimeout(_connectTimeout);
    client.setSendTimeout(_transferTimeout);
    client.setReceiveTimeout(_transferTimeout);

    return client;
  }

  /// 规范化服务器地址：去掉末尾斜杠（根路径除外）
  static String _normalizeUrl(String url) {
    final u = url.trim();
    if (u.length > 'https://'.length && u.endsWith('/')) {
      return u.substring(0, u.length - 1);
    }
    return u;
  }

  /// 检测服务器是否可以连接（含认证）。
  ///
  /// 当前使用的"优选 IP"链路存在间歇性 reset（curl 实测同样复现），
  /// 这里自动重试：最多尝试 [retries] 次，只要有一次成功即视为在线，
  /// 全部失败才抛出最后一次异常。
  Future<void> ping({int retries = 5}) async {
    Object? lastError;

    for (var attempt = 1; attempt <= retries; attempt++) {
      try {
        await _createClient().ping();
        return;
      } catch (e) {
        lastError = e;

        // 不是最后一次尝试时，稍等片刻再重试
        if (attempt < retries) {
          await Future.delayed(_retryDelay);
        }
      }
    }

    throw lastError ?? StateError('连接服务器失败');
  }

  /// 确保远端备份目录存在（不存在则递归创建）
  Future<void> ensureRemoteDir() async {
    await _createClient().mkdirAll('/${_config.effectiveRemotePath}');
  }

  /// 上传本地文件到远端备份目录
  Future<void> uploadFile(String localPath, String remoteFileName) async {
    await _createClient().writeFromFile(
      localPath,
      '/${_config.effectiveRemotePath}/$remoteFileName',
    );
  }

  /// 获取远端备份列表，按文件名倒序（时间戳命名，新的在前）
  Future<List<RemoteBackup>> listBackups() async {
    final files = await _createClient().readDir(
      '/${_config.effectiveRemotePath}',
    );

    final backups = files
        .where((f) => !(f.isDir ?? false))
        .where(
          (f) =>
              (f.name ?? '').startsWith('music_app_') &&
              (f.name ?? '').endsWith('.db'),
        )
        .map(
          (f) => RemoteBackup(
            name: f.name ?? '',
            size: f.size ?? 0,
            mTime: f.mTime,
          ),
        )
        .toList();

    backups.sort((a, b) => b.name.compareTo(a.name));
    return backups;
  }

  /// 下载备份文件到本地路径
  Future<void> downloadFile(String remoteFileName, String localSavePath) async {
    await _createClient().read2File(
      '/${_config.effectiveRemotePath}/$remoteFileName',
      localSavePath,
    );
  }

  /// 删除远端备份文件
  Future<void> deleteBackup(String remoteFileName) async {
    await _createClient().remove('/${_config.effectiveRemotePath}/$remoteFileName');
  }
}