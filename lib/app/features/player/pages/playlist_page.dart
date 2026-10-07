import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../songs/data/models/song_model.dart';
import '../../songs/presentation/providers/song_list_provider.dart';
import '../../songs/presentation/widgets/song_tile.dart';
import '../../songs/presentation/widgets/song_tile_style.dart';
import '../models/play_request.dart';
import '../models/playback_source.dart';
import '../player_provider.dart';

/// 播放列表/当前播放队列页面。
///
/// 页面背景：
///
/// 当前播放歌曲
///      ↓
/// coverThumbnailPath
///      ↓
/// Image.file
///      ↓
/// 高斯模糊
///
/// 播放列表区域：
///
/// 背景
///   ↓
/// BackdropFilter
///   ↓
/// 半透明白色层
///   ↓
/// SongTile
///
/// 注意：
///
/// BackdropFilter 只负责处理背景，
/// 不会直接模糊 SongTile 的文字。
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
    // ===============================================================
    // 当前播放歌曲
    // ===============================================================

    final currentSongAsync = ref.watch(currentSongProvider);

    // ===============================================================
    // 歌曲库
    // ===============================================================

    final songsAsync = ref.watch(songsProvider);

    // ===============================================================
    // 播放器状态
    // ===============================================================

    final playerState = ref.watch(playerControllerProvider);

    final queueIds = playerState?.queue ?? [];

    return songsAsync.when(
      loading: () => const Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: Text('加载失败：$error')),
      ),
      data: (allSongs) {
        // ===========================================================
        // ID -> SongModel
        // ===========================================================

        final songMap = {for (final song in allSongs) song.id: song};

        // ===========================================================
        // 根据播放队列 ID 获取歌曲
        // ===========================================================

        final queueSongs = queueIds
            .map((id) => songMap[id])
            .whereType<SongModel>()
            .toList();

        return _buildContent(
          length: queueSongs.length,
          songList: queueSongs,
          currentSong: currentSongAsync.value,
        );
      },
    );
  }

  // =================================================================
  // 页面主体
  // =================================================================

  Widget _buildContent({
    required int length,
    required List<SongModel> songList,
    required SongModel? currentSong,
  }) {
    return Scaffold(
      // =============================================================
      // 保持整个 Scaffold 透明。
      // =============================================================
      backgroundColor: Colors.transparent,

      body: Stack(
        fit: StackFit.expand,
        children: [
          // =========================================================
          // 第一层：当前歌曲背景
          // =========================================================
          _buildBackground(currentSong: currentSong),

          // =========================================================
          // 第二层：页面内容
          // =========================================================
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // ---------------------------------------------------
                // 顶部标题
                // ---------------------------------------------------
                _buildHeader(length: length),

                SizedBox(height: 10.w),

                // ---------------------------------------------------
                // 播放列表
                // ---------------------------------------------------
                Expanded(
                  child: _buildPlaylistContainer(
                    length: length,
                    songList: songList,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),

      // =============================================================
      // 右下角置顶按钮
      // =============================================================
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

  // =================================================================
  // 播放列表容器
  // =================================================================
  //
  // 这里是这次修改的核心。
  //
  // 不再直接：
  //
  // Container(
  //   color: Colors.transparent,
  //   child: ListView(...)
  // )
  //
  // 而是：
  //
  // ClipRRect
  //      ↓
  // BackdropFilter
  //      ↓
  // 半透明白色
  //      ↓
  // ListView
  //
  // 这样背景仍然能够透过来，
  // 但 SongTile 背景会变得更加均匀。
  // =================================================================

  Widget _buildPlaylistContainer({
    required int length,
    required List<SongModel> songList,
  }) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12.w),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
        child: BackdropFilter(
          // =========================================================
          // 只模糊这个区域背后的背景。
          //
          // SongTile 自己不会被这个 Filter 模糊。
          // =========================================================
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),

          child: Container(
            // =======================================================
            // 半透明白色毛玻璃层。
            //
            // 0.72：
            // 背景还能看见。
            //
            // 但又足够让文字和图标清晰。
            // =======================================================
            // color: Colors.white.withValues(alpha: 0.5),
            color: Colors.transparent,
            child: length == 0
                ? Center(
                    child: Text(
                      '播放列表暂无歌曲',
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: Colors.grey[500],
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: _scrollController,
                    padding: EdgeInsets.symmetric(vertical: 8.w),
                    itemCount: length,
                    itemBuilder: (context, index) {
                      return _buildSongTile(index: index, songList: songList);
                    },
                    separatorBuilder: (context, index) => const Divider(
                      height: 2,
                      thickness: 2,
                      color: Color.fromARGB(20, 239, 239, 239),
                      indent: 16, // 左侧留白（可选）
                      endIndent: 16, // 右侧留白（可选）
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  // =================================================================
  // 当前歌曲背景
  // =================================================================

  Widget _buildBackground({required SongModel? currentSong}) {
    // ---------------------------------------------------------------
    // 没有当前歌曲
    // ---------------------------------------------------------------
    if (currentSong == null) {
      return Container(color: Colors.grey.shade100);
    }

    // ---------------------------------------------------------------
    // 没有封面
    // ---------------------------------------------------------------
    final coverPath = currentSong.coverThumbnailPath;

    if (coverPath == null || coverPath.trim().isEmpty) {
      return Container(color: currentSong.palette.background);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 35, sigmaY: 35),
              child: Image.file(
                File(coverPath),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) {
                  return ColoredBox(color: currentSong.palette.background);
                },
              ),
            ),
          ),
        ),

        // -------------------------------------------------------------
        // 背景遮罩
        // -------------------------------------------------------------
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
        ),
      ],
    );
  }

  // =================================================================
  // 顶栏
  // =================================================================

  Widget _buildHeader({required int length}) {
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
                  color: Colors.white,
                  shadows: const [
                    Shadow(
                      color: Colors.black38,
                      blurRadius: 6,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),

              SizedBox(width: 8.w),

              Text(
                '$length 首',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: Colors.white70,
                  shadows: const [Shadow(color: Colors.black38, blurRadius: 4)],
                ),
              ),
            ],
          ),

          // ---------------------------------------------------------
          // 清空按钮
          // ---------------------------------------------------------
          if (length > 0)
            IconButton(
              onPressed: _clearPlaylist,
              icon: Icon(
                Icons.delete_sweep_outlined,
                color: Colors.white,
                size: 22.sp,
                shadows: const [Shadow(color: Colors.black38, blurRadius: 4)],
              ),
              tooltip: '清空列表',
            ),
        ],
      ),
    );
  }

  // =================================================================
  // 歌曲列表项
  // =================================================================

  Widget _buildSongTile({
    required int index,
    required List<SongModel> songList,
  }) {
    final playerState = ref.watch(playerControllerProvider);

    final currentSong = songList[index];

    // ---------------------------------------------------------------
    // 判断当前歌曲是否正在播放
    // ---------------------------------------------------------------

    final isPlaying =
        playerState != null && playerState.currentSongId == currentSong.id;

    return Column(
      children: [
        SongTile(
          song: currentSong,
          isPlaying: isPlaying,
          theme: SongTileTheme.white,
          // ---------------------------------------------------------
          // 点击播放
          // ---------------------------------------------------------
          onTap: () => _songTileOnTap(index: index, songList: songList),

          // ---------------------------------------------------------
          // 删除
          // ---------------------------------------------------------
          moreIcon: Icons.delete_outline,

          onMoreTap: () =>
              _removeSongFromQueue(targetIndex: index, songList: songList),
        ),
      ],
    );
  }

  // =================================================================
  // 点击歌曲
  // =================================================================

  Future<void> _songTileOnTap({
    required int index,
    required List<SongModel> songList,
  }) async {
    final playerState = ref.read(playerControllerProvider);

    final controller = ref.read(playerControllerProvider.notifier);

    // ---------------------------------------------------------------
    // 已经存在播放队列
    // ---------------------------------------------------------------

    if (playerState != null) {
      await controller.playAt(index);
      return;
    }

    // ---------------------------------------------------------------
    // 重新建立播放队列
    // ---------------------------------------------------------------

    await controller.play(
      PlayRequest(
        source: const PlaybackSource(type: PlaybackSourceType.library),
        songIds: songList.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }

  // =================================================================
  // 删除播放队列中的单首歌曲
  // =================================================================

  Future<void> _removeSongFromQueue({
    required int targetIndex,
    required List<SongModel> songList,
  }) async {
    final controller = ref.read(playerControllerProvider.notifier);

    final playerState = ref.read(playerControllerProvider);

    if (playerState == null) {
      return;
    }

    final updatedSongs = List<SongModel>.from(songList)..removeAt(targetIndex);

    // ---------------------------------------------------------------
    // 全部删除
    // ---------------------------------------------------------------

    if (updatedSongs.isEmpty) {
      await controller.clear();
      return;
    }

    // ---------------------------------------------------------------
    // 计算删除后的 currentIndex
    // ---------------------------------------------------------------

    int newIndex = playerState.currentIndex;

    if (targetIndex < playerState.currentIndex) {
      newIndex = playerState.currentIndex - 1;
    } else if (targetIndex == playerState.currentIndex) {
      if (newIndex >= updatedSongs.length) {
        newIndex = updatedSongs.length - 1;
      }
    }

    // ---------------------------------------------------------------
    // 更新播放队列
    // ---------------------------------------------------------------

    await controller.play(
      PlayRequest(
        source: playerState.source,
        songIds: updatedSongs.map((e) => e.id).toList(),
        index: newIndex,
      ),
    );
  }

  // =================================================================
  // 清空播放列表
  // =================================================================

  Future<void> _clearPlaylist() async {
    final controller = ref.read(playerControllerProvider.notifier);

    await controller.clear();
  }
}
