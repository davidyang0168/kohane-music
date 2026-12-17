import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../../core/widgets/kohane_track_scrollbar.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/presentation/providers/song_list_provider.dart';
import '../../../songs/presentation/widgets/song_tile.dart';
import '../../../songs/presentation/widgets/song_tile_style.dart';
import '../../data/models/play_request.dart';
import '../../../songs/data/models/song_source.dart';
import '../providers/player_provider.dart';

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
class PlayerQueuePage extends ConsumerStatefulWidget {
  const PlayerQueuePage({super.key});

  @override
  ConsumerState<PlayerQueuePage> createState() => _PlayerQueuePageState();
}

class _PlayerQueuePageState extends ConsumerState<PlayerQueuePage> {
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
        body: Center(child: KohaneLoading.page()),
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
          source: playerState?.source,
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
    required SongSource? source,
  }) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      // 返回首页转场时父级约束可能短暂非有限，StackFit.expand 会触发 height NaN。
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.maxHeight.isFinite ||
              constraints.maxHeight <= 0 ||
              !constraints.maxWidth.isFinite ||
              constraints.maxWidth <= 0) {
            return const SizedBox.shrink();
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              _buildBackground(currentSong: length == 0 ? null : currentSong),
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _buildHeader(length: length, source: source),
                    SizedBox(height: 10.w),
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
          );
        },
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
    final playerState = ref.watch(playerControllerProvider);
    final playingIndex = playerState?.currentIndex ?? -1;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12.w),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            color: Colors.transparent,
            child: length == 0
                ? Center(
                    child: Text(
                      '播放列表暂无歌曲',
                      style: TextStyle(fontSize: 14.sp, color: Colors.white54),
                    ),
                  )
                : KohaneTrackScrollbar(
                    controller: _scrollController,
                    totalCount: length,
                    playingIndex: playingIndex,
                    themeColor: Colors.white.withValues(alpha: 0.75),
                    secondaryColor: Colors.white,
                    trackTopInset: 12,
                    trackBottomInset: 24,
                    // 💡 播放队列深色浮层：右下角按钮单独配色，避免跟列表页 cardBg 发白
                    actionButtonBackgroundColor:
                        Colors.white.withValues(alpha: 0.14),
                    actionButtonForegroundColor: Colors.white,
                    actionButtonBorderColor:
                        Colors.white.withValues(alpha: 0.28),
                    child: ListView.separated(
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
                        indent: 16,
                        endIndent: 16,
                      ),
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
      return Container(color: Colors.black38);
    }

    // ---------------------------------------------------------------
    // 没有封面
    // ---------------------------------------------------------------
    final coverPath = currentSong.coverThumbnailPath;

    if (coverPath == null || coverPath.trim().isEmpty) {
      return Container(color: currentSong.palette.background);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.maxHeight.isFinite ||
            constraints.maxHeight <= 0 ||
            !constraints.maxWidth.isFinite) {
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
      },
    );
  }

  // =================================================================
  // 顶栏
  // =================================================================

  Widget _buildHeader({required int length, required SongSource? source}) {
    final title = source?.name?.trim().isNotEmpty == true
        ? source!.name!.trim()
        : '播放列表';

    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.w, 20.w, 4.w),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                title,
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
        source: SongSource(type: SongSourceType.library),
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
    final playerState = ref.read(playerControllerProvider);

    if (playerState == null) {
      return;
    }

    if (targetIndex < 0 || targetIndex >= songList.length) {
      return;
    }

    final song = songList[targetIndex];
    final title = (song.title?.trim().isNotEmpty == true)
        ? song.title!.trim()
        : song.fileName;

    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '从播放列表移除',
      subtitle: '将「$title」从当前播放列表中移除？',
      topIcon: Icons.delete_outline_rounded,
      confirmText: '移除',
      isDestructive: true,
    );

    if (!confirmed || !mounted) {
      return;
    }

    final controller = ref.read(playerControllerProvider.notifier);

    try {
      await controller.removeQueueAt(targetIndex);

      if (!mounted) {
        return;
      }

      KohaneToast.success(
        context,
        '已从播放列表移除',
        position: KohaneToastPosition.bottom,
      );
    } catch (_) {
      if (!mounted) {
        return;
      }

      KohaneToast.error(context, '移除失败', position: KohaneToastPosition.bottom);
    }
  }

  // =================================================================
  // 清空播放列表
  // =================================================================

  Future<void> _clearPlaylist() async {
    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '清空播放列表',
      subtitle: '将移除当前播放列表中的全部歌曲，并停止播放。',
      topIcon: Icons.delete_sweep_outlined,
      confirmText: '清空',
      isDestructive: true,
    );

    if (!confirmed || !mounted) {
      return;
    }

    final controller = ref.read(playerControllerProvider.notifier);

    try {
      await controller.clear();

      if (!mounted) {
        return;
      }

      KohaneToast.success(
        context,
        '已清空播放列表',
        position: KohaneToastPosition.bottom,
      );
    } catch (_) {
      if (!mounted) {
        return;
      }

      KohaneToast.error(context, '清空失败', position: KohaneToastPosition.bottom);
    }
  }
}
