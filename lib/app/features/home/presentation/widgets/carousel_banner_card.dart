import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/kohane_cover_flight.dart';
import '../../../player/data/models/play_mode.dart';
import '../../../songs/data/models/song_model.dart';
import '../../../songs/data/models/song_source.dart';
import '../../../player/presentation/providers/player_provider.dart';
import '../../data/repositories/home_repository.dart';
import '../../../../core/theme/app_colors.dart';

/// 独立的轮播图组件
class CarouselBannerCard extends ConsumerStatefulWidget {
  const CarouselBannerCard({Key? key}) : super(key: key);

  @override
  ConsumerState<CarouselBannerCard> createState() => _CarouselBannerCardState();
}

class _CarouselBannerCardState extends ConsumerState<CarouselBannerCard>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final PageController _pageController;

  // 每张卡片独立的规则滚动控制器
  final Map<String, ScrollController> _ruleScrollControllers = {};

  // 每张卡片独立的规则 Key
  final Map<String, Map<String, GlobalKey>> _ruleKeys = {};

  // 防止自动滚动规则时触发监听
  bool _isAutoScrollingRule = false;

  /// 播放按钮连点锁：上一次 toggle 未完成前忽略新点击。
  bool _playToggleInFlight = false;

  // 心跳动画
  AnimationController? _heartbeatController;
  Animation<double>? _heartbeatAnimation;

  /// 各模式播放按钮的 GlobalKey，
  /// 用于封面飞行动画读取起点矩形。
  final Map<String, GlobalKey> _playButtonKeys = {
    'shuffle': GlobalKey(debugLabel: 'carousel-play-shuffle'),
    'loop': GlobalKey(debugLabel: 'carousel-play-loop'),
    'sequence': GlobalKey(debugLabel: 'carousel-play-sequence'),
  };

  // 卡片自动轮播
  Timer? _carouselTimer;

  // 用户操作后的 3 秒暂停倒计定时器
  Timer? _userInteractedTimer;

  bool _isAutoPlaying = true;

  /// 首页数据仓库。
  final HomeRepository _repository = HomeRepository();

  /// 路由信息提供者，用于判断首页 Branch 是否处于可见状态。
  ///
  /// 注意：StatefulShellRoute.indexedStack 下所有 Branch 的路由
  /// 都常驻在栈中，切 Tab 时首页路由依然是「current」，
  /// 因此不能用 ModalRoute.isCurrent 判断可见性，
  /// 必须读取 GoRouter 顶层 URI。
  RouteInformationProvider? _routeInfoProvider;

  // 每张卡片独立规则。
  final Map<String, String> _selectedRules = {
    'shuffle': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
    'loop': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
    'sequence': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
  };

  static const int _initialVirtualIndex = 1000;
  int _virtualPageIndex = _initialVirtualIndex;
  late int _currentPage;

  final List<Map<String, dynamic>> _carouselModes = [
    {
      'tag': '随机播放',
      'title': '随心漫游',
      'subtitle': '让音乐碰撞出不一样的惊喜',
      'gradient': const [Color(0xFFFFE8E0), Color(0xFFFFD0C4)],
      'shadow': const Color(0xFFFFD0C4),
      'modeType': 'shuffle',
    },
    {
      'tag': '列表循环',
      'title': '循环往复',
      'subtitle': '在熟悉的旋律里反复沉溺',
      'gradient': const [Color(0xFFF3EEFF), Color(0xFFE0D4FF)],
      'shadow': const Color(0xFFE0D4FF),
      'modeType': 'loop',
    },
    {
      'tag': '列表播放',
      'title': '顺序畅听',
      'subtitle': '按列表顺序细细品味每一首',
      'gradient': const [Color(0xFFE6F7F2), Color(0xFFBFEDE3)],
      'shadow': const Color(0xFFBFEDE3),
      'modeType': 'sequence',
    },
  ];

  /// 规则列表，「智能推荐」放在第一位。
  final List<Map<String, dynamic>> _rules = [
    {'label': '智能推荐', 'color': const Color(0xFF7C3AED)},
    {'label': '最近播放', 'color': const Color(0xFFD97706)},
    {'label': '最近添加', 'color': const Color(0xFF059669)},
    {'label': '最多播放', 'color': const Color(0xFFDB2777)},
    {'label': '最少播放', 'color': const Color(0xFF2563EB)},
  ];


  /// 暗色主题下大幅压低轮播渐变饱和度与明度，避免过艳。
  List<Color> _darkenGradient(BuildContext context, List<Color> colors) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return colors;
    final blend = context.appColors.scaffoldBg;
    return [
      for (final c in colors)
        Color.lerp(Color.lerp(c, blend, 0.55)!, Colors.black, 0.25)!,
    ];
  }

  @override
  void initState() {
    super.initState();

    // 监听应用前后台切换，用于在后台时停止轮播定时器。
    WidgetsBinding.instance.addObserver(this);

    _currentPage = _virtualPageIndex % _carouselModes.length;

    _pageController = PageController(initialPage: _virtualPageIndex);

    for (final mode in _carouselModes) {
      final modeType = mode['modeType'] as String;

      final controller = ScrollController();
      _ruleScrollControllers[modeType] = controller;

      _ruleKeys[modeType] = {
        for (final rule in _rules) rule['label'] as String: GlobalKey(),
      };
    }

    _heartbeatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _heartbeatAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.22,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.22,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_heartbeatController!);

    _loadSettings();
    _startAutoPlay();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelectedRule();
      _updatePlaybackAnimation(_isSongPlaying(ref));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // 缓存路由信息提供者。
    //
    // 在 didChangeDependencies 中获取（而非 initState），
    // 因为 GoRouter.of 依赖 InheritedWidget。
    _routeInfoProvider ??= GoRouter.of(context).routeInformationProvider;
  }

  Future<void> _loadSettings() async {
    final results = await Future.wait([
      _repository.getModeRule('shuffle'),
      _repository.getModeRule('loop'),
      _repository.getModeRule('sequence'),
    ]);

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedRules['shuffle'] = results[0];
      _selectedRules['loop'] = results[1];
      _selectedRules['sequence'] = results[2];
    });

    _scrollToSelectedRule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _stopAutoPlay();
    _userInteractedTimer?.cancel();

    _pageController.dispose();

    for (final controller in _ruleScrollControllers.values) {
      controller.dispose();
    }

    _heartbeatController?.dispose();

    super.dispose();
  }

  /// 应用前后台切换时调用：
  /// - 退到后台：停止轮播定时器，防止后台期间动画任务堆积；
  /// - 回到前台：若没有正在播放轮播歌曲，则重新开始自动轮播。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _stopAutoPlay();
      return;
    }

    if (state == AppLifecycleState.resumed) {
      final playerState = ref.read(playerControllerProvider);

      var carouselPlaying = false;

      if (playerState != null && playerState.isPlaying) {
        final type = playerState.source.type;

        carouselPlaying =
            type == SongSourceType.systemRoaming ||
            type == SongSourceType.systemLoop ||
            type == SongSourceType.systemSequence;
      }

      if (!carouselPlaying) {
        _startAutoPlay();
      }
    }
  }

  /// 轮播图是否处于“前台可见”状态。
  ///
  /// 需要同时满足：
  /// 1. 组件已挂载；
  /// 2. 本分支的 TickerMode 已开启（分支切换容器按
  ///    「传送带距离 ≤ 1 屏」开启 TickerMode——
  ///    路由切到 /home 后、滑动动画结束前的窗口期内，
  ///    TickerMode 仍是关闭的，此时启动的动画会冻结、
  ///    入场中途续播，表现为首页左右晃动）；
  /// 3. 应用处于前台（resumed）；
  /// 4. GoRouter 顶层路由位于首页 Branch（/home 前缀）。
  ///
  /// 不满足时定时器跳过本次动画，不取消定时器，
  /// 回到首页后按正常节奏继续轮播。
  ///
  /// 注意：StatefulShellRoute.indexedStack 下，
  /// 切到其他 Tab 时首页路由依然处于「current」状态，
  /// ModalRoute.isCurrent 无法用来判断分支可见性，
  /// 因此这里通过顶层 URI 的前缀判断。
  bool _isEffectivelyVisible() {
    if (!mounted) {
      return false;
    }

    // 分支仍在传送带离屏侧（TickerMode 关闭）：
    // 此时启动的任何动画都会被冻结到入场中途才续播，
    // 直接跳过，等 TickerMode 开启后的下一个周期。
    if (!TickerMode.of(context)) {
      return false;
    }

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }

    final routeInfo = _routeInfoProvider?.value;
    if (routeInfo == null) {
      return false;
    }

    final path = routeInfo.uri.path;
    if (path != '/home' && !path.startsWith('/home/')) {
      return false;
    }

    return true;
  }

  String get _currentModeType {
    return _carouselModes[_currentPage]['modeType'] as String;
  }

  /// 当前播放源是否属于指定轮播模式（不论正在播还是已暂停）。
  SongSourceType? _sourceTypeForMode(String modeType) {
    return switch (modeType) {
      'shuffle' => SongSourceType.systemRoaming,
      'loop' => SongSourceType.systemLoop,
      'sequence' => SongSourceType.systemSequence,
      _ => null,
    };
  }

  /// 响应式判断指定卡片是否正在播放
  bool _isModePlaying(WidgetRef ref, String modeType) {
    final playerState = ref.watch(playerControllerProvider);

    if (playerState == null || !playerState.isPlaying) {
      return false;
    }

    final expected = _sourceTypeForMode(modeType);
    return expected != null && playerState.source.type == expected;
  }

  /// 当前队列是否仍是「同一模式 + 同一规则」会话（暂停后可续播）。
  ///
  /// 仅 type 相同不够：用户换了规则后必须按新规则重开，
  /// 因此同时比较 [SongSource.name]（创建时写入的规则展示名）。
  bool _isSameModeSession(
    WidgetRef ref,
    String modeType,
    String selectedRule,
  ) {
    final playerState = ref.read(playerControllerProvider);
    if (playerState == null) {
      return false;
    }
    final expected = _sourceTypeForMode(modeType);
    if (expected == null) {
      return false;
    }
    return playerState.source.type == expected &&
        playerState.source.name == selectedRule;
  }

  /// 响应式判断当前显示的卡片是否正在播放
  bool _isSongPlaying(WidgetRef ref) {
    return _isModePlaying(ref, _currentModeType);
  }

  void _startAutoPlay() {
    _carouselTimer?.cancel();

    if (!_isAutoPlaying || _isSongPlaying(ref)) {
      return;
    }

    _carouselTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_isSongPlaying(ref)) {
        timer.cancel();
        return;
      }

      // 页面不可见（切到其他 Tab、被 /player 覆盖或
      // 应用退到后台）时跳过本次动画，不取消定时器，
      // 回到首页后按正常节奏继续轮播。
      if (!_isEffectivelyVisible()) {
        return;
      }

      if (_pageController.hasClients) {
        _virtualPageIndex++;

        _pageController.animateToPage(
          _virtualPageIndex,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _stopAutoPlay() {
    _carouselTimer?.cancel();
    _carouselTimer = null;
  }

  /// 用户交互后暂停 3 秒自动播放
  void _pauseAutoPlayForInteractivity() {
    _stopAutoPlay();
    _userInteractedTimer?.cancel();

    _userInteractedTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        _startAutoPlay();
      }
    });
  }

  /// 同步心跳动画控制器状态
  void _updatePlaybackAnimation(bool isPlaying) {
    if (_heartbeatController == null) return;

    if (isPlaying) {
      if (!_heartbeatController!.isAnimating) {
        _heartbeatController!.repeat();
      }
    } else {
      if (_heartbeatController!.isAnimating ||
          _heartbeatController!.value != 0) {
        _heartbeatController!.stop();
        _heartbeatController!.value = 0;
      }
    }
  }

  Future<void> _toggleAudioPlayPause(String modeType) async {
    // 连点锁：上一次 toggle 未完成前直接忽略。
    if (_playToggleInFlight) {
      return;
    }
    _playToggleInFlight = true;

    try {
      final isPlaying = _isModePlaying(ref, modeType);

      if (isPlaying) {
        await ref.read(playerControllerProvider.notifier).pause();
        _pauseAutoPlayForInteractivity();
        return;
      }

      final selectedRule =
          _selectedRules[modeType] ??
          HomeRepository.ruleLabels[HomeRepository.defaultRule]!;

      // 同一模式 + 同一规则且仅暂停：续播；换规则则必须重开。
      if (_isSameModeSession(ref, modeType, selectedRule)) {
        await ref.read(playerControllerProvider.notifier).resume();
        if (mounted) {
          _stopAutoPlay();
        }
        return;
      }

      final rule =
          HomeRepository.ruleKeys[selectedRule] ?? HomeRepository.defaultRule;

      // 1. 获取轮播图生成的歌曲列表
      final rawSongs = await _repository.getRoamingSongs(rule);

      if (!mounted || rawSongs.isEmpty) {
        return;
      }

      // 过滤空 id，保证每个 ID 对应数据库主键。
      var validSongs =
          rawSongs.where((s) => s.id.trim().isNotEmpty).toList();
      var validSongIds = validSongs.map((s) => s.id).toList();

      if (validSongIds.isEmpty) {
        return;
      }

      final sourceType =
          _sourceTypeForMode(modeType) ?? SongSourceType.systemRoaming;

      final playMode = switch (modeType) {
        'shuffle' => PlayMode.shuffle,
        'loop' => PlayMode.loop,
        'sequence' => PlayMode.sequence,
        _ => PlayMode.shuffle,
      };

      // 随机漫游：传入前打乱列表，首屏观感也随机；起点固定为 0。
      // 循环 / 顺序：保持规则列表顺序，从第一首开始。
      var startIndex = 0;
      if (modeType == 'shuffle') {
        final order = List<int>.generate(validSongs.length, (i) => i)
          ..shuffle(math.Random());
        validSongs = [for (final i in order) validSongs[i]];
        validSongIds = [for (final i in order) validSongIds[i]];
        startIndex = 0;
      }

      // 播放前：从播放按钮位置飞「即将播放」那首的封面到中央圆盘。
      _flyCoverToDisc(modeType: modeType, song: validSongs[startIndex]);

      // 2. 传入清洗后的 validSongIds 播放
      await ref
          .read(playerControllerProvider.notifier)
          .playSystemPlaylist(
            songIds: validSongIds,
            index: startIndex,
            source: SongSource(type: sourceType, name: selectedRule),
            mode: playMode,
          );

      if (!mounted) {
        return;
      }

      _stopAutoPlay();
    } finally {
      _playToggleInFlight = false;
    }
  }

  /// 轮播播放按钮 → 中央圆盘封面飞行。
  ///
  /// [song] 为即将开始播放的那一首（随机漫游时不一定是列表第 0 首）。
  /// 该首无可用封面时使用黑色占位飞行。
  ///
  /// 起点为对应模式的播放按钮矩形；
  /// 终点由 [KohaneCoverFlight.flyToDisc] 内部用稳定矩形确定。
  void _flyCoverToDisc({
    required String modeType,
    required SongModel song,
  }) {
    final coverPath = song.coverThumbnailPath;

    final buttonKey = _playButtonKeys[modeType];

    if (buttonKey == null) {
      return;
    }

    // play() 之前立刻冻结，避免底栏跟着 currentSong 提前换图。
    KohaneDiscCoverSlot.freezeDiscArtwork(
      KohaneDiscCoverSlot.lastDisplayedCoverPath,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final renderObject = buttonKey.currentContext?.findRenderObject();

      if (renderObject is! RenderBox || !renderObject.attached) {
        KohaneDiscCoverSlot.unfreezeDiscArtwork();
        return;
      }

      final fromRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;

      KohaneCoverFlight.flyToDisc(
        context: context,
        fromRect: fromRect,
        coverPath: coverPath,
        fromBorderRadius: BorderRadius.circular(999),
      );
    });
  }

  /// 自动将当前选中的规则移动到可见区域
  void _scrollToSelectedRule({String? modeType, bool force = false}) {
    // 分支离屏（TickerMode 关闭）时不启动滚动动画，
    // 避免冻结-续播造成的横向抖动。
    if (!mounted || !TickerMode.of(context)) {
      return;
    }
    final targetModeType = modeType ?? _currentModeType;
    final selectedRule =
        _selectedRules[targetModeType] ??
        HomeRepository.ruleLabels[HomeRepository.defaultRule]!;
    final controller = _ruleScrollControllers[targetModeType];
    final key = _ruleKeys[targetModeType]?[selectedRule];

    if (controller == null || key == null || !controller.hasClients) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final context = key.currentContext;
      if (context == null) return;

      final renderObject = context.findRenderObject() as RenderBox?;
      if (renderObject == null) return;

      final scrollable = Scrollable.of(context);
      final scrollRenderBox =
          scrollable.context.findRenderObject() as RenderBox?;
      if (scrollRenderBox == null) return;

      final itemOffset = renderObject.localToGlobal(
        Offset.zero,
        ancestor: scrollRenderBox,
      );
      final itemLeft = itemOffset.dx;
      final itemRight = itemLeft + renderObject.size.width;
      final viewportWidth = scrollRenderBox.size.width;

      final isVisible = itemLeft >= 0 && itemRight <= viewportWidth;

      if (!force && isVisible) {
        return;
      }

      double targetOffset = controller.offset;
      if (itemLeft < 0) {
        targetOffset += itemLeft;
      } else if (itemRight > viewportWidth) {
        targetOffset += (itemRight - viewportWidth);
      }

      final clampedOffset = targetOffset.clamp(
        0.0,
        controller.position.maxScrollExtent,
      );

      if ((controller.offset - clampedOffset).abs() < 1.0) {
        return;
      }

      _isAutoScrollingRule = true;

      controller
          .animateTo(
            clampedOffset,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          )
          .whenComplete(() {
            _isAutoScrollingRule = false;
          });
    });
  }

  Future<void> _selectRule(String modeType, String rule) async {
    // 该模式正在播放时不允许换规则（需先暂停）。
    if (_isModePlaying(ref, modeType)) {
      return;
    }

    setState(() {
      _selectedRules[modeType] = rule;
    });

    await _repository.setModeRule(modeType, rule);
    _scrollToSelectedRule(modeType: modeType, force: true);
  }

  @override
  Widget build(BuildContext context) {
    final isSongPlaying = _isSongPlaying(ref);

    // 仅通过 ref.listen 在【状态改变】时调度动画，不再在 build 体内直接执行副作用代码
    ref.listen<(SongSourceType, bool)?>(
      playerControllerProvider.select(
        (state) => state == null ? null : (state.source.type, state.isPlaying),
      ),
      (_, __) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }

          final playing = _isSongPlaying(ref);
          _updatePlaybackAnimation(playing);

          if (playing) {
            _stopAutoPlay();
          } else {
            _startAutoPlay();
          }
        });
      },
    );

    return SizedBox(
      height: 175,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // 💡 轮播整体：Clamping 减少翻页边缘回弹传导到首页竖滑
          PageView.builder(
            controller: _pageController,
            physics: isSongPlaying
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            onPageChanged: (index) {
              setState(() {
                _virtualPageIndex = index;
                _currentPage = index % _carouselModes.length;
              });

              _scrollToSelectedRule();

              final playing = _isSongPlaying(ref);
              _updatePlaybackAnimation(playing);

              if (playing) {
                _stopAutoPlay();
              } else {
                _startAutoPlay();
              }
            },
            itemBuilder: (context, index) {
              final mode = _carouselModes[index % _carouselModes.length];
              return _buildBannerCard(mode);
            },
          ),
          Positioned(bottom: 12, child: _buildFixedWhiteIndicator()),
        ],
      ),
    );
  }

  Widget _buildBannerCard(Map<String, dynamic> mode) {
    final modeType = mode['modeType'] as String;
    final selectedRule =
        _selectedRules[modeType] ??
        HomeRepository.ruleLabels[HomeRepository.defaultRule]!;
    final isPlaying = _isModePlaying(ref, modeType);
    final controller = _ruleScrollControllers[modeType]!;
    final keys = _ruleKeys[modeType]!;

    return Container(
      width: double.infinity,
      height: 175,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: _darkenGradient(context, mode['gradient'] as List<Color>),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: _darkenGradient(context, [mode['shadow'] as Color]).first.withOpacity(0.35),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode['tag'] as String,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? context.appColors.secondaryText
                            : const Color(0xFF5D4037),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      mode['title'] as String,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? context.appColors.primaryText
                            : const Color(0xFF2C1810),
                      ),
                    ),
                    Text(
                      mode['subtitle'] as String,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? context.appColors.secondaryText
                            : const Color(0xFF6D4C41),
                      ),
                    ),
                    if (isPlaying)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          '● 正在播放',
                          style: TextStyle(
                            fontSize: 9,
                            color: Color(0xFFEE7968),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 14, right: 12),
                child: _buildRightPattern(modeType),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (!_isAutoScrollingRule) {
                      if (notification is ScrollStartNotification ||
                          notification is ScrollUpdateNotification) {
                        _pauseAutoPlayForInteractivity();
                      }
                    }
                    return false;
                  },
                  child: Container(
                    color: Colors.transparent,
                    // 💡 规则条横向滚动：Clamping，避免边缘回弹带动整页
                    child: SingleChildScrollView(
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: _rules.map((rule) {
                          final label = rule['label'] as String;
                          final selected = label == selectedRule;

                          return Container(
                            key: keys[label],
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              // 正在播放时禁用换规则，避免与「换规则必须重开」冲突。
                              onTap: isPlaying
                                  ? null
                                  : () => _selectRule(modeType, label),
                              child: Opacity(
                                opacity: isPlaying && !selected ? 0.45 : 1.0,
                                child: _buildRuleChip(rule, selected),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildAnimatedHeartbeatButton(
                modeType: modeType,
                isPlaying: isPlaying,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRuleChip(Map<String, dynamic> rule, bool selected) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFF2C1810)
            : context.appColors.cardBg.withOpacity(0.85),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: selected ? Colors.white : rule['color'] as Color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            rule['label'] as String,
            style: TextStyle(
              fontSize: 12,
              color: selected ? Colors.white : context.appColors.primaryText,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedHeartbeatButton({
    required String modeType,
    required bool isPlaying,
  }) {
    const themeColor = Color(0xFFEE7968);

    final button = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: isPlaying ? Colors.white : themeColor,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: isPlaying
                ? themeColor.withOpacity(0.65)
                : Colors.black.withOpacity(0.12),
            blurRadius: isPlaying ? 16 : 8,
            spreadRadius: isPlaying ? 3 : 0,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        color: isPlaying ? themeColor : Colors.white,
        size: 25,
      ),
    );

    return GestureDetector(
      key: _playButtonKeys[modeType],
      onTap: () {
        _toggleAudioPlayPause(modeType);
      },
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child:
              isPlaying &&
                  modeType == _currentModeType &&
                  _heartbeatAnimation != null
              ? ScaleTransition(scale: _heartbeatAnimation!, child: button)
              : button,
        ),
      ),
    );
  }

  Widget _buildRightPattern(String modeType) {
    if (modeType == 'shuffle') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(7, (index) {
          final heights = [16.0, 30.0, 22.0, 38.0, 24.0, 32.0, 18.0];

          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: 4.5,
            height: heights[index],
            decoration: BoxDecoration(
              color: const Color(0xFFE58B79).withOpacity(0.9),
              borderRadius: BorderRadius.circular(3),
            ),
          );
        }),
      );
    }

    if (modeType == 'loop') {
      return Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF7E57C2).withOpacity(0.25),
                width: 2.5,
              ),
            ),
          ),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF7E57C2).withOpacity(0.55),
                width: 2.5,
              ),
            ),
          ),
          Container(
            width: 14,
            height: 14,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF7E57C2),
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(5, (index) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 2.5),
          width: 6.5,
          height: 12.0 + index * 6,
          decoration: BoxDecoration(
            color: const Color(0xFF00897B).withOpacity(0.8),
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }

  Widget _buildFixedWhiteIndicator() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(_carouselModes.length, (index) {
        final isCurrent = index == _currentPage;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 2.5),
          height: 4,
          width: isCurrent ? 14 : 4,
          decoration: BoxDecoration(
            color: isCurrent ? Colors.white : Colors.white.withOpacity(0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}
