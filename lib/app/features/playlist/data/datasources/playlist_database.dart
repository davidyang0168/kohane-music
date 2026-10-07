import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../songs/data/models/song_model.dart';
import '../models/playlist_model.dart';

class PlaylistDatabase {
  PlaylistDatabase._();

  static final PlaylistDatabase instance = PlaylistDatabase._();

  Future<Database> get database => AppDatabase.instance.database;

  // ============================================================
  // 歌单
  // ============================================================

  /// 获取全部歌单。
  ///
  /// 最近修改的歌单排在前面。
  Future<List<PlaylistModel>> getAllPlaylists() async {
    final db = await database;

    final rows = await db.rawQuery('''
      SELECT
        p.id,
        p.name,
        p.created_at,
        p.updated_at,
        COUNT(ps.song_id) AS song_count
      FROM playlists p
      LEFT JOIN playlist_songs ps
        ON ps.playlist_id = p.id
      GROUP BY
        p.id,
        p.name,
        p.created_at,
        p.updated_at
      ORDER BY p.updated_at DESC
    ''');

    return rows.map(PlaylistModel.fromMap).toList();
  }

  /// 获取单个歌单。
  Future<PlaylistModel?> getPlaylist(String playlistId) async {
    final db = await database;

    final rows = await db.rawQuery(
      '''
      SELECT
        p.id,
        p.name,
        p.created_at,
        p.updated_at,
        COUNT(ps.song_id) AS song_count
      FROM playlists p
      LEFT JOIN playlist_songs ps
        ON ps.playlist_id = p.id
      WHERE p.id = ?
      GROUP BY
        p.id,
        p.name,
        p.created_at,
        p.updated_at
      LIMIT 1
      ''',
      [playlistId],
    );

    if (rows.isEmpty) {
      return null;
    }

    return PlaylistModel.fromMap(rows.first);
  }

  /// 创建歌单。
  Future<PlaylistModel> createPlaylist(String name) async {
    final db = await database;

    final now = DateTime.now().millisecondsSinceEpoch;

    // 使用时间戳作为 String ID。
    //
    // 歌单 ID 不需要暴露给用户，因此这里不使用 INTEGER。
    final id = now.toString();

    await db.insert('playlists', {
      'id': id,
      'name': name,
      'created_at': now,
      'updated_at': now,
    });

    return PlaylistModel(
      id: id,
      name: name,
      createdAt: now,
      updatedAt: now,
      songCount: 0,
    );
  }

  /// 重命名歌单。
  Future<void> renamePlaylist(String playlistId, String name) async {
    final db = await database;

    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'playlists',
      {'name': name, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  /// 删除单个歌单。
  ///
  /// 只删除：
  /// - 歌单
  /// - 歌单与歌曲之间的关系
  ///
  /// 不删除 songs 表中的歌曲。
  Future<void> deletePlaylist(String playlistId) async {
    final db = await database;

    await db.transaction((txn) async {
      await txn.delete(
        'playlist_songs',
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
      );

      await txn.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
    });
  }

  /// 批量删除歌单。
  Future<void> deletePlaylists(List<String> playlistIds) async {
    if (playlistIds.isEmpty) {
      return;
    }

    final db = await database;

    await db.transaction((txn) async {
      for (final playlistId in playlistIds) {
        await txn.delete(
          'playlist_songs',
          where: 'playlist_id = ?',
          whereArgs: [playlistId],
        );

        await txn.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
      }
    });
  }

  // ============================================================
  // 歌单歌曲
  // ============================================================

  /// 获取歌单中的歌曲。
  Future<List<SongModel>> getPlaylistSongs(String playlistId) async {
    final db = await database;

    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM songs s
      INNER JOIN playlist_songs ps
        ON ps.song_id = s.id
      WHERE ps.playlist_id = ?
      ORDER BY ps.sort_order ASC, ps.added_at ASC
      ''',
      [playlistId],
    );

    return rows.map(SongModel.fromMap).toList();
  }

  /// 获取歌单中已经存在的歌曲 ID。
  Future<Set<String>> getPlaylistSongIds(String playlistId) async {
    final db = await database;

    final rows = await db.query(
      'playlist_songs',
      columns: ['song_id'],
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
    );

    return rows.map((row) => row['song_id'] as String).toSet();
  }

  /// 添加一首歌曲到歌单。
  ///
  /// 使用 INSERT OR IGNORE。
  ///
  /// playlist_songs 的 PRIMARY KEY 是：
  ///
  /// (playlist_id, song_id)
  ///
  /// 因此同一首歌不会重复进入同一个歌单。
  Future<void> addSongToPlaylist({
    required String playlistId,
    required String songId,
  }) async {
    final db = await database;

    await db.transaction((txn) async {
      final songRows = await txn.query(
        'songs',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [songId],
        limit: 1,
      );

      if (songRows.isEmpty) {
        return;
      }

      final maxOrderResult = await txn.rawQuery(
        '''
        SELECT COALESCE(MAX(sort_order), -1) AS max_order
        FROM playlist_songs
        WHERE playlist_id = ?
        ''',
        [playlistId],
      );

      final maxOrder = (maxOrderResult.first['max_order'] as int?) ?? -1;

      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO playlist_songs (
          playlist_id,
          song_id,
          sort_order,
          added_at
        )
        VALUES (?, ?, ?, ?)
        ''',
        [
          playlistId,
          songId,
          maxOrder + 1,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );

      await txn.update(
        'playlists',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }

  /// 批量添加歌曲到歌单。
  Future<void> addSongsToPlaylist({
    required String playlistId,
    required List<String> songIds,
  }) async {
    if (songIds.isEmpty) {
      return;
    }

    final db = await database;

    await db.transaction((txn) async {
      final maxOrderResult = await txn.rawQuery(
        '''
        SELECT COALESCE(MAX(sort_order), -1) AS max_order
        FROM playlist_songs
        WHERE playlist_id = ?
        ''',
        [playlistId],
      );

      var sortOrder = (maxOrderResult.first['max_order'] as int?) ?? -1;

      final now = DateTime.now().millisecondsSinceEpoch;

      for (final songId in songIds) {
        final songRows = await txn.query(
          'songs',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [songId],
          limit: 1,
        );

        if (songRows.isEmpty) {
          continue;
        }

        sortOrder++;

        await txn.rawInsert(
          '''
          INSERT OR IGNORE INTO playlist_songs (
            playlist_id,
            song_id,
            sort_order,
            added_at
          )
          VALUES (?, ?, ?, ?)
          ''',
          [playlistId, songId, sortOrder, now],
        );
      }

      await txn.update(
        'playlists',
        {'updated_at': now},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }

  /// 从歌单移除歌曲。
  ///
  /// 不删除 songs 表中的歌曲。
  Future<void> removeSongFromPlaylist({
    required String playlistId,
    required String songId,
  }) async {
    final db = await database;

    await db.transaction((txn) async {
      await txn.delete(
        'playlist_songs',
        where: 'playlist_id = ? AND song_id = ?',
        whereArgs: [playlistId, songId],
      );

      await txn.update(
        'playlists',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }

  /// 修改歌单中歌曲的顺序。
  Future<void> reorderSongs({
    required String playlistId,
    required List<String> songIds,
  }) async {
    final db = await database;

    await db.transaction((txn) async {
      for (var i = 0; i < songIds.length; i++) {
        await txn.update(
          'playlist_songs',
          {'sort_order': i},
          where: 'playlist_id = ? AND song_id = ?',
          whereArgs: [playlistId, songIds[i]],
        );
      }

      await txn.update(
        'playlists',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }
}
