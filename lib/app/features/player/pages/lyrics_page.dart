import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mesh_gradient/mesh_gradient.dart';
import 'package:palette_generator/palette_generator.dart';

/// 通用歌词歌曲信息接口模型
class LyricSongInfo {
  final String id;
  final String title;
  final String artist;
  final String? rawLyrics;

  const LyricSongInfo({
    required this.id,
    required this.title,
    required this.artist,
    this.rawLyrics,
  });
}

/// 歌词视图可配置样式与参数集
class LyricStyleConfig {
  /// 选中的主歌词（第一行）字号
  /// 推荐值: 22.0，取值范围: [16.0 ~ 32.0]
  final double activePrimaryFontSize;

  /// 选中的副歌词（第二行，翻译或原文）字号
  /// 推荐值: 16.0，取值范围: [12.0 ~ 24.0]
  final double activeSecondaryFontSize;

  /// 未选中歌词的最小主字号
  /// 推荐值: 14.0，取值范围: [10.0 ~ 18.0]
  final double inactiveMinPrimaryFontSize;

  /// 未选中歌词的最小副字号
  /// 推荐值: 11.0，取值范围: [8.0 ~ 14.0]
  final double inactiveMinSecondaryFontSize;

  /// 主副歌词之间的垂直间距 (px)
  /// 推荐值: 6.0，取值范围: [2.0 ~ 16.0]
  final double lineSpacing;

  /// 每组歌词块（单句）之间的上下垂直 Padding 间距 (px)
  /// 推荐值: 22.0，取值范围: [12.0 ~ 40.0]
  final double blockPadding;

  /// 歌词左右两侧的边距 Padding (px)
  /// 推荐值: 28.0，取值范围: [16.0 ~ 48.0]
  final double horizontalPadding;

  /// 选中行歌词的透明度 (0.0 ~ 1.0)
  /// 推荐值: 1.0
  final double activeOpacity;

  /// 选中行副歌词的透明度 (0.0 ~ 1.0)
  /// 推荐值: 0.85
  final double activeSecondaryOpacity;

  /// 非选中歌词基础透明度 (0.0 ~ 1.0)
  /// 推荐值: 0.40
  final double inactiveBaseOpacity;

  /// 未选中歌词随距离衰减的系数 (每远离一行减少的透明度)
  /// 推荐值: 0.08，取值范围: [0.03 ~ 0.20]
  final double opacityDecayFactor;

  /// 滚动动画持续时长 (毫秒)
  /// 推荐值: 380，取值范围: [200 ~ 800]
  final int animationDurationMs;

  /// 选中歌词处于屏幕高度的比例 (0.0 ~ 1.0，0.5为正中央)
  /// 推荐值: 0.42
  final double viewportFocusRatio;
  final bool filterHeaderMetadata; // 是否自动过滤开头的制作人员/元数据信息
  final String customMetadataKeywords; // 自定义过滤关键字列表，以 "|" 分隔
  final TextAlign lyricAlignment; // 歌词对齐方式（默认居中）

  /// 是否启用卡拉OK逐字歌词高亮（需要歌词原文行带逐字时间轴）
  /// 推荐值: true
  final bool karaokeEnabled;

  /// 卡拉OK逐字歌词"已唱部分"的高亮颜色
  /// 推荐值: Color(0xFFFFD54F) 暖黄色
  final Color karaokeHighlightColor;

  /// 卡拉OK逐字歌词"已唱部分"的字重
  /// 推荐值: FontWeight.bold
  final FontWeight karaokeHighlightFontWeight;

  /// 译文行是否也启用逐字高亮（译文行同样需要带逐字时间轴）
  /// 推荐值: false
  final bool karaokeTranslationEnabled;

  /// 💡 内部旋转状态下的额外安全区偏移 - 水平方向 (px)，作用于内容的左/右两边；
  /// 用于在系统 inset 之外手动微调内容左右两侧与状态栏/挖孔/屏幕边缘的距离，
  /// 仅在手动旋转（90°/180°/270°）时生效，竖屏(0°)不追加
  /// 推荐值: 8.0，取值范围: [0.0 ~ 24.0]
  final double rotatedExtraPaddingHorizontal;

  /// 💡 内部旋转状态下的额外安全区偏移 - 垂直方向 (px)，作用于内容的上/下两边；
  /// 用途同上，针对上下边缘的微调（如状态栏转到了内容上/下方时），
  /// 仅在手动旋转（90°/180°/270°）时生效，竖屏(0°)不追加
  /// 推荐值: 8.0，取值范围: [0.0 ~ 24.0]
  final double rotatedExtraPaddingVertical;

  /// 💡 是否隐藏歌曲信息（封面图片 + 标题/歌手文字，即歌词页顶部 Header 的左半部分）；
  /// 开启后 Header 只保留右侧操作按钮（旋转/锁定），
  /// 适合横屏沉浸式场景或歌词优先的极简显示
  /// 推荐值: false（默认显示歌曲信息）
  final bool hideSongInfo;

  /// 💡 是否关闭 mesh_gradient 网格渐变背景的动态效果；
  /// true 时：动画控制器完全停止，网格以静态渲染（固定参数下的一帧），
  ///          背景仍是渐变配色但不流动，可省电、降发热、减少眩晕感；
  /// false 时：保持原有的呼吸流动动效（跟随播放状态启停）
  /// 推荐值: false（默认开启动效）
  final bool disableMeshAnimation;

  /// 💡 进入歌词页时是否把 App 方向固定为竖屏（页面级行为开关，非样式）。
  ///
  /// true（默认）：
  ///   进入页面即固定竖屏，横竖切换完全由旋转按钮内部控制，
  ///   无论系统方向锁开没开，行为都一致（唯一在所有系统状态下表现一致的选项）。
  ///
  /// false：
  ///   完全不干预系统方向——系统没锁时跟手物理旋转（横竖配置随系统自动切换），
  ///   旋转按钮仅作为"系统给不了的 180° 翻转"补充存在；
  ///   ⚠️ 系统方向锁开启时使用按钮旋转，会出现手势拖拽方向
  ///      与视觉方向不一致的问题（界面坐标系没转）。
  ///
  /// ⚠️ 开启本开关（true）后带来的问题，务必知悉：
  ///   1. SystemChrome 是【全局】设置：歌词页打开期间，被固定的
  ///      不止歌词页，而是【整个 App 的所有页面】都无法物理旋转，
  ///      直到退出歌词页才恢复；
  ///   2. 若宿主 App 的其他页面有自己设置的方向偏好（比如某个页面
  ///      只允许横屏），会被本开关覆盖，需要在退出歌词页后重新设置；
  ///   3. 该值【只在基础配置（LyricStyleConfig）中读取】：
  ///      LandscapeLyricStyleConfig 里不写此字段，即使横屏配置
  ///      继承了其他值也不会生效，横竖屏共用同一个方向锁定行为。
  ///
  /// 推荐值: true（固定竖屏，行为可预期）
  final bool lockToPortrait;

