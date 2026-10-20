import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../data/models/song_model.dart';
import '../../data/repositories/music_repository.dart';

// 乐库歌曲列表（本地 + 远程入库曲）。
//
// 播放中补全的封面/色板只写 DB + 列表局部刷新，不在此 invalidate（避免闪屏）。
// 换源时由 librarySourceFilterProvider.setFilter → invalidate(songsProvider) 从 DB 重载。
final songsProvider = FutureProvider<List<SongModel>>((ref) {
  return MusicRepository().getSongs();
});

/// 全部歌曲的排序规则（持久化存储的 rule id）。
///
/// 没有记录时返回 null，页面显示为「默认顺序」。
final librarySortRuleProvider = FutureProvider<String?>((ref) {
  return MusicRepository().getLibrarySortRule();
});


/// 单曲元数据（封面 / 色板 / 歌词 / 时长）写入库后递增。
///
/// 用于驱动当前曲、底栏圆盘、列表中该行的局部刷新，
/// 避免整表 invalidate(songsProvider) 造成整页闪动。
final songMetadataRevisionProvider = StateProvider<int>((ref) => 0);

/// 最近一次元数据更新的歌曲 id。
final songMetadataLastSongIdProvider = StateProvider<String?>((ref) => null);

/// 元数据入库后调用：通知 UI 局部刷新。
void notifySongMetadataUpdated(dynamic ref, String songId) {
  ref.read(songMetadataLastSongIdProvider.notifier).state = songId;
  ref.read(songMetadataRevisionProvider.notifier).state =
      ref.read(songMetadataRevisionProvider) + 1;
}
