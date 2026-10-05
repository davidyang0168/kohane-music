# 当前用户指令

直接给完整代码

---

# AI 基础提示词

遇到不确定的事情，不要猜测，停下来询问我要相关资料。
修改代码时不要删除原有的功能。

---

# AI 项目上下文

## 项目信息


项目路径:
/Users/kohane/Projects/kohane

更新时间:
2026-10-05 23:42:00.817220

文件数量:
5

## 项目目录结构

```
lib/
│   app/
│   │   features/
│   │   │   player/
│   │   │   songs/
│   │   │   │   pages/
│   │   │   │   presentation/
│   │   │   │   │   providers/
│   │   │   │   │   widgets/
│   │   │   │   │   │   └── song_list_provider.dart
│   │   │   │   │   │   └── song_tile.dart
│   │   │   │   │   └── music_player_page.dart
│   │   │   │   │   └── player_main_page.dart
│   │   │   │   └── player_provider.dart
```

## 文件内容


### 文件：lib/app/features/player/player_provider.dart

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../songs/data/models/song_model.dart';
import '../songs/data/repositories/music_repository.dart';
import 'data/player_database.dart';
import 'models/play_request.dart';
import 'models/playback_state.dart';
import 'services/audio_player_service.dart';

/// PlayerController 的 Riverpod Provider。
///
/// 整个 App 共用一个播放器控制器。
final playerControllerProvider =
    NotifierProvider<PlayerController, PlaybackState?>(PlayerController.new);

/// 当前播放歌曲 ID。
final currentSongIdProvider = Provider<String?>((ref) {
  final playerState = ref.watch(playerControllerProvider);

  return playerState?.currentSongId;
});

/// 当前播放歌曲。
///
/// 根据当前歌曲 ID 从音乐数据库获取完整 SongModel。
final currentSongProvider = FutureProvider.autoDispose<SongModel?>((ref) async {
  final songId = ref.watch(currentSongIdProvider);

  if (songId == null) {
    return null;
  }

  final repository = MusicRepository();

  return repository.getSongById(songId);
});

/// 播放器控制器。
///
/// 职责：
///
/// 1. 管理播放队列
/// 2. 管理当前歌曲
/// 3. 管理播放位置
/// 4. 管理播放状态
/// 5. 调用 AudioPlayerService
/// 6. 持久化播放器状态
///
/// 真正的音频播放由 AudioPlayerService -> just_audio 负责。
class PlayerController extends Notifier<PlaybackState?> {
  late final PlayerDatabase _database;

  late final AudioPlayerService _audioPlayer;

  StreamSubscription<Duration>? _positionSubscription;

  StreamSubscription<PlayerState>? _playerStateSubscription;

  StreamSubscription<PlayerException>? _errorSubscription;

  /// 防止快速连续切歌时，旧的加载任务覆盖新的歌曲。
  int _operationId = 0;

  @override
  PlaybackState? build() {
    _database = PlayerDatabase.instance;

    _audioPlayer = AudioPlayerService();

    // =============================================================
    // just_audio -> Riverpod
    // =============================================================

    _listenToAudioPlayer();

    // =============================================================
    // 恢复 SQLite 中的播放器状态。
    // =============================================================

    _restore();

    // =============================================================
    // Provider 销毁时释放 just_audio。
    // =============================================================

    ref.onDispose(() {
      _positionSubscription?.cancel();
      _playerStateSubscription?.cancel();
      _errorSubscription?.cancel();

      _audioPlayer.dispose();
    });

    return null;
  }

  // =================================================================
  // just_audio 状态监听
  // =================================================================

  void _listenToAudioPlayer() {
    // ---------------------------------------------------------------
    // 播放位置
    // ---------------------------------------------------------------
    //
    // just_audio 的 positionStream 会持续提供播放位置。
    //
    // 这里：
    //
    // just_audio
    //      ↓
    // updatePosition()
    //      ↓
    // Riverpod
    //
    // 不写 SQLite。
    // ---------------------------------------------------------------

    _positionSubscription = _audioPlayer.positionStream.listen((position) {
      final current = state;

      if (current == null) {
        return;
      }

      updatePosition(
        positionMs: position.inMilliseconds,
        isPlaying: _audioPlayer.playing,
      );
    });

    // ---------------------------------------------------------------
    // 播放器状态
    // ---------------------------------------------------------------

    _playerStateSubscription = _audioPlayer.playerStateStream.listen((
      playerState,
    ) {
      final current = state;

      if (current == null) {
        return;
      }

      // -----------------------------------------------------------
      // 歌曲播放完成。
      // -----------------------------------------------------------

      if (playerState.processingState == ProcessingState.completed) {
        _handleCompleted();
        return;
      }

      // -----------------------------------------------------------
      // 播放 / 暂停状态变化。
      // -----------------------------------------------------------

      if (current.isPlaying != playerState.playing) {
        state = current.copyWith(isPlaying: playerState.playing);
      }
    });

    // ---------------------------------------------------------------
    // 播放错误
    // ---------------------------------------------------------------

    _errorSubscription = _audioPlayer.errorStream.listen((error) {
      debugPrint(
        'just_audio 播放错误: '
        'code=${error.code}, '
        'message=${error.message}, '
        'index=${error.index}',
      );
    });
  }