  const LyricStyleConfig({
    this.activePrimaryFontSize = 26.0,
    this.activeSecondaryFontSize = 16.0,
    this.inactiveMinPrimaryFontSize = 15.0,
    this.inactiveMinSecondaryFontSize = 12.0,
    this.lineSpacing = 8.0,
    this.blockPadding = 24.0,
    this.horizontalPadding = 28.0,
    this.activeOpacity = 1.0,
    this.activeSecondaryOpacity = 0.6,
    this.inactiveBaseOpacity = 0.15,
    this.opacityDecayFactor = 0.03,
    this.animationDurationMs = 380,
    this.viewportFocusRatio = 0.4,
    this.filterHeaderMetadata = true,
    this.customMetadataKeywords =
        '作词|作曲|填词|谱曲|编曲|词曲|制作人|监制|录音|混音|母带|吉他|贝斯|鼓|钢琴|和声|弦乐|企划|文案|出品|发行|提供|人声|编辑|民乐|戏剧|念白|演唱|OP|SP|Lyricist|Composer|Arranger|Producer|Mixing|Mastering|Guitar|Bass|Drums',
    this.lyricAlignment = TextAlign.center, // 默认居中
    this.karaokeEnabled = true,
    this.karaokeHighlightColor = const Color(0xFFFFD54F),
    this.karaokeHighlightFontWeight = FontWeight.bold,
    this.karaokeTranslationEnabled = false,
    this.rotatedExtraPaddingHorizontal =
        8.0, // 💡 竖屏默认，横屏默认见 LandscapeLyricStyleConfig
    this.rotatedExtraPaddingVertical =
        8.0, // 💡 竖屏默认，横屏默认见 LandscapeLyricStyleConfig
    this.hideSongInfo = false, // 💡 默认显示歌曲信息
    this.disableMeshAnimation = false, // 💡 默认开启动态网格效果
    this.lockToPortrait = false, // 💡 默认固定竖屏，旋转按钮为唯一方向控制
  });
}

/// 💡 横屏专属默认配置（独立默认值，不复用竖屏默认）。
///
/// 适用场景：手机系统级横屏、以及 App 内部旋转 90°/270° 后的横屏状态。
///
/// 与竖屏默认值的差异 rationale：
/// - 横屏可用"高度"远小于竖屏（长行变扁），观看距离通常也更远，
///   因此主/副/未选中字号整体上调（26→30 / 16→18 / 15→16 / 12→13）；
/// - 横屏行宽富余，左右边距加大（28→48），避免歌词一行铺得过宽、视觉疲劳；
/// - 横屏纵向空间紧张，歌词块间距收紧（24→20），同屏显示更多行；
/// - 可视高度小，当前行焦点位置上移（0.40→0.45），歌词整体偏上，留底给操作区；
/// - 横屏状态栏/挖孔位于屏幕短边（内容的左/右边缘），水平方向额外偏移加大
///   （8→16），垂直方向保持 8.0；
/// - 歌曲信息默认与竖屏一致（显示）：横屏空间充足，默认仍展示封面与标题；
///   若追求横屏沉浸感可继承改为 true；
/// - 网格动效默认与竖屏一致（开启）：横屏屏幕大、动效更出效果，
///   若横屏长时间停留担心耗电发热，可继承改为 true 关闭；
/// - 其余开关类默认值与竖屏保持一致（卡拉OK开、译文逐字关、元数据过滤开等）。
///
/// 用法：landscapeStyleConfig: const LandscapeLyricStyleConfig()，
/// 也可继承后覆盖任意字段来自定义横屏样式。
class LandscapeLyricStyleConfig extends LyricStyleConfig {
  const LandscapeLyricStyleConfig({
    // 主歌词（第一行）字号：横屏观看距离更远，默认比竖屏(26.0)更大
    super.activePrimaryFontSize = 30.0,
    // 副歌词（第二行）字号：跟随主歌词同比例上调
    super.activeSecondaryFontSize = 18.0,
    // 未选中主歌词最小字号：同比例上调，保证远处可读
    super.inactiveMinPrimaryFontSize = 16.0,
    // 未选中副歌词最小字号：同比例上调
    super.inactiveMinSecondaryFontSize = 13.0,
    // 主副歌词垂直间距：与竖屏一致
    super.lineSpacing = 8.0,
    // 歌词块间距：横屏高度紧张，较竖屏(24.0)收紧
    super.blockPadding = 20.0,
    // 左右边距：横屏行宽富余，较竖屏(28.0)加大
    super.horizontalPadding = 48.0,
    // 以下透明度/动画/过滤/卡拉OK默认值与竖屏保持一致
    super.activeOpacity = 1.0,
    super.activeSecondaryOpacity = 0.6,
    super.inactiveBaseOpacity = 0.15,
    super.opacityDecayFactor = 0.03,
    super.animationDurationMs = 380,
    // 当前行焦点高度比例：横屏可视高度小，较竖屏(0.40)上移
    super.viewportFocusRatio = 0.45,
    super.filterHeaderMetadata = true,
    super.customMetadataKeywords =
        '作词|作曲|填词|谱曲|编曲|词曲|制作人|监制|录音|混音|母带|吉他|贝斯|鼓|钢琴|和声|弦乐|企划|文案|出品|发行|提供|人声|编辑|民乐|戏剧|念白|演唱|OP|SP|Lyricist|Composer|Arranger|Producer|Mixing|Mastering|Guitar|Bass|Drums',
    super.lyricAlignment = TextAlign.center,
    super.karaokeEnabled = true,
    super.karaokeHighlightColor = const Color(0xFFFFD54F),
    super.karaokeHighlightFontWeight = FontWeight.bold,
    super.karaokeTranslationEnabled = false,
    // 💡 内部旋转额外安全区偏移（水平）：横屏状态栏/挖孔在内容的左/右边缘，
    //    且横屏字号更大，较竖屏默认(8.0)加倍
    super.rotatedExtraPaddingHorizontal = 16.0,
    // 💡 内部旋转额外安全区偏移（垂直）：上下边缘压力与竖屏相当，保持 8.0
    super.rotatedExtraPaddingVertical = 8.0,
    // 💡 是否隐藏歌曲信息：横屏默认 false（与竖屏一致，仍显示封面/标题/歌手）；
    //    横屏行宽富余，Header 占用很小，无隐藏必要；
    //    若做横屏沉浸模式可继承改为 true
    super.hideSongInfo = true,
    // 💡 是否关闭网格动效：横屏默认 false（与竖屏一致，开启动效）；
    //    横屏画面大、动效更出效果；若长时间横屏停留担心耗电发热，
    //    可继承改为 true 关闭动画（背景仍为静态渐变）
    super.disableMeshAnimation = true,
  });
}

enum LyricDisplayOrder {
  originalFirst, // 原文在上，译文在下
  translationFirst, // 译文在上，原文在下
}

/// 卡拉OK逐字歌词单元：单个字/词及其开始时间
class LyricWord {
  final Duration start; // 该字/词的开始时间
  final String text; // 该字/词的文本

  const LyricWord({required this.start, required this.text});
}

class LyricLine {
  final Duration time;
  final String text; // 原文
  final String? translation; // 译文
  final List<LyricWord>? words; // 💡 原文逐字时间轴（卡拉OK逐字歌词）
  final List<LyricWord>? translationWords; // 💡 译文逐字时间轴（卡拉OK逐字歌词）

  LyricLine({
    required this.time,
    required this.text,
    this.translation,
    this.words,
    this.translationWords,
  });

  LyricLine copyWith({
    Duration? time,
    String? text,
    String? translation,
    List<LyricWord>? words,
    List<LyricWord>? translationWords,
  }) {
    return LyricLine(
      time: time ?? this.time,
      text: text ?? this.text,
      translation: translation ?? this.translation,
      words: words ?? this.words,
      translationWords: translationWords ?? this.translationWords,
    );
  }
}

class LyricsPage extends StatefulWidget {
  final LyricSongInfo? currentSong;
  final Duration position;
  final bool isPlaying;
  final LyricDisplayOrder displayOrder;
  final LyricStyleConfig styleConfig;

  /// 💡 横屏专属配置；不传时横屏使用 [LandscapeLyricStyleConfig] 横屏默认配置
  final LyricStyleConfig? landscapeStyleConfig;
  final Future<Uint8List?> Function(String songId)? fetchArtworkBytes;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<bool>? onLockChanged;

