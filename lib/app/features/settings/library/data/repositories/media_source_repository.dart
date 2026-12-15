import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../../data/settings_database.dart';
import '../datasources/media_source_database.dart';
import '../models/media_source_model.dart';

/// 媒体来源仓库。
///
/// 负责：
/// - media_sources CRUD
/// - OpenList 登录探测并回写 token
/// - 乐库「当前来源过滤」读写（app_settings）
class MediaSourceRepository {
  MediaSourceRepository({
    MediaSourceDatabase? database,
    SettingsDatabase? settingsDatabase,
  }) : _database = database ?? MediaSourceDatabase.instance,
       _settings = settingsDatabase ?? SettingsDatabase();

  final MediaSourceDatabase _database;
  final SettingsDatabase _settings;

  static const String librarySourceFilterKey = 'library_media_source_filter';

  Future<List<MediaSourceModel>> getAllSources() {
    return _database.getAll();
  }

  Future<List<MediaSourceModel>> getEnabledSources() {
    return _database.getEnabled();
  }

  Future<MediaSourceModel?> getSourceById(String id) {
    return _database.getById(id);
  }

  /// 新增或更新服务器配置。
  Future<void> saveSource(MediaSourceModel source) async {
    final existing = await _database.getById(source.id);
    if (existing == null) {
      await _database.insert(source);
    } else {
      await _database.update(source);
    }
  }

  Future<void> deleteSource(String id) async {
    await _database.delete(id);

    // 若当前过滤指向已删源，回退到本地。
    final filter = await getLibrarySourceFilter();
    if (filter.sourceId == id) {
      await setLibrarySourceFilter(LibrarySourceFilter.local);
    }
  }

  Future<LibrarySourceFilter> getLibrarySourceFilter() async {
    final raw = await _settings.getSetting(librarySourceFilterKey);
    return LibrarySourceFilter.fromStorage(raw);
  }

  Future<void> setLibrarySourceFilter(LibrarySourceFilter filter) async {
    await _settings.setSetting(
      key: librarySourceFilterKey,
      value: filter.value,
      shortDescription: '乐库来源过滤',
      fullDescription:
          '全部歌曲页当前选中的媒体来源：local 仅本地；all 全部；'
          'source:{id} 指定 media_sources 中的服务器。',
    );
  }

  /// 生成稳定 id（同一 baseUrl + username + rootPath 保持同一 id，便于覆盖更新）。
  ///
  /// 同一地址、同一账号、不同音乐根目录会得到不同 id，可共存。
  String createSourceId({
    required MediaSourceType type,
    required String baseUrl,
    required String username,
    String rootPath = '/',
  }) {
    final normalized = baseUrl.trim().toLowerCase();
    var root = rootPath.trim();
    if (root.isEmpty) root = '/';
    if (!root.startsWith('/')) root = '/$root';
    // 去掉末尾斜杠（根路径 `/` 除外），避免 `/music` 与 `/music/` 算出不同 id
    while (root.length > 1 && root.endsWith('/')) {
      root = root.substring(0, root.length - 1);
    }
    final key = '${type.name}|$normalized|${username.trim()}|$root';
    return sha256.convert(utf8.encode(key)).toString().substring(0, 32);
  }

  /// 调用 OpenList `/api/auth/login` 验证账号并返回 token。
  ///
  /// 文档：https://fox.oplist.org/364155678e0.md
  /// Authorization 使用裸 JWT（无 Bearer 前缀）。
  Future<String> loginOpenList({
    required String baseUrl,
    required String username,
    required String password,
    String? otpCode,
  }) async {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.isEmpty) {
      throw Exception('服务器地址不能为空');
    }

    final uri = Uri.parse('$url/api/auth/login');
    final body = <String, dynamic>{
      'username': username,
      'password': password,
    };
    if (otpCode != null && otpCode.trim().isNotEmpty) {
      body['otp_code'] = otpCode.trim();
    }

    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();

      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('登录响应格式异常');
      }

      final code = decoded['code'];
      if (code != 200) {
        final message = decoded['message']?.toString() ?? '登录失败';
        throw Exception(message);
      }

      final data = decoded['data'];
      if (data is Map<String, dynamic>) {
        final token = data['token']?.toString();
        if (token != null && token.isNotEmpty) {
          return token;
        }
      }
      throw Exception('登录成功但未返回 token');
    } on SocketException {
      throw Exception('无法连接服务器，请检查地址与网络');
    } on HandshakeException {
      throw Exception('HTTPS 证书或协议错误');
    } finally {
      client.close(force: true);
    }
  }

  /// 测试连接：登录成功则写回 token 并返回更新后的模型。
  Future<MediaSourceModel> testAndUpdateToken(MediaSourceModel source) async {
    final token = await loginOpenList(
      baseUrl: source.baseUrl,
      username: source.username,
      password: source.password,
    );
    final updated = source.copyWith(
      token: token,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await saveSource(updated);
    return updated;
  }
}
