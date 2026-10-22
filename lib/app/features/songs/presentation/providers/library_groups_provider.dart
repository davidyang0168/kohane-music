import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../data/models/library_group.dart';
import '../../data/models/song_model.dart';
import 'song_list_provider.dart';

const _unknownAlbum = '未知专辑';
const _unknownArtist = '未知歌手';

/// 按浏览类型把乐库歌曲分组，结果按标题排序。
final libraryGroupsProvider =
    Provider.family<AsyncValue<List<LibraryGroup>>, LibraryBrowseKind>((
      ref,
      kind,
    ) {
      final songsAsync = ref.watch(songsProvider);
      return songsAsync.when(
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
        data: (songs) => AsyncValue.data(_groupSongs(songs, kind)),
      );
    });

List<LibraryGroup> _groupSongs(List<SongModel> songs, LibraryBrowseKind kind) {
  final map = <String, List<SongModel>>{};

  for (final song in songs) {
    final key = _groupKey(song, kind);
    (map[key] ??= <SongModel>[]).add(song);
  }

  final groups = map.entries.map((e) {
    final id = e.key;
    final list = e.value;
    final origin = _resolveOrigin(list);
    switch (kind) {
      case LibraryBrowseKind.folder:
        final base = p.basename(id);
        return LibraryGroup(
          id: id,
          title: base.isEmpty ? id : base,
          subtitle: id,
          songs: list,
          originSourceType: origin.$1,
          originSourceId: origin.$2,
          originMixed: origin.$3,
        );
      case LibraryBrowseKind.album:
        return LibraryGroup(
          id: id,
          title: id,
          songs: list,
          originSourceType: origin.$1,
          originSourceId: origin.$2,
          originMixed: origin.$3,
        );
      case LibraryBrowseKind.artist:
        return LibraryGroup(
          id: id,
          title: id,
          songs: list,
          originSourceType: origin.$1,
          originSourceId: origin.$2,
          originMixed: origin.$3,
        );
    }
  }).toList();

  groups.sort(
    (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
  );
  return groups;
}

String _groupKey(SongModel song, LibraryBrowseKind kind) {
  switch (kind) {
    case LibraryBrowseKind.folder:
      final parent = p.dirname(song.path);
      return parent.isEmpty ? song.path : parent;
    case LibraryBrowseKind.album:
      final a = song.album?.trim();
      return (a == null || a.isEmpty) ? _unknownAlbum : a;
    case LibraryBrowseKind.artist:
      final a = song.artist?.trim();
      return (a == null || a.isEmpty) ? _unknownArtist : a;
  }
}

/// 解析组内媒体来源：(sourceType, sourceId, isMixed)
(String?, String?, bool) _resolveOrigin(List<SongModel> songs) {
  if (songs.isEmpty) return (null, null, false);

  String? type;
  String? id;
  for (final s in songs) {
    final t = s.isLocalSource
        ? 'local'
        : (s.isOpenListSource ? 'openlist' : s.sourceType);
    final sid = s.isLocalSource ? null : s.sourceId;
    if (type == null) {
      type = t;
      id = sid;
      continue;
    }
    if (type != t || id != sid) {
      return (null, null, true);
    }
  }
  return (type, id, false);
}
