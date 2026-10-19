import 'package:flutter/foundation.dart';

import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/data/repositories/media_source_repository.dart';
import '../../../settings/library/data/services/openlist_client.dart';
import '../../../settings/library/data/services/remote_audio_cache_service.dart';
import '../../../settings/library/data/services/remote_cache_settings.dart';
import '../models/song_model.dart';

/// 可交给 just_audio 的播放源描述。

/// 媒体服务器不可用（未启动、地址错误、网络不通等）。
///
/// 供 UI 展示友好提示，避免表现为未处理异常。
class MediaSourceUnavailableException implements Exception {
  MediaSourceUnavailableException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

String mediaSourceErrorMessage(Object error) {
  final s = error.toString().toLowerCase();
  if (s.contains('connection refused') ||
      s.contains('connection reset') ||
      s.contains('network is unreachable') ||
      s.contains('failed host lookup') ||
      s.contains('errno = 111') ||
      s.contains('errno = 101') ||
      s.contains('socketexception')) {
    return '无法连接媒体服务器，请确认 OpenList 已启动且地址可访问';
  }
  if (s.contains('timed out') || s.contains('timeout')) {
    return '连接媒体服务器超时，请检查网络或服务器地址';
  }
  if (s.contains('401') || s.contains('unauthorized') || s.contains('登录')) {
    return '媒体服务器登录失败，请检查账号密码或重新测试连接';
  }
  if (error is MediaSourceUnavailableException) {
    return error.message;
  }
  return '暂时无法播放该歌曲，请稍后重试';
}

class PlayableMedia {
  const PlayableMedia({
    required this.uri,
    this.headers,
  });

  /// 本地绝对路径，或 http(s) 直链。
  final String uri;

  /// 仅 http(s) 时使用（如 OpenList Authorization）。
  final Map<String, String>? headers;

  bool get isNetwork =>
      uri.startsWith('http://') || uri.startsWith('https://');
}

/// 将 [SongModel] 解析为 just_audio 可播放源。

/// Android 默认禁止 cleartext HTTP；外链尽量升到 https。
/// 本机 OpenList（127.0.0.1 / localhost）保持 http。
String preferHttps(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'http') return url;
  final host = uri.host;
  if (host == '127.0.0.1' || host == 'localhost') return url;
  return uri.replace(scheme: 'https').toString();
}

class MediaPlaybackResolver {
  MediaPlaybackResolver({
    MediaSourceRepository? mediaSourceRepository,
    OpenListClient? client,
  }) : _sources = mediaSourceRepository ?? MediaSourceRepository(),
       _client = client ?? OpenListClient();

  final MediaSourceRepository _sources;
  final OpenListClient _client;

  Future<PlayableMedia> resolve(SongModel song) async {
    debugPrint(
      '[KohanePlay] resolve start '
      'id=${song.id} sourceType=${song.sourceType} '
      'sourceId=${song.sourceId} path=${song.path}',
    );

    if (song.isLocalSource) {
      final p = song.path.trim();
      if (p.isEmpty) {
        throw StateError('本地歌曲路径为空: ${song.id}');
      }
      debugPrint('[KohanePlay] resolve local uri=$p');
      return PlayableMedia(uri: p);
    }

    if (song.isOpenListSource) {
      return _resolveOpenList(song);
    }

    final p = song.path.trim();
    if (p.startsWith('http://') || p.startsWith('https://')) {
      debugPrint('[KohanePlay] resolve raw-http uri=$p');
      return PlayableMedia(uri: p);
    }
    throw StateError('不支持的歌曲来源: ${song.sourceType}');
  }

  /// 兼容旧调用：只返回 uri 字符串。
  Future<String> resolvePlayablePath(SongModel song) async {
    return (await resolve(song)).uri;
  }

