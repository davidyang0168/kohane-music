import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../songs/data/models/song_model.dart';
import '../../data/repositories/favorite_repository.dart';

/// 收藏仓库 Provider。
final favoriteRepositoryProvider = Provider<FavoriteRepository>((ref) {
  return FavoriteRepository();
});

/// 收藏歌曲列表。
///
/// 默认按照收藏时间倒序：
/// 最近收藏的歌曲在最前面。
final favoriteSongsProvider = FutureProvider.autoDispose<List<SongModel>>((
  ref,
) async {
  final repository = ref.read(favoriteRepositoryProvider);

  // 清理已经不存在于音乐库的收藏记录。
  await repository.removeOrphanFavorites();

  return repository.getFavoriteSongs();
});

/// 收藏数量。
final favoriteCountProvider = FutureProvider.autoDispose<int>((ref) {
  final repository = ref.read(favoriteRepositoryProvider);

  return repository.getFavoriteCount();
});

/// 判断单首歌曲是否收藏。
///
/// 使用 family：
///
/// favoriteStatusProvider(songId)
final favoriteStatusProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  songId,
) {
  final repository = ref.read(favoriteRepositoryProvider);

  return repository.isFavorite(songId);
});