  const LyricsPage({
    super.key,
    required this.currentSong,
    required this.position,
    required this.isPlaying,
    this.displayOrder = LyricDisplayOrder.translationFirst,
    this.styleConfig = const LyricStyleConfig(),
    this.landscapeStyleConfig, // 💡 新增
    this.fetchArtworkBytes,
    this.onSeek,
    this.onLockChanged,
  });

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  bool _isLocked = false;

  List<LyricLine> _lyricLines = [];
  int _currentLyricIndex = -1;
  bool _isLoadingLyrics = true;

  Uint8List? _blurArtworkBytes;

  List<Color> _meshColors = const [
    Color(0xFF1E1E2C),
    Color(0xFF2D2B55),
    Color(0xFF14131A),
    Color(0xFF4A4E69),
  ];

  String _currentLoadingSongId = '';

  late AnimationController _meshAnimationController;

  // 💡 手动旋转状态：0/1/2/3 对应 0/90/180/270 度（不再依赖传感器推断系统方向锁）
  int _manualQuarterTurns = 0;
  LyricStyleConfig? _appliedStyleConfig; // 最近一次解析歌词时使用的生效配置
  // 💡 网格动效是否关闭（来自当前生效配置，横竖屏可独立控制）；
  // 关闭时动画控制器停止，背景渲染为静态渐变网格
  bool _meshAnimationDisabled = false;
  // 💡 进入页面时是否执行了"固定竖屏"（来自基础配置的 lockToPortrait）；
  // dispose 时按此标记决定是否恢复全部方向，避免未固定却调用恢复、误改宿主 App 设置
  bool _lockedOrientation = false;

  @override
  void initState() {
    super.initState();

    _meshAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );

    // 💡 网格动效关闭时，动画控制器不启动，背景将渲染为静态网格
    _meshAnimationDisabled = widget.styleConfig.disableMeshAnimation;

    if (widget.isPlaying && !_meshAnimationDisabled) {
      _meshAnimationController.repeat(reverse: true);
    }

