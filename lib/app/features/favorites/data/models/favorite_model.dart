/// 收藏歌曲关系模型。
///
/// 对应 SQLite：favorite_songs 表。
///
/// 注意：
/// FavoriteModel 只描述“收藏关系”，
/// 不包含歌曲本身的标题、歌手、封面等信息。
///
/// 歌曲详细信息仍然由 SongModel 负责。
class FavoriteModel {
  const FavoriteModel({
    required this.songId,
    required this.addedAt,
    required this.sortOrder,
  });

  /// 对应 songs.id。
  final String songId;

  /// 收藏时间。
  final int addedAt;

  /// 收藏列表中的排序位置。
  ///
  /// 当前默认按照 addedAt DESC 排序。
  /// 这个字段为以后手动排序预留。
  final int sortOrder;

  /// 转换成 SQLite Map。
  Map<String, Object?> toMap() {
    return {'song_id': songId, 'added_at': addedAt, 'sort_order': sortOrder};
  }

  /// 从 SQLite Map 创建模型。
  factory FavoriteModel.fromMap(Map<String, Object?> map) {
    return FavoriteModel(
      songId: map['song_id'] as String,
      addedAt: (map['added_at'] as int?) ?? 0,
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }
}
