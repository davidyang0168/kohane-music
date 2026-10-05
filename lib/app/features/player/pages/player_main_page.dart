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

    // 默认初始页为 1。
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
        backgroundColor: Colors.black,

        body: PageView(
          controller: _pageController,

          onPageChanged: (index) {
            setState(() {
              _currentPageIndex = index;
            });
          },

          physics: _isLyricsLocked
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),

          children: [
            // =========================================================
            // Index 0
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
              // 这里不再只修改页面自己的变量。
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
            // 保留你原来的歌词页代码。
            // =========================================================

            // LyricsPage(
            //   onLockChanged: (isLocked) {
            //     setState(() {
            //       _isLyricsLocked = isLocked;
            //     });
            //   },
            // ),
          ],
        ),
      ),
    );
  }
}
