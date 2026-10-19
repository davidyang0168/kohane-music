import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:sqflite/sqflite.dart';
import '../../../../core/database/app_database.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/repositories/music_repository.dart';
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

  Future<int> removeOrphanPlaylistSongs({String? playlistId}) {
    return _database.removeOrphanPlaylistSongs(playlistId: playlistId);
  }

  /// 含失效占位：失效项 title=「歌曲已不在库中」。
  Future<List<SongModel>> getPlaylistSongsIncludingMissing(
    String playlistId,
  ) async {
    final rows = await _database.getPlaylistEntryRows(playlistId);
    final music = MusicRepository();
    final result = <SongModel>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final row in rows) {
      final songId = row['song_id'] as String;
      if (row['live_id'] != null) {
        final song = await music.getSongById(songId);
        if (song != null) {
          result.add(song);
          continue;
        }
      }
      result.add(
        SongModel(
          id: songId,
          path: '',
          fileName: '',
          extension: '',
          size: '0',
          duration: '0',
          title: '歌曲已不在库中',
          artist: '可从歌单中移除',
          addedAt: now,
          sortOrder: (row['sort_order'] as int?) ?? 0,
          sourceType: 'missing',
        ),
      );
    }
    return result;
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

  /// 读取歌单的排序规则。
  ///
  /// 规则保存在 app_settings 表的 playlist_sort_rule 一条记录中：
  ///
  /// ```json
  /// {
  ///   "<playlistId>": "<ruleId>",
  ///   ...
  /// }
  /// ```
  ///
  /// 每个歌单独立记忆，全部歌单的数据整合在这一条 JSON 里。
  ///
  /// 没有记录时返回 null（页面显示为「默认顺序」）。
  Future<String?> getSortRule(String playlistId) async {
    final db = await AppDatabase.instance.database;

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['playlist_sort_rule'],
      limit: 1,
    );

    if (rows.isNotEmpty) {
      final value = rows.first['value'] as String?;

      if (value != null && value.isNotEmpty) {
        try {
          final decoded = jsonDecode(value);

          if (decoded is Map) {
            final rule = decoded[playlistId];

            if (rule is String) {
              return rule;
            }
          }
        } catch (_) {
          // JSON 损坏时按无记录处理。
        }
      }
    }

    // --------------------------------------------------------
    // 兼容旧格式：
    //
    // 早期版本每个歌单一条记录（key = playlist_sort_rule_<id>），
    // 这里读取一次旧数据，避免已保存的规则丢失。
    // --------------------------------------------------------

    final legacyRows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['playlist_sort_rule_$playlistId'],
      limit: 1,
    );

    if (legacyRows.isEmpty) {
      return null;
    }

    return legacyRows.first['value'] as String?;
  }

  /// 保存歌单的排序规则。
  ///
  /// 读取现有的 playlist_sort_rule JSON，
  /// 更新对应歌单的规则后整体写回（单条记录）。
  Future<void> saveSortRule(String playlistId, String ruleId) async {
    final db = await AppDatabase.instance.database;

    // --------------------------------------------------------
    // 1. 读取现有 JSON
    // --------------------------------------------------------

    final rules = <String, String>{};

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['playlist_sort_rule'],
      limit: 1,
    );

    if (rows.isNotEmpty) {
      final value = rows.first['value'] as String?;

      if (value != null && value.isNotEmpty) {
        try {
          final decoded = jsonDecode(value);

          if (decoded is Map) {
            for (final entry in decoded.entries) {
              if (entry.key is String && entry.value is String) {
                rules[entry.key as String] = entry.value as String;
              }
            }
          }
        } catch (_) {
          // JSON 损坏时从空表重新开始。
        }
      }
    }

    // --------------------------------------------------------
    // 2. 更新当前歌单的规则
    // --------------------------------------------------------

    rules[playlistId] = ruleId;

    // --------------------------------------------------------
    // 3. 整体写回（单条记录）
    // --------------------------------------------------------
    await db.update(
      'app_settings',
      {'value': jsonEncode(rules)},
      where: 'key = ?',
      whereArgs: ['playlist_sort_rule'],
    );
  }

}
