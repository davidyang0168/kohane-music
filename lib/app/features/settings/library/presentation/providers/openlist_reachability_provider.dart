import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../songs/data/models/song_model.dart';
import '../../../../songs/presentation/providers/song_list_provider.dart';
import '../../data/models/media_source_model.dart';
import '../../data/services/openlist_client.dart';
import '../../data/services/remote_audio_cache_service.dart';
import 'media_source_provider.dart';

/// 当前乐库过滤对应的 OpenList 是否可达。
///
/// - `null`：当前不是单一 OpenList 源（本地 / 全部），不做离线限制
/// - `true` / `false`：已探测
final openListCurrentSourceReachableProvider =
    StateProvider<bool?>((ref) => null);

/// 探测中（切换源时短暂 true，避免误灰）。
final openListReachabilityCheckingProvider =
    StateProvider<bool>((ref) => false);

/// 服务器不可达时，仍可播放的「已完整缓存」远程 song id。
final openListOfflineCachedSongIdsProvider =
    FutureProvider.autoDispose<Set<String>>((ref) async {
  final reachable = ref.watch(openListCurrentSourceReachableProvider);
  if (reachable != false) {
    return const <String>{};
  }
  final filter =
      ref.watch(librarySourceFilterProvider).value ?? LibrarySourceFilter.local;
  final sourceId = filter.sourceId;
  if (sourceId == null) {
    return const <String>{};
  }

  final songs = await ref.watch(songsProvider.future);
  final remote = songs.where(
    (s) => s.isOpenListSource && s.sourceId == sourceId,
  );
  final ids = <String>{};
  for (final song in remote) {
    final path =
        await RemoteAudioCacheService.instance.localPathIfComplete(song);
    if (path != null) {
      ids.add(song.id);
    }
  }
  return ids;
});

/// 对指定 OpenList 源做轻量联通探测（login/token + 列根一页）。
///
/// 不递归、不拉第三方直链，避免频繁访问挂载源。
Future<bool> probeOpenListSourceReachable(MediaSourceModel source) async {
  final client = OpenListClient();
  try {
    final token = source.token.trim().isNotEmpty
        ? source.token.trim()
        : await client
            .login(
              baseUrl: source.baseUrl,
              username: source.username,
              password: source.password,
            )
            .timeout(const Duration(seconds: 5));

    final path = source.rootPath.trim().isEmpty ? '/' : source.rootPath.trim();
    await client
        .listDir(
          baseUrl: source.baseUrl,
          token: token,
          path: path,
          page: 1,
          perPage: 1,
        )
        .timeout(const Duration(seconds: 5));
    return true;
  } catch (e) {
    debugPrint('[OpenListReach] probe failed ${source.id}: $e');
    return false;
  } finally {
    client.close();
  }
}

/// 按当前过滤刷新可达状态；非单一远程源时置 null。
Future<void> refreshOpenListReachabilityForFilter(
  WidgetRef ref,
  LibrarySourceFilter filter,
) async {
  final sourceId = filter.sourceId;
  if (sourceId == null) {
    ref.read(openListCurrentSourceReachableProvider.notifier).state = null;
    ref.read(openListReachabilityCheckingProvider.notifier).state = false;
    return;
  }

  ref.read(openListReachabilityCheckingProvider.notifier).state = true;
  try {
    final sources = await ref.read(mediaSourcesProvider.future);
    MediaSourceModel? source;
    for (final s in sources) {
      if (s.id == sourceId) {
        source = s;
        break;
      }
    }
    if (source == null || source.type != MediaSourceType.openlist) {
      ref.read(openListCurrentSourceReachableProvider.notifier).state = null;
      return;
    }
    final ok = await probeOpenListSourceReachable(source);
    ref.read(openListCurrentSourceReachableProvider.notifier).state = ok;
  } finally {
    ref.read(openListReachabilityCheckingProvider.notifier).state = false;
  }
}

/// 列表项是否因服务器离线且无缓存而不可播。
bool isOpenListOfflineUnavailable({
  required SongModel song,
  required bool? sourceReachable,
  required Set<String> cachedSongIds,
  required bool checking,
}) {
  if (checking) return false;
  if (sourceReachable != false) return false;
  if (!song.isOpenListSource) return false;
  if (song.isMissingFromLibrary) return true;
  return !cachedSongIds.contains(song.id);
}
