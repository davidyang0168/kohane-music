import 'dart:typed_data';
import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/kohane_cover_flight.dart';
import '../../../../core/widgets/kohane_track_scrollbar.dart';
import '../../../settings/lyrics/presentation/pages/lyric_settings_page.dart';
import '../../../settings/library/data/services/external_media_settings.dart';
import '../../../favorites/data/repositories/favorite_repository.dart';
import '../../../favorites/presentation/providers/favorite_provider.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/services/sidecar_media_resolver.dart';
import '../../data/models/play_mode.dart';
import '../providers/player_provider.dart';
import '../widgets/landscape_player_controls.dart';
import '../../../songs/data/services/song_cover_resolver.dart';
import '../../../songs/presentation/providers/song_list_provider.dart';
import '../../../songs/data/services/song_lyrics_resolver.dart';
import 'lyrics_page.dart';
import 'music_player_page.dart';
import 'player_queue_page.dart';

class PlayerMainPage extends ConsumerStatefulWidget {
  const PlayerMainPage({super.key});

  @override
  ConsumerState<PlayerMainPage> createState() => _PlayerMainPageState();
}

class _PlayerMainPageState extends ConsumerState<PlayerMainPage> {
  late final PageController _pageController;

  /// 无限循环 PageView 的初始物理页。
  ///
  /// `10000 % 3 == 1`，对应逻辑页「播放详情」。
  /// 向两侧无限延伸后，0/1/2 循环出现，两端滑动动画与中间一致。
  static const int _kCenterPage = 10000;

  // 记录歌词页是否处于锁定状态。
  bool _isLyricsLocked = false;

  // 记录歌词页当前是否处于横屏（由 LyricsPage 的 onLandscapeChanged 回调驱动）。
  //
  // 两种横屏都涵盖：系统物理旋转（lockToPortrait=false）与
  // 旋转按钮内部旋转（lockToPortrait=true，MediaQuery 仍是竖屏，
  // 只有 LyricsPage 内部知道真实生效方向）。
  // 横屏时禁用 PageView 滑动，禁止左右滑到其他页面。
  bool _isLyricsLandscape = false;

  // 记录当前 PageView 的逻辑索引（0 播放列表 / 1 播放详情 / 2 歌词）。
  int _currentPageIndex = 1;

  // 上次构建 LyricsPage 所用的歌词配置对象。
  //
  // 配置对象在 Provider 刷新后会变成新实例；
  // 用 identical 对比检测"配置已变化"，以此同步锁定状态。
  Object? _lastLyricSettings;

  /// 物理页 → 逻辑页（0 / 1 / 2）。
  int _logicalPage(int physical) => ((physical % 3) + 3) % 3;

  /// 飞回圆盘结束后允许一次真正的 pop。
  ///
  /// 根因修复：若始终 canPop:false，飞行结束后 maybePop 只会再次
  /// 触发 onPopInvoked → 再次起飞 → 图片循环飞且页面关不掉。
  bool _allowPopOnce = false;

  /// 按当前外置配置实时解析出的歌词（不依赖库内旧缓存）。
  String? _liveLyrics;

  /// 与 [_liveLyrics] 对应的歌曲 id + 配置指纹，变化时重新解析。
  String? _liveLyricsToken;

  @override
  void initState() {
    super.initState();

    // 默认初始页为播放页（物理中心页，逻辑索引 1）。
    _pageController = PageController(initialPage: _kCenterPage);

    // 初始即由中心播放详情页持有 playerCoverKey。
    MusicPlayerPage.activePlayerPhysicalIndex.value = _kCenterPage;

    // 飞回动画结束后：放行一次 pop。
    KohaneDiscCoverSlot.onPlayerCloseFlightCompleted = _popAfterFlight;
  }

  @override
  void dispose() {
    if (KohaneDiscCoverSlot.onPlayerCloseFlightCompleted == _popAfterFlight) {
      KohaneDiscCoverSlot.onPlayerCloseFlightCompleted = null;
    }
    KohaneDiscCoverSlot.isClosingToDisc = false;
    // 关闭播放器时清空，避免下次进入前残留旧物理索引。
    MusicPlayerPage.activePlayerPhysicalIndex.value = null;
    _pageController.dispose();

    super.dispose();
  }

