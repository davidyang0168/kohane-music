import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_track_scrollbar.dart';
import '../../../player/models/play_request.dart';
import '../../../player/models/playback_source.dart';
import '../../../player/player_provider.dart';
import '../../data/models/song_model.dart';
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

  /// 是否显示返回按钮（歌单页为 true，Tab 首页为 false）
  final bool showBackButton;

  /// 封面图标（默认使用音乐库图标）
  final IconData headerIcon;

  /// 点击排序或其他操作的回调
  final VoidCallback? onSortPressed;

  /// 歌单页面移除歌曲的回调。
  ///
  /// 其他页面不传，因此不会显示移除操作。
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
            // 1. 沉浸式 SliverAppBar 向上滚动动画 Header
            _buildSliverAppBar(),

            // 2. 操作工具栏
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
                child: _buildOperationHeader(),
              ),
            ),

            // 3. 歌曲列表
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
                                onTap: () => _songTileOnTap(index: index),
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

            // 4. 底部播放器留白
            SliverToBoxAdapter(child: SizedBox(height: 100.h)),
          ],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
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
              onPressed: () => Navigator.maybePop(context),
            )
          : null,
      flexibleSpace: FlexibleSpaceBar(
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 4.h),
            child: Container(
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6C5CE7).withOpacity(0.3),
                    blurRadius: 12.r,
                    offset: Offset(0, 4.h),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 80.w,
                    height: 80.w,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16.r),
                      color: Colors.white.withOpacity(0.2),
                    ),
                    child: Center(
                      child: Icon(
                        widget.headerIcon,
                        size: 40.sp,
                        color: Colors.white,
                      ),
                    ),
                  ),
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

  void _songTileOnTap({required int index}) async {
    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);
    final clickedSong = widget.songList[index];

    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }
      return;
    }

    // 使用传入的 sourceType, sourceId, sourceName 动态构建 PlaybackSource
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

class _SongTileAdapter extends ConsumerWidget {
  final int index;
  final SongModel song;
  final VoidCallback onTap;
  final Future<void> Function(SongModel song)? onRemoveSong;

  const _SongTileAdapter({
    required this.index,
    required this.song,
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
      ),
    );
  }
}
