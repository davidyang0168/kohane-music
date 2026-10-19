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
  /// 同时获取：
  /// - 歌曲数量
  /// - 第一首有封面的歌曲
  /// - 第一首有封面歌曲的调色板
  Future<List<PlaylistModel>> getAllPlaylists() async {
    final db = await database;

    final rows = await db.rawQuery('''
      SELECT
        p.id,
        p.name,
        p.description,
        p.created_at,
        p.updated_at,

        COUNT(ps.song_id) AS song_count,

        (
          SELECT s.cover_thumbnail_path
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_cover_thumbnail_path,

        (
          SELECT s.palette_version
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_version,

        (
          SELECT s.palette_primary
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_primary,

        (
          SELECT s.palette_secondary
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_secondary,

        (
          SELECT s.palette_background
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_background,

        (
          SELECT s.palette_mesh_1
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_1,

        (
          SELECT s.palette_mesh_2
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_2,

        (
          SELECT s.palette_mesh_3
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_3,

        (
          SELECT s.palette_mesh_4
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_4,

        (
          SELECT s.palette_mesh_5
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_5

      FROM playlists p
      LEFT JOIN playlist_songs ps
        ON ps.playlist_id = p.id

      GROUP BY
        p.id,
        p.name,
        p.description,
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
        p.description,
        p.created_at,
        p.updated_at,

        COUNT(ps.song_id) AS song_count,

        (
          SELECT s.cover_thumbnail_path
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_cover_thumbnail_path,

        (
          SELECT s.palette_version
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_version,

        (
          SELECT s.palette_primary
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_primary,

        (
          SELECT s.palette_secondary
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_secondary,

        (
          SELECT s.palette_background
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_background,

        (
          SELECT s.palette_mesh_1
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_1,

        (
          SELECT s.palette_mesh_2
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_2,

        (
          SELECT s.palette_mesh_3
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_3,

        (
          SELECT s.palette_mesh_4
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_4,

        (
          SELECT s.palette_mesh_5
          FROM playlist_songs ps2
          INNER JOIN songs s
            ON s.id = ps2.song_id
          WHERE ps2.playlist_id = p.id
            AND s.cover_thumbnail_path IS NOT NULL
            AND s.cover_thumbnail_path != ''
          ORDER BY ps2.sort_order ASC, ps2.added_at ASC
          LIMIT 1
        ) AS first_song_palette_mesh_5

      FROM playlists p

      LEFT JOIN playlist_songs ps
        ON ps.playlist_id = p.id

      WHERE p.id = ?

      GROUP BY
        p.id,
        p.name,
        p.description,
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
  Future<PlaylistModel> createPlaylist(
    String name, {
    String description = '',
  }) async {
    final db = await database;

    final now = DateTime.now().millisecondsSinceEpoch;
    final id = now.toString();

    await db.insert('playlists', {
      'id': id,
      'name': name,
      'description': description,
      'created_at': now,
      'updated_at': now,
    });

    return PlaylistModel(
      id: id,
      name: name,
      description: description,
      createdAt: now,
      updatedAt: now,
      songCount: 0,
    );
  }

  /// 修改歌单。
  ///
  /// 同时修改：
  /// - 名称
  /// - 描述
  Future<void> updatePlaylist({
    required String playlistId,
    required String name,
    required String description,
  }) async {
    final db = await database;

    final now = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      'playlists',
      {'name': name, 'description': description, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  /// 保留原来的重命名接口。
  ///
  /// 兼容已有调用。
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

  /// 获取歌单内每首歌的加入时间。
  ///
  /// 返回：歌曲 ID -> 加入歌单时间（playlist_songs.added_at）。
  ///
  /// 用于「按最近添加排序」：
  /// 歌单维度的"添加"指加入歌单的时间，
  /// 与歌曲加入音乐库的时间（songs.added_at）不同。
  Future<Map<String, int>> getPlaylistAddedAtMap(String playlistId) async {
    final db = await database;

    final rows = await db.query(
      'playlist_songs',
      columns: ['song_id', 'added_at'],
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
    );

    return {
      for (final row in rows) row['song_id'] as String: row['added_at'] as int,
    };
  }

  // ============================================================
  // 歌单歌曲
  // ============================================================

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

  /// 删除已不在 songs 表中的歌单关联，返回删除行数。
  Future<int> removeOrphanPlaylistSongs({String? playlistId}) async {
    final db = await database;
    if (playlistId != null && playlistId.isNotEmpty) {
      return db.rawDelete(
        'DELETE FROM playlist_songs WHERE playlist_id = ? AND song_id NOT IN (SELECT id FROM songs)',
        [playlistId],
      );
    }
    return db.rawDelete(
      'DELETE FROM playlist_songs WHERE song_id NOT IN (SELECT id FROM songs)',
    );
  }

  /// 歌单条目行（含失效）。live_id 为空表示歌曲已不在库。
  Future<List<Map<String, Object?>>> getPlaylistEntryRows(String playlistId) async {
    final db = await database;
    return db.rawQuery(
      'SELECT ps.song_id AS song_id, ps.sort_order AS sort_order, s.id AS live_id '
      'FROM playlist_songs ps '
      'LEFT JOIN songs s ON s.id = ps.song_id '
      'WHERE ps.playlist_id = ? '
      'ORDER BY ps.sort_order ASC, ps.added_at ASC',
      [playlistId],
    );
  }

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

      final result = await txn.rawInsert(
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

      if (result > 0) {
        await txn.update(
          'playlists',
          {'updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [playlistId],
        );
      }
    });
  }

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

      var addedCount = 0;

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

        final result = await txn.rawInsert(
          '''
          INSERT OR IGNORE INTO playlist_songs (
            playlist_id,
            song_id,
            sort_order,
            added_at
          )
          VALUES (?, ?, ?, ?)
          ''',
          [playlistId, songId, sortOrder + 1, now],
        );

        if (result > 0) {
          sortOrder++;
          addedCount++;
        }
      }

      if (addedCount > 0) {
        await txn.update(
          'playlists',
          {'updated_at': now},
          where: 'id = ?',
          whereArgs: [playlistId],
        );
      }
    });
  }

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


  /// 恢复歌单歌曲的加入顺序。
  ///
  /// 按歌曲加入歌单的时间 added_at 从早到晚排序，
  /// 然后重新写入 sort_order。
  ///
  /// 注意：
  /// - 不修改 added_at
  /// - 不修改歌曲本身
  /// - 只恢复当前歌单内的 sort_order
  Future<void> restorePlaylistOrder(String playlistId) async {
    final db = await database;

    await db.transaction((txn) async {
      final rows = await txn.query(
        'playlist_songs',
        columns: ['song_id', 'added_at'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
        orderBy: 'added_at ASC, rowid ASC',
      );

      for (var i = 0; i < rows.length; i++) {
        final songId = rows[i]['song_id'] as String;

        await txn.update(
          'playlist_songs',
          {'sort_order': i},
          where: 'playlist_id = ? AND song_id = ?',
          whereArgs: [playlistId, songId],
        );
      }

      if (rows.isNotEmpty) {
        await txn.update(
          'playlists',
          {'updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'id = ?',
          whereArgs: [playlistId],
        );
      }
    });
  }
}