  Future<PlayableMedia> _resolveOpenList(SongModel song) async {
    final sourceId = song.sourceId;
    if (sourceId == null || sourceId.isEmpty) {
      throw StateError('远程歌曲缺少 source_id');
    }
    // 完整本地缓存优先（仍是远程源记录，只是文件在私有缓存目录）
    try {
      final cfg = await RemoteCacheConfig.load();
      if (cfg.enabled) {
        final local = await RemoteAudioCacheService.instance.localPathIfComplete(song);
        if (local != null) {
          debugPrint('[KohanePlay] resolve openlist from CACHE $local');
          return PlayableMedia(uri: local);
        }
      }
    } catch (e) {
      debugPrint('[KohanePlay] cache lookup skip: $e');
    }
    final source = await _sources.getSourceById(sourceId);
    if (source == null) {
      throw StateError('找不到媒体服务器配置');
    }

    debugPrint(
      '[KohanePlay] openlist config '
      'baseUrl=${source.baseUrl} rootPath=${source.rootPath} '
      'tokenLen=${source.token.trim().length}',
    );

    var token = source.token.trim();

    Future<OpenListFsObject> fetch(String t) {
      debugPrint(
        '[KohanePlay] fs/get request path=${song.path} tokenLen=${t.length}',
      );
      return _client.getFile(
        baseUrl: source.baseUrl,
        token: t,
        path: song.path,
      );
    }

    OpenListFsObject file;
    try {
      if (token.isEmpty) {
        debugPrint('[KohanePlay] token empty, login…');
        token = await _client.login(
          baseUrl: source.baseUrl,
          username: source.username,
          password: source.password,
        );
        debugPrint('[KohanePlay] login ok tokenLen=${token.length}');
      }
      file = await fetch(token);
    } catch (e, st) {
      debugPrint('[KohanePlay] fs/get or token failed: $e');
      debugPrint('[KohanePlay] stack: $st');
      // 连接类错误：服务器未开/地址不可达，再 login 也无意义
      final msg = mediaSourceErrorMessage(e);
      if (msg.contains('无法连接') || msg.contains('超时')) {
        throw MediaSourceUnavailableException(msg, cause: e);
      }
      try {
        token = await _client.login(
          baseUrl: source.baseUrl,
          username: source.username,
          password: source.password,
        );
        debugPrint('[KohanePlay] re-login ok tokenLen=${token.length}');
        await _sources.saveSource(
          source.copyWith(
            token: token,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        file = await fetch(token);
      } catch (e2, st2) {
        debugPrint('[KohanePlay] re-login/fetch failed: $e2');
        debugPrint('[KohanePlay] stack: $st2');
        throw MediaSourceUnavailableException(
          mediaSourceErrorMessage(e2),
          cause: e2,
        );
      }
    }

    debugPrint(
      '[KohanePlay] fs/get result name=${file.name} size=${file.size} '
      'fullPath=${file.fullPath} signLen=${file.sign.length} '
      'rawUrl=${file.rawUrl} type=${file.type}',
    );

    if (token != source.token) {
      await _sources.saveSource(
        source.copyWith(
          token: token,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }

    final url = _client.buildPlaybackUrl(
      baseUrl: source.baseUrl,
      file: file,
      logicalPath: song.path,
    );
    debugPrint('[KohanePlay] buildPlaybackUrl => $url');

    final openListHost = Uri.tryParse(source.baseUrl)?.host ?? '';
    final urlHost = Uri.tryParse(url)?.host ?? '';

    // raw_url 已是网易/对象存储等外链：不要跟跳、不要带 OpenList JWT。
    // 日志证据：sameHost 曾用 CDN 自身 host 比较，把 Authorization 打到 music.126.net。
    final isOnOpenListHost = openListHost.isNotEmpty &&
        (urlHost == openListHost ||
            urlHost == '127.0.0.1' ||
            urlHost == 'localhost');

    if (!isOnOpenListHost) {
      final httpsUrl = preferHttps(url);
      debugPrint(
        '[KohanePlay] playable external host=$urlHost '
        '(openListHost=$openListHost) no Authorization https=$httpsUrl',
      );
      return PlayableMedia(uri: httpsUrl);
    }

    try {
      final followed = await _client.followRedirects(
        url: url,
        authorization: token,
        openListHost: openListHost,
      );
      debugPrint(
        '[KohanePlay] followRedirects final=${followed.url} '
        'sameHost=${followed.sameHost}',
      );
      if (!followed.sameHost) {
        final httpsUrl = preferHttps(followed.url);
        debugPrint(
          '[KohanePlay] playable after-redirect external no Authorization https=$httpsUrl',
        );
        return PlayableMedia(uri: httpsUrl);
      }
      debugPrint('[KohanePlay] playable openlist host with Authorization');
      return PlayableMedia(
        uri: followed.url,
        headers: {'Authorization': token},
      );
    } catch (e, st) {
      debugPrint('[KohanePlay] followRedirects failed: $e');
      debugPrint('[KohanePlay] stack: $st');
      debugPrint('[KohanePlay] fallback openlist url with Authorization');
      return PlayableMedia(
        uri: url,
        headers: {'Authorization': token},
      );
    }
  }
}
