import 'package:flutter/cupertino.dart';

import '../../../songs/data/models/song_model.dart';
import '../datasources/playlist_database.dart';
import '../models/playlist_model.dart';

class PlaylistRepository {
  PlaylistRepository._();

  static final PlaylistRepository instance = PlaylistRepository._();

  final PlaylistDatabase _database = PlaylistDatabase.instance;

  // ============================================================
  // 歌单
  // ============================================================

  Future<List<PlaylistModel>> getAllPlaylists() {
    return _database.getAllPlaylists();
  }

  Future<PlaylistModel?> getPlaylist(String playlistId) {
    return _database.getPlaylist(playlistId);
  }

  Future<PlaylistModel> createPlaylist(String name, {String description = ''}) {
    return _database.createPlaylist(name, description: description);
  }

  Future<void> updatePlaylist({
    required String playlistId,
    required String name,
    required String description,
  }) {
    return _database.updatePlaylist(
      playlistId: playlistId,
      name: name,
      description: description,
    );
  }

  /// 保留旧接口。
  Future<void> renamePlaylist(String playlistId, String name) {
    return _database.renamePlaylist(playlistId, name);
  }

  Future<void> deletePlaylist(String playlistId) {
    return _database.deletePlaylist(playlistId);
  }

  Future<void> deletePlaylists(List<String> playlistIds) {
    return _database.deletePlaylists(playlistIds);
  }

  // ============================================================
  // 歌单歌曲
  // ============================================================

  Future<List<SongModel>> getPlaylistSongs(String playlistId) {
    return _database.getPlaylistSongs(playlistId);
  }

  Future<Set<String>> getPlaylistSongIds(String playlistId) {
    return _database.getPlaylistSongIds(playlistId);
  }

  Future<void> addSongToPlaylist({
    required String playlistId,
    required String songId,
  }) {
    return _database.addSongToPlaylist(playlistId: playlistId, songId: songId);
  }

  Future<void> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
  }) {
    return _database.addSongsToPlaylist(
      playlistId: playlistId,
      songIds: songIds,
    );
  }

  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
  }) {
    return _database.removeSongFromPlaylist(
      playlistId: playlistId,
      songId: songId,
    );
  }

  Future<void> reorderSongs({
    required String playlistId,
    required List<String> songIds,
  }) {
    return _database.reorderSongs(playlistId: playlistId, songIds: songIds);
  }

  /// 获取歌单内每首歌的加入时间。
  ///
  /// 返回：歌曲 ID -> 加入歌单时间。
  Future<Map<String, int>> getPlaylistAddedAtMap(String playlistId) {
    return _database.getPlaylistAddedAtMap(playlistId);
  }

    /// 恢复歌单歌曲的加入顺序。
  Future<void> restorePlaylistOrder(String playlistId) {
    return _database.restorePlaylistOrder(playlistId);
  }
}
