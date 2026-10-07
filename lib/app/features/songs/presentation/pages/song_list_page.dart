import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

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
  @override
  Widget build(BuildContext context) {
    // 监听所有歌曲
    final songs = ref.watch(songsProvider);

    return songs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Text(
          '加载失败：$error',
          style: TextStyle(fontSize: 14.sp, color: Colors.grey[600]),
        ),
      ),
      data: (list) {
        return _buildContent(lenth: list.length, songList: list);
      },
    );
  }

  Widget _buildContent({
    required int lenth,
    required List<SongModel> songList,
  }) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 顶栏：全部歌曲 + 计数
            _buildHeader(lenth: lenth),
            SizedBox(height: 12.h),
            // 歌曲列表区域（带有圆角白底背景）
            Expanded(
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: 16.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    itemCount: lenth,
                    itemBuilder: (context, index) {
                      return _buildSongTile(index: index, songList: songList);
                    },
                    separatorBuilder: (context, index) => Divider(
                      height: 1.h,
                      thickness: 0.8,
                      color: const Color(0xFFF0F0F2),
                      indent: 72.w, // 与封面对齐留白
                      endIndent: 16.w,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 构建页头
  Widget _buildHeader({required int lenth}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 4.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '全部歌曲',
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1D1D1F),
              letterSpacing: -0.5,
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            '$lenth 首',
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF8E8E93),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongTile({
    required int index,
    required List<SongModel> songList,
  }) {
    // 1. 监听播放器当前状态
    final playerState = ref.watch(playerControllerProvider);
    final currentSong = songList[index];

    // 2. 动态判断当前列表项是否正在播放
    final isCurrentSong =
        playerState != null && playerState.currentSongId == currentSong.id;

    final isPlaying = isCurrentSong && playerState!.isPlaying;
    final isPaused = isCurrentSong && !playerState.isPlaying;

    return SongTile(
      song: currentSong,
      isPlaying: isPlaying,
      isPaused: isPaused,
      theme: SongTileTheme.colorful,
      onTap: () => _songTileOnTap(index: index, songList: songList),
    );
  }

  // 点击歌曲
  void _songTileOnTap({
    required int index,
    required List<SongModel> songList,
  }) async {
    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);
    final clickedSong = songList[index];

    // 点击的就是当前歌曲
    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }
      return;
    }

    // 点击的是其他歌曲
    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}
