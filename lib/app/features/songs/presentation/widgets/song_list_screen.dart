import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_track_scrollbar.dart';
import '../../../player/models/play_request.dart';
import '../../../player/models/playback_source.dart';
import '../../../player/player_provider.dart';
import '../../data/models/song_model.dart';
import '../widgets/song_action_sheet.dart';
import '../widgets/song_tile.dart';
import '../widgets/song_tile_style.dart';

class SongListScreen extends ConsumerStatefulWidget {
  /// 顶部 Card 标题（如："全部歌曲" 或 "流行精选辑 Vol.1"）
  final String title;

  /// 顶部 Card 副标题/描述
  final String description;

  /// 歌曲列表数据
  final List<SongModel> songList;

  /// 播放来源类型（必传，如 PlaybackSourceType.library, PlaybackSourceType.playlist 等）
  final PlaybackSourceType sourceType;

  /// 播放来源实体 ID（如歌单 ID、专辑 ID，library 可为空）
  final String? sourceId;

  /// 播放来源名称（如歌单名称、专辑名称）
  final String? sourceName;

  /// 是否显示返回按钮
  final bool showBackButton;

  /// 封面图标（当没有歌曲封面时使用）
  final IconData headerIcon;

  /// 点击排序或其他操作的回调
  final VoidCallback? onSortPressed;

  /// 歌单页面移除歌曲的回调。
  ///
  /// 其他页面不传，因此不会显示长按移除操作。
  final Future<void> Function(SongModel song)? onRemoveSong;

  /// 歌单页面添加歌曲。
  ///
  /// 其他页面不传，因此不会显示添加按钮。
  final VoidCallback? onAddSongPressed;

  const SongListScreen({
    super.key,
    required this.title,
    required this.description,
    required this.songList,
    required this.sourceType,
    this.sourceId,
    this.sourceName,
    this.showBackButton = false,
    this.headerIcon = Icons.library_music_rounded,
    this.onSortPressed,
    this.onRemoveSong,
    this.onAddSongPressed,
  });

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  late final ScrollController _scrollController;

  /// 没有封面时使用的随机渐变。
  ///
  /// key = playlist/source 对应的唯一 ID
  /// value = 渐变颜色索引
  ///
  /// 这样可以保证：
  /// 1. 同一个页面重新 build 时颜色不会变化。
  /// 2. 不同来源尽量使用不同的渐变。
  final Map<String, int> _fallbackGradientIndexes = {};

  final Set<int> _usedFallbackGradientIndexes = {};

  final Random _random = Random();

  /// 无封面时的备用渐变。
  static const List<List<Color>> _fallbackGradients = [
    [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
    [Color(0xFFFF9A9E), Color(0xFFFAD0C4)],
    [Color(0xFF74B9FF), Color(0xFF0984E3)],
    [Color(0xFF55EFC4), Color(0xFF00B894)],
    [Color(0xFFFFD86F), Color(0xFFFF9F43)],
    [Color(0xFFFF7675), Color(0xFFD63031)],
    [Color(0xFF81ECEC), Color(0xFF00CEC9)],
    [Color(0xFFA8E063), Color(0xFF56AB2F)],
    [Color(0xFFDDA0DD), Color(0xFF9B59B6)],
    [Color(0xFF89F7FE), Color(0xFF66A6FF)],
    [Color(0xFFF6D365), Color(0xFFFDA085)],
    [Color(0xFF96E6A1), Color(0xFFD4FC79)],
  ];

  @override
  void initState() {
    super.initState();

    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentSongId = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId),
    );

    final currentPlayIndex = widget.songList.indexWhere(
      (s) => s.id == currentSongId,
    );

    final currentSong = currentPlayIndex != -1
        ? widget.songList[currentPlayIndex]
        : null;

