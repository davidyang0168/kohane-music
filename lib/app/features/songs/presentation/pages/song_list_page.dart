import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../core/widgets/kohane_edge_sidebar.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/presentation/providers/media_source_provider.dart';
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
    final filter =
        ref.watch(librarySourceFilterProvider).value ?? LibrarySourceFilter.local;
    final sources =
        ref.watch(mediaSourcesProvider).value ?? const <MediaSourceModel>[];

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
              style: TextStyle(
                fontSize: 14.sp,
                color: context.appColors.secondaryText,
              ),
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

          // MVP：曲目尚未按 source 入库，远程源下列表为空；
          // 本地 / 全部 显示现有本地曲库。
          final visibleList = _filterSongsForSource(list, filter);
          final sourceLabel = _sourceLabel(filter, sources);

          return SongListScreen(
            title: '全部歌曲',
            description: filter.isLocal
                ? '本地音乐库与高品质音频收藏'
                : filter.isAll
                    ? '全部来源曲目'
                    : '远程 OpenList 曲目（可点播放 stream）',
            source: SongSource(type: SongSourceType.library), // 本地音乐库类型
            songList: visibleList,
            showBackButton: false,
            headerIcon: Icons.library_music_rounded,

            // 顶栏直接显示当前排序规则（文案 + 图标）。
            sortLabel: sortRule.label,
            sortIcon: sortRule.icon,

            sourceLabel: sourceLabel,
            onSourcePressed: () {
              _showSourceMenu(context, ref, filter, sources);
            },

            // 全部歌曲页提供排序（菜单与歌单页一致）。
            onSortPressed: () {
              _showSortMenu(context, ref, list);
            },
          );
        },
      ),
    );
  }

  List<SongModel> _filterSongsForSource(
    List<SongModel> list,
    LibrarySourceFilter filter,
  ) {
    if (filter.isAll) {
      return list;
    }
    if (filter.isLocal) {
      return list.where((s) => s.isLocalSource).toList();
    }
    final id = filter.sourceId;
    if (id == null || id.isEmpty) {
      return list;
    }
    return list.where((s) => s.sourceId == id).toList();
  }

  String _sourceLabel(
    LibrarySourceFilter filter,
    List<MediaSourceModel> sources,
  ) {
    if (filter.isAll) return '全部来源';
    if (filter.isLocal) return '本地音乐';
    final id = filter.sourceId;
    if (id == null) return '换源';
    for (final s in sources) {
      if (s.id == id) {
        return s.name.isEmpty ? s.type.displayName : s.name;
      }
    }
    return '换源';
  }

  Future<void> _showSourceMenu(
    BuildContext context,
    WidgetRef ref,
    LibrarySourceFilter current,
    List<MediaSourceModel> sources,
  ) async {
    final enabledSources = sources.where((s) => s.enabled).toList();

    await KohaneActionSheet.show<void>(
      context: context,
      title: '切换乐库来源',
      subtitle: '选择要浏览的音乐来源（每源独立，不合并）',
      items: [
        KohaneActionSheetItem(
          id: 'local',
          icon: Icons.phone_android_rounded,
          title: '本地音乐',
          subtitle: '设备上已扫描的音频',
          trailing: current.isLocal
              ? const Icon(Icons.check_rounded, color: Color(0xFF6C5CE7))
              : null,
          onTap: () async {
            await ref
                .read(librarySourceFilterProvider.notifier)
                .setFilter(LibrarySourceFilter.local);
          },
        ),
        KohaneActionSheetItem(
          id: 'all',
          icon: Icons.library_music_rounded,
          title: '全部来源',
          subtitle: '本地与已配置服务器（远程曲目同步后可见）',
          trailing: current.isAll
              ? const Icon(Icons.check_rounded, color: Color(0xFF6C5CE7))
              : null,
          onTap: () async {
            await ref
                .read(librarySourceFilterProvider.notifier)
                .setFilter(LibrarySourceFilter.all);
          },
        ),
        for (final source in enabledSources)
          KohaneActionSheetItem(
            id: 'source_${source.id}',
            icon: Icons.cloud_rounded,
            title: source.name.isEmpty
                ? source.type.displayName
                : source.name,
            subtitle: source.normalizedBaseUrl,
            trailing: current.sourceId == source.id
                ? const Icon(Icons.check_rounded, color: Color(0xFF6C5CE7))
                : null,
            onTap: () async {
              await ref.read(librarySourceFilterProvider.notifier).setFilter(
                    LibrarySourceFilter.source(source.id),
                  );
              // 切换后自动同步该源曲目
              await _syncRemoteSource(context, ref, source.id);
            },
          ),
        if (enabledSources.isNotEmpty)
          KohaneActionSheetItem(
            id: 'sync_current',
            icon: Icons.sync_rounded,
            title: '重新同步当前远程源',
            subtitle: current.sourceId == null
                ? '请先选择一个服务器'
                : '从 OpenList 重新拉取音频列表',
            onTap: () async {
              final id = current.sourceId;
              if (id == null) {
                if (context.mounted) {
                  KohaneToast.error(context, '请先选择一个远程服务器');
                }
                return;
              }
              await _syncRemoteSource(context, ref, id);
            },
          ),
      ],
    );
  }

  Future<void> _syncRemoteSource(
    BuildContext context,
    WidgetRef ref,
    String sourceId,
  ) async {
    try {
      if (context.mounted) {
        KohaneToast.success(context, '正在同步远程曲目…');
      }
      final count =
          await ref.read(openListSyncServiceProvider).syncSource(sourceId);
      ref.invalidate(songsProvider);
      if (context.mounted) {
        KohaneToast.success(context, '同步完成，共 $count 首');
      }
    } catch (e) {
      if (context.mounted) {
        KohaneToast.error(
          context,
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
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
        // 按播放次数
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_play_count_asc',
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
          id: 'sort_play_count_desc',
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
        // 按最近添加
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
      ],
    );
  }

  String _songName(SongModel song) {
    final title = song.title?.trim();
    if (title != null && title.isNotEmpty) return title;
    return song.fileName;
  }

  Future<void> _applySortAndSave(
    WidgetRef ref,
    List<SongModel> songList, {
    required SongSortRule rule,
    required int Function(SongModel a, SongModel b) compare,
  }) async {
    final sorted = [...songList]..sort(compare);
    final repo = MusicRepository();
    await repo.reorderLibrarySongs(sorted.map((s) => s.id).toList());
    await repo.saveLibrarySortRule(rule.id);
    ref.invalidate(songsProvider);
    ref.invalidate(librarySortRuleProvider);
  }

  Future<void> _sortByPlayStatsAndSave(
    WidgetRef ref,
    List<SongModel> songList, {
    required bool byLastPlayed,
    required bool ascending,
    required SongSortRule rule,
  }) async {
    final repo = MusicRepository();
    final stats = await repo.getPlayStats();
    final sorted = [...songList];
    sorted.sort((a, b) {
      final sa = stats[a.id];
      final sb = stats[b.id];
      if (byLastPlayed) {
        final va = sa?.lastPlayedAt ?? 0;
        final vb = sb?.lastPlayedAt ?? 0;
        if (va == 0 && vb == 0) return 0;
        if (va == 0) return 1;
        if (vb == 0) return -1;
        return ascending ? va.compareTo(vb) : vb.compareTo(va);
      }
      final va = sa?.playCount ?? 0;
      final vb = sb?.playCount ?? 0;
      return ascending ? va.compareTo(vb) : vb.compareTo(va);
    });
    await repo.reorderLibrarySongs(sorted.map((s) => s.id).toList());
    await repo.saveLibrarySortRule(rule.id);
    ref.invalidate(songsProvider);
    ref.invalidate(librarySortRuleProvider);
  }
}
