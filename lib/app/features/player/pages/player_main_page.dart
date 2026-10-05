import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/play_mode.dart';
import '../player_provider.dart';
import 'lyrics_page.dart';
import 'music_player_page.dart';
import 'playlist_page.dart';

class PlayerMainPage extends ConsumerStatefulWidget {
  const PlayerMainPage({super.key});

  @override
  ConsumerState<PlayerMainPage> createState() => _PlayerMainPageState();
}

class _PlayerMainPageState extends ConsumerState<PlayerMainPage> {
  late final PageController _pageController;

  // 记录歌词页是否处于锁定状态。
  bool _isLyricsLocked = false;

  // 记录当前 PageView 的索引。
  int _currentPageIndex = 1;

  @override
  void initState() {
    super.initState();

    // 默认初始页为播放页。
    _pageController = PageController(initialPage: 1);
  }

  @override
  void dispose() {
    _pageController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ===============================================================
    // 播放器控制器
    // ===============================================================

    final player = ref.read(playerControllerProvider.notifier);

    // ===============================================================
    // 播放器状态
    //
    // 用于 LyricsPage：
    //   - 当前播放位置
    //   - 是否正在播放
    // ===============================================================

    final playbackState = ref.watch(playerControllerProvider);

    final Duration position = Duration(
      milliseconds: playbackState?.positionMs ?? 0,
    );

    final bool isPlaying = playbackState?.isPlaying ?? false;

    // ===============================================================
    // 当前歌曲
    // ===============================================================

    final currentSongAsync = ref.watch(currentSongProvider);

    final currentSong = currentSongAsync.hasValue
        ? currentSongAsync.value
        : null;

    // ===============================================================
    // 当前播放模式
    // ===============================================================

    final playMode = ref.watch(playModeProvider);

    // ===============================================================
    // 歌词页锁定
    // ===============================================================

    final bool canPop = !(_currentPageIndex == 2 && _isLyricsLocked);

    return PopScope(
      canPop: canPop,

      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
      },

      child: Scaffold(
        backgroundColor: Colors.transparent,

        body: PageView(
          controller: _pageController,

          onPageChanged: (index) {
            setState(() {
              _currentPageIndex = index;
            });
          },

          physics: _isLyricsLocked
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(parent: ClampingScrollPhysics()),
              
          children: [
            // =========================================================
            // Index 0
            //
            // 播放列表
            // =========================================================
            const PlayListPage(),

            // =========================================================
            // Index 1
            //
            // 播放页面
            // =========================================================
            MusicPlayerPage(
              playMode: playMode,

              // -----------------------------------------------------
              // 返回
              // -----------------------------------------------------
              onBackPressed: () {
                Navigator.of(context).maybePop();
              },

              // -----------------------------------------------------
              // 播放 / 暂停
              // -----------------------------------------------------
              onPlayPausePressed: () {
                player.togglePlayPause();
              },

              // -----------------------------------------------------
              // 上一首
              // -----------------------------------------------------
              onPreviousPressed: () {
                player.previous();
              },

              // -----------------------------------------------------
              // 下一首
              // -----------------------------------------------------
              onNextPressed: () {
                player.next();
              },

              // -----------------------------------------------------
              // Seek
              // -----------------------------------------------------
              onSeek: (position) {
                player.seek(position);
              },

              // -----------------------------------------------------
              // 播放模式
              //
              // 真正修改 PlayerController。
              // -----------------------------------------------------
              onPlayModeChanged: (mode) {
                player.setPlayMode(mode);
              },
            ),

            // =========================================================
            // Index 2
            //
            // 歌词页面
            // =========================================================
            LyricsPage(
              // -------------------------------------------------------
              // 当前歌曲
              //
              // SongModel -> LyricSongInfo
              // -------------------------------------------------------
              currentSong: currentSong == null
                  ? null
                  : LyricSongInfo(
                      id: currentSong.id.toString(),
                      title: currentSong.title ?? '未知标题',
                      artist: currentSong.artist ?? '未知艺术家',
                      rawLyrics: currentSong.lyrics,
                      filePath: currentSong.path,
                    ),

              // -------------------------------------------------------
              // 当前播放位置
              // -------------------------------------------------------
              position: position,

              // -------------------------------------------------------
              // 播放状态
              // -------------------------------------------------------
              isPlaying: isPlaying,

              // -------------------------------------------------------
              // 歌词点击跳转
              // -------------------------------------------------------
              onSeek: (position) {
                player.seek(position);
              },

              // -------------------------------------------------------
              // 歌词锁定状态
              //
              // LyricsPage 锁定后：
              //   1. PageView 禁止左右滑动
              //   2. PlayerMainPage 禁止返回
              // -------------------------------------------------------
              onLockChanged: (isLocked) {
                setState(() {
                  _isLyricsLocked = isLocked;
                });
              },

              // -------------------------------------------------------
              // 封面
              //
              // 当前 SongModel 保存的是封面缩略图路径。
              // LyricsPage 只需要 Uint8List。
              // -------------------------------------------------------
              fetchArtworkBytes: (songId) async {
                final song = currentSong;

                if (song == null) {
                  return null;
                }

                final String coverPath = song.coverThumbnailPath ?? '';

                if (coverPath.isEmpty) {
                  return null;
                }

                final file = File(coverPath);

                if (!await file.exists()) {
                  return null;
                }

                return file.readAsBytes();
              },
            ),
          ],
        ),
      ),
    );
  }
}