    _prepareFallbackGradients();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: KohaneTrackScrollbar(
        controller: _scrollController,
        themeColor: currentSong?.palette.primary,
        secondaryColor: currentSong?.palette.secondary,
        totalCount: widget.songList.length,
        playingIndex: currentPlayIndex,
        child: CustomScrollView(
          controller: _scrollController,
          cacheExtent: 300,
          slivers: [
            // =========================================================
            // 1. 沉浸式 SliverAppBar Header
            // =========================================================
            _buildSliverAppBar(),

            // =========================================================
            // 2. 操作工具栏
            // =========================================================
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
                child: _buildOperationHeader(),
              ),
            ),

            // =========================================================
            // 3. 歌曲列表
            // =========================================================
            if (widget.songList.isEmpty)
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 60.h),
                  alignment: Alignment.center,
                  child: Text(
                    '暂无歌曲',
                    style: TextStyle(
                      color: const Color(0xFFB2BEC3),
                      fontSize: 14.sp,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverList.builder(
                      itemCount: widget.songList.length,
                      itemBuilder: (context, index) {
                        final isFirst = index == 0;
                        final isLast = index == widget.songList.length - 1;

                        return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: isFirst
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                              bottom: isLast
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SongTileAdapter(
                                index: index,
                                song: widget.songList[index],
                                sourceType: widget.sourceType,
                                onTap: () {
                                  _songTileOnTap(index: index);
                                },
                                onRemoveSong: widget.onRemoveSong,
                              ),
                              if (!isLast)
                                Divider(
                                  height: 1.h,
                                  thickness: 0.5,
                                  indent: 12.w,
                                  endIndent: 12.w,
                                  color: const Color(0xFFF1F2F6),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

            // =========================================================
            // 4. 底部播放器留白
            // =========================================================
            SliverToBoxAdapter(child: SizedBox(height: 100.h)),
          ],
        ),
      ),
    );
  }

  /// 获取列表中第一首有封面的歌曲。
  ///
  /// 不是简单取 [songList.first]，
  /// 因为第一首歌曲可能没有封面，而后面的歌曲有封面。
  SongModel? get _firstSongWithCover {
    for (final song in widget.songList) {
      final path = song.coverThumbnailPath;

      if (path != null && path.isNotEmpty) {
        return song;
      }
    }

    return null;
  }

  /// 顶部 Header 使用的歌曲。
  ///
  /// 如果存在有封面的歌曲，就使用第一首有封面的歌曲。
  SongModel? get _headerSong {
    return _firstSongWithCover;
  }

  /// 当前顶部卡片使用的渐变颜色。
  List<Color> get _headerGradientColors {
    final song = _headerSong;

    // 有封面歌曲：
    // 直接使用 SongPalette。
    if (song != null) {
      final palette = song.palette;

      return [
        palette.mesh1,
        palette.primary,
        palette.mesh4,
        palette.mesh3,
        palette.secondary,
        palette.mesh5,
        palette.background,
        palette.mesh2,
      ];
    }

    // 没有任何歌曲封面：
    // 使用随机不重复颜色。
    return _fallbackGradientForCurrentSource;
  }

  /// 获取当前页面无封面时的随机渐变。
  List<Color> get _fallbackGradientForCurrentSource {
    final key = widget.sourceId ?? '${widget.sourceType.name}_${widget.title}';

    final index = _fallbackGradientIndexes[key];

    if (index != null) {
      return _fallbackGradients[index];
    }

    // 理论上 _prepareFallbackGradients()
    // 已经提前分配。
    // 这里再做一次保护。
    final newIndex = _takeUnusedFallbackGradientIndex();

    _fallbackGradientIndexes[key] = newIndex;
    _usedFallbackGradientIndexes.add(newIndex);

    return _fallbackGradients[newIndex];
  }

  /// 给当前没有封面的来源提前分配随机渐变。
  void _prepareFallbackGradients() {
    final key = widget.sourceId ?? '${widget.sourceType.name}_${widget.title}';

    // 如果已经有颜色，不重新随机。
    if (_fallbackGradientIndexes.containsKey(key)) {
      return;
    }

    final index = _takeUnusedFallbackGradientIndex();

    _fallbackGradientIndexes[key] = index;
    _usedFallbackGradientIndexes.add(index);
  }

  /// 从没有使用过的渐变中随机选择一个。
  int _takeUnusedFallbackGradientIndex() {
    final availableIndexes = <int>[];

    for (int i = 0; i < _fallbackGradients.length; i++) {
      if (!_usedFallbackGradientIndexes.contains(i)) {
        availableIndexes.add(i);
      }
    }

    // 如果真的超过备用渐变数量，
    // 清空已使用记录重新随机。
    if (availableIndexes.isEmpty) {
      _usedFallbackGradientIndexes.clear();

      for (int i = 0; i < _fallbackGradients.length; i++) {
        availableIndexes.add(i);
      }
    }

    return availableIndexes[_random.nextInt(availableIndexes.length)];
  }