    // 💡 按基础配置（lockToPortrait，横屏配置不覆盖）决定是否固定竖屏：
    // 固定后横竖切换完全由旋转按钮内部控制，SystemChrome 为全局设置，
    // 歌词页存活期间对整个 App 生效
    _lockedOrientation = widget.styleConfig.lockToPortrait;
    if (_lockedOrientation) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }

    // 💡 初始为 0°（未旋转）：恢复 edgeToEdge 系统栏模式
    _applySystemUiMode();

    _loadLyricsForCurrentSong();
  }

  @override
  void didUpdateWidget(covariant LyricsPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 💡 网格动效开关变化（横竖屏配置切换也算）：即时启停动画控制器
    final bool newMeshDisabled = _effectiveStyleConfig.disableMeshAnimation;
    if (newMeshDisabled != _meshAnimationDisabled) {
      setState(() {
        _meshAnimationDisabled = newMeshDisabled;
      });
      if (_meshAnimationDisabled) {
        _meshAnimationController.stop();
      } else if (widget.isPlaying && !_meshAnimationController.isAnimating) {
        _meshAnimationController.repeat(reverse: true);
      }
    }

    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        if (!_meshAnimationController.isAnimating && !_meshAnimationDisabled) {
          _meshAnimationController.repeat(reverse: true);
        }
      } else {
        if (_meshAnimationController.isAnimating) {
          _meshAnimationController.stop();
        }
      }
    }

    final LyricStyleConfig newConfig = _effectiveStyleConfig;

    if (widget.currentSong?.id != oldWidget.currentSong?.id ||
        widget.currentSong?.rawLyrics != oldWidget.currentSong?.rawLyrics ||
        newConfig.filterHeaderMetadata !=
            _appliedStyleConfig?.filterHeaderMetadata ||
        newConfig.customMetadataKeywords !=
            _appliedStyleConfig?.customMetadataKeywords ||
        newConfig.lyricAlignment != _appliedStyleConfig?.lyricAlignment) {
      _loadLyricsForCurrentSong();
    }

    if (widget.position != oldWidget.position) {
      _updateLyricIndex(widget.position);
    }
  }

  @override
  void dispose() {
    // 💡 仅在进入页面时真正固定过方向的情况下才恢复全部方向，
    // 交还系统/宿主 App 控制；未固定（lockToPortrait=false）则不干预
    if (_lockedOrientation) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    // 💡 恢复系统栏显示（edgeToEdge 为 Android 15+/现代默认模式）
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _meshAnimationController.dispose();
    super.dispose();
  }

  // 💡 当前生效的歌词配置：横屏优先用传入的 landscapeStyleConfig，否则用横屏默认配置
  LyricStyleConfig get _effectiveStyleConfig {
    if (_effectiveOrientation == Orientation.landscape) {
      return widget.landscapeStyleConfig ?? const LandscapeLyricStyleConfig();
    }
    return widget.styleConfig;
  }

  // 💡 当前生效的方向：界面方向叠加手动旋转（90°/270° 时横竖互换，180° 方向不变）。
  // 本 App 方向被固定为竖屏，因此界面方向恒为竖屏，生效方向实际由旋转角度决定
  Orientation get _effectiveOrientation {
    final Orientation uiOrientation = MediaQuery.of(context).orientation;
    final int turns = _manualQuarterTurns % 4;
    final bool swapped = turns == 1 || turns == 3;
    if (!swapped) return uiOrientation;
    return uiOrientation == Orientation.portrait
        ? Orientation.landscape
        : Orientation.portrait;
  }

  // 💡 方式B：按内部旋转角度手动计算内容安全区（替代 SafeArea）。
  // MediaQuery.padding 报告的是"界面坐标系"（本 App 固定为竖屏）下的系统安全区；
  // 内容经 RotatedBox 旋转后，需把四条边的 inset 按旋转角度逻辑旋转到内容坐标系：
  //   顺时针 90°：界面顶 -> 内容左、界面右 -> 内容上、界面底 -> 内容右、界面左 -> 内容底
  //   180°：      界面顶 -> 内容底、界面右 -> 内容左、界面底 -> 内容上、界面左 -> 内容右
  //   顺时针 270°：界面顶 -> 内容右、界面右 -> 内容底、界面底 -> 内容左、界面左 -> 内容上
  // 每次 build 都会随旋转角度重新计算；系统安全区变化（如来电状态栏）也会触发重建自动重算。
  // 内部旋转状态下会额外追加当前生效配置中的水平/垂直偏移
  EdgeInsets _computeContentPadding(int turns) {
    final EdgeInsets systemPadding = MediaQuery.of(context).padding;
    final int t = turns % 4;

    EdgeInsets result;
    switch (t) {
      case 1:
        // 顺时针 90°：内容左内边距 = 界面顶部 inset（状态栏/刘海），内容整体右移避开
        result = EdgeInsets.fromLTRB(
          systemPadding.top,
          systemPadding.right,
          systemPadding.bottom,
          systemPadding.left,
        );
        break;
      case 2:
        // 180°：上下、左右互换
        result = EdgeInsets.fromLTRB(
          systemPadding.right,
          systemPadding.bottom,
          systemPadding.left,
          systemPadding.top,
        );
        break;
      case 3:
        // 顺时针 270°：与 90° 相反
        result = EdgeInsets.fromLTRB(
          systemPadding.bottom,
          systemPadding.left,
          systemPadding.top,
          systemPadding.right,
        );
        break;
      case 0:
      default:
        result = systemPadding;
        break;
    }

    // 💡 内部旋转状态下追加配置的额外安全区偏移（横屏用横屏配置的默认值）：
    // 水平方向作用于内容左/右，垂直方向作用于内容上/下
    if (t != 0) {
      final LyricStyleConfig config = _effectiveStyleConfig;
      result =
          result +
          EdgeInsets.symmetric(
            horizontal: config.rotatedExtraPaddingHorizontal,
            vertical: config.rotatedExtraPaddingVertical,
          );
    }

    return result;
  }

  // 💡 按动画进度生成网格渐变点（动效与静态渲染共用，仅进度值不同）
  List<MeshGradientPoint> _buildMeshPoints(double progress) {
    final dx1 = math.sin(progress * math.pi * 2) * 0.25;
    final dy1 = math.cos(progress * math.pi * 2) * 0.20;

    final dx2 = math.cos(progress * math.pi * 2 + 1.0) * 0.22;
    final dy2 = math.sin(progress * math.pi * 2 + 1.0) * 0.25;

    return [
      MeshGradientPoint(
        position: Offset(0.2 + dx1, 0.2 + dy1),
        color: _meshColors[0],
      ),
      MeshGradientPoint(
        position: Offset(0.8 - dx2, 0.2 - dy2),
        color: _meshColors[1],
      ),
      MeshGradientPoint(
        position: Offset(0.2 - dy2, 0.8 + dx1),
        color: _meshColors[2],
      ),
      MeshGradientPoint(
        position: Offset(0.8 + dy1, 0.8 - dx2),
        color: _meshColors[3],
      ),
    ];
  }

  // 💡 按旋转状态应用系统栏模式：
  // 内部旋转（横屏）时隐藏状态栏（保留底部导航条），回到 0° 或退出页面时恢复
  void _applySystemUiMode() {
    final bool rotated = _manualQuarterTurns % 4 != 0;
    if (rotated) {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: const [SystemUiOverlay.bottom],
      );
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _loadLyricsForCurrentSong() async {
    final currentSong = widget.currentSong;
    if (currentSong == null) return;

    final songId = currentSong.id;
    _currentLoadingSongId = songId;

    setState(() {
      _isLoadingLyrics = true;
      _lyricLines = [];
      _currentLyricIndex = -1;
      _blurArtworkBytes = null;
    });

    if (widget.fetchArtworkBytes != null) {
      widget.fetchArtworkBytes!(songId).then((bytes) async {
        if (mounted && _currentLoadingSongId == songId) {
          setState(() {
            _blurArtworkBytes = bytes;
          });

          if (bytes != null && bytes.isNotEmpty) {
            final extractedColors = await _extractColorsFromBytes(bytes);
            if (mounted && _currentLoadingSongId == songId) {
              setState(() {
                _meshColors = extractedColors;
              });
            }
          }
        }
      });
    }

    try {
      // 💡 歌词完全依赖外部传入的 rawLyrics（由上层经 AudioMetadataReader 读取），
      // 本页面不再直接读取音频文件
      final String? directLyrics = currentSong.rawLyrics;

      if (directLyrics != null && directLyrics.trim().isNotEmpty) {
        if (_currentLoadingSongId == songId) {
          _parseLrc(directLyrics);
        }
      }
    } catch (e) {
      debugPrint("加载或解析歌词失败: $e");
    } finally {
      // 💡 记录本次解析使用的生效配置，供 didUpdateWidget 比对差异
      _appliedStyleConfig = _effectiveStyleConfig;

      if (mounted && _currentLoadingSongId == songId) {
        setState(() {
          _isLoadingLyrics = false;
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _updateLyricIndex(widget.position);
          }
        });
      }
    }
  }

  Future<List<Color>> _extractColorsFromBytes(Uint8List bytes) async {
    try {
      final imageProvider = MemoryImage(bytes);
      final paletteGenerator = await PaletteGenerator.fromImageProvider(
        imageProvider,
        maximumColorCount: 16,
      );

      final Color dominant =
          paletteGenerator.dominantColor?.color ?? const Color(0xFF1E1E2C);
      final Color vibrant =
          paletteGenerator.vibrantColor?.color ?? const Color(0xFF2D2B55);
      final Color darkVibrant =
          paletteGenerator.darkVibrantColor?.color ?? const Color(0xFF14131A);
      final Color muted =
          paletteGenerator.mutedColor?.color ?? const Color(0xFF4A4E69);

      final rawColors = [dominant, vibrant, darkVibrant, muted];

      return rawColors.map(_adjustColorForBackground).toList();
    } catch (e) {
      debugPrint("PaletteGenerator 提取失败: $e");
      return _meshColors;
    }
  }

  Color _adjustColorForBackground(Color color) {
    final hsl = HSLColor.fromColor(color);
    final adjustedLightness = hsl.lightness.clamp(0.18, 0.42);
    final adjustedSaturation = (hsl.saturation * 1.25).clamp(0.40, 0.90);

    return hsl
        .withLightness(adjustedLightness)
        .withSaturation(adjustedSaturation)
        .toColor();
  }

  bool _isHeaderMetadataLine(String text, Duration time) {
    if (!widget.styleConfig.filterHeaderMetadata) return false;

    if (time.inSeconds > 15) return false;

    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;

    final keywords = widget.styleConfig.customMetadataKeywords;
    if (keywords.trim().isEmpty) return false;

    final RegExp metadataKeywordsRegExp = RegExp(
      '($keywords)',
      caseSensitive: false,
    );

    return metadataKeywordsRegExp.hasMatch(trimmed);
  }

  void _parseLrc(String lrcContent) {
    final Map<Duration, LyricLine> lyricMap = {};
    final lines = lrcContent.split('\n');

    final RegExp timeRegExp = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\]');
    final RegExp standardHeaderRegExp = RegExp(
      r'^\[(ti|ar|al|by|offset):.+\]$',
      caseSensitive: false,
    );

    // 💡 解析卡拉OK逐字文本片段，返回逐字时间轴；
    // 时间标签不足两个时视为普通文本，返回 null
    List<LyricWord>? parseKaraokeWords(String content) {
      final tagMatches = timeRegExp.allMatches(content).toList();
      if (tagMatches.length < 2) return null;

      final List<LyricWord> parsedWords = [];
      for (int i = 0; i < tagMatches.length; i++) {
        final int minutes = int.parse(tagMatches[i].group(1)!);
        final int seconds = int.parse(tagMatches[i].group(2)!);
        final String millisecondsStr = tagMatches[i].group(3)!;
        final int milliseconds = int.parse(millisecondsStr.padRight(3, '0'));
        final start = Duration(
          minutes: minutes,
          seconds: seconds,
          milliseconds: milliseconds,
        );
        final wordText = (i + 1 < tagMatches.length)
            ? content.substring(tagMatches[i].end, tagMatches[i + 1].start)
            : content.substring(tagMatches[i].end);
        if (wordText.isEmpty) continue;
        parsedWords.add(LyricWord(start: start, text: wordText));
      }
      return parsedWords.length >= 2 ? parsedWords : null;
    }

    for (var line in lines) {
      final trimmedLine = line.trim();
      if (trimmedLine.isEmpty) continue;

      if (widget.styleConfig.filterHeaderMetadata &&
          standardHeaderRegExp.hasMatch(trimmedLine)) {
        continue;
      }

      final matches = timeRegExp.allMatches(line).toList();
      if (matches.isNotEmpty) {
        // 💡 判断是否为卡拉OK逐字行：首尾时间标签之间夹有非标签文本（如 [t1]祝[t2]你）；
        // 普通重复整行标签（如 [t1][t2]同一句）标签之间为空，仍走原整行逻辑不变
        bool isKaraokeLine = false;
        if (matches.length >= 2) {
          final String betweenText = line
              .substring(matches.first.end, matches.last.start)
              .replaceAll(timeRegExp, '');
          isKaraokeLine = betweenText.trim().isNotEmpty;
        }

        if (isKaraokeLine) {
          final words = parseKaraokeWords(line.substring(matches.first.start));
          if (words != null) {
            final time = words.first.start;
            final mainText = words.map((w) => w.text).join();

            if (_isHeaderMetadataLine(mainText, time)) {
              continue;
            }

            if (lyricMap.containsKey(time)) {
              final existing = lyricMap[time]!;
              if (existing.words != null) {
                // 💡 同一时间点已存在原文逐字行：本条视为译文逐字行
                lyricMap[time] = existing.copyWith(
                  translation: existing.translation ?? mainText,
                  translationWords: existing.translationWords ?? words,
                );
              } else {
                lyricMap[time] = existing.copyWith(translation: mainText);
              }
            } else {
              lyricMap[time] = LyricLine(
                time: time,
                text: mainText,
                words: words,
              );
            }
            continue;
          }
        }

        // —— 以下为原有整行解析逻辑，保持不变 ——
        final lastMatch = matches.last;
        final String rawText = line.substring(lastMatch.end).trim();

        for (var match in matches) {
          final int minutes = int.parse(match.group(1)!);
          final int seconds = int.parse(match.group(2)!);
          final String millisecondsStr = match.group(3)!;
          final int milliseconds = int.parse(millisecondsStr.padRight(3, '0'));

          final time = Duration(
            minutes: minutes,
            seconds: seconds,
            milliseconds: milliseconds,
          );

          String mainText = rawText;
          String? transText;

          if (rawText.contains(' | ')) {
            final parts = rawText.split(' | ');
            mainText = parts[0].trim();
            transText = parts.sublist(1).join(' | ').trim();
          } else if (rawText.contains(' / ')) {
            final parts = rawText.split(' / ');
            mainText = parts[0].trim();
            transText = parts.sublist(1).join(' / ').trim();
          }

          if (_isHeaderMetadataLine(mainText, time)) {
            continue;
          }

          if (lyricMap.containsKey(time)) {
            final existing = lyricMap[time]!;
            lyricMap[time] = existing.copyWith(translation: mainText);
          } else {
            lyricMap[time] = LyricLine(
              time: time,
              text: mainText,
              translation: transText,
            );
          }
        }
      }
    }

    final List<LyricLine> parsedLines = lyricMap.values.toList()
      ..sort((a, b) => a.time.compareTo(b.time));

    setState(() {
      _lyricLines = parsedLines;
    });
  }

  void _updateLyricIndex(Duration position) {
    if (_lyricLines.isEmpty) return;

    int newIndex = -1;
    for (int i = 0; i < _lyricLines.length; i++) {
      if (position >= _lyricLines[i].time) {
        newIndex = i;
      } else {
        break;
      }
    }

    if (newIndex != _currentLyricIndex) {
      setState(() {
        _currentLyricIndex = newIndex;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // 💡 当前生效的歌词配置（横竖屏独立）：旋转后此处立即切换，
    // CanvasLyricView 检测到 styleConfig 变化会立刻重新测量并应用（如字体变大）
    final LyricStyleConfig effectiveConfig = _effectiveStyleConfig;

    // 💡 方式B：手动计算当前旋转角度下内容应有的安全区内边距（每次 build 重新计算）
    final EdgeInsets contentPadding = _computeContentPadding(
      _manualQuarterTurns,
    );

    Widget body = Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: _blurArtworkBytes != null
                ? AnimatedSwitcher(
                    duration: const Duration(milliseconds: 600),
                    child: Image.memory(
                      _blurArtworkBytes!,
                      key: ValueKey(_currentLoadingSongId),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  )
                : Container(color: const Color(0xFF121212)),
          ),

          Positioned.fill(
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Container(color: Colors.black.withOpacity(0.2)),
              ),
            ),
          ),

          // 💡 网格渐变背景：按配置决定动/静渲染；
          // 关闭动效时取进度 0.5 的一帧做静态渲染（动画控制器已停止，无额外开销）
          Positioned.fill(
            child: _meshAnimationDisabled
                ? Opacity(
                    opacity: 0.65,
                    child: MeshGradient(
                      points: _buildMeshPoints(0.5),
                      options: MeshGradientOptions(blend: 4.0),
                    ),
                  )
                : AnimatedBuilder(
                    animation: _meshAnimationController,
                    builder: (context, child) {
                      final progress = _meshAnimationController.value;
                      return Opacity(
                        opacity: 0.65,
                        child: MeshGradient(
                          points: _buildMeshPoints(progress),
                          options: MeshGradientOptions(blend: 4.0),
                        ),
                      );
                    },
                  ),
          ),

          Positioned.fill(
            child: Container(color: Colors.black.withOpacity(0.25)),
          ),

          // 💡 方式B：用计算出的 contentPadding 替代 SafeArea，
          // 保证旋转后内容避开状态栏/挖孔区，且方向随旋转角度正确变化
          Padding(
            padding: contentPadding,
            child: Column(
              children: [
                _buildHeader(widget.currentSong),

                Expanded(
                  child: _isLoadingLyrics
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white54,
                          ),
                        )
                      : _lyricLines.isEmpty
                      ? const Center(
                          child: Text(
                            "暂无歌词",
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 16,
                            ),
                          ),
                        )
                      : CanvasLyricView(
                          lyricLines: _lyricLines,
                          currentIndex: _currentLyricIndex,
                          isLocked: _isLocked,
                          displayOrder: widget.displayOrder,
                          styleConfig: effectiveConfig, // 💡 当前方向对应的配置
                          position: widget.position, // 💡 传入播放进度，用于卡拉OK逐字高亮
                          onLyricTap: (time) {
                            widget.onSeek?.call(time);
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // 💡 App 内部旋转：通过 RotatedBox 旋转渲染（每次点击 +90°，0→90→180→270→0 循环）
    final int turns = _manualQuarterTurns % 4;
    if (turns != 0) {
      final Size screenSize = MediaQuery.of(context).size;
      final bool swapDimensions = turns % 2 == 1; // 90°/270° 需要互换宽高
      body = RotatedBox(
        quarterTurns: turns,
        child: SizedBox(
          width: swapDimensions ? screenSize.height : screenSize.width,
          height: swapDimensions ? screenSize.width : screenSize.height,
          child: body,
        ),
      );
    }

    return PopScope(
      canPop: !_isLocked,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
      },
      child: body,
    );
  }

  Widget _buildHeader(LyricSongInfo? song) {
    // 💡 按当前生效方向读取配置：横屏/竖屏可独立控制是否隐藏歌曲信息
    final LyricStyleConfig config = _effectiveStyleConfig;

    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 12),
      child: Row(
        children: [
          // 💡 歌曲信息（封面 + 标题/歌手）：受 hideSongInfo 控制
          if (!config.hideSongInfo) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 44,
                height: 44,
                color: Colors.white10,
                child: _blurArtworkBytes != null
                    ? Image.memory(_blurArtworkBytes!, fit: BoxFit.cover)
                    : const Icon(Icons.music_note, color: Colors.white54),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song?.title ?? "未知歌曲",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song?.artist ?? "未知歌手",
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ] else ...[
            // 💡 隐藏歌曲信息时用等宽 Expanded 占位：
            // 与显示时的封面(44) + 间距(12) + 文字区(Expanded) 占据完全相同的宽度，
            // 保证右侧旋转/锁定按钮位置不随隐藏而移动
            const SizedBox(width: 44 + 12),
            const Expanded(child: SizedBox.shrink()),
          ],

          // 💡 手动旋转按钮：页面未锁定时始终显示；
          // 单击每次顺时针旋转 90°（0→90→180→270→0 循环）；
          // 长按复位回到 0°（竖屏）
          if (!_isLocked)
            GestureDetector(
              onLongPress: () {
                if (_manualQuarterTurns == 0) return;
                setState(() {
                  _manualQuarterTurns = 0;
                });
                _applySystemUiMode();
              },
              child: IconButton(
                icon: const Icon(
                  Icons.screen_rotation,
                  color: Colors.white54,
                  size: 22,
                ),
                onPressed: () {
                  setState(() {
                    _manualQuarterTurns = (_manualQuarterTurns + 1) % 4;
                  });
                  _applySystemUiMode();
                },
              ),
            ),

          IconButton(
            icon: Icon(
              _isLocked ? Icons.lock : Icons.lock_open,
              color: _isLocked ? Colors.white : Colors.white54,
              size: 22,
            ),
            onPressed: () {
              setState(() {
                _isLocked = !_isLocked;
              });
              widget.onLockChanged?.call(_isLocked);
            },
          ),
        ],
      ),
    );
  }
}

