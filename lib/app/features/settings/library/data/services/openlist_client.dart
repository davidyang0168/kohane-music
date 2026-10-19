import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/media_source_model.dart';

/// OpenList / Alist 兼容 API 客户端。
///
/// 文档：https://fox.oplist.org/llms.txt
/// - 登录 POST /api/auth/login
/// - 列目录 POST /api/fs/list
/// - 文件信息 POST /api/fs/get
/// Authorization 使用裸 JWT（无 Bearer 前缀）。
class OpenListClient {
  OpenListClient({HttpClient? httpClient}) : _http = httpClient ?? HttpClient();

  final HttpClient _http;

  static const Set<String> audioExtensions = {
    'mp3',
    'flac',
    'm4a',
    'aac',
    'wav',
    'ogg',
    'opus',
    'wma',
    'ape',
    'dsf',
    'dff',
    'aiff',
    'aif',
    'alac',
    'tak',
    'tta',
    'wv',
  };

  void close() {
    _http.close(force: true);
  }

  Future<Map<String, dynamic>> _postJson({
    required String baseUrl,
    required String apiPath,
    required Map<String, dynamic> body,
    String? token,
  }) async {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final uri = Uri.parse('$base$apiPath');
    final request = await _http.postUrl(uri);
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    if (token != null && token.isNotEmpty) {
      // OpenList：Authorization 直接放 JWT，不加 Bearer
      request.headers.set(HttpHeaders.authorizationHeader, token);
    }
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('响应格式异常');
    }
    final code = decoded['code'];
    if (code != 200) {
      throw Exception(decoded['message']?.toString() ?? '请求失败 ($code)');
    }
    return decoded;
  }

  /// 登录并返回 token。
  Future<String> login({
    required String baseUrl,
    required String username,
    required String password,
    String? otpCode,
  }) async {
    final body = <String, dynamic>{
      'username': username,
      'password': password,
    };
    if (otpCode != null && otpCode.trim().isNotEmpty) {
      body['otp_code'] = otpCode.trim();
    }
    final decoded = await _postJson(
      baseUrl: baseUrl,
      apiPath: '/api/auth/login',
      body: body,
    );
    final data = decoded['data'];
    if (data is Map<String, dynamic>) {
      final token = data['token']?.toString();
      if (token != null && token.isNotEmpty) return token;
    }
    throw Exception('登录成功但未返回 token');
  }

  /// 列目录一页。
  Future<({List<OpenListFsObject> content, int total})> listDir({
    required String baseUrl,
    required String token,
    required String path,
    int page = 1,
    int perPage = 100,
    bool refresh = false,
  }) async {
    final decoded = await _postJson(
      baseUrl: baseUrl,
      apiPath: '/api/fs/list',
      token: token,
      body: {
        'path': path.isEmpty ? '/' : path,
        'password': '',
        'page': page,
        'per_page': perPage,
        'refresh': refresh,
      },
    );
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      return (content: <OpenListFsObject>[], total: 0);
    }
    final raw = data['content'];
    final list = <OpenListFsObject>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          list.add(OpenListFsObject.fromJson(item, parentPath: path));
        }
      }
    }
    final total = (data['total'] as num?)?.toInt() ?? list.length;
    return (content: list, total: total);
  }

  /// 递归列出目录下全部音频文件（含子目录）。
  Future<List<OpenListFsObject>> listAudioFilesRecursive({
    required String baseUrl,
    required String token,
    required String rootPath,
    int maxDepth = 12,
    int maxFiles = 8000,
  }) async {
    final result = <OpenListFsObject>[];
    final queue = <({String path, int depth})>[
      (path: _normalizePath(rootPath), depth: 0),
    ];

    while (queue.isNotEmpty) {
      if (result.length >= maxFiles) break;
      final current = queue.removeAt(0);
      if (current.depth > maxDepth) continue;

      var page = 1;
      while (true) {
        final pageData = await listDir(
          baseUrl: baseUrl,
          token: token,
          path: current.path,
          page: page,
          perPage: 100,
        );
        if (pageData.content.isEmpty) break;

        for (final obj in pageData.content) {
          if (obj.isDir) {
            queue.add((path: obj.fullPath, depth: current.depth + 1));
          } else if (obj.isAudio) {
            result.add(obj);
            if (result.length >= maxFiles) break;
          }
        }

        if (page * 100 >= pageData.total) break;
        page++;
      }
    }

    return result;
  }

  /// 获取单个文件信息（含 sign / raw_url）。
  Future<OpenListFsObject> getFile({
    required String baseUrl,
    required String token,
    required String path,
  }) async {
    final decoded = await _postJson(
      baseUrl: baseUrl,
      apiPath: '/api/fs/get',
      token: token,
      body: {
        'path': path,
        'password': '',
      },
    );
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw Exception('无法获取文件信息');
    }
    return OpenListFsObject.fromJson(data, parentPath: _parentOf(path));
  }

  /// 构造可播放的直链。
  ///
  /// 优先 [OpenListFsObject.rawUrl]（fs/get 返回）；
  /// 将其中的 127.0.0.1/localhost 重写为配置的主机；
  /// `/p/` 代理路径改为 `/d/` 更利于直链拉取。
  /// 无 raw_url 时回退：`{base}/d{logicalPath}?sign=`。
  String buildPlaybackUrl({
    required String baseUrl,
    required OpenListFsObject file,
    String? logicalPath,
  }) {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }

    final raw = file.rawUrl?.trim() ?? '';
    debugPrint('[KohanePlay] buildPlaybackUrl rawUrl="$raw" base=$base');
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      var url = _rewriteHostToBase(raw, base);
      debugPrint('[KohanePlay] buildPlaybackUrl after host rewrite=$url');
      if (url.contains('/p/')) {
        url = url.replaceFirst('/p/', '/d/');
        debugPrint('[KohanePlay] buildPlaybackUrl /p/ -> /d/ => $url');
      }
      return url;
    }

    final path = (logicalPath ?? file.fullPath).trim();
    final normalized = path.startsWith('/') ? path : '/$path';
    final encoded = normalized
        .split('/')
        .map((s) => s.isEmpty ? '' : Uri.encodeComponent(s))
        .join('/');
    final sign = file.sign.trim();
    final result = sign.isNotEmpty
        ? '$base/d$encoded?sign=${Uri.encodeQueryComponent(sign)}'
        : '$base/d$encoded';
    debugPrint(
      '[KohanePlay] buildPlaybackUrl fallback path=$normalized signLen=${sign.length} => $result',
    );
    return result;
  }

  /// 把 raw_url 里的 127.0.0.1 / localhost 换成用户配置的主机。
  static String _rewriteHostToBase(String url, String baseUrl) {
    try {
      final u = Uri.parse(url);
      final b = Uri.parse(baseUrl);
      if (u.host == '127.0.0.1' ||
          u.host == 'localhost' ||
          u.host.isEmpty) {
        return u
            .replace(
              scheme: b.scheme.isEmpty ? u.scheme : b.scheme,
              host: b.host,
              port: b.hasPort ? b.port : null,
            )
            .toString();
      }
      return url;
    } catch (_) {
      return url;
    }
  }

  /// 跟随 302/301 等跳转，得到最终可播 URL。
  ///
  /// just_audio / ExoPlayer 对「带 Authorization 的跳转」支持不稳定，
  /// 先在客户端解开跳转，再交给播放器播最终源链。
  ///
  /// 返回 (finalUrl, stillNeedsAuth)：
  /// - 仍落在同一 OpenList 主机时可能仍需 JWT；
  /// - 跳到对象存储/CDN 后一般不再带 Authorization。
  Future<({String url, bool sameHost})> followRedirects({
    required String url,
    String? authorization,
    String? openListHost,
    int maxHops = 8,
  }) async {
    var current = url;
    final originalHost = Uri.tryParse(url)?.host ?? '';
    final baseHost = (openListHost ?? originalHost).trim();
    debugPrint(
      '[KohanePlay] followRedirects start url=$url originalHost=$originalHost openListHost=$baseHost auth=${authorization != null && authorization.isNotEmpty}',
    );

    for (var i = 0; i < maxHops; i++) {
      final uri = Uri.parse(current);
      final request = await _http.openUrl('HEAD', uri);
      request.followRedirects = false;
      request.maxRedirects = 0;
      if (authorization != null &&
          authorization.isNotEmpty &&
          (uri.host == originalHost || i == 0)) {
        request.headers.set(HttpHeaders.authorizationHeader, authorization);
      }
      final response = await request.close();
      // 读完 body，避免连接泄漏
      await response.drain<void>();

      final code = response.statusCode;
      final locHdr = response.headers.value(HttpHeaders.locationHeader);
      debugPrint(
        '[KohanePlay] followRedirects hop=$i method=HEAD code=$code location=$locHdr current=$current',
      );
      if (code >= 300 && code < 400) {
        final loc = locHdr;
        if (loc == null || loc.isEmpty) {
          break;
        }
        current = uri.resolve(loc).toString();
        continue;
      }

      // 部分服务 HEAD 不支持，改用 GET 只读状态
      if (code == 405 || code == 501) {
        final getReq = await _http.openUrl('GET', uri);
        getReq.followRedirects = false;
        getReq.maxRedirects = 0;
        if (authorization != null &&
            authorization.isNotEmpty &&
            (uri.host == originalHost || i == 0)) {
          getReq.headers.set(HttpHeaders.authorizationHeader, authorization);
        }
        // 只取头部，不下载整文件
        getReq.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
        final getResp = await getReq.close();
        await getResp.drain<void>();
        final gCode = getResp.statusCode;
        final gLoc = getResp.headers.value(HttpHeaders.locationHeader);
        debugPrint(
          '[KohanePlay] followRedirects hop=$i method=GET code=$gCode location=$gLoc',
        );
        if (gCode >= 300 && gCode < 400) {
          final loc = gLoc;
          if (loc == null || loc.isEmpty) break;
          current = uri.resolve(loc).toString();
          continue;
        }
      }

      break;
    }

    final finalHost = Uri.tryParse(current)?.host ?? '';
    // sameHost = 最终是否仍在 OpenList 配置主机上（不是 CDN 自己的 host）
    final sameHost = finalHost.isNotEmpty &&
        baseHost.isNotEmpty &&
        (finalHost == baseHost ||
            (baseHost == '127.0.0.1' && finalHost == 'localhost') ||
            (baseHost == 'localhost' && finalHost == '127.0.0.1'));
    debugPrint(
      '[KohanePlay] followRedirects done final=$current sameHost=$sameHost finalHost=$finalHost openListHost=$baseHost',
    );
    return (url: current, sameHost: sameHost);
  }

  /// 确保有有效 token（空或失败时重新登录）。
  Future<String> ensureToken(MediaSourceModel source) async {
    if (source.token.trim().isNotEmpty) {
      return source.token.trim();
    }
    return login(
      baseUrl: source.baseUrl,
      username: source.username,
      password: source.password,
    );
  }

  static String _normalizePath(String path) {
    var p = path.trim();
    if (p.isEmpty) return '/';
    if (!p.startsWith('/')) p = '/$p';
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static String _parentOf(String path) {
    final p = _normalizePath(path);
    final idx = p.lastIndexOf('/');
    if (idx <= 0) return '/';
    return p.substring(0, idx);
  }

  /// Range 拉取文件前缀。
  ///
  /// 返回 null 表示请求失败。
  /// [RangeFetchResult.isPartial] 为 true 表示服务端返回了 206。
  Future<RangeFetchResult?> fetchRangeBytes({
    required String url,
    required int maxBytes,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = Uri.parse(url);
      final request = await _http.getUrl(uri);
      request.headers.set('Range', 'bytes=0-${maxBytes - 1}');
      headers?.forEach((k, v) {
        request.headers.set(k, v);
      });
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      final status = response.statusCode;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
        if (builder.length >= maxBytes) break;
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return null;
      final isPartial = status == 206;
      final out = bytes.length > maxBytes ? bytes.sublist(0, maxBytes) : bytes;
      return RangeFetchResult(
        bytes: Uint8List.fromList(out),
        isPartial: isPartial,
        statusCode: status,
      );
    } catch (e) {
      debugPrint('[OpenList] fetchRangeBytes failed: $e');
      return null;
    }
  }
}