  /// 构建顶部沉浸式卡片。
  Widget _buildSliverAppBar() {
    final headerSong = _headerSong;
    final gradientColors = _headerGradientColors;

    return SliverAppBar(
      expandedHeight: 180.h,
      pinned: false,
      elevation: 0,
      backgroundColor: const Color(0xFFF7F9FC),
      automaticallyImplyLeading: false,
      leading: widget.showBackButton
          ? IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 20.sp,
              ),
              onPressed: () {
                Navigator.maybePop(context);
              },
            )
          : null,
      flexibleSpace: FlexibleSpaceBar(
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 4.h),
            child: Container(
              padding: EdgeInsets.all(20.w),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: gradientColors
                      .map((color) => color.withValues(alpha: 0.3))
                      .toList(),
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: _buildGradientStops(gradientColors.length),
                ),
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: gradientColors.first.withOpacity(0.3),
                    blurRadius: 12.r,
                    offset: Offset(0, 4.h),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _buildHeaderArtwork(headerSong),
                  SizedBox(width: 16.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          widget.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.sp,
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Text(
                            '${widget.songList.length} 首歌曲',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 顶部卡片左侧封面。
  Widget _buildHeaderArtwork(SongModel? song) {
    final coverPath = song?.coverThumbnailPath;

    return Container(
      width: 80.w,
      height: 80.w,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.r),
        color: Colors.white.withOpacity(0.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 8.r,
            offset: Offset(0, 3.h),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: coverPath != null && coverPath.isNotEmpty
          ? Image.file(
              File(coverPath),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return _buildFallbackHeaderIcon();
              },
            )
          : _buildFallbackHeaderIcon(),
    );
  }

  Widget _buildFallbackHeaderIcon() {
    return Center(
      child: Icon(widget.headerIcon, size: 40.sp, color: Colors.white),
    );
  }

  /// 根据颜色数量生成均匀的 Gradient stops。
  List<double> _buildGradientStops(int count) {
    if (count <= 1) {
      return [0.0];
    }

    return List<double>.generate(count, (index) => index / (count - 1));
  }

  Widget _buildOperationHeader() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Row(
        children: [
          Icon(
            Icons.music_note_rounded,
            color: const Color(0xFF6C5CE7),
            size: 20.sp,
          ),
          SizedBox(width: 8.w),
          Text(
            '歌曲列表',
            style: TextStyle(
              fontSize: 15.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF2D3436),
            ),
          ),
          SizedBox(width: 6.w),
          Text(
            '(${widget.songList.length})',
            style: TextStyle(fontSize: 13.sp, color: const Color(0xFF636E72)),
          ),
          const Spacer(),

          if (widget.onAddSongPressed != null)
            IconButton(
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.playlist_add_rounded,
                color: const Color(0xFF6C5CE7),
                size: 21.sp,
              ),
              tooltip: '添加歌曲',
              onPressed: widget.onAddSongPressed,
            ),

          if (widget.onSortPressed != null)
            IconButton(
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.sort_rounded,
                color: const Color(0xFF636E72),
                size: 20.sp,
              ),
              onPressed: widget.onSortPressed,
            ),
        ],
      ),
    );
  }

  /// 点击歌曲。
  ///
  /// 原有播放逻辑保持不变。
  void _songTileOnTap({required int index}) async {
    final controller = ref.read(playerControllerProvider.notifier);

    final playerState = ref.read(playerControllerProvider);

    final clickedSong = widget.songList[index];

    // 点击当前正在播放/暂停的歌曲：
    // 只切换播放状态，不重新开始播放。
    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }

      return;
    }

    // 使用传入的 sourceType、sourceId、sourceName
    // 动态构建 PlaybackSource。
    await controller.play(
      PlayRequest(
        source: PlaybackSource(
          type: widget.sourceType,
          id: widget.sourceId,
          name: widget.sourceName,
        ),
        songIds: widget.songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}

/// SongTile 与播放器状态之间的适配层。
class _SongTileAdapter extends ConsumerWidget {
  final int index;
  final SongModel song;
  final PlaybackSourceType sourceType;
  final VoidCallback onTap;
  final Future<void> Function(SongModel song)? onRemoveSong;

  const _SongTileAdapter({
    required this.index,
    required this.song,
    required this.sourceType,
    required this.onTap,
    this.onRemoveSong,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrentSong = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId == song.id),
    );

    final isPlayingState = ref.watch(
      playerControllerProvider.select((s) => s?.isPlaying ?? false),
    );

    final isPlaying = isCurrentSong && isPlayingState;

    final isPaused = isCurrentSong && !isPlayingState;

    return GestureDetector(
      onLongPress: onRemoveSong == null ? null : () => onRemoveSong!(song),
      child: SongTile(
        index: index,
        song: song,
        isPlaying: isPlaying,
        isPaused: isPaused,
        theme: SongTileTheme.colorful,
        onTap: onTap,

        // ===========================================================
        // 新增：
        // 点击右侧三个点打开歌曲操作菜单。
        // ===========================================================
        onMoreTap: () {
          SongActionSheet.show(
            context: context,
            song: song,
            sourceType: sourceType,
          );
        },
      ),
    );
  }
}
