import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_action_sheet_item.dart';
import '../../data/models/song_model.dart';
import '../../data/models/song_source.dart';
import '../../data/repositories/music_repository.dart';
import '../providers/song_list_provider.dart';
import '../widgets/song_list_screen.dart';

/// 全部歌曲页。
///
/// 排序说明：
///   与歌单页一样，排序结果持久化到数据库（sort_order 字段），
///   退出页面、重新扫描后仍然保持。
class SongListPage extends ConsumerWidget {
  const SongListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songsProvider);

    return songs.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFFF7F9FC),
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        body: Center(
          child: Text(
            '加载失败：$error',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF636E72)),
          ),
        ),
      ),
      data: (list) {
        return SongListScreen(
          title: '全部歌曲',
          description: '本地音乐库与高品质音频收藏',
          source: SongSource(type: SongSourceType.library), // 本地音乐库类型
          songList: list,
          showBackButton: false,
          headerIcon: Icons.library_music_rounded,

          // 全部歌曲页提供排序（菜单与歌单页一致）。
          onSortPressed: () {
            _showSortMenu(context, ref, list);
          },
        );
      },
    );
  }

  // ============================================================
  // 排序
  //
  // 与歌单页的菜单保持一致：
  //   按歌曲名称升序 / 降序 / 恢复加入顺序。
  //
  // 排序结果写入数据库（sort_order 字段），
  // 退出页面、重新扫描后仍然保持。
  // ============================================================

  Future<void> _showSortMenu(
    BuildContext context,
    WidgetRef ref,
    List<SongModel> songList,
  ) async {
    await CustomActionSheet.show<void>(
      context: context,
      title: '歌曲排序',
      subtitle: '调整“全部歌曲”的显示顺序',
      items: [
        ActionSheetItem(
          id: 'sort_asc',
          icon: Icons.arrow_upward_rounded,
          title: '按歌曲名称升序',
          onTap: () async {
            await _applySortAndSave(ref, songList, ascending: true);
          },
        ),
        ActionSheetItem(
          id: 'sort_desc',
          icon: Icons.arrow_downward_rounded,
          title: '按歌曲名称降序',
          onTap: () async {
            await _applySortAndSave(ref, songList, ascending: false);
          },
        ),
        ActionSheetItem(
          id: 'restore_order',
          icon: Icons.restore_rounded,
          title: '恢复加入顺序',
          onTap: () async {
            await _restoreDefaultOrder(ref, songList);
          },
        ),
      ],
    );
  }

  /// 按歌曲名称排序并保存到数据库。
  Future<void> _applySortAndSave(
    WidgetRef ref,
    List<SongModel> songList, {
    required bool ascending,
  }) async {
    final sorted = [...songList];

    sorted.sort((a, b) {
      return ascending
          ? _songName(a).compareTo(_songName(b))
          : _songName(b).compareTo(_songName(a));
    });

    await MusicRepository().reorderLibrarySongs(
      sorted.map((e) => e.id).toList(),
    );

    ref.invalidate(songsProvider);
  }

  /// 恢复加入顺序（按 addedAt 升序）并保存到数据库。
  Future<void> _restoreDefaultOrder(
    WidgetRef ref,
    List<SongModel> songList,
  ) async {
    // ============================================================
    // 稳定排序：
    //
    // addedAt 相同的歌曲（例如同一批扫描进来的），
    // 保持当前列表中的相对顺序。
    // ============================================================

    final indexed = <(int, SongModel)>[
      for (var i = 0; i < songList.length; i++) (i, songList[i]),
    ];

    indexed.sort((a, b) {
      final byAddedAt = a.$2.addedAt.compareTo(b.$2.addedAt);

      if (byAddedAt != 0) {
        return byAddedAt;
      }

      return a.$1.compareTo(b.$1);
    });

    final sorted = [for (final entry in indexed) entry.$2];

    await MusicRepository().reorderLibrarySongs(
      sorted.map((e) => e.id).toList(),
    );

    ref.invalidate(songsProvider);
  }

  String _songName(SongModel song) {
    if (song.title?.isNotEmpty == true) {
      return song.title!;
    }

    return song.fileName;
  }
}
