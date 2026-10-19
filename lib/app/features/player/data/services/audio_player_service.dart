import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:flutter/foundation.dart';

/// just_audio 播放服务。
///
/// 职责：
///
/// 1. 管理 AudioPlayer
/// 2. 管理播放列表
/// 3. 播放 / 暂停
/// 4. Seek
/// 5. 下一首 / 上一首
/// 6. 随机播放
/// 7. 顺序播放
/// 8. 单曲循环
/// 9. 列表循环
///
/// PlayerController 不直接操作 just_audio。
/// 所有底层播放操作统一经过这个 Service。
class AudioPlayerService {
  /// [player] 由系统播放栏 Handler（KohaneAudioHandler）创建并传入，
  /// 保证系统栏按钮和业务层操作同一个播放器。
  /// 不传时保持原有行为，自己创建一个 AudioPlayer。
  AudioPlayerService({AudioPlayer? player}) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  // =================================================================
  // 基础状态
  // =================================================================

  /// 当前播放位置。
  Duration get position => _player.position;

  /// 当前是否正在播放。
  bool get playing => _player.playing;

  /// 当前播放器状态。
  PlayerState get playerState => _player.playerState;

  /// 当前歌曲时长。
  Duration? get duration => _player.duration;

  /// 当前歌曲索引。
  int? get currentIndex => _player.currentIndex;

  /// 最近一次 setPlaylist 写入的源数量。
  int _sequenceLength = 0;

  /// 当前 just_audio 序列长度（可能小于逻辑队列：远程只解析当前曲）。
  int get sequenceLength => _sequenceLength;

  /// 当前是否存在下一首。
  bool get hasNext => _player.hasNext;

  /// 当前是否存在上一首。
  bool get hasPrevious => _player.hasPrevious;

  /// 当前循环模式。
  LoopMode get loopMode => _player.loopMode;

  /// 当前是否开启随机播放。
  bool get shuffleModeEnabled => _player.shuffleModeEnabled;

  // =================================================================
  // Stream
  // =================================================================

  /// 播放位置。
  Stream<Duration> get positionStream => _player.positionStream;

  /// 播放器状态。
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  /// 播放错误。
  Stream<PlayerException> get errorStream => _player.errorStream;

  /// 当前歌曲索引变化。
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  // =================================================================
  // 设置播放列表
  // =================================================================

  /// 设置整个播放列表。
  ///
  /// [filePaths]
  ///     本地音乐文件路径。
  ///
  /// [initialIndex]
  ///     初始播放歌曲索引。
  ///
  /// [initialPosition]
  ///     初始播放位置。
  ///
  /// 例如：
  ///
  /// A
  /// B
  /// C
  /// D
  ///
  /// initialIndex = 2
  ///
  /// 就从 C 开始。
  Future<void> setPlaylist({
    required List<String> filePaths,
    List<Map<String, String>?>? httpHeaders,
    required int initialIndex,
    Duration initialPosition = Duration.zero,
  }) async {
    if (filePaths.isEmpty) {
      throw StateError('播放列表不能为空');
    }

    if (initialIndex < 0 || initialIndex >= filePaths.length) {
      throw RangeError.index(initialIndex, filePaths, 'initialIndex');
    }

    final sources = <AudioSource>[];
    for (var i = 0; i < filePaths.length; i++) {
      final headers =
          httpHeaders != null && i < httpHeaders.length ? httpHeaders[i] : null;
      final path = filePaths[i];
      final isHttp =
          path.startsWith('http://') || path.startsWith('https://');
      debugPrint(
        '[KohanePlay] setPlaylist[$i] isHttp=$isHttp '
        'hasAuth=${headers != null && headers.containsKey('Authorization')} '
        'uri=$path',
      );
      sources.add(_audioSourceFromPath(path, headers: headers));
    }

    debugPrint(
      '[KohanePlay] setAudioSources count=${sources.length} '
      'initialIndex=$initialIndex initialPosition=$initialPosition',
    );
    try {
      _sequenceLength = sources.length;
      await _player.setAudioSources(
        sources,
        initialIndex: initialIndex,
        initialPosition: initialPosition,
        // useLazyPreparation: true,
        shuffleOrder: DefaultShuffleOrder(),
      );
      final dur = _player.duration;
      debugPrint(
        '[KohanePlay] setAudioSources done duration=$dur '
        'index=${_player.currentIndex}',
      );
    } catch (e, st) {
      debugPrint('[KohanePlay] setAudioSources FAILED: $e');
      debugPrint('[KohanePlay] stack: $st');
      rethrow;
    }
  }

  // =================================================================
  // 动态修改播放列表（不中断当前播放）
  // =================================================================

  /// 在指定索引插入一首歌。
  ///
  /// [filePath] 可为本地路径或 http(s) 直链。
  Future<void> insertFile(
    int index,
    String filePath, {
    Map<String, String>? headers,
  }) {
    return _player.insertAudioSource(
      index,
      _audioSourceFromPath(filePath, headers: headers),
    );
  }