/// OpenList 目录/文件对象。
class OpenListFsObject {
  OpenListFsObject({
    required this.name,
    required this.size,
    required this.isDir,
    required this.fullPath,
    this.sign = '',
    this.thumb = '',
    this.type = 0,
    this.modified,
    this.rawUrl,
  });

  final String name;
  final int size;
  final bool isDir;
  final String fullPath;
  final String sign;
  final String thumb;
  final int type;
  final String? modified;
  final String? rawUrl;

  bool get isAudio {
    if (isDir) return false;
    // type 3 = Audio（OpenList 文档）
    if (type == 3) return true;
    final ext = extension.toLowerCase();
    return OpenListClient.audioExtensions.contains(ext);
  }

  String get extension {
    final i = name.lastIndexOf('.');
    if (i < 0 || i == name.length - 1) return '';
    return name.substring(i + 1);
  }

  factory OpenListFsObject.fromJson(
    Map<String, dynamic> json, {
    required String parentPath,
  }) {
    final name = json['name']?.toString() ?? '';
    final isDir = json['is_dir'] == true;

    // list 接口通常只有 name，用父路径拼接逻辑路径；
    // get 接口可能带 raw 系统 path，仍以 parent+name 为准（对挂载路径更稳）。
    final parent = parentPath.endsWith('/') && parentPath.length > 1
        ? parentPath.substring(0, parentPath.length - 1)
        : parentPath;
    final full =
        parent == '/' || parent.isEmpty ? '/$name' : '$parent/$name';

    return OpenListFsObject(
      name: name,
      size: (json['size'] as num?)?.toInt() ?? 0,
      isDir: isDir,
      fullPath: full,
      sign: json['sign']?.toString() ?? '',
      thumb: json['thumb']?.toString() ?? '',
      type: (json['type'] as num?)?.toInt() ?? 0,
      modified: json['modified']?.toString(),
      rawUrl: json['raw_url']?.toString(),
    );
  }
}


/// Range 读取结果。
class RangeFetchResult {
  const RangeFetchResult({
    required this.bytes,
    required this.isPartial,
    required this.statusCode,
  });

  final Uint8List bytes;
  final bool isPartial;
  final int statusCode;
}
