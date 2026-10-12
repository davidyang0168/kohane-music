import 'dart:convert';
import 'dart:io';

import '../../../data/settings_database.dart';

/// WebDAV 信息持久化存储。
///
/// 勾选"记住 WebDAV 信息"后，把服务器地址、用户名、远端目录
/// （不包含密码）写入系统 Music 目录下的隐藏文件 .kohane_music.json。
///
/// 用途：App 卸载重装后 app_settings 会被清除，但该文件不会，
/// 重新进入同步设置页时可自动回填输入框。
///
/// 勾选状态本身记录在 app_settings 的 sync_remember_webdav 中。
class WebdavProfileStore {
  WebdavProfileStore._();

  /// app_settings 中记录"是否记住"的 key
  static const String _rememberKey = 'sync_remember_webdav';

  /// 系统 Music 目录（与默认扫描目录一致）
  static const String _musicDir = '/storage/emulated/0/Music';

  /// 隐藏文件名（以 . 开头）
  static const String _fileName = '.kohane_music.json';

  static File get _file => File('$_musicDir/$_fileName');

  // ============================================================
  // 勾选状态（记录在 app_settings，默认 true）
  // ============================================================

  /// 是否勾选了"记住 WebDAV 信息"，默认 true
  static Future<bool> isRememberEnabled() async {
    final raw = await SettingsDatabase().getSetting(_rememberKey);

    if (raw == null) {
      return true;
    }

    return raw == '1' || raw == 'true';
  }

  static Future<void> setRememberEnabled(bool enabled) {
    return SettingsDatabase().setSetting(
      key: _rememberKey,
      value: enabled ? '1' : '0',
      shortDescription: '记住 WebDAV 信息',
      fullDescription:
          '是否将 WebDAV 服务器地址、用户名、远端目录持久化到系统 Music 目录的 .kohane_music.json 隐藏文件中，默认开启。',
    );
  }

  // ============================================================
  // 文件读写
  // ============================================================

  /// 读取保存的 WebDAV 信息。
  ///
  /// 文件不存在、无读取权限或内容损坏时返回 null。
  static Future<Map<String, dynamic>?> read() async {
    try {
      final file = _file;

      if (!await file.exists()) {
        return null;
      }

      final decoded = jsonDecode(await file.readAsString());

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  /// 保存 WebDAV 信息到隐藏文件
  static Future<void> write({
    required String serverUrl,
    required String username,
    required String remotePath,
  }) async {
    // 目录不存在时先创建
    await Directory(_musicDir).create(recursive: true);

    await _file.writeAsString(
      jsonEncode({
        'serverUrl': serverUrl,
        'username': username,
        'remotePath': remotePath,
      }),
    );
  }

  /// 删除已保存的信息（取消勾选时调用），文件不存在时静默跳过
  static Future<void> delete() async {
    try {
      final file = _file;

      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
