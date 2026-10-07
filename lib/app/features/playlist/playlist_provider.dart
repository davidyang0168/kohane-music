import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/models/playlist_model.dart';
import 'data/repositories/playlist_repository.dart';
import '../songs/data/models/song_model.dart';

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return PlaylistRepository.instance;
});

/// 所有自定义歌单。
final playlistsProvider = FutureProvider<List<PlaylistModel>>((ref) async {
  final repository = ref.read(playlistRepositoryProvider);

  return repository.getAllPlaylists();
});

/// 单个歌单。
final playlistProvider = FutureProvider.family<PlaylistModel?, String>((
  ref,
  playlistId,
) async {
  final repository = ref.read(playlistRepositoryProvider);

  return repository.getPlaylist(playlistId);
});

/// 单个歌单中的歌曲。
final playlistSongsProvider = FutureProvider.family<List<SongModel>, String>((
  ref,
  playlistId,
) async {
  final repository = ref.read(playlistRepositoryProvider);

  return repository.getPlaylistSongs(playlistId);
});

/// 单个歌单中已经存在的歌曲 ID。
final playlistSongIdsProvider = FutureProvider.family<Set<String>, String>((
  ref,
  playlistId,
) async {
  final repository = ref.read(playlistRepositoryProvider);

  return repository.getPlaylistSongIds(playlistId);
});
