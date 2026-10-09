import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../player/models/play_mode.dart';
import '../songs/data/models/song_source.dart';
import '../player/player_provider.dart';
import 'data/home_repository.dart';

/// 独立的轮播图组件
class CarouselBannerCard extends ConsumerStatefulWidget {
  const CarouselBannerCard({Key? key}) : super(key: key);

  @override
  ConsumerState<CarouselBannerCard> createState() => _CarouselBannerCardState();
}

class _CarouselBannerCardState extends ConsumerState<CarouselBannerCard>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;

  // 每张卡片独立的规则滚动控制器
  final Map<String, ScrollController> _ruleScrollControllers = {};

  // 每张卡片独立的规则 Key
  final Map<String, Map<String, GlobalKey>> _ruleKeys = {};

  // 防止自动滚动规则时触发监听
  bool _isAutoScrollingRule = false;

  // 心跳动画
  AnimationController? _heartbeatController;
  Animation<double>? _heartbeatAnimation;

  // 卡片自动轮播
  Timer? _carouselTimer;

  // 用户操作后的 3 秒暂停倒计时定时器
  Timer? _userInteractedTimer;

  bool _isAutoPlaying = true;

  /// 首页数据仓库。
  final HomeRepository _repository = HomeRepository();

  // 每张卡片独立规则。
  //
  // 默认规则是「智能推荐」。
  // 真正进入页面后会从 app_settings 恢复用户上次选择。
  final Map<String, String> _selectedRules = {
    'shuffle': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
    'loop': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
    'sequence': HomeRepository.ruleLabels[HomeRepository.defaultRule]!,
  };

  int _virtualPageIndex = 1000;
  int _currentPage = 0;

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
    {'label': '最常播放', 'color': const Color(0xFFDB2777)},
    {'label': '最少播放', 'color': const Color(0xFF2563EB)},
  ];

  @override
  void initState() {
    super.initState();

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

    _updatePlaybackAnimation();
    _startAutoPlay();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelectedRule();
    });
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
    _stopAutoPlay();
    _userInteractedTimer?.cancel();

    _pageController.dispose();

    for (final controller in _ruleScrollControllers.values) {
      controller.dispose();
    }

    _heartbeatController?.dispose();

    super.dispose();
  }

  String get _currentModeType {
    return _carouselModes[_currentPage]['modeType'] as String;
  }

  bool _isModePlaying(String modeType) {
    final playerState = ref.read(playerControllerProvider);

    if (playerState == null || !playerState.isPlaying) {
      return false;
    }

    switch (modeType) {
      case 'shuffle':
        return playerState.source.type == SongSourceType.systemRoaming;
      case 'loop':
        return playerState.source.type == SongSourceType.systemLoop;
      case 'sequence':
        return playerState.source.type == SongSourceType.systemSequence;
      default:
        return false;
    }
  }

  bool get _isSongPlaying {
    return _isModePlaying(_currentModeType);
  }

  void _startAutoPlay() {
    _carouselTimer?.cancel();

    if (!_isAutoPlaying || _isSongPlaying) {
      return;
    }

    _carouselTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_isSongPlaying) {
        timer.cancel();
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

  /// 用户交互（滑动模式区域或切换播放状态）后，暂停 3 秒自动播放
  void _pauseAutoPlayForInteractivity() {
    _stopAutoPlay();
    _userInteractedTimer?.cancel();

    _userInteractedTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        _startAutoPlay();
      }
    });
  }

  void _updatePlaybackAnimation() {
    if (_isSongPlaying) {
      _heartbeatController?.repeat();
    } else {
      _heartbeatController?.stop();
      _heartbeatController?.value = 0;
    }
  }

  Future<void> _toggleAudioPlayPause(String modeType) async {
    final isPlaying = _isModePlaying(modeType);

    // 当前就是这张首页卡片在播放：点击后暂停。
    if (isPlaying) {
      await ref.read(playerControllerProvider.notifier).pause();
      _updatePlaybackAnimation();
      _pauseAutoPlayForInteractivity();
      return;
    }

    // ============================================================
    // 1. 获取当前页面选择的规则
    //
    // _selectedRules 保存的是页面显示名称：
    // 智能推荐
    // 最近播放
    // 最近添加
    // 最常播放
    // 最少播放
    // ============================================================

    final selectedRule =
        _selectedRules[modeType] ??
        HomeRepository.ruleLabels[HomeRepository.defaultRule]!;

    // ============================================================
    // 2. 将页面显示名称转换成数据库/业务层使用的内部 key
    //
    // 智能推荐 -> smartRecommend
    // 最近播放 -> recentPlayed
    // 最近添加 -> recentAdded
    // 最常播放 -> mostPlayed
    // 最少播放 -> leastPlayed
    // ============================================================

    final rule =
        HomeRepository.ruleKeys[selectedRule] ?? HomeRepository.defaultRule;

    // ============================================================
    // 3. 根据当前规则生成歌曲列表
    // ============================================================

    final songs = await _repository.getRoamingSongs(rule);

    if (!mounted || songs.isEmpty) {
      return;
    }

    // ============================================================
    // 4. 根据当前首页卡片决定播放器来源类型
    // ============================================================

    final sourceType = switch (modeType) {
      'shuffle' => SongSourceType.systemRoaming,
      'loop' => SongSourceType.systemLoop,
      'sequence' => SongSourceType.systemSequence,
      _ => SongSourceType.systemRoaming,
    };

    // ============================================================
    // 5. 根据当前首页卡片决定播放模式
    // ============================================================

    final playMode = switch (modeType) {
      'shuffle' => PlayMode.shuffle,
      'loop' => PlayMode.loop,
      'sequence' => PlayMode.sequence,
      _ => PlayMode.shuffle,
    };

    // ============================================================
    // 6. 点击首页播放按钮：
    //
    //    - 清空旧播放列表
    //    - 使用当前规则重新生成 Queue
    //    - 从第一首开始播放
    //    - 使用当前卡片对应的播放模式
    // ============================================================

    await ref
        .read(playerControllerProvider.notifier)
        .playSystemPlaylist(
          songIds: songs.map((song) => song.id).toList(),
          index: 0,
          source: SongSource(type: sourceType, name: selectedRule),
          mode: playMode,
        );

    if (!mounted) {
      return;
    }

    _stopAutoPlay();
    _updatePlaybackAnimation();
  }

  /// 自动将当前选中的规则移动到可见区域
  void _scrollToSelectedRule({String? modeType, bool force = false}) {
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
    setState(() {
      _selectedRules[modeType] = rule;
    });

    // 保存用户选择的规则。
    //
    // HomeRepository 内部会把：
    // 智能推荐 -> smartRecommend
    // 最近播放 -> recentPlayed
    // 最近添加 -> recentAdded
    // 最常播放 -> mostPlayed
    // 最少播放 -> leastPlayed
    //
    // 保存到 app_settings。
    await _repository.setModeRule(modeType, rule);

    _scrollToSelectedRule(modeType: modeType, force: true);
  }

  @override
  Widget build(BuildContext context) {
    // 只监听“来源 + 播放状态”，不监听 positionMs，
    // 避免播放器每秒更新进度时导致整个首页轮播卡片重建。
    ref.watch(
      playerControllerProvider.select(
        (state) => state == null ? null : (state.source.type, state.isPlaying),
      ),
    );

    ref.listen<(SongSourceType, bool)?>(
      playerControllerProvider.select(
        (state) => state == null ? null : (state.source.type, state.isPlaying),
      ),
      (_, __) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }

          _updatePlaybackAnimation();

          if (_isSongPlaying) {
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
          PageView.builder(
            controller: _pageController,
            physics: _isSongPlaying
                ? const NeverScrollableScrollPhysics()
                : const BouncingScrollPhysics(),
            onPageChanged: (index) {
              setState(() {
                _virtualPageIndex = index;
                _currentPage = index % _carouselModes.length;
              });

              _scrollToSelectedRule();
              _updatePlaybackAnimation();

              if (_isSongPlaying) {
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
    final isPlaying = _isModePlaying(modeType);
    final controller = _ruleScrollControllers[modeType]!;
    final keys = _ruleKeys[modeType]!;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          height: 175,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: mode['gradient'] as List<Color>,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: (mode['shadow'] as Color).withOpacity(0.5),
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
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF5D4037),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          mode['title'] as String,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2C1810),
                          ),
                        ),
                        Text(
                          mode['subtitle'] as String,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6D4C41),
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
                    // 监听播放模式区域的滚动手势
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        // 过滤掉程序触发的自动移动，仅处理用户手势引起的滚动
                        if (!_isAutoScrollingRule) {
                          if (notification is ScrollStartNotification ||
                              notification is ScrollUpdateNotification) {
                            _pauseAutoPlayForInteractivity();
                          }
                        }
                        return false; // 允许通知继续向上传递
                      },
                      child: Container(
                        color: Colors.transparent, // 确保空白处也能捕获手势
                        child: SingleChildScrollView(
                          controller: controller,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: _rules.map((rule) {
                              final label = rule['label'] as String;
                              final selected = label == selectedRule;

                              return Container(
                                key: keys[label],
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _selectRule(modeType, label);
                                  },
                                  child: _buildRuleChip(rule, selected),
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
        ),
        // 左下角突角
        Positioned(
          left: 12,
          bottom: -4,
          child: Container(
            width: 16,
            height: 10,
            decoration: BoxDecoration(
              color: (mode['shadow'] as Color).withOpacity(0.6),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
          ),
        ),
        // 右下角突角
        Positioned(
          right: 12,
          bottom: -4,
          child: Container(
            width: 16,
            height: 10,
            decoration: BoxDecoration(
              color: (mode['shadow'] as Color).withOpacity(0.6),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 规则 Chip
  Widget _buildRuleChip(Map<String, dynamic> rule, bool selected) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFF2C1810)
            : Colors.white.withOpacity(0.55),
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
              color: selected ? Colors.white : const Color(0xFF4A3E3D),
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// 歌曲播放按钮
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
