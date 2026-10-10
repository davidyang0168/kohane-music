import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song_model.dart';
import '../../data/repositories/music_repository.dart';

//本地音乐列表
final songsProvider = FutureProvider<List<SongModel>>((ref) {
  return MusicRepository().getSongs();
});

/// 全部歌曲的排序规则（持久化存储的 rule id）。
///
/// 没有记录时返回 null，页面显示为「默认顺序」。
final librarySortRuleProvider = FutureProvider<String?>((ref) {
  return MusicRepository().getLibrarySortRule();
});
