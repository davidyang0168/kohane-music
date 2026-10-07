import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widget/kohane_track_scrollbar.dart';
import '../../../player/models/play_request.dart';
import '../../../player/models/playback_source.dart';
import '../../../player/player_provider.dart';
import '../../data/models/song_model.dart';
import '../providers/song_list_provider.dart';
import '../widgets/song_tile.dart';
import '../widgets/song_tile_style.dart';

class SongListPage extends ConsumerStatefulWidget {
  const SongListPage({super.key});

  @override
  ConsumerState<SongListPage> createState() => _SongListPageState();
}

class _SongListPageState extends ConsumerState<SongListPage> {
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
        return _buildContent(length: list.length, songList: list);
      },
    );
  }

  Widget _buildContent({
    required int length,
    required List<SongModel> songList,
  }) {
    final currentSongId = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId),
    );

    final currentPlayIndex = songList.indexWhere((s) => s.id == currentSongId);

    final currentSong = currentPlayIndex != -1
        ? songList[currentPlayIndex]
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: KohaneTrackScrollbar(
        controller: _scrollController,
        themeColor: currentSong?.palette.primary,
        secondaryColor: currentSong?.palette.secondary,
        totalCount: songList.length,
        playingIndex: currentPlayIndex,
        child: CustomScrollView(
          controller: _scrollController,
          cacheExtent: 300,
          slivers: [
            // 1. 沉浸式 SliverAppBar（实现向上滚动收缩动画）
            _buildSliverAppBar(length: length),

            // 2. 操作工具栏
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
                child: _buildOperationHeader(length: length),
              ),
            ),

            // 3. 歌曲列表
            if (songList.isEmpty)
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 60.h),
                  alignment: Alignment.center,
                  child: Text(
                    '暂无本地歌曲',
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
                      itemCount: songList.length,
                      itemBuilder: (context, index) {
                        final isFirst = index == 0;
                        final isLast = index == songList.length - 1;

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
                                song: songList[index],
                                onTap: () => _songTileOnTap(
                                  index: index,
                                  songList: songList,
                                ),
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

            // 4. 底部留白
            SliverToBoxAdapter(child: SizedBox(height: 100.h)),
          ],
        ),
      ),
    );
  }

  /// 替换原有的 _buildHeaderCard，改为 SliverAppBar
  Widget _buildSliverAppBar({required int length}) {
    return SliverAppBar(
      expandedHeight: 180.h,
      pinned: false,
      elevation: 0,
      backgroundColor: const Color(0xFFF7F9FC),
      automaticallyImplyLeading: false, // 首页/主标签页通常无返回按钮，设为 false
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
                        Icons.library_music_rounded,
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
                          '全部歌曲',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          '本地音乐库与高品质音频收藏',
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
                            '$length 首歌曲',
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

  Widget _buildOperationHeader({required int length}) {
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
            '($length)',
            style: TextStyle(fontSize: 13.sp, color: const Color(0xFF636E72)),
          ),
          const Spacer(),
          IconButton(
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.sort_rounded,
              color: const Color(0xFF636E72),
              size: 20.sp,
            ),
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  void _songTileOnTap({
    required int index,
    required List<SongModel> songList,
  }) async {
    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);
    final clickedSong = songList[index];

    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }
      return;
    }

    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}

class _SongTileAdapter extends ConsumerWidget {
  final int index;
  final SongModel song;
  final VoidCallback onTap;

  const _SongTileAdapter({
    required this.index,
    required this.song,
    required this.onTap,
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

    return SongTile(
      index: index,
      song: song,
      isPlaying: isPlaying,
      isPaused: isPaused,
      theme: SongTileTheme.colorful,
      onTap: onTap,
    );
  }
}