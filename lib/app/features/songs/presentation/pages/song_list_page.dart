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
    //监听所有歌曲
    final songs = ref.watch(songsProvider);

    return songs.when(
      loading: () => const CircularProgressIndicator(),
      error: (error, stack) => Text('加载失败：$error'),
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
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 顶栏：全部歌曲 + 计数 + 排序筛选按钮
            _buildHeader(lenth: lenth),
            SizedBox(height: 10.w),
            // 歌曲列表区域（带有圆角白底背景）
            Expanded(
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: 12.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(vertical: 8.w),
                    itemCount: lenth,
                    itemBuilder: (context, index) {
                      return _buildSongTile(index: index, songList: songList);
                    },
                    separatorBuilder: (context, index) => const Divider(
                      height: 2,
                      thickness: 2,
                      color: Color.fromARGB(100, 239, 239, 239),
                      indent: 16, // 左侧留白（可选）
                      endIndent: 16, // 右侧留白（可选）
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      // 右下角置顶/快捷图标按钮
      // floatingActionButton: FloatingActionButton.small(
      //   onPressed: () {},
      //   backgroundColor: Colors.white,
      //   elevation: 2,
      //   shape: const CircleBorder(),
      //   child: const Icon(Icons.keyboard_double_arrow_up, color: Colors.grey),
      // ),
    );
  }

  // 构建页头
  Widget _buildHeader({required int lenth}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.w, 20.w, 4.w),
      child: Row(
        children: [
          Text(
            '全部歌曲',
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            '$lenth 首',
            style: TextStyle(fontSize: 14.sp, color: Colors.grey[500]),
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

    // 2. 动态判断当前列表项是否正在播放（建议通过 songId 比对，更稳妥）
    final isCurrentSong =
        playerState != null && playerState.currentSongId == currentSong.id;

    final isPlaying = isCurrentSong && playerState!.isPlaying;

    final isPaused = isCurrentSong && !playerState.isPlaying;

    return Column(
      children: [
        SongTile(
          song: currentSong,
          isPlaying: isPlaying,
          isPaused: isPaused,
          theme: SongTileTheme.colorful,
          onTap: () => _songTileOnTap(index: index, songList: songList),
        ),
      ],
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

    // ============================================================
    // 点击的就是当前歌曲
    // ============================================================

    if (playerState?.currentSongId == clickedSong.id) {
      // 当前正在播放 → 暂停
      if (playerState!.isPlaying) {
        await controller.pause();
      }
      // 当前已经暂停 → 继续播放
      else {
        await controller.resume();
      }

      return;
    }

    // ============================================================
    // 点击的是其他歌曲
    //
    // 正常切换歌曲，并从头开始播放。
    // ============================================================

    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }
}
