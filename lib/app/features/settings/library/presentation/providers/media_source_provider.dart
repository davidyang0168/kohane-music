import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/media_source_model.dart';
import '../../data/repositories/media_source_repository.dart';
import '../../data/services/openlist_sync_service.dart';
import '../../../../songs/presentation/providers/song_list_provider.dart';
import 'openlist_reachability_provider.dart';

final mediaSourceRepositoryProvider = Provider<MediaSourceRepository>((ref) {
  return MediaSourceRepository();
});

final openListSyncServiceProvider = Provider<OpenListSyncService>((ref) {
  return OpenListSyncService();
});

/// 已配置的媒体来源列表。
final mediaSourcesProvider =
    FutureProvider.autoDispose<List<MediaSourceModel>>((ref) async {
  return ref.watch(mediaSourceRepositoryProvider).getAllSources();
});

/// 乐库当前来源过滤（持久化）。
final librarySourceFilterProvider =
    AsyncNotifierProvider<LibrarySourceFilterNotifier, LibrarySourceFilter>(
  LibrarySourceFilterNotifier.new,
);

class LibrarySourceFilterNotifier extends AsyncNotifier<LibrarySourceFilter> {
  @override
  Future<LibrarySourceFilter> build() async {
    final filter =
        await ref.read(mediaSourceRepositoryProvider).getLibrarySourceFilter();
    // 冷启动若当前就是 OpenList 源，补一次联通探测
    Future.microtask(() => _probeReachability(filter));
    return filter;
  }

  Future<void> setFilter(LibrarySourceFilter filter) async {
    await ref.read(mediaSourceRepositoryProvider).setLibrarySourceFilter(filter);
    state = AsyncData(filter);
    // 换源时强制从 DB 重载，避免列表仍持有换源前缓存的旧封面/色板
    ref.invalidate(songsProvider);
    // OpenList 源：轻量探测联通（不访问第三方挂载直链）
    await _probeReachability(filter);
  }

  Future<void> _probeReachability(LibrarySourceFilter filter) async {
    final sourceId = filter.sourceId;
    if (sourceId == null) {
      ref.read(openListCurrentSourceReachableProvider.notifier).state = null;
      ref.read(openListReachabilityCheckingProvider.notifier).state = false;
      return;
    }
    ref.read(openListReachabilityCheckingProvider.notifier).state = true;
    try {
      final sources =
          await ref.read(mediaSourceRepositoryProvider).getAllSources();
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

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(
      await ref.read(mediaSourceRepositoryProvider).getLibrarySourceFilter(),
    );
  }
}