class CanvasLyricView extends StatefulWidget {
  final List<LyricLine> lyricLines;
  final int currentIndex;
  final bool isLocked;
  final LyricDisplayOrder displayOrder;
  final LyricStyleConfig styleConfig;
  final Duration position; // 💡 当前播放进度（卡拉OK逐字高亮用）
  final Function(Duration time)? onLyricTap;

  const CanvasLyricView({
    super.key,
    required this.lyricLines,
    required this.currentIndex,
    required this.styleConfig,
    required this.position, // 💡 新增
    this.isLocked = false,
    this.displayOrder = LyricDisplayOrder.translationFirst,
    this.onLyricTap,
  });

  @override
  State<CanvasLyricView> createState() => _CanvasLyricViewState();
}

class _CanvasLyricViewState extends State<CanvasLyricView>
    with SingleTickerProviderStateMixin {
  final List<double> _lineHeights = [];
  final List<double> _lineOffsets = [];
  double _totalContentHeight = 0.0;

  late AnimationController _scrollController;
  Animation<double>? _scrollAnimation;
  double _currentOffsetY = 0.0;

  bool _isUserDragging = false;
  Timer? _resumeTimer;

  Size? _lastMeasuredSize; // 💡 最近一次测量时的布局尺寸（用于检测宽高变化后重新测量）

  @override
  void initState() {
    super.initState();
    _scrollController =
        AnimationController(
          vsync: this,
          duration: Duration(
            milliseconds: widget.styleConfig.animationDurationMs,
          ),
        )..addListener(() {
          setState(() {
            _currentOffsetY = _scrollAnimation?.value ?? _currentOffsetY;
          });
        });
  }

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CanvasLyricView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.lyricLines != widget.lyricLines ||
        oldWidget.displayOrder != widget.displayOrder ||
        oldWidget.styleConfig != widget.styleConfig) {
      _measureLyrics();
      setState(() {});
    }

    if (oldWidget.currentIndex != widget.currentIndex) {
      if (!_isUserDragging) {
        _animateToCurrentIndex();
      }
    }

    // 💡 播放进度变化时刷新重绘（卡拉OK逐字高亮需要随进度逐帧更新）
    if (oldWidget.position != widget.position) {
      setState(() {});
    }
  }

  void _measureLyrics() {
    _lineHeights.clear();
    _lineOffsets.clear();
    double currentY = 0;

    // 💡 优先使用自身渲染宽度（App 内部旋转时 MediaQuery 仍是竖屏值，不能直接用它）
    final renderBox = context.findRenderObject() as RenderBox?;
    final double viewWidth =
        renderBox?.size.width ?? MediaQuery.of(context).size.width;
    final double maxTextWidth =
        viewWidth - (widget.styleConfig.horizontalPadding * 2);
    final isOriginalFirst =
        widget.displayOrder == LyricDisplayOrder.originalFirst;

    for (var line in widget.lyricLines) {
      double itemHeight = 0;

      final rawPrimary = isOriginalFirst ? line.text : line.translation;
      final rawSecondary = isOriginalFirst ? line.translation : line.text;

      final String? topText = (rawPrimary != null && rawPrimary.isNotEmpty)
          ? rawPrimary
          : rawSecondary;
      final String? bottomText = (rawPrimary != null && rawPrimary.isNotEmpty)
          ? rawSecondary
          : null;

      if (topText != null && topText.isNotEmpty) {
        final tpTop = TextPainter(
          text: TextSpan(
            text: topText,
            style: TextStyle(
              fontSize: widget.styleConfig.activePrimaryFontSize,
              fontWeight: FontWeight.bold,
              height: 1.25,
            ),
          ),
          textAlign: widget.styleConfig.lyricAlignment,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: maxTextWidth);
        itemHeight += tpTop.height;
      }

      if (bottomText != null && bottomText.isNotEmpty) {
        final tpBottom = TextPainter(
          text: TextSpan(
            text: bottomText,
            style: TextStyle(
              fontSize: widget.styleConfig.activeSecondaryFontSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          textAlign: widget.styleConfig.lyricAlignment,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: maxTextWidth);
        itemHeight += tpBottom.height + widget.styleConfig.lineSpacing;
      }

      itemHeight += widget.styleConfig.blockPadding;

      _lineHeights.add(itemHeight);
      _lineOffsets.add(currentY);
      currentY += itemHeight;
    }

    _totalContentHeight = currentY;
    _lastMeasuredSize = renderBox?.size;
    _animateToCurrentIndex();
  }

  void _animateToCurrentIndex() {
    if (_lineOffsets.isEmpty) return;

    final targetIndex = widget.currentIndex < 0 ? 0 : widget.currentIndex;
    if (targetIndex >= _lineOffsets.length) return;

    final renderBox = context.findRenderObject() as RenderBox?;
    final viewportHeight =
        renderBox?.size.height ?? MediaQuery.of(context).size.height;

    final targetLineY = _lineOffsets[targetIndex];
    final currentLineHeight = _lineHeights[targetIndex];

    final double targetOffsetY =
        targetLineY +
        (currentLineHeight / 2) -
        (viewportHeight * widget.styleConfig.viewportFocusRatio);

    _scrollToOffset(targetOffsetY);
  }

  void _scrollToOffset(double targetOffsetY) {
    _scrollAnimation = Tween<double>(begin: _currentOffsetY, end: targetOffsetY)
        .animate(
          CurvedAnimation(
            parent: _scrollController,
            curve: Curves.easeOutCubic,
          ),
        );

    _scrollController.forward(from: 0);
  }

  void _onPanStart(DragStartDetails details) {
    if (widget.isLocked) return;
    setState(() {
      _isUserDragging = true;
    });
    _resumeTimer?.cancel();
    if (_scrollController.isAnimating) {
      _scrollController.stop();
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (widget.isLocked) return;

    final renderBox = context.findRenderObject() as RenderBox?;
    final viewportHeight =
        renderBox?.size.height ?? MediaQuery.of(context).size.height;

    final double minOffsetY =
        -_lineHeights.first / 2 -
        (viewportHeight * widget.styleConfig.viewportFocusRatio);
    final double maxOffsetY =
        _totalContentHeight -
        (viewportHeight * widget.styleConfig.viewportFocusRatio);

    setState(() {
      _currentOffsetY = (_currentOffsetY - details.delta.dy).clamp(
        minOffsetY,
        math.max(minOffsetY, maxOffsetY),
      );
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (widget.isLocked) return;

    // 滑动停止 3 秒后复位，并切回按播放进度高亮
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _isUserDragging = false;
        });
        _animateToCurrentIndex();
      }
    });
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.isLocked || widget.onLyricTap == null) return;

    final clickY = details.localPosition.dy + _currentOffsetY;

    for (int i = 0; i < _lineOffsets.length; i++) {
      final startY = _lineOffsets[i];
      final endY = startY + _lineHeights[i];

      if (clickY >= startY && clickY <= endY) {
        widget.onLyricTap!(widget.lyricLines[i].time);
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_lineHeights.isEmpty && widget.lyricLines.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureLyrics());
    }

    // 💡 检测自身布局尺寸变化（如 App 内部旋转 90°/270° 后宽高互换），变化后重新测量，
    // 保证横屏配置（字体、间距等）在旋转后立即生效
    if (_lineHeights.isNotEmpty) {
      final renderBox = context.findRenderObject() as RenderBox?;
      final Size? currentSize = renderBox?.size;
      if (currentSize != null && currentSize != _lastMeasuredSize) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _measureLyrics();
        });
      }
    }

    return GestureDetector(
      onTapUp: _handleTapUp,
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      behavior: HitTestBehavior.opaque,
      child: CustomPaint(
        size: Size.infinite,
        painter: LyricPainter(
          lyricLines: widget.lyricLines,
          currentIndex: widget.currentIndex,
          displayOrder: widget.displayOrder,
          styleConfig: widget.styleConfig,
          lineOffsets: _lineOffsets,
          lineHeights: _lineHeights,
          offsetY: _currentOffsetY,
          isUserDragging: _isUserDragging, // 💡 传给绘制层
          currentPosition: widget.position, // 💡 传给绘制层，用于卡拉OK逐字高亮
        ),
      ),
    );
  }
}

