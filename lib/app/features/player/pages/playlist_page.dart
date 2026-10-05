import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../songs/data/models/song_model.dart';
import '../../songs/presentation/providers/song_list_provider.dart';
import '../../songs/presentation/widgets/song_tile.dart';
import '../models/play_request.dart';
import '../models/playback_source.dart';
import '../player_provider.dart';



/// 播放列表/当前播放队列页面
class PlayListPage extends ConsumerStatefulWidget {
  const PlayListPage({super.key});

  @override
  ConsumerState<PlayListPage> createState() => _PlayListPageState();
}

class _PlayListPageState extends ConsumerState<PlayListPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 监听所有歌曲库，用于根据 ID 匹配完整的 SongModel
    final songsAsync = ref.watch(songsProvider);
    // 监听播放器状态，获取当前播放队列 ID 列表 (List<String>)
    final playerState = ref.watch(playerControllerProvider);
    final queueIds = playerState?.queue ?? [];

    return songsAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, stack) =>
          Scaffold(body: Center(child: Text('加载失败：$error'))),
      data: (allSongs) {
        // 构建 ID -> SongModel 的映射表，快速查找
        final songMap = {for (var song in allSongs) song.id: song};

        // 将 queueIds (List<String>) 映射回 queueSongs (List<SongModel>)
        final queueSongs = queueIds
            .map((id) => songMap[id])
            .whereType<SongModel>()
            .toList();

        return _buildContent(lenth: queueSongs.length, songList: queueSongs);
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
            // 顶栏：播放列表 + 计数 + 清空按钮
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
                  child: lenth == 0
                      ? Center(
                          child: Text(
                            '播放列表暂无歌曲',
                            style: TextStyle(
                              fontSize: 14.sp,
                              color: Colors.grey[400],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: EdgeInsets.symmetric(vertical: 8.w),
                          itemCount: lenth,
                          itemBuilder: (context, index) {
                            return _buildSongTile(
                              index: index,
                              songList: songList,
                            );
                          },
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
      // 右下角置顶按钮
      floatingActionButton: FloatingActionButton.small(
        onPressed: () {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        },
        backgroundColor: Colors.white,
        elevation: 2,
        shape: const CircleBorder(),
        child: const Icon(Icons.keyboard_double_arrow_up, color: Colors.grey),
      ),
    );
  }

  // 构建页头
  Widget _buildHeader({required int lenth}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.w, 20.w, 4.w),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                '当前播放列表',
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
          // 列表不为空时展示右上角清空列表按钮
          if (lenth > 0)
            IconButton(
              onPressed: _clearPlaylist,
              icon: Icon(
                Icons.delete_sweep_outlined,
                color: Colors.grey[600],
                size: 22.sp,
              ),
              tooltip: '清空列表',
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
    final isPlaying =
        playerState != null && playerState.currentSongId == currentSong.id;

    return Column(
      children: [
        SongTile(
          song: currentSong,
          isPlaying: isPlaying,
          onTap: () => _songTileOnTap(index: index, songList: songList),

          // 将右侧操作图标替换为垃圾桶图标，并绑定单曲移除回调
          moreIcon: Icons.delete_outline,
          onMoreTap: () =>
              _removeSongFromQueue(targetIndex: index, songList: songList),

          // 使用当前歌曲自己的调色板。
          // SongTile 内部如果没有显式传入这些颜色，也会自动使用 song.palette。
          activeColor: currentSong.palette.primary,
          activeBackgroundColor: currentSong.palette.primary.withValues(
            alpha: 0.12,
          ),
          tagColor: currentSong.palette.secondary,
          tagBackgroundColor: currentSong.palette.secondary.withValues(
            alpha: 0.12,
          ),
          secondaryTextColor: currentSong.palette.secondary,
          dividerColor: currentSong.palette.mesh1.withValues(alpha: 0.18),
          iconColor: currentSong.palette.secondary.withValues(alpha: 0.65),
          placeholderColor: currentSong.palette.background,
          placeholderIconColor: currentSong.palette.secondary,
        ),
      ],
    );
  }

  // 点击歌曲
  void _songTileOnTap({
    required int index,
    required List<SongModel> songList,
  }) async {
    final playerState = ref.read(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);

    // 如果选中的是当前列表中的项，直接通过 playAt 切换播放索引
    if (playerState != null) {
      await controller.playAt(index);
      return;
    }

    // 备用：重新建立播放索引
    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }

  // 从播放列表中删除单首歌曲
  void _removeSongFromQueue({
    required int targetIndex,
    required List<SongModel> songList,
  }) async {
    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);

    if (playerState == null) return;

    final updatedSongs = List<SongModel>.from(songList)..removeAt(targetIndex);

    // 如果删光了，直接清空队列
    if (updatedSongs.isEmpty) {
      await controller.clear();
      return;
    }

    // 计算删除后新的 currentIndex
    int newIndex = playerState.currentIndex;
    if (targetIndex < playerState.currentIndex) {
      // 删除了当前播放歌曲前面的项，索引减 1
      newIndex = playerState.currentIndex - 1;
    } else if (targetIndex == playerState.currentIndex) {
      // 删除了当前正在播放的歌曲，如果超出列表范围则停留在最后一首
      if (newIndex >= updatedSongs.length) {
        newIndex = updatedSongs.length - 1;
      }
    }

    // 更新队列
    await controller.play(
      PlayRequest(
        source: playerState.source,
        songIds: updatedSongs.map((e) => e.id).toList(),
        index: newIndex,
      ),
    );
  }

  // 清空整个播放列表
  void _clearPlaylist() async {
    final controller = ref.read(playerControllerProvider.notifier);
    await controller.clear();
  }
}
