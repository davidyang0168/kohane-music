import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../core/widgets/kohane_edge_sidebar.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../data/models/song_model.dart';
import '../../data/models/song_sort_rule.dart';
import '../../data/models/song_source.dart';
import '../../data/repositories/music_repository.dart';
import '../providers/song_list_provider.dart';
import '../widgets/song_list_screen.dart';
import '../../../../core/theme/app_colors.dart';

/// 全部歌曲页。
///
/// 排序说明：
///   与歌单页一样，排序结果持久化到数据库（sort_order 字段），
///   排序规则持久化到 app_settings，
///   退出页面、重新扫描后仍然保持。
class SongListPage extends ConsumerWidget {
  const SongListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songsProvider);

    // 用边缘手势侧边栏包裹：
    // 左右边缘滑动可拖出侧边栏，
    // 本分支没有子页面，
    // 侧边栏手势只作用于这个顶级页面。
    return KohaneEdgeSidebar(
      child: songs.when(
        loading: () => Scaffold(
          backgroundColor: context.appColors.scaffoldBg,
          body: const Center(child: KohaneLoading.page()),
        ),
        error: (error, stack) => Scaffold(
          backgroundColor: context.appColors.scaffoldBg,
          body: Center(
            child: Text(
              '加载失败：$error',
              style: TextStyle(fontSize: 14.sp, color: context.appColors.secondaryText),
            ),
          ),
        ),
        data: (list) {
          // 当前排序规则。
          //
          // 加载规则期间先按「默认顺序」显示，
          // 规则读取完成后自动刷新。
          final sortRule = SongSortRule.fromId(
            ref.watch(librarySortRuleProvider).value,
          );

          return SongListScreen(
            title: '全部歌曲',
            description: '本地音乐库与高品质音频收藏',
            source: SongSource(type: SongSourceType.library), // 本地音乐库类型
            songList: list,
            showBackButton: false,
            headerIcon: Icons.library_music_rounded,

            // 顶栏直接显示当前排序规则（文案 + 图标）。
            sortLabel: sortRule.label,
            sortIcon: sortRule.icon,

            // 全部歌曲页提供排序（菜单与歌单页一致）。
            onSortPressed: () {
              _showSortMenu(context, ref, list);
            },
          );
        },
      ),
    );
  }

  // ============================================================
  // 排序
  //
  // 与歌单页的菜单保持一致。
  //
  // 排序结果写入数据库（sort_order 字段），
  // 排序规则写入 app_settings，
  // 退出页面、重新扫描后仍然保持。
  //
  // "最近添加"指加入音乐库的时间（addedAt），
  // 从未播放过的歌曲始终排在最后。
  // ============================================================

  Future<void> _showSortMenu(
    BuildContext context,
    WidgetRef ref,
    List<SongModel> songList,
  ) async {
    await KohaneActionSheet.show<void>(
      context: context,
      title: '歌曲排序',
      subtitle: '调整“全部歌曲”的显示顺序',
      items: [
        // --------------------------------------------------------
        // 按歌曲名称
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_asc',
          icon: Icons.arrow_upward_rounded,
          title: '按歌曲名称升序',
          onTap: () async {
            await _applySortAndSave(
              ref,
              songList,
              rule: SongSortRule.nameAsc,
              compare: (a, b) => _songName(a).compareTo(_songName(b)),
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_desc',
          icon: Icons.arrow_downward_rounded,
          title: '按歌曲名称降序',
          onTap: () async {
            await _applySortAndSave(
              ref,
              songList,
              rule: SongSortRule.nameDesc,
              compare: (a, b) => _songName(b).compareTo(_songName(a)),
            );
          },
        ),

        // --------------------------------------------------------
        // 按最近播放
        //
        // 从未播放过的歌曲始终排在最后。
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_last_played_asc',
          icon: Icons.history_rounded,
          title: '按最近播放升序',
          onTap: () async {
            await _sortByPlayStatsAndSave(
              ref,
              songList,
              byLastPlayed: true,
              ascending: true,
              rule: SongSortRule.lastPlayedAsc,
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_last_played_desc',
          icon: Icons.history_rounded,
          title: '按最近播放降序',
          onTap: () async {
            await _sortByPlayStatsAndSave(
              ref,
              songList,
              byLastPlayed: true,
              ascending: false,
              rule: SongSortRule.lastPlayedDesc,
            );
          },
        ),

        // --------------------------------------------------------
        // 按最近添加
        //
        // "添加"指加入音乐库的时间（addedAt）。
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_added_asc',
          icon: Icons.schedule_rounded,
          title: '按最近添加升序',
          onTap: () async {
            await _applySortAndSave(
              ref,
              songList,
              rule: SongSortRule.addedAsc,
              compare: (a, b) => a.addedAt.compareTo(b.addedAt),
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_added_desc',
          icon: Icons.schedule_rounded,
          title: '按最近添加降序',
          onTap: () async {
            await _applySortAndSave(
              ref,
              songList,
              rule: SongSortRule.addedDesc,
              compare: (a, b) => b.addedAt.compareTo(a.addedAt),
            );
          },
        ),

        // --------------------------------------------------------
        // 按播放次数
        //
        // 从未播放过的歌曲始终排在最后。
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_most_played_asc',
          icon: Icons.trending_up_rounded,
          title: '按最多播放升序',
          onTap: () async {
            await _sortByPlayStatsAndSave(
              ref,
              songList,
              byLastPlayed: false,
              ascending: true,
              rule: SongSortRule.mostPlayedAsc,
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_most_played_desc',
          icon: Icons.trending_up_rounded,
          title: '按最多播放降序',
          onTap: () async {
            await _sortByPlayStatsAndSave(
              ref,
              songList,
              byLastPlayed: false,
              ascending: false,
              rule: SongSortRule.mostPlayedDesc,
            );
          },
        ),

        // --------------------------------------------------------
        // 恢复加入顺序
        //
        // 规则记录为「默认顺序」。
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'restore_order',
          icon: Icons.restore_rounded,
          title: '恢复加入顺序',
          onTap: () async {
            await _applySortAndSave(
              ref,
              songList,
              rule: SongSortRule.defaultOrder,
              compare: (a, b) => a.addedAt.compareTo(b.addedAt),
            );
          },
        ),
      ],
    );
  }

  /// 通用排序并保存到数据库。
  ///
  /// [compare]：排序比较函数。
  /// [rule]：本次使用的排序规则（持久化记录，用于页面展示）。
  Future<void> _applySortAndSave(
    WidgetRef ref,
    List<SongModel> songList, {
    required int Function(SongModel a, SongModel b) compare,
    required SongSortRule rule,
  }) async {
    final sorted = _stableSort(songList, compare);

    await _persistSort(ref, sorted, rule: rule);
  }

  /// 按播放统计排序并保存到数据库。
  ///
  /// [byLastPlayed]：
  /// - true：按最近一次播放时间排序
  /// - false：按累计播放次数排序
  ///
  /// 从未播放过的歌曲始终排在最后。
  Future<void> _sortByPlayStatsAndSave(
    WidgetRef ref,
    List<SongModel> songList, {
    required bool byLastPlayed,
    required bool ascending,
    required SongSortRule rule,
  }) async {
    final stats = await MusicRepository().getPlayStats();

    final sorted = _stableSort(songList, (a, b) {
      final int? keyA = byLastPlayed
          ? stats[a.id]?.lastPlayedAt
          : stats[a.id]?.playCount;
      final int? keyB = byLastPlayed
          ? stats[b.id]?.lastPlayedAt
          : stats[b.id]?.playCount;

      return _compareNullableInt(keyA, keyB, ascending);
    });

    await _persistSort(ref, sorted, rule: rule);
  }

  /// 把排序结果和排序规则一起持久化。
  Future<void> _persistSort(
    WidgetRef ref,
    List<SongModel> sorted, {
    required SongSortRule rule,
  }) async {
    final repository = MusicRepository();

    await repository.reorderLibrarySongs(sorted.map((e) => e.id).toList());

    // 记录本次使用的排序规则，用于页面顶栏直接展示。
    await repository.saveLibrarySortRule(rule.id);

    ref.invalidate(songsProvider);

    ref.invalidate(librarySortRuleProvider);
  }

  /// 稳定排序。
  ///
  /// Dart 的 List.sort 不保证稳定，
  /// 因此额外用原始下标打破平局，
  /// 保证排序键相同的歌曲保持原有相对顺序。
  List<SongModel> _stableSort(
    List<SongModel> list,
    int Function(SongModel a, SongModel b) compare,
  ) {
    final indexed = <(int, SongModel)>[
      for (var i = 0; i < list.length; i++) (i, list[i]),
    ];

    indexed.sort((a, b) {
      final cmp = compare(a.$2, b.$2);

      if (cmp != 0) {
        return cmp;
      }

      return a.$1.compareTo(b.$1);
    });

    return [for (final entry in indexed) entry.$2];
  }

  /// 可空数值比较。
  ///
  /// null（从未播放 / 无记录）始终排在最后，
  /// 其余按 [ascending] 指定的方向比较。
  int _compareNullableInt(int? a, int? b, bool ascending) {
    if (a == null && b == null) {
      return 0;
    }

    if (a == null) {
      return 1;
    }

    if (b == null) {
      return -1;
    }

    return ascending ? a.compareTo(b) : b.compareTo(a);
  }

  String _songName(SongModel song) {
    if (song.title?.isNotEmpty == true) {
      return song.title!;
    }

    return song.fileName;
  }
}