class LyricPainter extends CustomPainter {
  final List<LyricLine> lyricLines;
  final int currentIndex;
  final LyricDisplayOrder displayOrder;
  final LyricStyleConfig styleConfig;
  final List<double> lineOffsets;
  final List<double> lineHeights;
  final double offsetY;
  final bool isUserDragging; // 💡 是否处于手势滑动状态
  final Duration currentPosition; // 💡 当前播放进度（卡拉OK逐字高亮用）

  LyricPainter({
    required this.lyricLines,
    required this.currentIndex,
    required this.displayOrder,
    required this.styleConfig,
    required this.lineOffsets,
    required this.lineHeights,
    required this.offsetY,
    required this.isUserDragging,
    required this.currentPosition, // 💡 新增
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (lyricLines.isEmpty || lineOffsets.isEmpty) return;

    canvas.save();
    canvas.translate(0, -offsetY);

    final double maxTextWidth =
        size.width - (styleConfig.horizontalPadding * 2);
    final isOriginalFirst = displayOrder == LyricDisplayOrder.originalFirst;

    // 视口中心线 Y 坐标（用于滑动拖拽时的计算）
    final double viewportCenterY =
        offsetY + (size.height * styleConfig.viewportFocusRatio);
    const double maxDistanceRange = 260.0;

    for (int i = 0; i < lyricLines.length; i++) {
      final lineY = lineOffsets[i];
      final lineHeight = lineHeights[i];

      if (lineY + lineHeight < offsetY || lineY > offsetY + size.height) {
        continue;
      }

      final isSelected = i == currentIndex;
      final isIntroStage = currentIndex == -1;

      double primaryFontSize;
      double secondaryFontSize;
      double primaryOpacity;
      double secondaryOpacity;

      if (isUserDragging) {
        // 💡 模式一：拖拽滑动中 - 根据距离屏幕中心的物理距离决定高亮/渐变
        final double lineCenterY = lineY + (lineHeight / 2);
        final double distanceToCenter = (lineCenterY - viewportCenterY).abs();

        final double factor = (1.0 - (distanceToCenter / maxDistanceRange))
            .clamp(0.0, 1.0);
        final double smoothFactor = Curves.easeOut.transform(factor);

        primaryFontSize = lerpDouble(
          styleConfig.inactiveMinPrimaryFontSize,
          styleConfig.activePrimaryFontSize,
          smoothFactor,
        )!;

        secondaryFontSize = lerpDouble(
          styleConfig.inactiveMinSecondaryFontSize,
          styleConfig.activeSecondaryFontSize,
          smoothFactor,
        )!;

        primaryOpacity = lerpDouble(
          styleConfig.inactiveBaseOpacity,
          styleConfig.activeOpacity,
          smoothFactor,
        )!;

        secondaryOpacity = lerpDouble(
          styleConfig.inactiveBaseOpacity * 0.75,
          styleConfig.activeSecondaryOpacity,
          smoothFactor,
        )!;
      } else {
        // 💡 模式二：自动播放中 - 按当前播放索引 currentIndex 决定透明度和字号
        if (isIntroStage && i == 0) {
          primaryFontSize = styleConfig.activePrimaryFontSize;
          secondaryFontSize = styleConfig.activeSecondaryFontSize;
          primaryOpacity = 0.65;
          secondaryOpacity = 0.50;
        } else {
          final distance = currentIndex >= 0 ? (i - currentIndex).abs() : i;

          primaryFontSize = distance <= 1
              ? styleConfig.activePrimaryFontSize
              : math.max(
                  styleConfig.inactiveMinPrimaryFontSize,
                  styleConfig.activePrimaryFontSize - (distance - 1) * 3.0,
                );

          secondaryFontSize = distance <= 1
              ? styleConfig.activeSecondaryFontSize
              : math.max(
                  styleConfig.inactiveMinSecondaryFontSize,
                  styleConfig.activeSecondaryFontSize - (distance - 1) * 2.0,
                );

          primaryOpacity = isSelected
              ? styleConfig.activeOpacity
              : math.max(
                  0.05,
                  styleConfig.inactiveBaseOpacity -
                      distance * styleConfig.opacityDecayFactor,
                );

          secondaryOpacity = isSelected
              ? styleConfig.activeSecondaryOpacity
              : math.max(
                  0.05,
                  (styleConfig.inactiveBaseOpacity * 0.8) -
                      distance * styleConfig.opacityDecayFactor,
                );
        }
      }

      final Color primaryColor = Colors.white.withOpacity(primaryOpacity);
      final Color secondaryColor = Colors.white.withOpacity(secondaryOpacity);

      final line = lyricLines[i];
      double currentDrawY = lineY + (styleConfig.blockPadding / 2);

      // 💡 下一行开始时间：用于计算逐行最后一个字的结束时间
      final Duration? nextLineTime = (i + 1 < lyricLines.length)
          ? lyricLines[i + 1].time
          : null;

      final rawPrimary = isOriginalFirst ? line.text : line.translation;
      final rawSecondary = isOriginalFirst ? line.translation : line.text;

      final String? topText = (rawPrimary != null && rawPrimary.isNotEmpty)
          ? rawPrimary
          : rawSecondary;
      final String? bottomText = (rawPrimary != null && rawPrimary.isNotEmpty)
          ? rawSecondary
          : null;

      if (topText != null && topText.isNotEmpty) {
        final List<LyricWord>? karaokeWords = styleConfig.karaokeEnabled
            ? line.words
            : null;

        // 💡 只有"当前正在播放"的行（进度落在该行时间范围内）才显示逐字高亮；
        // 已播放完的行走下方普通绘制分支，样式与非选中行规则完全一致
        final bool isLinePlaying =
            karaokeWords != null &&
            karaokeWords.isNotEmpty &&
            currentPosition >= line.time &&
            currentPosition < _karaokeLineEnd(karaokeWords, nextLineTime);

        if (isLinePlaying) {
          final double paintedHeight = _paintKaraokeText(
            canvas: canvas,
            words: karaokeWords,
            drawY: currentDrawY,
            maxTextWidth: maxTextWidth,
            canvasWidth: size.width,
            baseStyle: TextStyle(
              fontSize: primaryFontSize,
              fontWeight: (isSelected || isUserDragging)
                  ? FontWeight.bold
                  : FontWeight.w500,
              color: primaryColor,
              height: 1.25,
            ),
            highlightStyle: TextStyle(
              fontSize: primaryFontSize,
              fontWeight: styleConfig.karaokeHighlightFontWeight,
              color: styleConfig.karaokeHighlightColor,
              height: 1.25,
            ),
            position: currentPosition,
            nextLineTime: nextLineTime,
          );
          currentDrawY += paintedHeight + styleConfig.lineSpacing;
        } else {
          final tpTop = TextPainter(
            text: TextSpan(
              text: topText,
              style: TextStyle(
                fontSize: primaryFontSize,
                fontWeight: (isSelected || isUserDragging)
                    ? FontWeight.bold
                    : FontWeight.w500,
                color: primaryColor,
                height: 1.25,
              ),
            ),
            textAlign: styleConfig.lyricAlignment,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: maxTextWidth);

          double drawXTop = styleConfig.horizontalPadding;
          if (styleConfig.lyricAlignment == TextAlign.center) {
            drawXTop = (size.width - tpTop.width) / 2;
          } else if (styleConfig.lyricAlignment == TextAlign.right) {
            drawXTop = size.width - styleConfig.horizontalPadding - tpTop.width;
          }

          tpTop.paint(canvas, Offset(drawXTop, currentDrawY));
          currentDrawY += tpTop.height + styleConfig.lineSpacing;
        }
      }

      if (bottomText != null && bottomText.isNotEmpty) {
        final List<LyricWord>? karaokeTransWords =
            (styleConfig.karaokeEnabled &&
                styleConfig.karaokeTranslationEnabled)
            ? line.translationWords
            : null;

        // 💡 译文行同样：仅当前正在播放时逐字高亮，已播完则按普通样式绘制
        final bool isTransLinePlaying =
            karaokeTransWords != null &&
            karaokeTransWords.isNotEmpty &&
            currentPosition >= line.time &&
            currentPosition < _karaokeLineEnd(karaokeTransWords, nextLineTime);

        if (isTransLinePlaying) {
          _paintKaraokeText(
            canvas: canvas,
            words: karaokeTransWords,
            drawY: currentDrawY,
            maxTextWidth: maxTextWidth,
            canvasWidth: size.width,
            baseStyle: TextStyle(
              fontSize: secondaryFontSize,
              fontWeight: (isSelected || isUserDragging)
                  ? FontWeight.w600
                  : FontWeight.w400,
              color: secondaryColor,
              height: 1.2,
            ),
            highlightStyle: TextStyle(
              fontSize: secondaryFontSize,
              fontWeight: styleConfig.karaokeHighlightFontWeight,
              color: styleConfig.karaokeHighlightColor,
              height: 1.2,
            ),
            position: currentPosition,
            nextLineTime: nextLineTime,
          );
        } else {
          final tpBottom = TextPainter(
            text: TextSpan(
              text: bottomText,
              style: TextStyle(
                fontSize: secondaryFontSize,
                fontWeight: (isSelected || isUserDragging)
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: secondaryColor,
                height: 1.2,
              ),
            ),
            textAlign: styleConfig.lyricAlignment,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: maxTextWidth);

          double drawXBottom = styleConfig.horizontalPadding;
          if (styleConfig.lyricAlignment == TextAlign.center) {
            drawXBottom = (size.width - tpBottom.width) / 2;
          } else if (styleConfig.lyricAlignment == TextAlign.right) {
            drawXBottom =
                size.width - styleConfig.horizontalPadding - tpBottom.width;
          }

          tpBottom.paint(canvas, Offset(drawXBottom, currentDrawY));
        }
      }
    }

    canvas.restore();
  }

  // 💡 计算逐行最后一个字的结束时间（用于判定该行是否已播放完）
  Duration _karaokeLineEnd(List<LyricWord> words, Duration? nextLineTime) {
    final LyricWord lastWord = words.last;
    if (nextLineTime != null && nextLineTime > lastWord.start) {
      return nextLineTime;
    }
    return lastWord.start + _fallbackWordDuration(words, words.length - 1);
  }

  // 💡 绘制一行卡拉OK逐字歌词：先用基础样式整行绘制，
  // 再按播放进度裁剪绘制"已唱部分"的高亮样式，返回该行文本高度
  double _paintKaraokeText({
    required Canvas canvas,
    required List<LyricWord> words,
    required double drawY,
    required double maxTextWidth,
    required double canvasWidth,
    required TextStyle baseStyle,
    required TextStyle highlightStyle,
    required Duration position,
    required Duration? nextLineTime,
  }) {
    final String fullText = words.map((w) => w.text).join();

    // 每个字的结束时间：默认取下一个字的开始时间；
    // 最后一个字取下一行开始时间，取不到时用前序字间隔均值兜底
    final List<Duration> wordEnds = List.generate(words.length, (index) {
      if (index + 1 < words.length) return words[index + 1].start;
      if (nextLineTime != null && nextLineTime > words[index].start) {
        return nextLineTime;
      }
      return words[index].start + _fallbackWordDuration(words, index);
    });

    TextPainter buildPainter(TextStyle style) {
      return TextPainter(
        text: TextSpan(text: fullText, style: style),
        textAlign: styleConfig.lyricAlignment,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxTextWidth);
    }

    final baseTp = buildPainter(baseStyle);

    double drawX = styleConfig.horizontalPadding;
    if (styleConfig.lyricAlignment == TextAlign.center) {
      drawX = (canvasWidth - baseTp.width) / 2;
    } else if (styleConfig.lyricAlignment == TextAlign.right) {
      drawX = canvasWidth - styleConfig.horizontalPadding - baseTp.width;
    }

    baseTp.paint(canvas, Offset(drawX, drawY));

    // 播放进度未到本行第一个字：不高亮
    if (position < words.first.start) {
      return baseTp.height;
    }

    // 计算"已唱截止"位置（相对文本左边缘的 x 偏移），默认视为整行已唱完
    double prefixWidth = 0;
    double highlightX = baseTp.width;
    for (int i = 0; i < words.length; i++) {
      final int wordMs =
          wordEnds[i].inMilliseconds - words[i].start.inMilliseconds;
      if (position < wordEnds[i]) {
        final double wordWidth = _measureTextWidth(words[i].text, baseStyle);
        final double fraction = wordMs <= 0
            ? 1.0
            : ((position.inMilliseconds - words[i].start.inMilliseconds) /
                      wordMs)
                  .clamp(0.0, 1.0);
        highlightX = prefixWidth + wordWidth * fraction;
        break;
      }
      prefixWidth += _measureTextWidth(words[i].text, baseStyle);
    }

    // 裁剪绘制高亮部分
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        drawX,
        drawY - 2,
        drawX + highlightX,
        drawY + baseTp.height + 2,
      ),
    );
    final highlightTp = buildPainter(highlightStyle);
    highlightTp.paint(canvas, Offset(drawX, drawY));
    canvas.restore();

    return baseTp.height;
  }

  // 💡 测量一段文本的宽度（用于计算逐字高亮的裁剪位置）
  double _measureTextWidth(String text, TextStyle style) {
    if (text.isEmpty) return 0;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  // 💡 逐行最后一个字取不到结束时间时，用前序字间隔的均值兜底
  Duration _fallbackWordDuration(List<LyricWord> words, int index) {
    if (index <= 0) return const Duration(milliseconds: 300);
    int sumMs = 0;
    for (int i = 0; i < index; i++) {
      sumMs += (words[i + 1].start - words[i].start).inMilliseconds;
    }
    return Duration(milliseconds: (sumMs / index).round());
  }

  @override
  bool shouldRepaint(covariant LyricPainter oldDelegate) {
    return oldDelegate.currentIndex != currentIndex ||
        oldDelegate.offsetY != offsetY ||
        oldDelegate.displayOrder != displayOrder ||
        oldDelegate.styleConfig != styleConfig ||
        oldDelegate.lyricLines != lyricLines ||
        oldDelegate.isUserDragging != isUserDragging ||
        oldDelegate.currentPosition != currentPosition; // 💡 播放进度变化需重绘
  }
}
