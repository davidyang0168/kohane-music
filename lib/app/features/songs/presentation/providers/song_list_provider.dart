import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song_model.dart';
import '../../data/repositories/music_repository.dart';

//本地音乐列表
final songsProvider = FutureProvider<List<SongModel>>((ref) {
  return MusicRepository().getSongs();
});