  /// 根据当前歌曲与外置配置，异步解析歌词并刷新歌词页。
  void _scheduleLiveLyrics(
    SongModel? song,
    ExternalMediaConfig? config,
  ) {
    if (song == null) {
      if (_liveLyrics != null || _liveLyricsToken != null) {
        _liveLyrics = null;
        _liveLyricsToken = null;
      }
      return;
    }

    final token = [
      song.id,
      song.sourceType,
      song.sourceId ?? '',
      // 表内已有歌词时 token 需带上，避免一直用旧空缓存
      (song.lyrics ?? '').length.toString(),
      config?.mode.name ?? '',
      config?.lyricsDir ?? '',
      config?.coverDir ?? '',
      ...(config?.lyricsPriority.map((e) => e.storageKey) ?? const <String>[]),
    ].join('|');

    if (token == _liveLyricsToken) {
      return;
    }
    _liveLyricsToken = token;

    // 统一解析：本地用全局优先级，OpenList 用该服务器独立优先级；结果写入 songs.lyrics
    // 优先使用表内已缓存的 lyrics；仅在无缓存时按优先级解析并写回
    SongLyricsResolver().resolveAndPersist(song, preferCached: true).then((lyrics) {
      if (!mounted || _liveLyricsToken != token) {
        return;
      }
      if (lyrics != null && lyrics.isNotEmpty) {
        notifySongMetadataUpdated(ref, song.id);
      }
      setState(() {
        _liveLyrics = lyrics;
      });
    });
  }