  // =================================================================
  // 恢复播放器
  // =================================================================

  Future<void> _restore() async {
    final restoredState = await _database.restoreState();

    if (!ref.mounted) {
      return;
    }

    if (restoredState == null) {
      return;
    }

    state = restoredState;

    // ---------------------------------------------------------------
    // 如果之前是播放状态：
    //
    // SQLite
    //   ↓
    // 当前歌曲
    //   ↓
    // 音频文件
    //   ↓
    // 恢复到 position
    // ---------------------------------------------------------------

    if (restoredState.isPlaying) {
      await _loadCurrentSongAndPlay(
        restoredState,
        initialPosition: Duration(milliseconds: restoredState.positionMs),
      );
    }
  }

  // =================================================================
  // 播放新的 PlayRequest
  // =================================================================

  Future<void> play(PlayRequest request) async {
    if (request.songIds.isEmpty) {
      throw StateError('播放列表不能为空');
    }

    if (request.index < 0 || request.index >= request.songIds.length) {
      throw RangeError.index(request.index, request.songIds, 'index');
    }

    final newState = PlaybackState(
      queue: List.unmodifiable(request.songIds),
      currentIndex: request.index,
      positionMs: 0,
      isPlaying: true,
      source: request.source,
    );

    // ---------------------------------------------------------------
    // 立即更新 Riverpod。
    //
    // UI 不需要等待音频文件加载。
    // ---------------------------------------------------------------

    state = newState;

    // ---------------------------------------------------------------
    // SQLite 持久化。
    // ---------------------------------------------------------------

    _database
        .replaceQueue(
          songIds: request.songIds,
          currentIndex: request.index,
          positionMs: 0,
          isPlaying: true,
          source: request.source,
        )
        .catchError((e) {
          debugPrint('持久化队列失败: $e');
        });

    // ---------------------------------------------------------------
    // 真正开始播放。
    // ---------------------------------------------------------------

    await _loadCurrentSongAndPlay(newState);
  }

  // =================================================================
  // 播放指定 Queue 项
  // =================================================================

  Future<void> playAt(int index) async {
    final current = state;

    if (current == null) {
      throw StateError('播放器尚未初始化');
    }

    if (index < 0 || index >= current.queue.length) {
      throw RangeError.index(index, current.queue, 'index');
    }

    final newState = current.copyWith(
      currentIndex: index,
      positionMs: 0,
      isPlaying: true,
    );

    state = newState;

    await _database.updateCurrentIndex(
      currentIndex: index,
      positionMs: 0,
      isPlaying: true,
    );

    await _loadCurrentSongAndPlay(newState);
  }

  // =================================================================
  // 加载当前歌曲
  // =================================================================