  /// 在播放列表末尾追加一首歌。
  ///
  /// [filePath] 可为本地路径或 http(s) 直链。
  Future<void> addFile(String filePath, {Map<String, String>? headers}) {
    return _player.addAudioSource(
      _audioSourceFromPath(filePath, headers: headers),
    );
  }

  /// 本地路径 → file；http(s) → uri 流式播放（可带鉴权头）。
  AudioSource _audioSourceFromPath(
    String path, {
    Map<String, String>? headers,
  }) {
    final p = path.trim();
    if (p.startsWith('http://') || p.startsWith('https://')) {
      // 网易云等 CDN 签名参数里的 '+' 不能被当成空格。
      // Uri.parse 会把 query 中的 + 解成 space，导致 Source error。
      final uri = Uri.parse(p.replaceAll('+', '%2B'));
      debugPrint('[KohanePlay] AudioSource.uri $uri');
      return AudioSource.uri(
        uri,
        headers: headers,
      );
    }
    return AudioSource.file(p);
  }

  /// 从播放列表移除指定索引的歌曲。
  Future<void> removeAt(int index) {
    return _player.removeAudioSourceAt(index);
  }

  // =================================================================
  // 播放
  // =================================================================

  Future<void> play() {
    return _player.play();
  }

  // =================================================================
  // 播放 / 加载指定文件
  // =================================================================

  /// 保留单文件播放能力。
  ///
  /// 当前播放器主要使用 setPlaylist()。
  /// 这个方法保留是为了兼容原有调用。
  Future<Duration?> playFile(
    String filePath, {
    Duration initialPosition = Duration.zero,
  }) async {
    final duration = await _player.setFilePath(
      filePath,
      initialPosition: initialPosition,
      preload: true,
    );

    await _player.play();

    return duration;
  }

  // =================================================================
  // 播放模式
  // =================================================================

  /// 设置播放模式。
  ///
  /// shuffle:
  ///     随机播放
  ///
  /// sequence:
  ///     顺序播放
  ///
  /// singleLoop:
  ///     当前歌曲无限循环
  ///
  /// loop:
  ///     播放列表循环
  Future<void> setPlayMode(dynamic mode) async {
    // ---------------------------------------------------------------
    // 这里不直接依赖 App 层 PlayMode。
    //
    // 使用字符串判断，Service 可以保持底层独立。
    // ---------------------------------------------------------------

    switch (mode.toString()) {
      case 'PlayMode.shuffle':
        await _player.setLoopMode(LoopMode.off);
        await _player.setShuffleModeEnabled(true);
        break;

      case 'PlayMode.sequence':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.off);
        break;

      case 'PlayMode.singleLoop':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.one);
        break;

      case 'PlayMode.loop':
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.all);
        break;

      default:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.off);
    }
  }

  // =================================================================
  // 重新洗牌
  // =================================================================

  /// 重新生成随机播放顺序。
  ///
  /// 当前歌曲会排在新顺序的队首，洗完后一定有下一首。
  ///
  /// 随机顺序播完后 hasNext 恒为 false，需要靠这个方法恢复。
  Future<void> shuffle() {
    return _player.shuffle();
  }

  // =================================================================
  // 下一首
  // =================================================================

  Future<void> next() {
    return _player.seekToNext();
  }

  // =================================================================
  // 上一首
  // =================================================================

  Future<void> previous() {
    return _player.seekToPrevious();
  }

  // =================================================================
  // 播放指定歌曲
  // =================================================================

  /// 播放播放列表中的指定索引。
  ///
  /// 这里使用 just_audio 的：
  ///
  /// seek(position, index: index)
  ///
  /// 而不是重新加载整个播放列表。
  Future<void> playAt(int index, {Duration position = Duration.zero}) async {
    await _player.seek(position, index: index);

    // play() 的 Future 要等暂停/停止/播完才会完成，
    // 列表循环（LoopMode.all）下永远不会完成，
    // 不能阻塞调用方（currentIndex 已在 seek 时更新完毕）。
    unawaited(_player.play());
  }

  /// 切换到播放列表中的指定索引，不改变播放/暂停状态。
  ///
  /// just_audio 的 seek 本身会保持当前的 playing：
  /// 播放中切过去会继续播放，暂停时切过去保持暂停。
  Future<void> seekTo(int index, {Duration position = Duration.zero}) {
    return _player.seek(position, index: index);
  }

  // =================================================================
  // 暂停
  // =================================================================

  Future<void> pause() {
    return _player.pause();
  }

  // =================================================================
  // Seek
  // =================================================================

  Future<void> seek(Duration position) {
    return _player.seek(position);
  }

  // =================================================================
  // 停止
  // =================================================================

  Future<void> stop() {
    return _player.stop();
  }

  // =================================================================
  // 释放
  // =================================================================

  Future<void> dispose() {
    return _player.dispose();
  }
}
