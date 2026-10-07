/// 自定义歌单模型。
class PlaylistModel {
  final String id;
  final String name;
  final int createdAt;
  final int updatedAt;
  final int songCount;

  const PlaylistModel({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    required this.songCount,
  });

  factory PlaylistModel.fromMap(Map<String, dynamic> map) {
    return PlaylistModel(
      id: map['id'] as String,
      name: map['name'] as String,
      createdAt: map['created_at'] as int,
      updatedAt: map['updated_at'] as int,
      songCount: (map['song_count'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
