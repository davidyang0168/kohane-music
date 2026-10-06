import 'dart:async';
import 'package:flutter/material.dart';

/// 独立的轮播图组件
class CarouselBannerCard extends StatefulWidget {
  const CarouselBannerCard({Key? key}) : super(key: key);

  @override
  State<CarouselBannerCard> createState() => _CarouselBannerCardState();
}

class _CarouselBannerCardState extends State<CarouselBannerCard>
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

  // 每张卡片独立播放状态
  final Map<String, bool> _audioPlayingStates = {
    'shuffle': false,
    'loop': false,
    'sequence': false,
  };

  // 每张卡片独立规则
  final Map<String, String> _selectedRules = {
    'shuffle': '最近播放',
    'loop': '最近播放',
    'sequence': '最近播放',
  };

  int _virtualPageIndex = 1000;
  int _currentPage = 0;

  final List<Map<String, dynamic>> _carouselModes = [
    {
      'tag': '随机播放',
      'title': '随心漫游',
      'subtitle': '让音乐碰撞出不一样的惊喜',
      'gradient': const [Color(0xFFFFECE5), Color(0xFFFFD8CC)],
      'shadow': const Color(0xFFFFD8CC),
      'modeType': 'shuffle',
    },
    {
      'tag': '列表循环',
      'title': '循环往复',
      'subtitle': '在熟悉的旋律里反复沉溺',
      'gradient': const [Color(0xFFEDE7F6), Color(0xFFD1C4E9)],
      'shadow': const Color(0xFFD1C4E9),
      'modeType': 'loop',
    },
    {
      'tag': '列表播放',
      'title': '顺序畅听',
      'subtitle': '按列表顺序细细品味每一首',
      'gradient': const [Color(0xFFE0F2F1), Color(0xFFB2DFDB)],
      'shadow': const Color(0xFFB2DFDB),
      'modeType': 'sequence',
    },
  ];

  final List<Map<String, dynamic>> _rules = [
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

    _updatePlaybackAnimation();
    _startAutoPlay();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelectedRule();
    });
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

  bool get _isSongPlaying {
    return _audioPlayingStates[_currentModeType] ?? false;
  }

  void _startAutoPlay() {
    _carouselTimer?.cancel();

    if (!_isAutoPlaying || _isSongPlaying) {
      return;
    }

    _carouselTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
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

  void _toggleAudioPlayPause(String modeType) {
    final current = _audioPlayingStates[modeType] ?? false;

    setState(() {
      _audioPlayingStates[modeType] = !current;
    });

    if (modeType != _currentModeType) {
      return;
    }

    _updatePlaybackAnimation();

    if (_audioPlayingStates[modeType]!) {
      _stopAutoPlay();
    } else {
      // 切换到暂停状态时，暂停 3 秒自动轮播后恢复
      _pauseAutoPlayForInteractivity();
    }
  }

  /// 自动将当前选中的规则移动到可见区域
  void _scrollToSelectedRule({String? modeType, bool force = false}) {
    final targetModeType = modeType ?? _currentModeType;
    final selectedRule = _selectedRules[targetModeType] ?? '最近播放';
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

  void _selectRule(String modeType, String rule) {
    setState(() {
      _selectedRules[modeType] = rule;
    });

    _scrollToSelectedRule(modeType: modeType, force: true);
  }

  @override
  Widget build(BuildContext context) {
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
    final selectedRule = _selectedRules[modeType] ?? '最近播放';
    final isPlaying = _audioPlayingStates[modeType] ?? false;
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