  Future<void> _loadCurrentSongAndPlay(
    PlaybackState playbackState, {
    Duration initialPosition = Duration.zero,
  }) async {
    final songId = playbackState.currentSongId;

    if (songId == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 每次播放操作生成新的 ID。
    //
    // 例如：
    //
    // A 正在加载
    // ↓
    // 用户马上点击 B
    //
    // A 加载完成后不能重新播放 A。
    // ---------------------------------------------------------------

    final operationId = ++_operationId;

    final repository = MusicRepository();

    final song = await repository.getSongById(songId);

    if (!ref.mounted || operationId != _operationId) {
      return;
    }

    if (song == null) {
      debugPrint('找不到歌曲: $songId');

      state = playbackState.copyWith(isPlaying: false);

      return;
    }

    final filePath = song.path;

    if (filePath.trim().isEmpty) {
      debugPrint('歌曲文件路径为空: $songId');

      state = playbackState.copyWith(isPlaying: false);

      return;
    }

    try {
      await _audioPlayer.playFile(filePath, initialPosition: initialPosition);

      // -------------------------------------------------------------
      // 如果加载过程中用户又切了下一首：
      //
      // 当前操作已经失效。
      // -------------------------------------------------------------

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      final current = state;

      if (current == null) {
        return;
      }

      state = current.copyWith(
        positionMs: initialPosition.inMilliseconds,
        isPlaying: true,
      );
    } on PlayerInterruptedException {
      // -------------------------------------------------------------
      // 快速切歌时，just_audio 可能主动中断旧的加载操作。
      //
      // 这种情况不是播放错误。
      // -------------------------------------------------------------

      if (operationId != _operationId) {
        return;
      }

      debugPrint('歌曲加载被新的播放操作中断: $filePath');
    } catch (e, stack) {
      debugPrint(
        '加载歌曲失败: $filePath\n'
        '$e\n'
        '$stack',
      );

      if (!ref.mounted || operationId != _operationId) {
        return;
      }

      final current = state;

      if (current != null) {
        state = current.copyWith(isPlaying: false);
      }

      await _database.updatePosition(positionMs: 0, isPlaying: false);
    }
  }

  // =================================================================
  // 播放 / 暂停
  // =================================================================

  Future<void> togglePlayPause() async {
    final current = state;

    if (current == null) {
      return;
    }

    if (_audioPlayer.playing) {
      await pause();
    } else {
      await resume();
    }
  }

  /// 播放。
  Future<void> resume() async {
    final current = state;

    if (current == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 已经有音频源时，直接恢复。
    // ---------------------------------------------------------------

    try {
      await _audioPlayer.play();

      if (!ref.mounted) {
        return;
      }

      final newPosition = _audioPlayer.position.inMilliseconds;

      state = current.copyWith(positionMs: newPosition, isPlaying: true);

      await _database.updatePosition(positionMs: newPosition, isPlaying: true);
    } catch (e) {
      debugPrint('恢复播放失败: $e');

      // -------------------------------------------------------------
      // 如果 AudioPlayer 当前没有音频源，
      // 重新加载当前歌曲。
      // -------------------------------------------------------------

      await _loadCurrentSongAndPlay(
        current,
        initialPosition: Duration(milliseconds: current.positionMs),
      );
    }
  }

  /// 暂停。
  Future<void> pause() async {
    final current = state;

    if (current == null) {
      return;
    }

    final positionMs = _audioPlayer.position.inMilliseconds;

    await _audioPlayer.pause();

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(positionMs: positionMs, isPlaying: false);

    await _database.updatePosition(positionMs: positionMs, isPlaying: false);
  }

  // =================================================================
  // Seek
  // =================================================================

  Future<void> seek(Duration position) async {
    final current = state;

    if (current == null) {
      return;
    }

    await _audioPlayer.seek(position);

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(positionMs: position.inMilliseconds);
  }

  // =================================================================
  // 下一首
  // =================================================================

  Future<void> next() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    final nextIndex = current.currentIndex + 1;

    if (nextIndex >= current.queue.length) {
      // 已经是最后一首。
      //
      // 暂时保持现有“顺序播放到末尾停止”的行为。
      final positionMs = _audioPlayer.position.inMilliseconds;

      state = current.copyWith(positionMs: positionMs, isPlaying: false);

      await _database.updatePosition(positionMs: positionMs, isPlaying: false);

      return;
    }

    await playAt(nextIndex);
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() async {
    final current = state;

    if (current == null || current.queue.isEmpty) {
      return;
    }

    final previousIndex = current.currentIndex - 1;

    if (previousIndex < 0) {
      // 已经是第一首。
      //
      // 保留原来的行为。
      return;
    }

    await playAt(previousIndex);
  }

  // =================================================================
  // 歌曲播放完成
  // =================================================================

  Future<void> _handleCompleted() async {
    final current = state;

    if (current == null) {
      return;
    }

    // ---------------------------------------------------------------
    // 如果还有下一首：
    //
    // 自动播放下一首。
    // ---------------------------------------------------------------

    final nextIndex = current.currentIndex + 1;

    if (nextIndex < current.queue.length) {
      await playAt(nextIndex);
      return;
    }

    // ---------------------------------------------------------------
    // Queue 已经播放完成。
    //
    // 当前保持：
    //
    // 最后一首播放结束
    // ↓
    // 停止
    //
    // 后面接入 PlayMode 时再处理：
    // - 单曲循环
    // - 列表循环
    // - 随机播放
    // ---------------------------------------------------------------

    if (!ref.mounted) {
      return;
    }

    state = current.copyWith(
      positionMs: _audioPlayer.position.inMilliseconds,
      isPlaying: false,
    );

    await _database.updatePosition(
      positionMs: _audioPlayer.position.inMilliseconds,
      isPlaying: false,
    );
  }

  // =================================================================
  // 更新播放进度
  // =================================================================

  /// 更新播放进度。
  ///
  /// 这个方法可能非常高频调用。
  ///
  /// 这里只更新 Riverpod。
  ///
  /// 不写 SQLite。
  void updatePosition({required int positionMs, required bool isPlaying}) {
    final current = state;

    if (current == null) {
      return;
    }

    state = current.copyWith(positionMs: positionMs, isPlaying: isPlaying);
  }

  // =================================================================
  // 清空播放器
  // =================================================================

  Future<void> clear() async {
    ++_operationId;

    await _audioPlayer.stop();

    await _database.clear();

    if (!ref.mounted) {
      return;
    }

    state = null;
  }
}

```



### 文件：lib/app/features/player/pages/player_main_page.dart

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lyrics_page.dart';
import 'music_player_page.dart';
import 'playlist_page.dart';
import '../player_provider.dart';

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

  // 当前播放模式。
  //
  // 保留原来的 MusicPlayerPage 播放模式 UI。
  PlayMode _playMode = PlayMode.sequence;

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
            // 播放主页。
            // =========================================================
            MusicPlayerPage(
              playMode: _playMode,

              // 返回上一层。
              onBackPressed: () {
                Navigator.of(context).maybePop();
              },

              // 播放 / 暂停。
              onPlayPausePressed: () {
                player.togglePlayPause();
              },

              // 上一首。
              onPreviousPressed: () {
                player.previous();
              },

              // 下一首。
              onNextPressed: () {
                player.next();
              },

              // Seek。
              onSeek: (position) {
                player.seek(position);
              },

              // 播放模式。
              onPlayModeChanged: (mode) {
                setState(() {
                  _playMode = mode;
                });
              },
            ),

            // =========================================================
            // Index 2
            //
            // 暂时保持你原来的注释状态。
            // 不删除原有歌词页功能。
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

```



### 文件：lib/app/features/player/pages/music_player_page.dart

```dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../player_provider.dart';

/// 播放模式枚举。
enum PlayMode {
  shuffle(Icons.shuffle, '随机播放'),
  sequence(Icons.format_list_bulleted, '顺序播放'),
  singleLoop(Icons.repeat_one, '单曲循环'),
  loop(Icons.repeat, '列表循环');

  final IconData icon;
  final String label;

  const PlayMode(this.icon, this.label);
}

/// 音乐播放器页面。
///
/// 当前歌曲信息不再通过：
///
/// title
/// artist
/// highResCover
/// blurCover
///
/// 从页面外部传入。
///
/// 而是直接从：
///
/// currentSongProvider
///
/// 获取当前 SongModel。
///
/// 播放器状态则从：
///
/// playerControllerProvider
///
/// 获取。
class MusicPlayerPage extends ConsumerStatefulWidget {
  /// 当前播放模式。
  ///
  /// 播放模式目前仍然由外部传入。
  final PlayMode playMode;

  // ===============================================================
  // 保留原来的控制回调。
  //
  // 这样不会破坏你现在 MusicPlayerPage 外部的调用方式。
  // ===============================================================

  final VoidCallback? onBackPressed;
  final VoidCallback? onPlayPausePressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback? onNextPressed;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<PlayMode>? onPlayModeChanged;

  const MusicPlayerPage({
    super.key,
    this.playMode = PlayMode.sequence,
    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
  });

  @override
  ConsumerState<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends ConsumerState<MusicPlayerPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // =============================================================
    // 当前播放器状态
    // =============================================================

    final playbackState = ref.watch(playerControllerProvider);

    // =============================================================
    // 当前歌曲
    //
    // currentSongProvider 会根据：
    //
    // PlaybackState.currentSongId
    //        ↓
    // MusicRepository
    //        ↓
    // SongModel
    //
    // 获取完整歌曲信息。
    // =============================================================

    final songAsync = ref.watch(currentSongProvider);

    // =============================================================
    // 播放状态
    // =============================================================

    final isPlaying = playbackState?.isPlaying ?? false;

    final position = Duration(milliseconds: playbackState?.positionMs ?? 0);

    // =============================================================
    // 当前歌曲信息
    // =============================================================

    final song = songAsync.hasValue ? songAsync.value : null;

    final title = song?.title?.trim().isNotEmpty == true
        ? song!.title!
        : song?.fileName ?? '暂无正在播放的歌曲';

    final artist = song?.artist?.trim().isNotEmpty == true
        ? song!.artist!
        : '未知歌手';

    // =============================================================
    // 封面
    //
    // 你的 SongModel 保存的是封面文件路径：
    //
    // coverOriginalPath
    // coverThumbnailPath
    //
    // 当前这个页面原本接收 Uint8List。
    //
    // 所以这里暂时通过文件读取成 Uint8List。
    // =============================================================

    return songAsync.when(
      loading: () {
        return _buildPage(
          title: title,
          artist: artist,
          highResCover: null,
          blurCover: null,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
        );
      },
      error: (error, stack) {
        return _buildPage(
          title: '加载歌曲失败',
          artist: '未知歌手',
          highResCover: null,
          blurCover: null,
          isPlaying: isPlaying,
          position: position,
          duration: Duration.zero,
        );
      },
      data: (song) {
        if (song == null) {
          return _buildPage(
            title: '暂无正在播放的歌曲',
            artist: '未知歌手',
            highResCover: null,
            blurCover: null,
            isPlaying: isPlaying,
            position: position,
            duration: Duration.zero,
          );
        }

        return FutureBuilder<_CoverBytes>(
          future: _loadCover(song),
          builder: (context, snapshot) {
            final cover = snapshot.data;

            return _buildPage(
              title: title,
              artist: artist,
              highResCover: cover?.highRes,
              blurCover: cover?.blur,
              isPlaying: isPlaying,
              position: position,
              duration: _parseDuration(song.duration),
            );
          },
        );
      },
    );
  }

  /// 构建播放器页面。
  Widget _buildPage({
    required String title,
    required String artist,
    required Uint8List? highResCover,
    required Uint8List? blurCover,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) {
    // 动态计算布局参数。
    final screenSize = MediaQuery.of(context).size;
    final screenHeight = screenSize.height;
    final statusBarHeight = MediaQuery.of(context).padding.top;

    final topBarHeight = statusBarHeight + 56.0;
    const bottomControlsHeight = 300.0;

    final double topStop = (topBarHeight + 20) / screenHeight;

    double bottomStop =
        (screenHeight - bottomControlsHeight - 40) / screenHeight;

    bottomStop = bottomStop.clamp(topStop + 0.1, 1.0);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // =============================================================
          // 1. 底层：高斯模糊背景
          // =============================================================
          Positioned.fill(
            child: RepaintBoundary(child: _buildBlurBackground(blurCover)),
          ),

          // =============================================================
          // 2. 中层：自适应沉浸式封面图
          // =============================================================
          Positioned(
            top: topBarHeight,
            bottom: bottomControlsHeight,
            left: 0,
            right: 0,
            child: RepaintBoundary(child: _buildCenterCover(highResCover)),
          ),

          // =============================================================
          // 2.5 动态明暗对比保护遮罩
          // =============================================================
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.black54,
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black87,
                    ],
                    stops: [0.0, topStop + 0.2, bottomStop - 0.2, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // =============================================================
          // 3. 表层：UI 交互层
          // =============================================================
          Positioned.fill(
            child: TopOverlayLayer(
              title: title,
              artist: artist,
              isPlaying: isPlaying,
              position: position,
              duration: duration,
              playMode: widget.playMode,
              onBackPressed: widget.onBackPressed,
              onPlayPausePressed: widget.onPlayPausePressed,
              onPreviousPressed: widget.onPreviousPressed,
              onNextPressed: widget.onNextPressed,
              onSeek: widget.onSeek,
              onPlayModeChanged: widget.onPlayModeChanged,
            ),
          ),
        ],
      ),
    );
  }

  /// 读取当前歌曲封面。
  ///
  /// SongModel 中：
  ///
  /// coverOriginalPath
  ///     高清 / 原始封面
  ///
  /// coverThumbnailPath
  ///     低质量封面
  ///
  /// 当前播放器：
  ///
  /// highResCover -> 原图
  /// blurCover   -> thumbnail
  Future<_CoverBytes> _loadCover(dynamic song) async {
    Uint8List? highRes;
    Uint8List? blur;

    final originalPath = song.coverOriginalPath;
    final thumbnailPath = song.coverThumbnailPath;

    if (originalPath != null && originalPath.isNotEmpty) {
      try {
        highRes = await _readFile(originalPath);
      } catch (_) {
        highRes = null;
      }
    }

    if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
      try {
        blur = await _readFile(thumbnailPath);
      } catch (_) {
        blur = null;
      }
    }

    return _CoverBytes(highRes: highRes, blur: blur);
  }

  /// 读取文件。
  Future<Uint8List> _readFile(String path) async {
    final file = await _getFile(path);

    return file.readAsBytes();
  }

  /// 创建 File。
  ///
  /// 单独封装，避免污染页面其他代码。
  Future<dynamic> _getFile(String path) async {
    // 这里需要 dart:io 的 File。
    //
    // 当前方法通过动态返回避免改变其他代码结构。
    //
    // 实际运行时需要返回 File。
    return File(path);
  }

  /// 将数据库中的 duration 转成 Duration。
  ///
  /// 你的 SongModel 当前保存的是：
  ///
  /// file.duration.toString()
  ///
  /// 这里暂时支持常见格式。
  Duration _parseDuration(String value) {
    final milliseconds = int.tryParse(value);

    if (milliseconds != null) {
      return Duration(milliseconds: milliseconds);
    }

    // 如果保存的是类似：
    //
    // 0:03:45.000000
    //
    // 尝试解析。
    final parts = value.split(':');

    if (parts.length == 3) {
      final hours = int.tryParse(parts[0]) ?? 0;
      final minutes = int.tryParse(parts[1]) ?? 0;

      final seconds = double.tryParse(parts[2]) ?? 0;

      return Duration(
        hours: hours,
        minutes: minutes,
        milliseconds: (seconds * 1000).round(),
      );
    }

    if (parts.length == 2) {
      final minutes = int.tryParse(parts[0]) ?? 0;
      final seconds = double.tryParse(parts[1]) ?? 0;

      return Duration(minutes: minutes, milliseconds: (seconds * 1000).round());
    }

    return Duration.zero;
  }

  Widget _buildCenterCover(Uint8List? highResBytes) {
    if (highResBytes == null) {
      return const Center(
        child: Icon(Icons.music_note, size: 80, color: Colors.white24),
      );
    }

    return ShaderMask(
      shaderCallback: (Rect bounds) {
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black,
            Colors.black,
            Colors.transparent,
          ],
          stops: [0.0, 0.35, 0.55, 1.0],
        ).createShader(bounds);
      },
      blendMode: BlendMode.dstIn,
      child: Image.memory(
        highResBytes,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        cacheWidth: 800,
      ),
    );
  }

  Widget _buildBlurBackground(Uint8List? blurBytes) {
    if (blurBytes == null) {
      return const SizedBox.shrink();
    }

    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
      child: Image.memory(
        blurBytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 300,
      ),
    );
  }
}

/// 当前歌曲封面数据。
class _CoverBytes {
  const _CoverBytes({this.highRes, this.blur});

  final Uint8List? highRes;
  final Uint8List? blur;
}

String _formatDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');

  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');

  return '$minutes:$seconds';
}

class TopOverlayLayer extends StatelessWidget {
  final String title;
  final String artist;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final PlayMode playMode;

  final VoidCallback? onBackPressed;
  final VoidCallback? onPlayPausePressed;
  final VoidCallback? onPreviousPressed;
  final VoidCallback? onNextPressed;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<PlayMode>? onPlayModeChanged;

  const TopOverlayLayer({
    super.key,
    required this.title,
    required this.artist,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.playMode,
    this.onBackPressed,
    this.onPlayPausePressed,
    this.onPreviousPressed,
    this.onNextPressed,
    this.onSeek,
    this.onPlayModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isLeftActive =
        playMode == PlayMode.shuffle || playMode == PlayMode.sequence;

    final isRightActive =
        playMode == PlayMode.singleLoop || playMode == PlayMode.loop;

    final leftMode = isLeftActive ? playMode : PlayMode.shuffle;

    final rightMode = isRightActive ? playMode : PlayMode.singleLoop;

    return SafeArea(
      child: Column(
        children: [
          // =============================================================
          // 1. 顶部 App Bar
          // =============================================================
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                  onPressed:
                      onBackPressed ?? () => Navigator.of(context).maybePop(),
                ),
                const Text(
                  '常听',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),

          const Spacer(),

          // =============================================================
          // 2. 歌曲信息
          // =============================================================
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      artist,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        '关注',
                        style: TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // =============================================================
          // 3. 进度条与时间
          // =============================================================
          _PlayLineAndTime(
            position: position,
            duration: duration,
            onSeek: onSeek,
          ),

          const SizedBox(height: 12),

          // =============================================================
          // 4. 控制按钮
          // =============================================================
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 随机 / 顺序播放
                IconButton(
                  icon: Icon(
                    leftMode.icon,
                    color: isLeftActive ? Colors.white : Colors.white38,
                  ),
                  tooltip: isLeftActive ? leftMode.label : '随机 / 顺序播放',
                  onPressed: () {
                    if (onPlayModeChanged == null) {
                      return;
                    }

                    if (!isLeftActive) {
                      onPlayModeChanged!(leftMode);
                    } else {
                      final nextMode = playMode == PlayMode.shuffle
                          ? PlayMode.sequence
                          : PlayMode.shuffle;

                      onPlayModeChanged!(nextMode);
                    }
                  },
                ),

                // 上一首
                IconButton(
                  icon: const Icon(
                    Icons.skip_previous,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onPreviousPressed,
                ),

                // 播放 / 暂停
                IconButton(
                  iconSize: 56,
                  icon: Icon(
                    isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                    color: Colors.white,
                  ),
                  onPressed: onPlayPausePressed,
                ),

                // 下一首
                IconButton(
                  icon: const Icon(
                    Icons.skip_next,
                    color: Colors.white,
                    size: 36,
                  ),
                  onPressed: onNextPressed,
                ),

                // 单曲 / 列表循环
                IconButton(
                  icon: Icon(
                    rightMode.icon,
                    color: isRightActive ? Colors.white : Colors.white38,
                  ),
                  tooltip: isRightActive ? rightMode.label : '单曲 / 列表循环',
                  onPressed: () {
                    if (onPlayModeChanged == null) {
                      return;
                    }

                    if (!isRightActive) {
                      onPlayModeChanged!(rightMode);
                    } else {
                      final nextMode = playMode == PlayMode.singleLoop
                          ? PlayMode.loop
                          : PlayMode.singleLoop;

                      onPlayModeChanged!(nextMode);
                    }
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// 支持响应手势与实时拖动的进度条组件。
class _PlayLineAndTime extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration>? onSeek;

  const _PlayLineAndTime({
    required this.position,
    required this.duration,
    this.onSeek,
  });

  @override
  State<_PlayLineAndTime> createState() => _PlayLineAndTimeState();
}

class _PlayLineAndTimeState extends State<_PlayLineAndTime> {
  bool _isDragging = false;
  double _dragValue = 0.0;

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;

    final currentMs = widget.position.inMilliseconds;

    // 当前播放比例。
    final double progress = totalMs > 0
        ? (currentMs / totalMs).clamp(0.0, 1.0)
        : 0.0;

    final displayProgress = _isDragging ? _dragValue : progress;

    final currentPosition = _isDragging
        ? Duration(milliseconds: (totalMs * _dragValue).round())
        : widget.position;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: displayProgress.clamp(0.0, 1.0),
              onChangeStart: (value) {
                setState(() {
                  _isDragging = true;
                  _dragValue = value;
                });
              },
              onChanged: (value) {
                setState(() {
                  _dragValue = value;
                });
              },
              onChangeEnd: (value) {
                final targetPosition = Duration(
                  milliseconds: (totalMs * value).round(),
                );

                widget.onSeek?.call(targetPosition);

                setState(() {
                  _isDragging = false;
                });
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDuration(currentPosition),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
                const Text(
                  '无损',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
                Text(
                  _formatDuration(widget.duration),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

```



### 文件：lib/app/features/songs/presentation/providers/song_list_provider.dart

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/song_model.dart';
import '../../data/repositories/music_repository.dart';

//本地音乐列表
final songsProvider = FutureProvider<List<SongModel>>((ref) {
  return MusicRepository().getSongs();
});

```



### 文件：lib/app/features/songs/presentation/widgets/song_tile.dart

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_model.dart';

class SongTile extends StatelessWidget {
  final SongModel song;
  final bool isPlaying;
  final VoidCallback? onTap; // 点击回调

  /// 右侧更多操作按钮点击回调。
  final VoidCallback? onMoreTap;

  /// 右侧更多操作按钮图标。
  ///
  /// 如果不传，则默认使用 Icons.more_horiz。
  final IconData? moreIcon;

  /// 播放状态下的主题颜色。
  ///
  /// 如果不传，则使用 song.palette.primary。
  final Color? activeColor;

  /// 播放状态下的背景颜色。
  ///
  /// 如果不传，则使用 activeColor 的透明版本。
  final Color? activeBackgroundColor;

  /// 音质/格式标签文字颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? tagColor;

  /// 音质/格式标签背景颜色。
  ///
  /// 如果不传，则使用 tagColor 的透明版本。
  final Color? tagBackgroundColor;

  /// 歌手 / 专辑等辅助文字颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? secondaryTextColor;

  /// 歌曲之间的分割线颜色。
  ///
  /// 如果不传，则使用 song.palette.mesh1。
  final Color? dividerColor;

  /// 右侧更多操作按钮颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? iconColor;

  /// 无封面时的占位背景颜色。
  ///
  /// 如果不传，则使用 song.palette.background。
  final Color? placeholderColor;

  /// 无封面时的音乐图标颜色。
  ///
  /// 如果不传，则使用 song.palette.secondary。
  final Color? placeholderIconColor;

  const SongTile({
    super.key,
    required this.song,
    this.isPlaying = false,
    this.onTap,
    this.onMoreTap,
    this.moreIcon,
    this.activeColor,
    this.activeBackgroundColor,
    this.tagColor,
    this.tagBackgroundColor,
    this.secondaryTextColor,
    this.dividerColor,
    this.iconColor,
    this.placeholderColor,
    this.placeholderIconColor,
  });

  @override
  Widget build(BuildContext context) {
    // 当前歌曲自己的动态调色板。
    final palette = song.palette;

    // 如果外部传入颜色，则优先使用外部颜色。
    // 没有传入时，直接使用当前歌曲的 palette。
    final resolvedActiveColor = activeColor ?? palette.primary;

    final resolvedActiveBackgroundColor =
        activeBackgroundColor ?? resolvedActiveColor.withValues(alpha: 0.12);

    final resolvedTagColor = tagColor ?? palette.secondary;

    final resolvedTagBackgroundColor =
        tagBackgroundColor ?? resolvedTagColor.withValues(alpha: 0.12);

    final resolvedSecondaryTextColor = secondaryTextColor ?? palette.secondary;

    final resolvedDividerColor =
        dividerColor ?? palette.mesh1.withValues(alpha: 0.18);

    final resolvedIconColor =
        iconColor ?? palette.secondary.withValues(alpha: 0.65);

    final resolvedPlaceholderColor = placeholderColor ?? palette.background;

    final resolvedPlaceholderIconColor =
        placeholderIconColor ?? palette.secondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque, // 确保空白区域也能触发点击
      child: _buildSongTile(
        song,
        activeColor: resolvedActiveColor,
        activeBackgroundColor: resolvedActiveBackgroundColor,
        tagColor: resolvedTagColor,
        tagBackgroundColor: resolvedTagBackgroundColor,
        secondaryTextColor: resolvedSecondaryTextColor,
        dividerColor: resolvedDividerColor,
        iconColor: resolvedIconColor,
        placeholderColor: resolvedPlaceholderColor,
        placeholderIconColor: resolvedPlaceholderIconColor,
      ),
    );
  }

  // 构建单行歌曲 Item
  Widget _buildSongTile(
    SongModel song, {
    required Color activeColor,
    required Color activeBackgroundColor,
    required Color tagColor,
    required Color tagBackgroundColor,
    required Color secondaryTextColor,
    required Color dividerColor,
    required Color iconColor,
    required Color placeholderColor,
    required Color placeholderIconColor,
  }) {
    // 处理可空字段的默认展示逻辑
    final displayTitle = (song.title != null && song.title!.trim().isNotEmpty)
        ? song.title!
        : song.fileName;
    final displayArtist =
        (song.artist != null && song.artist!.trim().isNotEmpty)
        ? song.artist!
        : '未知歌手';
    final displayAlbum = song.album;

    // 优先取缩略图路径，无缩略图取原图路径
    final coverPath = song.coverThumbnailPath ?? song.coverOriginalPath;

    return Container(
      color: isPlaying ? activeBackgroundColor : Colors.transparent,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.w),
      child: Row(
        children: [
          // 封面图片 / 占位图
          ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: (coverPath != null && coverPath.isNotEmpty)
                ? Image.file(
                    File(coverPath),
                    width: 52.w,
                    height: 52.w,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildPlaceholder(
                          backgroundColor: placeholderColor,
                          iconColor: placeholderIconColor,
                        ),
                  )
                : _buildPlaceholder(
                    backgroundColor: placeholderColor,
                    iconColor: placeholderIconColor,
                  ),
          ),
          SizedBox(width: 12.w),

          // 歌曲信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 歌名
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: isPlaying ? activeColor : Colors.black87,
                  ),
                ),
                SizedBox(height: 4.w),

                // 标签 + 歌手/专辑
                Row(
                  children: [
                    // 音质/格式标签 (采用文件后缀展示)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4.w,
                        vertical: 1.w,
                      ),
                      decoration: BoxDecoration(
                        color: isPlaying
                            ? tagBackgroundColor
                            : tagColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                      child: Text(
                        song.extension.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                          color: isPlaying ? tagColor : tagColor,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),

                    // 正在播放提示 或 歌手/专辑信息
                    Expanded(
                      child: Text(
                        isPlaying
                            ? '正在播放 · $displayArtist'
                            : '$displayArtist${(displayAlbum != null && displayAlbum.isNotEmpty) ? " · $displayAlbum" : ""}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: isPlaying
                              ? secondaryTextColor.withValues(alpha: 0.8)
                              : secondaryTextColor.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 右侧更多操作按钮 "..."
          IconButton(
            onPressed: onMoreTap,
            icon: Icon(moreIcon ?? Icons.more_horiz, color: iconColor),
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  // 默认封面占位图 (无封面时显示)
  Widget _buildPlaceholder({
    required Color backgroundColor,
    required Color iconColor,
  }) {
    return Container(
      width: 52.w,
      height: 52.w,
      color: backgroundColor,
      child: Icon(Icons.music_note, color: iconColor, size: 28.sp),
    );
  }
}

```

