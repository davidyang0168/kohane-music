
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/repositories/music_repository.dart';
import '../datasources/favorite_database.dart';
import '../models/favorite_model.dart';


/// 收藏仓库。
///
/// 负责收藏相关业务。
///
/// FavoriteDatabase：
/// - 只负责 favorite_songs
///
/// MusicRepository：
/// - 负责 songs
///
/// FavoriteRepository：
/// - 将两者组合起来
/// - 对外提供收藏业务
class FavoriteRepository {
  FavoriteRepository({
    FavoriteDatabase? database,
    MusicRepository? musicRepository,
  }) : _database = database ?? FavoriteDatabase.instance,
       _musicRepository = musicRepository ?? MusicRepository();

  final FavoriteDatabase _database;
  final MusicRepository _musicRepository;

  /// 收藏歌曲。
  Future<void> addFavorite(String songId) {
    return _database.addFavorite(songId);
  }

  /// 取消收藏。
  Future<void> removeFavorite(String songId) {
    return _database.removeFavorite(songId);
  }

  /// 切换收藏状态。
  ///
  /// 返回操作完成后的收藏状态：
  ///
  /// true  = 已收藏
  /// false = 未收藏
  Future<bool> toggleFavorite(String songId) async {
    final isFavorite = await _database.isFavorite(songId);

    if (isFavorite) {
      await _database.removeFavorite(songId);
      return false;
    }

    await _database.addFavorite(songId);
    return true;
  }

  /// 判断歌曲是否已经收藏。
  Future<bool> isFavorite(String songId) {
    return _database.isFavorite(songId);
  }

  /// 获取收藏数量。
  Future<int> getFavoriteCount() {
    return _database.getFavoriteCount();
  }

  /// 获取全部收藏关系。
  Future<List<FavoriteModel>> getFavorites() {
    return _database.getAllFavorites();
  }

  /// 获取全部收藏歌曲。
  ///
  /// 收藏关系来自 favorite_songs。
  /// 歌曲详细信息来自 songs。
  ///
  /// 收藏顺序：
  /// favorite_songs.added_at DESC
  Future<List<SongModel>> getFavoriteSongs() async {
    final favorites = await _database.getAllFavorites();

    if (favorites.isEmpty) {
      return const [];
    }

    final songs = await Future.wait(
      favorites.map((favorite) {
        return _musicRepository.getSongById(favorite.songId);
      }),
    );

    // songs 的顺序与 favorites 一致。
    //
    // 某首歌曲如果已经从 songs 表删除，
    // getSongById 会返回 null。
    // 这里直接过滤掉无效歌曲。
    return songs.whereType<SongModel>().toList();
  }

  /// 清理已经不存在于音乐库的收藏记录。
  Future<void> removeOrphanFavorites() {
    return _database.removeOrphanFavorites();
  }
}
