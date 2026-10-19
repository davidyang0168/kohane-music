import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/media_source_model.dart';
import '../../data/repositories/media_source_repository.dart';
import '../../data/services/openlist_sync_service.dart';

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
  Future<LibrarySourceFilter> build() {
    return ref.read(mediaSourceRepositoryProvider).getLibrarySourceFilter();
  }

  Future<void> setFilter(LibrarySourceFilter filter) async {
    await ref.read(mediaSourceRepositoryProvider).setLibrarySourceFilter(filter);
    state = AsyncData(filter);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(
      await ref.read(mediaSourceRepositoryProvider).getLibrarySourceFilter(),
    );
  }
}
