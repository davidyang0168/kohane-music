import 'dart:async';
import '../../../../core/widgets/kohane_loading.dart';

import 'package:flutter/material.dart';

import '../../../../core/widgets/kohane_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../songs/data/models/song_source.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/presentation/providers/song_list_provider.dart';
import '../../../songs/presentation/widgets/song_list_screen.dart';
import '../../../songs/presentation/widgets/song_tile.dart';
import '../../../songs/presentation/widgets/song_tile_style.dart';
import '../../data/models/playlist_model.dart';
import '../../data/repositories/playlist_repository.dart';
import '../providers/playlist_provider.dart';
import '../../../songs/data/repositories/music_repository.dart';
import '../../../songs/data/models/song_sort_rule.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../songs/presentation/providers/song_list_style_provider.dart';

class PlaylistDetailPage extends ConsumerWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistAsync = ref.watch(playlistProvider(playlistId));

    final songsAsync = ref.watch(playlistSongsProvider(playlistId));

    return playlistAsync.when(
      loading: () => Scaffold(
        backgroundColor: context.appColors.scaffoldBg,
        body: const Center(child: KohaneLoading.page()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: context.appColors.scaffoldBg,
        body: Center(
          child: Text(
            '歌单加载失败：$error',
            style: TextStyle(fontSize: 14.sp, color: context.appColors.secondaryText),
          ),
        ),
      ),
      data: (playlist) {
        if (playlist == null) {
          return Scaffold(
            backgroundColor: context.appColors.scaffoldBg,
            body: const Center(child: Text('歌单不存在')),
          );
        }

        return songsAsync.when(
          loading: () => Scaffold(
            backgroundColor: context.appColors.scaffoldBg,
            body: const Center(child: KohaneLoading.page()),
          ),
          error: (error, stack) => Scaffold(
            backgroundColor: context.appColors.scaffoldBg,
            body: Center(
              child: Text(
                '歌曲加载失败：$error',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: context.appColors.secondaryText,
                ),
              ),
            ),
          ),
          data: (songList) {
            // 当前排序规则（每个歌单各自记忆）。
            //
            // 加载规则期间先按「默认顺序」显示，
            // 规则读取完成后自动刷新。
            final sortRule = SongSortRule.fromId(
              ref.watch(playlistSortRuleProvider(playlistId)).value,
            );

            return SongListScreen(
              title: playlist.name,
              description: playlist.description,
              source: SongSource(
                type: SongSourceType.playlist,
                id: playlist.id,
                name: playlist.name,
              ),

              songList: songList,
              showBackButton: true,
              headerIcon: Icons.queue_music_rounded,

              // 顶栏直接显示当前排序规则（文案 + 图标）。
              sortLabel: sortRule.label,
              sortIcon: sortRule.icon,

              // 歌单页面提供排序
              onSortPressed: () {
                _showSortMenu(context, ref, playlist, songList);
              },

              // 歌单页面支持移除歌曲
              onRemoveSong: (song) async {
                await _removeSong(context, ref, playlist, song);
              },

              // 歌单页面支持添加歌曲
              onAddSongPressed: () {
                _showAddSongsSheet(context, ref, playlist);
              },
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 添加歌曲弹窗
  // ============================================================

  Future<void> _showAddSongsSheet(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
  ) async {
    final allSongs = await ref.read(songsProvider.future);

    final repository = ref.read(playlistRepositoryProvider);

    final existingIds = await repository.getPlaylistSongIds(playlist.id);

    if (!context.mounted) {
      return;
    }

    await KohaneActionSheet.show<void>(
      context: context,
      title: '添加歌曲',
      subtitle: '选择要添加到“${playlist.name}”的歌曲',
      content: _AddSongsSheetContent(
        allSongs: allSongs,
        existingIds: existingIds,
        playlist: playlist,
        ref: ref,
      ),
    );
  }

  // ============================================================
  // 移除歌曲
  // ============================================================

  Future<void> _removeSong(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
    SongModel song,
  ) async {
    final songName =
        song.title?.isNotEmpty == true ? song.title! : song.fileName;
    final confirmed = await KohaneAlertDialog.show(
      context: context,
      topIcon: Icons.playlist_remove_rounded,
      title: '移除歌曲',
      message: '确定要将“$songName”从歌单“${playlist.name}”中移除吗？',
      confirmText: '移除',
      cancelText: '取消',
      isDestructive: true,
    );

    if (confirmed != true) {
      return;
    }

    final repository = ref.read(playlistRepositoryProvider);

    await repository.removeSongFromPlaylist(
      playlistId: playlist.id,
      songId: song.id,
    );

    ref.invalidate(playlistProvider(playlist.id));

    ref.invalidate(playlistSongsProvider(playlist.id));

    ref.invalidate(playlistSongIdsProvider(playlist.id));

    ref.invalidate(playlistsProvider);
  }

  // ============================================================
  // 排序
  // ============================================================
  Future<void> _showSortMenu(
    BuildContext context,
    WidgetRef ref,
    PlaylistModel playlist,
    List<SongModel> songList,
  ) async {
    // 当前选中规则：菜单项右侧打勾高亮
    final SongSortRule current = SongSortRule.fromId(
      ref.read(playlistSortRuleProvider(playlist.id)).value,
    );
    Widget? check(SongSortRule rule) => current == rule
        ? const Icon(Icons.check_rounded, color: Color(0xFF6C5CE7))
        : null;

    await KohaneActionSheet.show<void>(
      context: context,
      title: '歌曲排序',
      subtitle: '调整“${playlist.name}”歌单内的播放顺序',
      items: [
        // --------------------------------------------------------
        // 按歌曲名称
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_asc',
          icon: Icons.arrow_upward_rounded,
          title: '按歌曲名称升序',
          trailing: check(SongSortRule.nameAsc),
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _songName(a).compareTo(_songName(b)));

            await _saveOrder(ref, playlist, sorted, rule: SongSortRule.nameAsc);
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_desc',
          icon: Icons.arrow_downward_rounded,
          title: '按歌曲名称降序',
          trailing: check(SongSortRule.nameDesc),
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _songName(b).compareTo(_songName(a)));

            await _saveOrder(
              ref,
              playlist,
              sorted,
              rule: SongSortRule.nameDesc,
            );
          },
        ),

        // --------------------------------------------------------
        // 按歌手名称
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_artist_asc',
          icon: Icons.person_rounded,
          title: '按歌手名称升序',
          trailing: check(SongSortRule.artistAsc),
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _artistName(a).compareTo(_artistName(b)));

            await _saveOrder(
              ref,
              playlist,
              sorted,
              rule: SongSortRule.artistAsc,
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_artist_desc',
          icon: Icons.person_rounded,
          title: '按歌手名称降序',
          trailing: check(SongSortRule.artistDesc),
          onTap: () async {
            final sorted = [...songList]
              ..sort((a, b) => _artistName(b).compareTo(_artistName(a)));

            await _saveOrder(
              ref,
              playlist,
              sorted,
              rule: SongSortRule.artistDesc,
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
          trailing: check(SongSortRule.lastPlayedAsc),
          onTap: () async {
            await _sortByPlayStats(
              ref,
              playlist,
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
          trailing: check(SongSortRule.lastPlayedDesc),
          onTap: () async {
            await _sortByPlayStats(
              ref,
              playlist,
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
        // "添加"指加入当前歌单的时间，
        // 不是加入音乐库的时间。
        // --------------------------------------------------------
        KohaneActionSheetItem(
          id: 'sort_added_asc',
          icon: Icons.schedule_rounded,
          title: '按最近添加升序',
          trailing: check(SongSortRule.addedAsc),
          onTap: () async {
            await _sortByPlaylistAdded(
              ref,
              playlist,
              songList,
              ascending: true,
              rule: SongSortRule.addedAsc,
            );
          },
        ),
        KohaneActionSheetItem(
          id: 'sort_added_desc',
          icon: Icons.schedule_rounded,
          title: '按最近添加降序',
          trailing: check(SongSortRule.addedDesc),
          onTap: () async {
            await _sortByPlaylistAdded(
              ref,
              playlist,
              songList,
              ascending: false,
              rule: SongSortRule.addedDesc,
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
          trailing: check(SongSortRule.mostPlayedAsc),
          onTap: () async {
            await _sortByPlayStats(
              ref,
              playlist,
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
          trailing: check(SongSortRule.mostPlayedDesc),
          onTap: () async {
            await _sortByPlayStats(
              ref,
              playlist,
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
          trailing: check(SongSortRule.defaultOrder),
          onTap: () async {
            final repository = ref.read(playlistRepositoryProvider);

            await repository.restorePlaylistOrder(playlist.id);

            // 记录规则为「默认顺序」，用于页面直接展示。
            await repository.saveSortRule(
              playlist.id,
              SongSortRule.defaultOrder.id,
            );

            ref.invalidate(playlistProvider(playlist.id));

            ref.invalidate(playlistSongsProvider(playlist.id));

            ref.invalidate(playlistSortRuleProvider(playlist.id));

            ref.invalidate(playlistsProvider);
          },
        ),
      ],
    );
  }

  /// 按播放统计排序并保存。
  ///
  /// [byLastPlayed]：
  /// - true：按最近一次播放时间排序
  /// - false：按累计播放次数排序
  ///
  /// 从未播放过的歌曲始终排在最后。
  Future<void> _sortByPlayStats(
    WidgetRef ref,
    PlaylistModel playlist,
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

    await _saveOrder(ref, playlist, sorted, rule: rule);
  }

  /// 按加入歌单时间排序并保存。
  Future<void> _sortByPlaylistAdded(
    WidgetRef ref,
    PlaylistModel playlist,
    List<SongModel> songList, {
    required bool ascending,
    required SongSortRule rule,
  }) async {
    final addedAtMap = await PlaylistRepository.instance.getPlaylistAddedAtMap(
      playlist.id,
    );

    final sorted = _stableSort(songList, (a, b) {
      return _compareNullableInt(addedAtMap[a.id], addedAtMap[b.id], ascending);
    });

    await _saveOrder(ref, playlist, sorted, rule: rule);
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

  Future<void> _saveOrder(
    WidgetRef ref,
    PlaylistModel playlist,
    List<SongModel> songs, {
    required SongSortRule rule,
  }) async {
    final repository = ref.read(playlistRepositoryProvider);

    await repository.reorderSongs(
      playlistId: playlist.id,
      songIds: songs.map((e) => e.id).toList(),
    );

    // 记录本次使用的排序规则，用于页面顶栏直接展示。
    await repository.saveSortRule(playlist.id, rule.id);

    ref.invalidate(playlistProvider(playlist.id));

    ref.invalidate(playlistSongsProvider(playlist.id));

    ref.invalidate(playlistSortRuleProvider(playlist.id));

    ref.invalidate(playlistsProvider);
  }

  String _songName(SongModel song) {
    if (song.title?.isNotEmpty == true) {
      return song.title!;
    }

    return song.fileName;
  }

  /// 歌手名（空则落到「未知歌手」，保证排序稳定）。
  String _artistName(SongModel song) {
    final artist = song.artist?.trim();
    if (artist != null && artist.isNotEmpty) return artist;
    return '未知歌手';
  }
}

// ================================================================
// 添加歌曲 Sheet 内容
// ================================================================

class _AddSongsSheetContent extends StatefulWidget {
  const _AddSongsSheetContent({
    required this.allSongs,
    required this.existingIds,
    required this.playlist,
    required this.ref,
  });

  final List<SongModel> allSongs;
  final Set<String> existingIds;
  final PlaylistModel playlist;
  final WidgetRef ref;

  @override
  State<_AddSongsSheetContent> createState() => _AddSongsSheetContentState();
}

class _AddSongsSheetContentState extends State<_AddSongsSheetContent> {
  /// 当前实时选中状态。
  ///
  /// 点击 Checkbox 后只修改这个 Set，
  /// 不负责列表排序。
  late final Set<String> _selectedIds;

  /// ------------------------------------------------------------
  /// 关键：
  ///
  /// 列表顺序单独保存。
  ///
  /// 打开弹窗时：
  ///   已选歌曲 → 未选歌曲
  ///
  /// 后续点击 Checkbox：
  ///   只修改 _selectedIds
  ///   不修改 _sortedSongs
  ///
  /// 因此歌曲位置始终不变。
  /// ------------------------------------------------------------
  late final List<SongModel> _sortedSongs;

  /// ItemScrollController：
  ///
  /// 不需要知道 SongTile 的高度，
  /// 可以直接按照 item index 滚动。
  final ItemScrollController _itemScrollController = ItemScrollController();

  /// 防止打开弹窗时重复执行自动定位。
  bool _initialAutoScrollDone = false;

  bool _saving = false;

  @override
  void initState() {
    super.initState();

    // ============================================================
    // 初始选择状态
    // ============================================================

    _selectedIds = <String>{...widget.existingIds};

    // ============================================================
    // 打开弹窗时只排序一次
    //
    // 已选歌曲：
    //   放在前面
    //
    // 未选歌曲：
    //   放在后面
    //
    // 注意：
    // 后面点击 Checkbox 后，这个列表不会重新生成。
    // ============================================================

    _sortedSongs = <SongModel>[
      ...widget.allSongs.where((song) => _selectedIds.contains(song.id)),
      ...widget.allSongs.where((song) => !_selectedIds.contains(song.id)),
    ];

    // 等列表完成第一帧布局后进行自动定位。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToFirstUnselected();
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  // ============================================================
  // 自动滚动到打开时第一个未选中的歌曲
  // ============================================================

  void _scrollToFirstUnselected() {
    if (!mounted) {
      return;
    }

    if (_initialAutoScrollDone) {
      return;
    }

    // ------------------------------------------------------------
    // 这里使用的是打开弹窗时已经确定好的 _sortedSongs。
    //
    // 不根据当前 _selectedIds 重新排序。
    // ------------------------------------------------------------

    final firstUnselectedIndex = _sortedSongs.indexWhere(
      (song) => !_selectedIds.contains(song.id),
    );

    // 全部歌曲都已经选中。
    if (firstUnselectedIndex == -1) {
      _initialAutoScrollDone = true;
      return;
    }

    // ------------------------------------------------------------
    // 如果 Controller 还没有绑定到列表，
    // 说明 ScrollablePositionedList 还没有完成挂载。
    // ------------------------------------------------------------

    if (!_itemScrollController.isAttached) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToFirstUnselected();
      });

      return;
    }

    _initialAutoScrollDone = true;

    // ------------------------------------------------------------
    // 直接按照 index 滚动。
    //
    // 不关心 SongTile 的实际高度。
    // ------------------------------------------------------------

    _itemScrollController.scrollTo(
      index: firstUnselectedIndex,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.05,
    );
  }

  // ============================================================
  // 切换歌曲
  // ============================================================

  Future<void> _toggleSelection(String songId) async {
    final repository = widget.ref.read(playlistRepositoryProvider);

    final isSelected = _selectedIds.contains(songId);

    try {
      if (isSelected) {
        await repository.removeSongFromPlaylist(
          playlistId: widget.playlist.id,
          songId: songId,
        );
      } else {
        await repository.addSongToPlaylist(
          playlistId: widget.playlist.id,
          songId: songId,
        );
      }

      if (!mounted) {
        return;
      }

      // ----------------------------------------------------------
      // 这里只修改选择状态。
      //
      // _sortedSongs 完全不变。
      //
      // 所以歌曲位置完全不动。
      // ----------------------------------------------------------

      setState(() {
        if (isSelected) {
          _selectedIds.remove(songId);
        } else {
          _selectedIds.add(songId);
        }
      });

      // 立即刷新歌单相关 Provider。
      widget.ref.invalidate(playlistProvider(widget.playlist.id));

      widget.ref.invalidate(playlistSongsProvider(widget.playlist.id));

      widget.ref.invalidate(playlistSongIdsProvider(widget.playlist.id));

      widget.ref.invalidate(playlistsProvider);
    } catch (error) {
      if (!mounted) {
        return;
      }

      KohaneToast.error(context, isSelected ? '移除歌曲失败：$error' : '添加歌曲失败：$error',
      );
    }
  }

  // ============================================================
  // Checkbox
  // ============================================================

  Widget _buildCheckbox({
    required SongModel song,
    required bool isSelected,
    required bool isExisting,
  }) {
    // ------------------------------------------------------------
    // 原本就在歌单：
    //   灰色
    //
    // 本次新添加：
    //   蓝色
    // ------------------------------------------------------------

    final selectedColor = isExisting
        ? context.appColors.tertiaryText
        : const Color(0xFF4285F4);

    return SizedBox(
      width: 40.w,
      height: 40.w,
      child: Center(
        child: Checkbox(
          value: isSelected,
          onChanged: _saving
              ? null
              : (_) {
                  unawaited(_toggleSelection(song.id));
                },
          fillColor: MaterialStateProperty.resolveWith<Color?>((states) {
            if (states.contains(MaterialState.selected)) {
              return selectedColor;
            }

            return Colors.transparent;
          }),
          checkColor: Colors.white,
          side: BorderSide(color: context.appColors.tertiaryText, width: 1.5.w),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5.r),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: context.appColors.scaffoldBg,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: widget.allSongs.isEmpty
                ? const Center(child: Text('音乐库暂无歌曲'))
                : ScrollablePositionedList.separated(
                    itemScrollController: _itemScrollController,

                    padding: EdgeInsets.symmetric(
                      horizontal: 8.w,
                      vertical: 8.h,
                    ),

                    // ------------------------------------------------
                    // 使用固定好的 _sortedSongs。
                    //
                    // 不在 build 中重新排序。
                    // ------------------------------------------------
                    itemCount: _sortedSongs.length,

                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      indent: 72.w,
                      endIndent: 12.w,
                      color: Colors.black.withOpacity(0.06),
                    ),

                    itemBuilder: (context, index) {
                      final song = _sortedSongs[index];

                      // 打开弹窗时是否已经存在于歌单。
                      final isExisting = widget.existingIds.contains(song.id);

                      // 当前实时选择状态。
                      final isSelected = _selectedIds.contains(song.id);

                      return Container(
                        // ------------------------------------------------
                        // 选中的歌曲整行使用很浅的单色背景。
                        //
                        // 不影响列表顺序。
                        // ------------------------------------------------
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color.fromARGB(255, 235, 238, 252)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 2.h),
                          child: Row(
                            children: [
                              // --------------------------------------------
                              // 歌曲信息
                              //
                              // 不绑定 onTap。
                              // 点击歌曲本身不会改变选择状态。
                              // --------------------------------------------
                              Expanded(
                                child: SongTile(
                                  song: song,
                                  theme: songTileThemeForListStyle(
                                    widget.ref
                                            .watch(songListStyleProvider)
                                            .value ??
                                        SongListStyle.colorful,
                                    Theme.of(context).brightness,
                                  ),
                                  isShowMoreIcon: false,
                                  onTap: null,
                                ),
                              ),

                              // --------------------------------------------
                              // Checkbox 是唯一操作入口。
                              // --------------------------------------------
                              _buildCheckbox(
                                song: song,
                                isSelected: isSelected,
                                isExisting: isExisting,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