  /// 飞回结束后真正关闭播放页（只 pop 一次）。
  void _popAfterFlight() {
    if (!mounted) {
      KohaneDiscCoverSlot.isClosingToDisc = false;
      KohaneDiscCoverSlot.barCollapse.value = 0;
      KohaneDiscCoverSlot.playerPageOpacity.value = 1;
      KohaneDiscCoverSlot.discCoverVisible.value = true;
      return;
    }
    // 只改标志，不在 pop 后再 setState（路由销毁过程中易触发
    // setState after dispose / 子树 Stack 约束为 NaN）。
    _allowPopOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        KohaneDiscCoverSlot.isClosingToDisc = false;
        KohaneDiscCoverSlot.barCollapse.value = 0;
        KohaneDiscCoverSlot.playerPageOpacity.value = 1;
        KohaneDiscCoverSlot.discCoverVisible.value = true;
        return;
      }
      // canPop 已为 true，此次 pop 会真正离场，不会再进 onPopInvoked 起飞分支。
      Navigator.of(context).pop();
      KohaneDiscCoverSlot.isClosingToDisc = false;
      // 复位静态监听值（不依赖本 State，避免 dispose 后 setState）。
      KohaneDiscCoverSlot.barCollapse.value = 0;
      KohaneDiscCoverSlot.playerPageOpacity.value = 1;
      KohaneDiscCoverSlot.discCoverVisible.value = true;
      _allowPopOnce = false;
    });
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
    // 当前歌曲收藏状态（横屏控件区的心形按钮用；无歌曲时不显示）
    // ===============================================================

    final String? favoriteSongId = currentSong?.id;

    final bool? isFavorite = favoriteSongId == null
        ? null
        : ref
              .watch(favoriteStatusProvider(favoriteSongId))
              .maybeWhen(data: (value) => value, orElse: () => false);

    // ===============================================================
    // 当前播放模式
    // ===============================================================

    final playMode = ref.watch(playModeProvider);

    // ===============================================================
    // 歌词样式配置
    //
    // watch lyricSettingsProvider：
    //   - 进入播放器时自动从数据库读取；
    //   - 歌词设置页每次保存成功后会 invalidate 本 Provider，
    //     这里自动重新读库，修改即时生效，无需重启播放器；
    //   - 未保存过 / 读取失败时 valueOrNull 为 null，
    //     LyricsPage 使用默认配置。
    // ===============================================================

    final lyricSettings = ref.watch(lyricSettingsProvider).value;
    // 配置被重新加载（对象实例变化）说明 LyricsPage 即将被 key 重建，
    // 其内部的锁定状态会回到初始值，这里同步重置本地记录，
    // 否则 PageView 会一直保持禁止滑动、与实际状态不一致。
    if (!identical(lyricSettings, _lastLyricSettings)) {
      _lastLyricSettings = lyricSettings;
      _isLyricsLocked = false;
    }

    // 外置歌词路径 / 优先级变更时，按最新规则实时重解析。
    final externalMedia = ref.watch(externalMediaConfigProvider).value;
    _scheduleLiveLyrics(currentSong, externalMedia);

    // ===============================================================
    // 歌词页锁定
    // ===============================================================

    final bool canPop = !(_currentPageIndex == 2 && _isLyricsLocked);

    return PopScope(
      // 默认拦截返回以先播飞回动画；仅 _allowPopOnce 时放行一次真正 pop。
      // 歌词锁定时始终不可 pop。
      canPop: canPop && _allowPopOnce,

      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _allowPopOnce = false;
          KohaneDiscCoverSlot.isClosingToDisc = false;
          return;
        }
        // 歌词锁定：不处理。
        if (!canPop) {
          return;
        }
        // 已在关闭流程或飞行中：绝不二次起飞。
        if (KohaneCoverFlight.isBusy ||
            KohaneDiscCoverSlot.isClosingToDisc ||
            _allowPopOnce) {
          return;
        }
        final close = KohaneDiscCoverSlot.onPlayerCloseRequested;
        if (close != null) {
          close();
        }
      },

      child: ValueListenableBuilder<double>(
        valueListenable: KohaneDiscCoverSlot.playerPageOpacity,
        builder: (context, opacity, child) {
          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: child,
          );
        },
        child: Scaffold(
          // 半透明黑底：过渡中首页可透出，opacity=1 时接近不透。
          backgroundColor: Colors.black.withValues(alpha: 0.92),

          body: ValueListenableBuilder<bool>(
            valueListenable: KohaneTrackScrollbar.isDraggingNotifier,
            builder: (context, scrollbarDragging, _) {
              // 拖右侧滚动条时禁止 PageView 左右滑，避免手误带出播放详情。
              final lockHorizontal = scrollbarDragging ||
                  _isLyricsLocked ||
                  (_currentPageIndex == 2 && _isLyricsLandscape);

              // 返回/飞回转场瞬间父约束可能非有限，继续布局 PageView
              // 会让子页 Stack（播放列表/歌词）算出 height=NaN。
              return LayoutBuilder(
                builder: (context, constraints) {
                  if (!constraints.maxHeight.isFinite ||
                      constraints.maxHeight <= 0 ||
                      !constraints.maxWidth.isFinite ||
                      constraints.maxWidth <= 0) {
                    return const SizedBox.shrink();
                  }

              // 无限循环 PageView：逻辑页 0/1/2 在物理轴上循环排列，
              // 播放列表 ↔ 歌词 的边界滑动与中间页使用同一套滚动动画。
              // 横屏 / 锁定 / 拖滚动条时 lockHorizontal 仍禁用横向滑动。
              return PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  if (!mounted) return;
                  final logical = _logicalPage(index);
                  // 进入播放详情物理页时切换 GlobalKey 归属（KeepAlive 旧实例
                  // 会通过 ValueListenableBuilder 自行摘掉 key）。
                  if (logical == 1) {
                    MusicPlayerPage.activePlayerPhysicalIndex.value = index;
                  }
                  setState(() {
                    _currentPageIndex = logical;
                  });
                },
                // 💡 横屏歌词页 / 拖滚动条时禁止左右滑到其他页面
                physics: lockHorizontal
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                itemBuilder: (context, index) {
                  final logical = _logicalPage(index);

                  // =========================================================
                  // 逻辑 0：播放列表
                  // =========================================================
                  if (logical == 0) {
                    return const PlayerQueuePage();
                  }

                  // =========================================================
                  // 逻辑 1：播放详情
                  // =========================================================
                  if (logical == 1) {
                    return MusicPlayerPage(
                      playMode: playMode,
                      // 物理页索引：与 activePlayerPhysicalIndex 配合，
                      // 保证静态 playerCoverKey 全局只挂在一个实例上。
                      physicalPageIndex: index,

                      // -----------------------------------------------------
                      // 返回
                      // -----------------------------------------------------
                      onBackPressed: () {
                        Navigator.of(context).maybePop();
                      },

                      // -----------------------------------------------------
                      // 点击封面 → 歌词页（与左右划屏同一 PageView 动画）
                      // -----------------------------------------------------
                      onCoverTap: () {
                        if (_isLyricsLocked || _isLyricsLandscape) {
                          return;
                        }
                        final current =
                            _pageController.page?.round() ?? _kCenterPage;
                        _pageController.animateToPage(
                          current + 1,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                        );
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
                    );
                  }

                  // =========================================================
                  // 逻辑 2：歌词页
                  // =========================================================
                  return LyricsPage(
                    // -------------------------------------------------------
                    // key：配置对象变化时强制重建 LyricsPage，
                    // 使其在 initState 阶段读到最新的 styleConfig /
                    // landscapeStyleConfig，无需 LyricsPage 内部做任何
                    // 配置热更新逻辑。
                    // -------------------------------------------------------
                    key: ValueKey(lyricSettings),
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
                            // 歌词不入库，仅用实时解析结果。
                            rawLyrics: _liveLyrics,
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
                    // 歌词样式配置（数据库持久化的用户配置）
                    //
                    // 设置页保存后 Provider 刷新，这里随 build 自动更新，
                    // 修改即时生效。
                    // lockToPortrait 由 LyricsPage 从 styleConfig 中读取，
                    // 横竖屏共用同一个行为开关。
                    // -------------------------------------------------------
                    styleConfig:
                        lyricSettings?.portrait ?? const LyricStyleConfig(),
                    landscapeStyleConfig: lyricSettings?.landscape,

                    // -------------------------------------------------------
                    // 歌词点击跳转（仅竖屏生效；横屏单行/多行均不通过歌词跳转）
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
                      if (!mounted) return;
                      setState(() {
                        _isLyricsLocked = isLocked;
                      });
                    },

                    // -------------------------------------------------------
                    // 横屏状态变化通知
                    //
                    // 横屏（系统旋转或旋转按钮内部旋转）时禁用 PageView 滑动，
                    // 禁止左右滑到其他页面。
                    // -------------------------------------------------------
                    onLandscapeChanged: (isLandscape) {
                      if (!mounted) return;
                      setState(() {
                        _isLyricsLandscape = isLandscape;
                      });
                    },

                    // -------------------------------------------------------
                    // 横屏底部控件区（进度条 + 5 个播放控制按钮 + 收藏）
                    //
                    // 本组件构建后注入 LyricsPage；LyricsPage 只负责摆放与
                    // 自动隐藏（点击屏幕显示，无操作 controlsAutoHideMs 后隐藏，
                    // 手指按着不隐藏，锁定状态下不出现），
                    // 业务逻辑（播放控制 / 收藏切换）全部在本页完成。
                    // -------------------------------------------------------
                    landscapeControls: LandscapePlayerControls(
                      position: position,
                      duration: _parseSongDuration(currentSong?.duration),
                      isPlaying: isPlaying,
                      playMode: playMode,
                      isFavorite: isFavorite,
                      onSeek: (target) {
                        player.seek(target);
                      },
                      onPlayPausePressed: () {
                        player.togglePlayPause();
                      },
                      onPreviousPressed: () {
                        player.previous();
                      },
                      onNextPressed: () {
                        player.next();
                      },
                      onPlayModeChanged: (mode) {
                        player.setPlayMode(mode);
                      },
                      onToggleFavorite: () {
                        unawaited(_toggleFavorite());
                      },
                    ),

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

                      var coverPath = song.coverThumbnailPath ?? '';
                      if (coverPath.isEmpty ||
                          !await File(coverPath).exists()) {
                        // 无缓存时再解析；有 cover_thumbnail_path 且文件存在则直接用
                        coverPath =
                            await SongCoverResolver().resolveAndPersist(
                                  song,
                                  preferCached: true,
                                ) ??
                                '';
                        if (coverPath.isNotEmpty && mounted) {
                          notifySongMetadataUpdated(ref, song.id);
                        }
                      }
                      if (coverPath.isEmpty) {
                        return null;
                      }

                      final file = File(coverPath);
                      if (!await file.exists()) {
                        return null;
                      }

                      return file.readAsBytes();
                    },
                  );
                },
              );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  // =================================================================
  // 收藏切换（横屏控件区心形按钮）
  //
  // 逻辑与详情页 TopOverlayLayer._toggleFavorite 一致（横屏下不弹 Toast）。
  // =================================================================

  Future<void> _toggleFavorite() async {
    final songId = ref.read(currentSongProvider).value?.id;

    if (songId == null) {
      return;
    }

    final bool isFavorite = ref
        .read(favoriteStatusProvider(songId))
        .maybeWhen(data: (value) => value, orElse: () => false);

    final repository = FavoriteRepository();

    if (isFavorite) {
      await repository.removeFavorite(songId);
    } else {
      await repository.addFavorite(songId);
    }

    if (!mounted) {
      return;
    }

    ref.invalidate(favoriteSongsProvider);
    ref.invalidate(favoriteCountProvider);
    ref.invalidate(favoriteStatusProvider(songId));
  }

  // =================================================================
  // 歌曲时长解析（SongModel.duration -> Duration）
  //
  // 与详情页 MusicPlayerPage._parseDuration 同一套逻辑，
  // 支持毫秒字符串与 "时:分:秒.毫秒" / "分:秒.毫秒" 两种格式。
  // =================================================================

  Duration _parseSongDuration(String? value) {
    if (value == null) {
      return Duration.zero;
    }

    final milliseconds = int.tryParse(value);

    if (milliseconds != null) {
      return Duration(milliseconds: milliseconds);
    }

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
}
