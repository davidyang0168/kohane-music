import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mesh_gradient/mesh_gradient.dart';
import 'package:palette_generator/palette_generator.dart';

import 'package:kohane/app/core/widgets/kohane_loading.dart';

// 💡 横屏"锁定后防熄屏"功能依赖 wakelock_plus 插件，
// 需在 pubspec.yaml 中添加依赖：wakelock_plus: ^1.3.1
// （如不需要该功能，可删除本 import 及 _updateWakeLock/dispose 中的相关调用）
import 'package:wakelock_plus/wakelock_plus.dart';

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

  /// 💡 歌词显示顺序：原文在上 还是 译文在上
  /// 推荐值: LyricDisplayOrder.translationFirst（译文在上）
  /// 注：LyricsPage 不再提供 displayOrder 参数，横竖屏统一从各自配置读取；
  ///    横屏的显示顺序由 LandscapeLyricStyleConfig.displayOrder 独立控制
  final LyricDisplayOrder displayOrder;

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

  /// 💡 句间插入三点弹跳的最小「正文开始间隔」门槛。
  ///
  /// 规则：
  /// 1. 开局：第一句正文开始 ≥ 5 秒才加开局三点（固定 [kLyricGapIntroMin]，与本字段无关）；
  /// 2. 句间：下一句正文开始 − 本句正文开始 ≥ 本阈值才加三点
  ///    （LRC 空行优先；无空行则在中点补插）；
  /// 3. 最后一句之后：不加。
  ///
  /// 推荐值: Duration(seconds: 15)
  /// 取值建议: [12s ~ 25s]
  final Duration lyricGapLoadingThreshold;

  /// 💡 进入歌词页时是否把 App 方向固定为竖屏（页面级行为开关，非样式）。
  ///
  /// true（默认）：
  ///   进入页面即固定竖屏，横竖切换完全由旋转按钮内部控制，
  ///   无论系统方向锁开没开，行为都一致（唯一在所有系统状态下表现一致的选项）。
  ///   此模式下横屏时状态栏的显隐由旋转按钮控制（转 90°/270° 自动隐藏状态栏），
  ///   内容安全区微调用下方 rotatedExtraPadding* 三个字段。
  ///
  /// false：
  ///   不固定方向——旋转按钮隐藏（交由系统物理旋转）；系统没锁时跟手旋转，
  ///   横屏时自动隐藏状态栏，Header 的位置微调用下方 headerXxxWhenStatusBarHidden
  ///   三个字段。
  ///
  /// ⚠️ 开启本开关（true）后带来的问题，务必知悉：
  ///   1. SystemChrome 是【全局】设置：歌词页打开期间，被固定的
  ///      不止歌词页，而是【整个 App 的所有页面】都无法物理旋转，
  ///      直到退出歌词页才恢复；
  ///   2. 若宿主 App 的其他页面有自己设置的方向偏好（比如某个页面
  ///      只允许横屏），会被本开关覆盖，需要在退出歌词页后重新设置；
  ///   3. 该值【只在基础配置（LyricStyleConfig）中读取】：
  ///      LandscapeLyricStyleConfig 里不写此字段，横竖屏共用同一行为。
  ///
  /// 推荐值: true（固定竖屏，行为可预期）
  final bool lockToPortrait;

  // ─────────────────────────────────────────────────────────────
  // 安全区/边距微调（两套，按 lockToPortrait 二选一生效）
  // ─────────────────────────────────────────────────────────────

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的顶部内边距 (px)，
  /// 仅"未固定方向 + 横屏（状态栏已被自动隐藏）"时生效，其他状态 Header
  /// 顶部固定为 12.0（沿用原有布局）。
  /// 背景：横屏时状态栏被隐藏，原本"状态栏高度 + 12"撑出的顶部空间消失，
  /// 若仍保留 12 的顶距，锁图标/歌曲信息会显得离顶过远、上部大片空白；
  /// 用此值把 Header 上移到贴近屏幕顶缘的位置
  /// 推荐值: 4.0 ~ 8.0（过小会贴近挖孔/圆角），横屏默认见 LandscapeLyricStyleConfig
  final double headerTopPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的底部内边距 (px)，
  /// 与上面字段同一生效条件。用于在 Header 与歌词列表之间额外撑开/收紧距离；
  /// 原布局 Header 无底部内边距，默认给 0.0 不改变现有间距，
  /// 觉得横屏下 Header 与歌词贴得太近时可调大
  /// 推荐值: 0.0 ~ 12.0
  final double headerBottomPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的左右内边距 (px)，
  /// 与上面字段同一生效条件；其他状态沿用原有 20.0。
  /// 原布局左右边距就是 20.0，默认给 20.0 不改变现有间距，
  /// 横屏行宽富余时可配合加大，让 Header 内容更聚拢居中
  /// 推荐值: 16.0 ~ 32.0
  final double headerHorizontalPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 上 (px)，
  /// 作用于内容的上边缘；用于在系统 inset 之外手动微调内容与状态栏/
  /// 挖孔/屏幕边缘的距离（如旋转后状态栏转到了内容上方时），
  /// 仅在手动旋转（90°/180°/270°）时生效，0° 竖屏不追加
  /// 推荐值: 8.0，取值范围: [0.0 ~ 24.0]
  final double rotatedExtraPaddingTop;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 下 (px)，
  /// 作用于内容的下边缘（如导航手势区转到了内容下方时），
  /// 生效条件同上
  /// 推荐值: 8.0，取值范围: [0.0 ~ 24.0]
  final double rotatedExtraPaddingBottom;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 水平 (px)，
  /// 同时作用于内容的左/右两边（横屏时状态栏/挖孔正落在内容左/右边缘，
  /// 这是最主要需要微调的方向），生效条件同上
  /// 推荐值: 8.0，取值范围: [0.0 ~ 24.0]
  final double rotatedExtraPaddingHorizontal;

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
    this.displayOrder = LyricDisplayOrder.translationFirst, // 💡 默认译文在上
    this.karaokeEnabled = true,
    this.karaokeHighlightColor = const Color(0xFFFFD54F),
    this.karaokeHighlightFontWeight = FontWeight.bold,
    this.karaokeTranslationEnabled = false,
    this.hideSongInfo = false, // 💡 默认显示歌曲信息
    this.disableMeshAnimation = false, // 💡 默认开启动态网格效果
    this.lyricGapLoadingThreshold =
        const Duration(seconds: 15), // 💡 方案D：开局/句开始间隔 ≥15s 才插入三点行
    this.lockToPortrait = true, // 💡 默认固定竖屏，旋转按钮为唯一方向控制
    this.headerTopPaddingWhenStatusBarHidden =
        6.0, // 💡 兜底默认值，横屏默认见 LandscapeLyricStyleConfig
    this.headerBottomPaddingWhenStatusBarHidden = 0.0, // 💡 默认不改变 Header 底部间距
    this.headerHorizontalPaddingWhenStatusBarHidden = 20.0, // 💡 与原布局左右边距一致
    this.rotatedExtraPaddingTop =
        8.0, // 💡 竖屏默认，横屏默认见 LandscapeLyricStyleConfig
    this.rotatedExtraPaddingBottom =
        8.0, // 💡 竖屏默认，横屏默认见 LandscapeLyricStyleConfig
    this.rotatedExtraPaddingHorizontal =
        8.0, // 💡 竖屏默认，横屏默认见 LandscapeLyricStyleConfig
  });
}

/// 💡 横屏歌词位置四向微调参数集：
/// 歌词在"扣除四向内缩后的剩余盒子"内居中，因此——
/// - left/top 调大 → 歌词整体往右/往下移动
/// - right/bottom 调大 → 歌词整体往左/往上移动
///
/// 四值组合可把歌词调到屏幕（安全区内）任意位置；
/// 只影响歌词位置，不影响 Header。
class LandscapeLyricPosition {
  const LandscapeLyricPosition({
    this.left = 0.0,
    this.top = 0.0,
    this.right = 0.0,
    this.bottom = 0.0,
  });

  /// 左侧内缩 (px)：撑大后歌词整体右移
  final double left;

  /// 顶部内缩 (px)：撑大后歌词整体下移
  final double top;

  /// 右侧内缩 (px)：撑大后歌词整体左移
  final double right;

  /// 底部内缩 (px)：撑大后歌词整体上移
  final double bottom;
}

/// 💡 横屏专属配置（独立配置类，不再继承 LyricStyleConfig）。
///
/// 适用场景：
/// - 手机系统级横屏（lockToPortrait=false 时系统跟手旋转进入横屏）；
/// - App 内部旋转 90° / 270° 后的横屏状态（lockToPortrait=true 时旋转按钮进入横屏）。
///
/// 设计理念（横屏重构版）：
/// 横屏歌词渲染支持两种模式（见 [displayMode]）：
/// - 单行模式（默认）：只显示当前播放行——无副歌词时主歌词用
///   ScreenTextFontSizer 在整块可用区域内自适应字号填满，直接渲染；
///   有副歌词时副歌词按配置固定字号（activeSecondaryFontSize），
///   剩余空间全部留给主歌词继续自适应（主歌词不限上限、能放多大放多大）；
///   播放下一句时，新行从底部滑入、旧行向上滑出淡出（动画时长取 [animationDurationMs]）；
///   支持卡拉OK逐字高亮：按"顶行实际显示的文本"选时间轴
///   （译文在上且无译文时顶行回退原文、仍用原文逐字），仅正在播放的行高亮，与竖屏同一套规则；
/// - 多行模式：类似竖屏的滚动列表外观，但为【纯展示】——禁止点击与拖动，
///   歌词只随播放进度自动滚动跟随当前行；样式由 multiLine* 一组字段
///   独立配置（与竖屏完全独立）；
/// - 歌词位置可用 [manualRotationPosition] / [systemRotationPosition] 四向微调
///   （按 lockToPortrait 两种模式各一套），调试范围覆盖整个屏幕；
/// - 横屏锁定时可按 [keepScreenOnWhenLocked] 保持屏幕常亮（防熄屏）；
/// - 旋转按钮的单击旋转方式可按 [rotationMode] 配置
///   （顺时针循环 / 逆时针循环 / 180° 翻转 / 竖屏↔单侧横屏两步往返）；
/// - 横屏底部控件区（由调用方注入，含进度条与播放控制按钮）按
///   [controlsAutoHideMs] 自动隐藏；Header（锁/旋转按钮）按
///   [landscapeHeaderHideMs] 自动隐藏；新歌开始时 Header（封面+标题）
///   按 [songHeaderShowMs] 强制展示。
///
/// 单行模式下竖屏那套"非选中行"相关配置（未选中字号/透明度、距离衰减系数、
/// 焦点比例、块间距等）在横屏已无用武之地，本类【不再提供】；
/// 选中行透明度（[activeOpacity] / [activeSecondaryOpacity]）仍保留可用。
///
/// 注意：
/// 1. lockToPortrait 是页面级行为开关，【仍在基础配置 LyricStyleConfig 中声明与读取】，
///    横竖屏共用同一行为；
/// 2. 歌词解析过滤（filterHeaderMetadata / customMetadataKeywords）只在解析层生效，
///    横屏解析统一读基础配置，本类不提供对应字段；
/// 3. Header 的三个"状态栏隐藏时边距"字段与 rotatedExtraPadding* 三个字段
///    横屏仍在使用（Header 位置微调与手动旋转后的安全区微调，作用于整个内容含 Header，
///    与只调歌词位置的 manualRotationPosition / systemRotationPosition 互不冲突）。
///
/// 用法：
///   LyricsPage(
///     styleConfig: const LyricStyleConfig(),                    // 竖屏配置
///     landscapeStyleConfig: const LandscapeLyricStyleConfig(),  // 横屏配置（本类）
///   )
///
/// 也可继承后只覆盖部分字段来自定义横屏样式：
///   class MyLandscapeConfig extends LandscapeLyricStyleConfig {
///     const MyLandscapeConfig({super.activeSecondaryFontSize = 22.0});
///   }
class LandscapeLyricStyleConfig {
  const LandscapeLyricStyleConfig({
    // ═══════════════════════════════════════════════════════════
    // 横屏歌词渲染模式：单行 / 多行（多行样式由 multiLine* 字段配置）
    // ═══════════════════════════════════════════════════════════

    /// 横屏歌词渲染模式
    /// 横屏默认: LandscapeLyricDisplayMode.singleLine（单行大字体模式）
    this.displayMode = LandscapeLyricDisplayMode.singleLine,

    // ═══════════════════════════════════════════════════════════
    // 横屏手动旋转方式：旋转按钮（lockToPortrait=true）单击时的旋转行为
    // ═══════════════════════════════════════════════════════════

    /// 💡 旋转按钮单击时的旋转方式（仅 lockToPortrait=true 的"旋转按钮"
    /// 横屏方式生效；长按复位回竖屏的行为不受本项影响）
    /// 横屏默认: LandscapeRotationMode.portraitToLandscape90
    /// （竖屏 ↔ 90° 横屏两步往返，点一下转横、再点一下回竖）
    this.rotationMode = LandscapeRotationMode.portraitToLandscape90,

    // ═══════════════════════════════════════════════════════════
    // 字号类：单行模式下主歌词字号由 ScreenTextFontSizer
    // 自适应（不限上限），唯一固定字号是副歌词
    // ═══════════════════════════════════════════════════════════

    /// 副歌词（第二行，翻译或原文）字号——单行模式下唯一"固定"的字号，
    /// 主歌词字号自适应后剩余空间全部留给主歌词
    /// 横屏默认: 18.0
    /// 取值范围: [12.0 ~ 24.0]
    this.activeSecondaryFontSize = 18.0,

    /// 主歌词自适应字号的最小值（ScreenTextFontSizer 的下限）：
    /// 超长歌词一行放不下时缩到该值为止（再小失去可读性）
    /// 横屏默认: 10.0
    /// 取值范围: [8.0 ~ 16.0]
    this.minPrimaryFontSize = 10.0,

    // ═══════════════════════════════════════════════════════════
    // 间距类：横屏行宽富余，横向放宽；主副歌词同组间距与竖屏一致
    // ═══════════════════════════════════════════════════════════

    /// 主副歌词之间的垂直间距 (px)
    /// 横屏默认: 8.0（与竖屏一致）
    /// 取值范围: [2.0 ~ 16.0]
    /// 理由: 主副歌词属于同一语义组，间距与方向无关，保持竖屏手感
    this.lineSpacing = 8.0,

    /// 歌词左右两侧的边距 Padding (px)
    /// 横屏默认: 48.0（竖屏默认 28.0，+20.0）
    /// 取值范围: [16.0 ~ 48.0]
    /// 理由: 横屏行宽富余，若边距过小歌词一行铺得太宽，阅读时视线追踪
    ///       距离过长易疲劳；加大边距把行长控制在舒适范围
    this.horizontalPadding = 48.0,

    // ═══════════════════════════════════════════════════════════
    // 透明度类：单行模式只渲染选中行，仅保留选中行透明度两项
    // ═══════════════════════════════════════════════════════════

    /// 选中行（当前播放行）主歌词的透明度 (0.0 ~ 1.0)
    /// 横屏默认: 1.0
    this.activeOpacity = 1.0,

    /// 选中行（当前播放行）副歌词的透明度 (0.0 ~ 1.0)
    /// 横屏默认: 0.6
    this.activeSecondaryOpacity = 0.6,

    // ═══════════════════════════════════════════════════════════
    // 动画类：播放下一句时新行从底部滑入的动画时长
    // ═══════════════════════════════════════════════════════════

    /// 换行动画持续时长 (毫秒)
    /// 横屏默认: 380（与竖屏滚动一致）
    /// 取值范围: [200 ~ 800]
    this.animationDurationMs = 380,

    /// 歌词对齐方式
    /// 横屏默认: TextAlign.center（横屏仍推荐居中）
    this.lyricAlignment = TextAlign.center,

    /// 歌词原文/译文的显示顺序：横屏独立配置（默认译文在上），
    /// LyricsPage 不再提供 displayOrder 参数，横屏统一读本字段
    this.displayOrder = LyricDisplayOrder.translationFirst,

    /// 是否关闭 mesh_gradient 网格渐变背景的动态效果
    /// 横屏默认: false（开启动效）；横屏画面大、动效更出效果；
    /// 若长时间横屏停留担心耗电发热，可继承改为 true 关闭动画
    /// （背景仍为静态渐变）
    this.disableMeshAnimation = false,

    // ═══════════════════════════════════════════════════════════
    // 卡拉OK逐字类：横屏同样支持（仅正在播放的行逐字高亮），
    // 与竖屏 LyricStyleConfig 同名字段一一对应
    // ═══════════════════════════════════════════════════════════

    /// 是否启用卡拉OK逐字歌词高亮（需要歌词原文行带逐字时间轴）
    /// 横屏默认: true（与竖屏一致）
    this.karaokeEnabled = true,

    /// 卡拉OK逐字歌词"已唱部分"的高亮颜色
    /// 横屏默认: Color(0xFFFFD54F) 暖黄色（与竖屏一致）
    this.karaokeHighlightColor = const Color(0xFFFFD54F),

    /// 卡拉OK逐字歌词"已唱部分"的字重
    /// 横屏默认: FontWeight.bold（与竖屏一致）
    this.karaokeHighlightFontWeight = FontWeight.bold,

    /// 译文行是否也启用逐字高亮（译文行同样需要带逐字时间轴）
    /// 横屏默认: false（与竖屏一致）
    this.karaokeTranslationEnabled = false,

    // ═══════════════════════════════════════════════════════════
    // 歌词位置微调类：四向内缩，按 lockToPortrait 两种模式各一套；
    // 只移动歌词、不影响 Header；调试范围覆盖整个屏幕
    // ═══════════════════════════════════════════════════════════

    /// 【lockToPortrait=true 专用】手动旋转（旋转按钮转 90°/270°）进入横屏时的
    /// 歌词位置四向微调：left/top 越大歌词越靠右下，right/bottom 越大越靠左上
    this.manualRotationPosition = const LandscapeLyricPosition(),

    /// 【lockToPortrait=false 专用】系统物理旋转进入横屏时的歌词位置四向微调，
    /// 语义与上一字段一致
    this.systemRotationPosition = const LandscapeLyricPosition(),

    // ═══════════════════════════════════════════════════════════
    // 其他：横屏锁定防熄屏
    // ═══════════════════════════════════════════════════════════

    /// 💡 横屏下点击锁"锁定"后保持屏幕常亮（系统不自动熄屏）：
    /// true 时锁定且当前为横屏则持有唤醒锁，解锁或回到竖屏后释放
    /// ⚠️ 依赖 wakelock_plus 插件（pubspec.yaml 添加 wakelock_plus 依赖后生效）
    this.keepScreenOnWhenLocked = true,

    // ═══════════════════════════════════════════════════════════
    // 边距微调类：两套三字段，按 lockToPortrait 模式二选一生效
    // ═══════════════════════════════════════════════════════════

    /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的顶部内边距 (px)
    /// 横屏默认: 4.0（基础默认 6.0，-2.0）
    /// 取值范围: [0.0 ~ 12.0]
    /// 理由: lockToPortrait=false 系统级横屏时状态栏自动隐藏，
    ///       较基础默认进一步收紧，把锁图标/歌曲信息上移到贴近屏幕顶缘，
    ///       消除状态栏隐藏后顶部大片空白；过小会贴近挖孔/圆角
    this.headerTopPaddingWhenStatusBarHidden = 4.0,

    /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的底部内边距 (px)
    /// 横屏默认: 0.0（与基础默认一致）
    /// 取值范围: [0.0 ~ 12.0]
    /// 理由: 横屏高度紧张，Header 与歌词贴近反而显紧凑，不额外撑开
    this.headerBottomPaddingWhenStatusBarHidden = 0.0,

    /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的左右内边距 (px)
    /// 横屏默认: 20.0（与原布局左右边距一致）
    /// 取值范围: [16.0 ~ 32.0]
    /// 理由: 保持与原布局一致不改变现有视觉效果；
    ///       横屏行宽富余，如需 Header 内容更聚拢居中可加大
    this.headerHorizontalPaddingWhenStatusBarHidden = 20.0,

    /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 上 (px)
    /// 横屏默认: 8.0（与竖屏一致）
    /// 取值范围: [0.0 ~ 24.0]
    /// 理由: 仅在手动旋转（90°/180°/270°）时生效，0° 不追加
    this.rotatedExtraPaddingTop = 8.0,

    /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 下 (px)
    /// 横屏默认: 8.0（与竖屏一致）
    /// 取值范围: [0.0 ~ 24.0]
    /// 理由: 同上；如发现旋转后内容底部贴导航手势区再调大
    this.rotatedExtraPaddingBottom = 8.0,

    /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 水平 (px)
    /// 横屏默认: 16.0（竖屏默认 8.0，×2）
    /// 取值范围: [0.0 ~ 24.0]
    /// 理由: 横屏时状态栏/挖孔位于屏幕短边，正好对应内容的左/右边缘，
    ///       且横屏字号更大，内容左右两侧需要留出更多呼吸空间；
    ///       这是三个方向中最需要微调的一个
    this.rotatedExtraPaddingHorizontal = 16.0,

    // ═══════════════════════════════════════════════════════════
    // 多行模式样式（仅 displayMode = multiLine 时生效）：
    // 与竖屏完全独立的一套配置，用于横屏多行滚动列表
    // ═══════════════════════════════════════════════════════════

    /// 多行·选中主歌词字号
    /// 横屏默认: 26.0，取值范围: [16.0 ~ 32.0]
    this.multiLineActivePrimaryFontSize = 26.0,

    /// 多行·选中副歌词字号
    /// 横屏默认: 16.0，取值范围: [12.0 ~ 24.0]
    this.multiLineActiveSecondaryFontSize = 16.0,

    /// 多行·未选中主歌词最小字号
    /// 横屏默认: 15.0，取值范围: [10.0 ~ 18.0]
    this.multiLineInactiveMinPrimaryFontSize = 15.0,

    /// 多行·未选中副歌词最小字号
    /// 横屏默认: 12.0，取值范围: [8.0 ~ 14.0]
    this.multiLineInactiveMinSecondaryFontSize = 12.0,

    /// 多行·未选中行基础不透明度 (0.0 ~ 1.0)
    /// 横屏默认: 0.15
    this.multiLineInactiveBaseOpacity = 0.15,

    /// 多行·不透明度衰减系数（每远离一行减少的透明度）
    /// 横屏默认: 0.03，取值范围: [0.03 ~ 0.20]
    this.multiLineOpacityDecayFactor = 0.03,

    /// 多行·歌词块上下间距 (px)
    /// 横屏默认: 24.0，取值范围: [12.0 ~ 40.0]
    this.multiLineBlockPadding = 24.0,

    /// 多行·当前行焦点位置 (0.0 ~ 1.0，0.5 为正中央)
    /// 横屏默认: 0.5（完全居中）
    /// 取值范围: [0.2 ~ 0.6]
    this.multiLineViewportFocusRatio = 0.5,

    // ═══════════════════════════════════════════════════════════
    // 显隐时长类：横屏控件区 / Header / 歌曲开头展示
    // ═══════════════════════════════════════════════════════════

    /// 💡 横屏控件区（进度条 + 播放控制按钮，由调用方注入）自动隐藏时长 (毫秒)：
    /// 横屏下不管锁没锁都自动隐藏；点击屏幕任意处 / 任何操作显示，
    /// 无操作该时长后隐藏（手指仍按着时不隐藏，抬起后重新计时）；
    /// 显示时点击非控件区域立即隐藏
    /// 横屏默认: 2000
    this.controlsAutoHideMs = 2000,

    /// 💡 横屏 Header（锁/旋转按钮）自动隐藏时长 (毫秒)：
    /// 替换原写死的 1 秒；仅"横屏 + 已锁定"时生效，未锁定常显
    /// 横屏默认: 1000
    this.landscapeHeaderHideMs = 1000,

    /// 💡 歌曲开头 Header 展示时长 (毫秒)：
    /// 每首新歌开始播放时，横屏下强制显示 Header（封面+标题，
    /// 无视 hideSongInfo）；倒计时结束后恢复基础规则
    /// （已锁定 → 隐藏；未锁定 → 常显）
    /// 横屏默认: 5000
    this.songHeaderShowMs = 5000,

    /// 是否隐藏歌曲信息（封面图片 + 标题/歌手文字，即 Header 左半部分）
    /// 横屏默认: true（横屏沉浸式场景默认隐藏，Header 只留旋转/锁定按钮）；
    /// 如需在横屏保留封面/标题/歌手可继承改为 false
    /// 注：歌曲开头强制展示（songHeaderShowMs）期间不受此开关影响
    this.hideSongInfo = true,

    /// 💡 开局长前奏 / 句间超长间隔时插入三点行的时间门槛（方案 D，与竖屏同语义）。
    /// 只看「句开始 → 下一句开始」间隔，不估唱完时间；门槛较高以避免长句误判。
    ///
    /// 横屏默认: Duration(seconds: 15)
    /// 取值建议: [12s ~ 25s]
    this.lyricGapLoadingThreshold = const Duration(seconds: 15),
  });

  /// 横屏歌词渲染模式（单行 / 多行）
  final LandscapeLyricDisplayMode displayMode;

  /// 💡 旋转按钮单击时的旋转方式（仅 lockToPortrait=true 生效）
  final LandscapeRotationMode rotationMode;

  /// 副歌词（第二行，翻译或原文）字号——单行模式下唯一"固定"的字号
  final double activeSecondaryFontSize;

  /// 主歌词自适应字号的最小值（ScreenTextFontSizer 的下限）
  final double minPrimaryFontSize;

  /// 主副歌词之间的垂直间距 (px)
  final double lineSpacing;

  /// 歌词左右两侧的边距 Padding (px)
  final double horizontalPadding;

  /// 选中行（当前播放行）主歌词的透明度 (0.0 ~ 1.0)
  final double activeOpacity;

  /// 选中行（当前播放行）副歌词的透明度 (0.0 ~ 1.0)
  final double activeSecondaryOpacity;

  /// 换行动画持续时长 (毫秒)
  final int animationDurationMs;

  /// 歌词对齐方式
  final TextAlign lyricAlignment;

  /// 歌词原文/译文的显示顺序（横屏独立配置）
  final LyricDisplayOrder displayOrder;

  /// 是否关闭 mesh_gradient 网格渐变背景的动态效果
  final bool disableMeshAnimation;

  /// 是否启用卡拉OK逐字歌词高亮（横屏单行渲染下，仅当前正在播放的行逐字高亮）
  final bool karaokeEnabled;

  /// 卡拉OK逐字歌词"已唱部分"的高亮颜色
  final Color karaokeHighlightColor;

  /// 卡拉OK逐字歌词"已唱部分"的字重
  final FontWeight karaokeHighlightFontWeight;

  /// 译文行是否也启用逐字高亮（译文行需要带逐字时间轴）
  final bool karaokeTranslationEnabled;

  /// 【lockToPortrait=true 专用】手动旋转进入横屏时的歌词位置四向微调
  final LandscapeLyricPosition manualRotationPosition;

  /// 【lockToPortrait=false 专用】系统物理旋转进入横屏时的歌词位置四向微调
  final LandscapeLyricPosition systemRotationPosition;

  /// 💡 横屏锁定后保持屏幕常亮（依赖 wakelock_plus 插件）
  final bool keepScreenOnWhenLocked;

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的顶部内边距 (px)
  final double headerTopPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的底部内边距 (px)
  final double headerBottomPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=false 专用】状态栏隐藏时 Header 的左右内边距 (px)
  final double headerHorizontalPaddingWhenStatusBarHidden;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 上 (px)
  final double rotatedExtraPaddingTop;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 下 (px)
  final double rotatedExtraPaddingBottom;

  /// 【lockToPortrait=true 专用】内部旋转状态下的额外安全区偏移 - 水平 (px)
  final double rotatedExtraPaddingHorizontal;

  /// 多行·选中主歌词字号（仅 displayMode = multiLine 时生效）
  final double multiLineActivePrimaryFontSize;

  /// 多行·选中副歌词字号（仅 displayMode = multiLine 时生效）
  final double multiLineActiveSecondaryFontSize;

  /// 多行·未选中主歌词最小字号（仅 displayMode = multiLine 时生效）
  final double multiLineInactiveMinPrimaryFontSize;

  /// 多行·未选中副歌词最小字号（仅 displayMode = multiLine 时生效）
  final double multiLineInactiveMinSecondaryFontSize;

  /// 多行·未选中行基础不透明度（仅 displayMode = multiLine 时生效）
  final double multiLineInactiveBaseOpacity;

  /// 多行·不透明度衰减系数（仅 displayMode = multiLine 时生效）
  final double multiLineOpacityDecayFactor;

  /// 多行·歌词块上下间距（仅 displayMode = multiLine 时生效）
  final double multiLineBlockPadding;

  /// 多行·当前行焦点位置（仅 displayMode = multiLine 时生效）
  final double multiLineViewportFocusRatio;

  /// 💡 横屏控件区自动隐藏时长 (毫秒)，不管锁没锁都自动隐藏
  final int controlsAutoHideMs;

  /// 💡 横屏 Header（锁/旋转按钮）自动隐藏时长 (毫秒)，仅锁定后生效
  final int landscapeHeaderHideMs;

  /// 💡 歌曲开头 Header（封面+标题）强制展示时长 (毫秒)
  final int songHeaderShowMs;

  /// 是否隐藏歌曲信息（封面图片 + 标题/歌手文字，即 Header 左半部分）
  final bool hideSongInfo;

  /// 💡 句间长间隔 / 开局长前奏时显示三点加载动画的时间门槛（与竖屏同语义）
  final Duration lyricGapLoadingThreshold;
}

enum LyricDisplayOrder {
  originalFirst, // 原文在上，译文在下
  translationFirst, // 译文在上，原文在下
}

/// 💡 横屏歌词渲染模式
enum LandscapeLyricDisplayMode {
  singleLine, // 单行模式：大字体只显示当前播放行
  multiLine, // 多行模式：类似竖屏的滚动列表外观（纯展示：禁止点击与拖动）
}

/// 💡 横屏手动旋转方式（旋转按钮单击时的旋转行为，长按始终复位回 0°）
enum LandscapeRotationMode {
  clockwiseCycle, // 顺时针 90° 循环：0 → 90 → 180 → 270 → 0
  counterClockwiseCycle, // 逆时针 90° 循环：0 → 270 → 180 → 90 → 0
  flip180, // 180° 翻转：0 → 180 → 0（只横竖互换）
  portraitToLandscape90, // 竖屏 ↔ 顺时针 90° 横屏两步往返：0 → 90 → 0（默认）
  portraitToLandscape270, // 竖屏 ↔ 逆时针 90° 横屏两步往返：0 → 270 → 0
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
  /// 💡 是否为「长间隔三点」占位行：解析时写入歌词列表，与原歌词同列展示，
  /// 不替换任何原句；渲染时画三点弹跳而非文本。
  final bool isGapLoading;

  LyricLine({
    required this.time,
    required this.text,
    this.translation,
    this.words,
    this.translationWords,
    this.isGapLoading = false,
  });

  LyricLine copyWith({
    Duration? time,
    String? text,
    String? translation,
    List<LyricWord>? words,
    List<LyricWord>? translationWords,
    bool? isGapLoading,
  }) {
    return LyricLine(
      time: time ?? this.time,
      text: text ?? this.text,
      translation: translation ?? this.translation,
      words: words ?? this.words,
      translationWords: translationWords ?? this.translationWords,
      isGapLoading: isGapLoading ?? this.isGapLoading,
    );
  }
}

/// 💡 开局前奏插入三点的最短门槛：第一句正文开始早于此时长则不加开局三点。
const Duration kLyricGapIntroMin = Duration(seconds: 5);

/// 💡 整理三点占位行：
/// 1. 开局（第一句正文之前）：仅当第一句开始 ≥ [introMin]（默认 5s）；
/// 2. 两句正文之间：仅当下一句开始 − 本句开始 ≥ [interMin]（配置默认 15s）；
///    LRC 空行三点若间隔不够则丢弃；够则保留；无空行则方案 D 在中点补插；
/// 3. 最后一句正文之后：一律不加。
List<LyricLine> insertLyricGapLoadingLines(
  List<LyricLine> source,
  Duration interMin, {
  Duration introMin = kLyricGapIntroMin,
}) {
  if (source.isEmpty) {
    return const [];
  }

  final List<LyricLine> content =
      source.where((l) => !l.isGapLoading).toList(growable: false);
  if (content.isEmpty) {
    return const [];
  }

  final List<LyricLine> result = [];

  // —— 开局：第一句正文开始 ≥ introMin 才保留/插入开局三点 ——
  final Duration firstStart = content.first.time;
  if (firstStart >= introMin) {
    final List<LyricLine> leadingGaps = source
        .takeWhile((l) => l.isGapLoading)
        .where((l) => l.time < firstStart)
        .toList();
    if (leadingGaps.isNotEmpty) {
      result.add(leadingGaps.first);
    } else {
      result.add(
        LyricLine(time: Duration.zero, text: '', isGapLoading: true),
      );
    }
  }

  for (int c = 0; c < content.length; c++) {
    result.add(content[c]);
    if (c >= content.length - 1) {
      // 最后一句之后：不加三点
      break;
    }

    final Duration curStart = content[c].time;
    final Duration nextStart = content[c + 1].time;
    if (nextStart <= curStart) {
      continue;
    }
    final Duration startGap = nextStart - curStart;
    // 句间间隔不足 interMin：不加三点（含 LRC 短空行）
    if (startGap < interMin) {
      continue;
    }

    // 两句正文之间 LRC 已有空行三点：保留时间最早的一条
    final List<LyricLine> betweenGaps = source.where((l) {
      return l.isGapLoading && l.time > curStart && l.time < nextStart;
    }).toList();

    if (betweenGaps.isNotEmpty) {
      result.add(betweenGaps.first);
    } else {
      // 方案 D：无空行标记时在中点补插
      final Duration gapLineTime =
          curStart + Duration(milliseconds: startGap.inMilliseconds ~/ 2);
      result.add(
        LyricLine(time: gapLineTime, text: '', isGapLoading: true),
      );
    }
  }

  return result;
}

/// 💡 字号自适应结果：最终字号 + 该字号下文本是否完整放得下
class FontSizeFit {
  const FontSizeFit({required this.fontSize, required this.fits});

  final double fontSize;
  final bool fits;
}

/// 💡 在矩形内用真实排版二分出最大字号。汉字按「宽 = 字号」再封一顶，避免测窄了画出屏幕。
/// （由 fit_text_sizer 独立工具并入本文件，供横屏单行歌词自适应字号使用；
///   测量与渲染必须用同一个内缩，见 [insetFor]）
class ScreenTextFontSizer {
  const ScreenTextFontSizer({
    this.minFontSize = 8,
    this.maxFontSize = 400,
    this.step = 0.5,
  });

  final double minFontSize;
  final double maxFontSize;
  final double step;

  /// 墨迹会探出 advance，测量和绘制必须用同一个内缩。
  static double insetFor(double fontSize, TextScaler scaler) {
    return math.max(4, scaler.scale(fontSize) * 0.04);
  }

  FontSizeFit fit({
    required String text,
    required Size box,
    required TextStyle style,
    TextScaler textScaler = TextScaler.noScaling,
    TextHeightBehavior? textHeightBehavior,
    Locale? locale,
    TextAlign textAlign = TextAlign.center,
    int? maxLines,
  }) {
    if (box.width <= 0 || box.height <= 0) {
      return FontSizeFit(fontSize: minFontSize, fits: false);
    }

    bool laysOut(double fontSize) {
      final scaler = textScaler;
      final inset = insetFor(fontSize, scaler);
      final maxW = box.width - inset * 2;
      final maxH = box.height - inset * 2;
      if (maxW <= 1 || maxH <= 1) return false;

      // 中文满宽。列×行不够时直接否掉，不能只信 TextPainter（回退字体经常量窄）。
      final scaled = scaler.scale(fontSize);
      final cols = ((maxW - 1) / scaled).floor();
      final rows = ((maxH - 1) / (scaled * 1.45)).floor();
      final count = text.runes.length;
      if (count > 0 && (cols < 1 || rows < 1 || cols * rows < count)) {
        return false;
      }

      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(fontSize: fontSize),
        ),
        textAlign: textAlign,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        textHeightBehavior: textHeightBehavior,
        locale: locale,
        maxLines: maxLines,
      )..layout(maxWidth: maxW);

      var widest = 0.0;
      for (final line in painter.computeLineMetrics()) {
        if (line.width > widest) widest = line.width;
      }
      final ok =
          !painter.didExceedMaxLines &&
          widest <= maxW - 1 &&
          painter.height <= maxH - 1;
      painter.dispose();
      return ok;
    }

    if (text.isEmpty) {
      return FontSizeFit(fontSize: _snapDown(maxFontSize), fits: true);
    }
    if (!laysOut(minFontSize)) {
      return FontSizeFit(fontSize: minFontSize, fits: false);
    }

    final upper = math.min(maxFontSize, math.max(box.width, box.height));
    var low = minFontSize;
    var high = math.max(minFontSize, upper);
    for (var i = 0; i < 24; i++) {
      final mid = (low + high) / 2;
      if (laysOut(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }

    var size = _snapDown(low);
    while (size - step >= minFontSize && !laysOut(size)) {
      size = _snapDown(size - step);
    }
    if (!laysOut(size)) {
      return FontSizeFit(fontSize: minFontSize, fits: false);
    }
    return FontSizeFit(fontSize: size, fits: true);
  }

  double _snapDown(double value) {
    final clamped = value.clamp(minFontSize, maxFontSize).toDouble();
    if (step <= 0) return clamped;
    final steps = ((clamped - minFontSize) / step).floor();
    return minFontSize + steps * step;
  }
}

class LyricsPage extends StatefulWidget {
  final LyricSongInfo? currentSong;
  final Duration position;
  final bool isPlaying;
  final LyricStyleConfig styleConfig;

  /// 💡 横屏专属配置；不传时横屏使用 [LandscapeLyricStyleConfig] 横屏默认配置
  final LandscapeLyricStyleConfig? landscapeStyleConfig;
  final Future<Uint8List?> Function(String songId)? fetchArtworkBytes;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<bool>? onLockChanged;

  /// 💡 横屏底部控件区（进度条 + 播放控制按钮 + 收藏等），由调用方构建注入。
  /// LyricsPage 只负责在横屏时摆放于底部并按 [LandscapeLyricStyleConfig.controlsAutoHideMs]
  /// 自动隐藏，内部不包含任何播放业务逻辑（业务回调由注入的控件自行处理）。
  final Widget? landscapeControls;

  /// 💡 当前生效方向是否横屏的变化通知（每次 build 检测，经 postFrame 回调）。
  /// 调用方可据此做禁用外层 PageView 滑动等业务处理
  final ValueChanged<bool>? onLandscapeChanged;

  const LyricsPage({
    super.key,
    required this.currentSong,
    required this.position,
    required this.isPlaying,
    this.styleConfig = const LyricStyleConfig(),
    this.landscapeStyleConfig, // 💡 新增
    this.fetchArtworkBytes,
    this.onSeek,
    this.onLockChanged,
    this.landscapeControls, // 💡 新增
    this.onLandscapeChanged, // 💡 新增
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
  // 💡 lockToPortrait=false 时：记录"是否已按横屏隐藏状态栏"，
  // 防止 build 每帧重复调用 SystemChrome（状态翻转时才调用一次）
  bool _landscapeStatusBarHidden = false;
  // 💡 状态栏永久防唤出：横屏期间周期重放"隐藏状态栏"命令的定时器。
  // 依靠它而不是监听 insets——下滑唤出状态栏时系统不一定上报 inset 变化，
  // 定时重放才能保证任何情况下唤出后 1 秒内重新隐藏
  Timer? _statusBarKeepHiddenTimer;

  static const Duration _statusBarKeepHiddenInterval = Duration(seconds: 1);

  // 💡 横屏 Header 自动隐藏状态：横屏【锁定后】倒计时自动隐藏（未锁定不隐藏、保持常显），
  // 锁定状态下点击屏幕任意处重新显示（以便解锁）。
  // 倒计时时长取横屏配置 landscapeHeaderHideMs（设置页可调）
  bool _landscapeHeaderVisible = true;
  Timer? _landscapeHeaderHideTimer;
  // 💡 记录上一次 build 时的生效方向，用于检测进入/离开横屏
  // （setState 不会触发 didUpdateWidget，故方向切换的检测放在 build 中）
  bool? _lastLandscapeForHeader;
  // 💡 横屏锁定防熄屏：是否已持有 wakelock_plus 唤醒锁（避免重复开关）
  bool _wakeLockActive = false;

  // 💡 横屏控件区（进度条+播放按钮，由调用方注入）显隐状态：
  // 横屏下永远自动隐藏（不管锁没锁）；【点击非控件区域】在显示/隐藏间切换，
  // 无操作 controlsAutoHideMs 后自动隐藏；进入横屏时默认隐藏；
  // 锁定状态下永不显示
  bool _landscapeControlsVisible = false;
  Timer? _landscapeControlsHideTimer;

  // 💡 活跃手指计数：任何 pointer down +1，up/cancel -1。
  // 用于"倒计时到点时手指还按着则不隐藏"的判断
  int _activePointerCount = 0;

  // 💡 隐藏挂起标记：倒计时到点时仍有手指按着，隐藏操作挂起，
  // 等最后一个手指抬起后重新计时
  bool _controlsHidePending = false;

  // 💡 歌曲开头强制展示 Header 标记：新歌开始播放时置 true（此时封面+标题
  // 无视 hideSongInfo 始终展示），songHeaderShowMs 倒计时结束后置 false，
  // Header 恢复基础显隐规则
  bool _songHeaderForceShow = false;

  // 💡 记录上一次通知给调用方的横屏状态（避免重复回调）
  bool? _lastNotifiedLandscape;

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

    // 💡 lockToPortrait 运行时切换（如设置页改了配置）：
    // true -> false 立即恢复全部方向交还系统，否则之前 initState 施加的
    // 固定会一直残留，"设置成 false 无效"；false -> true 立即补固定
    if (widget.styleConfig.lockToPortrait !=
        oldWidget.styleConfig.lockToPortrait) {
      _lockedOrientation = widget.styleConfig.lockToPortrait;
      if (_lockedOrientation) {
        // 补固定前先把手动旋转归零，避免带着残留角度进入固定模式
        if (_manualQuarterTurns != 0) {
          setState(() {
            _manualQuarterTurns = 0;
          });
        }
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]);
      } else {
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    }

    // 💡 网格动效开关变化（横竖屏配置切换也算）：即时启停动画控制器
    final bool newMeshDisabled = _effectiveOrientation == Orientation.landscape
        ? _effectiveLandscapeConfig.disableMeshAnimation
        : widget.styleConfig.disableMeshAnimation;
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

    // 💡 切歌检测：横屏下每首新歌开始播放时强制显示 Header（封面+标题），
    // 以切歌事件为触发点，与第一句歌词的时间戳无关（开播即唱的歌也能正常展示）
    if (widget.currentSong?.id != oldWidget.currentSong?.id &&
        widget.currentSong?.id != null) {
      _onSongStartHeaderShow();
    }

    // 💡 歌词解析过滤与对齐读的是基础配置（LyricStyleConfig），
    // 横屏配置不再提供这些字段，此处统一与基础配置比对；
    // 句间三点门槛变化时也需重解析，把三点行重新写入列表
    if (widget.currentSong?.id != oldWidget.currentSong?.id ||
        widget.currentSong?.rawLyrics != oldWidget.currentSong?.rawLyrics ||
        widget.styleConfig.filterHeaderMetadata !=
            _appliedStyleConfig?.filterHeaderMetadata ||
        widget.styleConfig.customMetadataKeywords !=
            _appliedStyleConfig?.customMetadataKeywords ||
        widget.styleConfig.lyricAlignment !=
            _appliedStyleConfig?.lyricAlignment ||
        widget.styleConfig.lyricGapLoadingThreshold !=
            _appliedStyleConfig?.lyricGapLoadingThreshold) {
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
    // 💡 取消横屏 Header 自动隐藏的倒计时
    _landscapeHeaderHideTimer?.cancel();
    // 💡 取消横屏控件区自动隐藏的倒计时
    _landscapeControlsHideTimer?.cancel();
    // 💡 取消状态栏永久防唤出的周期定时器
    _statusBarKeepHiddenTimer?.cancel();
    // 💡 退出页面时若仍持有防熄屏唤醒锁则释放
    if (_wakeLockActive) {
      _wakeLockActive = false;
      WakelockPlus.disable();
    }
    _meshAnimationController.dispose();

    // 💡 退出页面时通知调用方横屏状态复位（postFrame 避免 build 期回调）
    final ValueChanged<bool>? onLandscapeChanged = widget.onLandscapeChanged;
    if (onLandscapeChanged != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onLandscapeChanged(false);
      });
    }

    super.dispose();
  }

  // 💡 当前生效的横屏配置：不传时用横屏默认配置
  LandscapeLyricStyleConfig get _effectiveLandscapeConfig {
    return widget.landscapeStyleConfig ?? const LandscapeLyricStyleConfig();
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

  // 💡 横屏 Header 自动隐藏：显示后倒计时隐藏。
  // 仅"横屏 + 已锁定"时真正隐藏——未锁定状态下两个图标常显，不隐藏；
  // 倒计时时长取横屏配置 landscapeHeaderHideMs（设置页可调）
  void _armLandscapeHeaderHide() {
    _landscapeHeaderHideTimer?.cancel();
    _landscapeHeaderHideTimer = Timer(
      Duration(milliseconds: _effectiveLandscapeConfig.landscapeHeaderHideMs),
      () {
        if (!mounted) return;
        if (_effectiveOrientation != Orientation.landscape) return;
        if (!_isLocked) return; // 💡 未锁定：锁/旋转两个图标保持常显
        setState(() {
          _landscapeHeaderVisible = false;
        });
      },
    );
  }

  // 💡 点击屏幕任意处：重新显示横屏 Header，并重新倒计时
  // （歌曲开头强制展示期间由 songHeaderShowMs 倒计时主导，不重置）
  void _revealLandscapeHeader() {
    if (!mounted) return;
    if (!_landscapeHeaderVisible) {
      setState(() {
        _landscapeHeaderVisible = true;
      });
    }
    if (!_songHeaderForceShow) {
      _armLandscapeHeaderHide();
    }
  }

  // 💡 横屏控件区（进度条+播放按钮，由调用方注入）显示：
  // 显示后按 controlsAutoHideMs 倒计时自动隐藏（不管锁没锁）；
  // 倒计时到点时手指仍按着 → 挂起，最后一个手指抬起后重新计时；
  // 锁定状态下永不显示
  void _revealLandscapeControls() {
    if (!mounted) return;
    if (_effectiveOrientation != Orientation.landscape) return;
    if (_isLocked) return; // 💡 锁定状态：控件不出现，也无法点击按钮
    if (!_landscapeControlsVisible) {
      setState(() {
        _landscapeControlsVisible = true;
      });
    }
    _controlsHidePending = false;
    _armLandscapeControlsHide();
  }

  // 💡 横屏控件区隐藏：取消倒计时/挂起状态并立即隐藏
  // （用于点击非控件区域切换隐藏、锁定时清理等场景）
  void _hideLandscapeControls() {
    _landscapeControlsHideTimer?.cancel();
    _controlsHidePending = false;
    if (_landscapeControlsVisible) {
      setState(() {
        _landscapeControlsVisible = false;
      });
    }
  }

  // 💡 横屏控件区切换显隐（点击非控件区域时调用）：
  // 隐藏时点击 → 显示（并重新倒计时）；
  // 显示时点击非控件区域 → 立即隐藏；
  // 锁定状态下不响应（控件本就不出现）
  void _toggleLandscapeControls() {
    if (!mounted) return;
    if (_effectiveOrientation != Orientation.landscape) return;
    if (_isLocked) return;
    if (_landscapeControlsVisible) {
      _hideLandscapeControls();
    } else {
      _revealLandscapeControls();
    }
  }

  // 💡 点击横屏非控件区域：唤出 Header；控件区在显示/隐藏间切换
  void _onLandscapeTap() {
    _revealLandscapeHeader();
    _toggleLandscapeControls();
  }

  void _armLandscapeControlsHide() {
    _landscapeControlsHideTimer?.cancel();
    _landscapeControlsHideTimer = Timer(
      Duration(milliseconds: _effectiveLandscapeConfig.controlsAutoHideMs),
      () {
        if (!mounted) return;
        if (_effectiveOrientation != Orientation.landscape) return;
        // 💡 倒计时到点时仍有手指按着（按按钮/拖进度条/触摸屏幕中）：
        // 不隐藏，标记挂起，等最后一个手指抬起后再重新计时
        if (_activePointerCount > 0) {
          _controlsHidePending = true;
          return;
        }
        setState(() {
          _landscapeControlsVisible = false;
        });
      },
    );
  }

  // 💡 活跃手指计数（down +1）：只用于"按着不隐藏"判断，不触发控件显示
  void _onPointerDown() {
    _activePointerCount++;
  }

  // 💡 活跃手指计数（up/cancel -1）：最后一个手指抬起时，
  // 若隐藏操作被挂起（倒计时到点时手指还按着），重新计隐藏倒计时
  void _onPointerUp() {
    if (_activePointerCount > 0) {
      _activePointerCount--;
    }
    if (_activePointerCount == 0 && _controlsHidePending) {
      _controlsHidePending = false;
      _armLandscapeControlsHide();
    }
  }

  // 💡 歌曲开头 Header 展示：每首新歌开始播放时（以切歌事件为触发点），
  // 横屏下强制显示 Header（此时封面+标题无视 hideSongInfo 始终展示）；
  // songHeaderShowMs 倒计时结束后恢复基础规则：已锁定 → 隐藏，未锁定 → 常显
  void _onSongStartHeaderShow() {
    if (_effectiveOrientation != Orientation.landscape) return;
    _songHeaderForceShow = true;
    if (!_landscapeHeaderVisible) {
      setState(() {
        _landscapeHeaderVisible = true;
      });
    }
    _landscapeHeaderHideTimer?.cancel();
    _landscapeHeaderHideTimer = Timer(
      Duration(milliseconds: _effectiveLandscapeConfig.songHeaderShowMs),
      () {
        if (!mounted) return;
        if (!_songHeaderForceShow) return;
        _songHeaderForceShow = false;
        if (_effectiveOrientation != Orientation.landscape) return;
        if (_isLocked) {
          setState(() {
            _landscapeHeaderVisible = false;
          });
        } else {
          // 💡 未锁定：Header 常显；歌曲信息块恢复受 hideSongInfo 控制
          setState(() {});
        }
      },
    );
  }

  // 💡 旋转按钮单击：按横屏配置的 rotationMode 计算下一个旋转角度
  // （0/1/2/3 对应 0/90/180/270 度；长按复位回 0° 的逻辑不变）
  void _rotateNext() {
    final int next;
    switch (_effectiveLandscapeConfig.rotationMode) {
      case LandscapeRotationMode.clockwiseCycle:
        // 顺时针 90° 循环：0 → 90 → 180 → 270 → 0
        next = (_manualQuarterTurns + 1) % 4;
      case LandscapeRotationMode.counterClockwiseCycle:
        // 逆时针 90° 循环：0 → 270 → 180 → 90 → 0
        next = (_manualQuarterTurns + 3) % 4;
      case LandscapeRotationMode.flip180:
        // 180° 翻转：0 → 180 → 0（只横竖互换）
        next = (_manualQuarterTurns + 2) % 4;
      case LandscapeRotationMode.portraitToLandscape90:
        // 竖屏 ↔ 90° 横屏两步往返：0 → 90 → 0
        next = _manualQuarterTurns == 1 ? 0 : 1;
      case LandscapeRotationMode.portraitToLandscape270:
        // 竖屏 ↔ 270° 横屏两步往返：0 → 270 → 0
        next = _manualQuarterTurns == 3 ? 0 : 3;
    }
    setState(() {
      _manualQuarterTurns = next;
    });
    _applySystemUiMode();
  }

  // 💡 横屏锁定防熄屏：锁定且当前为横屏时持有唤醒锁保持屏幕常亮，
  // 解锁/回竖屏/退出页面时释放（依赖 wakelock_plus 插件）
  void _updateWakeLock() {
    final bool shouldStayAwake =
        _effectiveLandscapeConfig.keepScreenOnWhenLocked &&
        _isLocked &&
        _effectiveOrientation == Orientation.landscape;
    if (shouldStayAwake && !_wakeLockActive) {
      _wakeLockActive = true;
      WakelockPlus.enable();
    } else if (!shouldStayAwake && _wakeLockActive) {
      _wakeLockActive = false;
      WakelockPlus.disable();
    }
  }

  // 💡 方式B：按内部旋转角度手动计算内容安全区（替代 SafeArea）。
  // MediaQuery.padding 报告的是"界面坐标系"（本 App 固定为竖屏）下的系统安全区；
  // 内容经 RotatedBox 旋转后，需把四条边的 inset 按旋转角度逻辑旋转到内容坐标系：
  //   顺时针 90°：界面顶 -> 内容左、界面右 -> 内容上、界面底 -> 内容右、界面左 -> 内容底
  //   180°：      界面顶 -> 内容底、界面右 -> 内容左、界面底 -> 内容上、界面左 -> 内容右
  //   顺时针 270°：界面顶 -> 内容右、界面右 -> 内容底、界面底 -> 内容左、界面左 -> 内容上
  // 每次 build 都会随旋转角度重新计算；系统安全区变化（如来电状态栏）也会触发重建自动重算。
  // 内部旋转状态下会额外追加当前生效配置中的上/下/水平三个偏移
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

    // 💡 内部旋转状态下追加配置的额外安全区偏移（横屏读横屏配置的默认值）：
    // 上/下/水平三个方向分别控制
    if (t != 0) {
      final bool isLandscape = _effectiveOrientation == Orientation.landscape;
      final double extraTop = isLandscape
          ? _effectiveLandscapeConfig.rotatedExtraPaddingTop
          : widget.styleConfig.rotatedExtraPaddingTop;
      final double extraBottom = isLandscape
          ? _effectiveLandscapeConfig.rotatedExtraPaddingBottom
          : widget.styleConfig.rotatedExtraPaddingBottom;
      final double extraHorizontal = isLandscape
          ? _effectiveLandscapeConfig.rotatedExtraPaddingHorizontal
          : widget.styleConfig.rotatedExtraPaddingHorizontal;
      result =
          result +
          EdgeInsets.only(
            left: extraHorizontal,
            right: extraHorizontal,
            top: extraTop,
            bottom: extraBottom,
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
      _appliedStyleConfig = widget.styleConfig;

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

          // 💡 空文本时间戳（如 [00:29.84]）：LRC 里常见的间奏/留白标记，
          // 解析为三点占位行；不走元数据过滤（空串在 15s 内会被当成片头丢掉）
          if (mainText.isEmpty && (transText == null || transText.isEmpty)) {
            if (!lyricMap.containsKey(time)) {
              lyricMap[time] = LyricLine(
                time: time,
                text: '',
                isGapLoading: true,
              );
            }
            continue;
          }

          if (_isHeaderMetadataLine(mainText, time)) {
            continue;
          }

          if (lyricMap.containsKey(time)) {
            final existing = lyricMap[time]!;
            // 💡 同时间点已是三点占位时，有正文则升级为真正歌词行
            if (existing.isGapLoading) {
              lyricMap[time] = LyricLine(
                time: time,
                text: mainText,
                translation: transText,
              );
            } else {
              lyricMap[time] = existing.copyWith(translation: mainText);
            }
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

    // 💡 长间隔三点行写入歌词列表（与原句同列，解析时即存在，不动态插在两句中间）
    final List<LyricLine> withGaps = insertLyricGapLoadingLines(
      parsedLines,
      widget.styleConfig.lyricGapLoadingThreshold,
    );

    setState(() {
      _lyricLines = withGaps;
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

    // 💡 当前生效方向：横屏走重构后的单行/多行歌词视图，竖屏沿用原有滚动列表
    final bool isLandscape = _effectiveOrientation == Orientation.landscape;

    // 💡 横屏 Header 显隐管理：进入横屏→显示；横屏下锁定后倒计时自动隐藏
    // （未锁定不隐藏、保持常显）；回竖屏→取消倒计时并恢复常显。
    // 注意：setState 不触发 didUpdateWidget，方向切换的检测放在 build 中进行
    if (isLandscape != _lastLandscapeForHeader) {
      _lastLandscapeForHeader = isLandscape;
      if (isLandscape) {
        _landscapeHeaderVisible = true;
        _armLandscapeHeaderHide();
        // 💡 控件区进入横屏时默认隐藏，等待用户点击屏幕后显示
      } else {
        _landscapeHeaderHideTimer?.cancel();
        _landscapeHeaderVisible = true;
        // 💡 回竖屏：歌曲开头强制展示结束，控件区恢复默认隐藏并取消倒计时/挂起
        _songHeaderForceShow = false;
        _landscapeControlsHideTimer?.cancel();
        _landscapeControlsVisible = false;
        _controlsHidePending = false;
      }
    }

    // 💡 通知调用方当前生效方向是否横屏（postFrame 回调，避免 build 期间
    // 触发父级 setState；调用方据此禁用外层 PageView 滑动等业务处理）
    if (isLandscape != _lastNotifiedLandscape) {
      _lastNotifiedLandscape = isLandscape;
      final bool landscape = isLandscape;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onLandscapeChanged?.call(landscape);
      });
    }

    // 💡 方式B：手动计算当前旋转角度下内容应有的安全区内边距（每次 build 重新计算）
    final EdgeInsets contentPadding = _computeContentPadding(
      _manualQuarterTurns,
    );

    // 💡 lockToPortrait=false 专属：系统级旋转进入横屏时自动隐藏状态栏，
    // 回竖屏时恢复 edgeToEdge。带状态守卫，只在横/竖状态翻转时调用一次 SystemChrome；
    // 与 lockToPortrait=true 的按钮旋转逻辑（_applySystemUiMode）完全独立、互不影响
    if (!widget.styleConfig.lockToPortrait) {
      final bool isLandscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
      if (isLandscape != _landscapeStatusBarHidden) {
        _landscapeStatusBarHidden = isLandscape;
        if (isLandscape) {
          SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: const [SystemUiOverlay.bottom],
          );
        } else {
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        }
      }
    }

    // 💡 状态栏永久防唤出：横屏（系统横屏 或 手动旋转 90°/180°/270°）期间启动
    // 定时器，每 1 秒重放一次"隐藏状态栏"命令。用户从顶部下滑唤出的状态栏
    // 会在 1 秒内重新隐藏；不再依赖 padding.top 检测（下滑唤出时很多机型
    // 不上报 inset 变化，且一次性重放容易错过时序），定时重放对任何机型都稳定
    final bool expectStatusBarHidden =
        (!widget.styleConfig.lockToPortrait &&
            MediaQuery.of(context).orientation == Orientation.landscape) ||
        (widget.styleConfig.lockToPortrait && _manualQuarterTurns % 4 != 0);
    if (expectStatusBarHidden) {
      if (_statusBarKeepHiddenTimer == null) {
        // 进入横屏：立即隐藏一次，并启动周期重放
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: const [SystemUiOverlay.bottom],
        );
        _statusBarKeepHiddenTimer = Timer.periodic(
          _statusBarKeepHiddenInterval,
          (_) {
            if (!mounted) return;
            SystemChrome.setEnabledSystemUIMode(
              SystemUiMode.manual,
              overlays: const [SystemUiOverlay.bottom],
            );
          },
        );
      }
    } else if (_statusBarKeepHiddenTimer != null) {
      _statusBarKeepHiddenTimer!.cancel();
      _statusBarKeepHiddenTimer = null;
    }

    Widget body = Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        // 💡 活跃手指计数：捕获页面内任意指针按下/抬起（含按钮点击、
        // 进度条拖动），用于"倒计时到点时手指还按着则不隐藏"的判断；
        // Listener 不参与手势竞争，不影响子组件手势；控件显隐由
        // 点击手势切换（见下方 GestureDetector onTap）
        onPointerDown: (_) => _onPointerDown(),
        onPointerUp: (_) => _onPointerUp(),
        onPointerCancel: (_) => _onPointerUp(),
        child: Stack(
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
              child: isLandscape
                  ? Stack(
                      children: [
                        // 💡 横屏歌词层：占满安全区内全屏，四向微调内缩后歌词在其中居中。
                        // 点击非控件区域：唤出 Header；控件区在显示/隐藏间切换
                        // （点击手势会透传到这里：单行视图 onTap 回调 /
                        // 多行纯展示模式不消费手势）
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _onLandscapeTap,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                return Padding(
                                  padding: _landscapeLyricPositionInsets(
                                    constraints.biggest,
                                  ),
                                  child: _buildLyricArea(isLandscape: true),
                                );
                              },
                            ),
                          ),
                        ),
                        // 💡 横屏 Header 浮动在歌词层上方；横屏锁定后（或锁定状态点击屏幕后）
                        // 按 landscapeHeaderHideMs 自动整体隐藏；未锁定时常显
                        if (_landscapeHeaderVisible)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: _buildHeader(widget.currentSong),
                          ),
                        // 💡 横屏控件区（进度条 + 播放控制 + 收藏，由调用方注入）：
                        // 横屏下永远自动隐藏（不管锁没锁）；点击非控件区域切换显隐，
                        // 无操作 controlsAutoHideMs 后自动隐藏；锁定状态下不出现；
                        // 点击控件上的按钮不会触发展开/收起（手势由按钮消费）
                        if (widget.landscapeControls != null &&
                            _landscapeControlsVisible)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: widget.landscapeControls!,
                          ),
                      ],
                    )
                  : Column(
                      children: [
                        _buildHeader(widget.currentSong),
                        Expanded(child: _buildLyricArea(isLandscape: false)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );

    // 💡 App 内部旋转：通过 RotatedBox 旋转渲染（每次点击 +90°，0→90→180→270→0 循环）
    final int turns = _manualQuarterTurns % 4;
    if (turns != 0) {
      final Size screenSize = MediaQuery.of(context).size;
      final bool swapDimensions = turns % 2 == 1; // 90°/270° 需要互换宽高
      // 返回转场时 size 可能非有限，避免 SizedBox/Stack 收到 NaN 高度。
      final double w = screenSize.width;
      final double h = screenSize.height;
      final double boxW =
          (swapDimensions ? h : w).isFinite && (swapDimensions ? h : w) > 0
              ? (swapDimensions ? h : w)
              : 1.0;
      final double boxH =
          (swapDimensions ? w : h).isFinite && (swapDimensions ? w : h) > 0
              ? (swapDimensions ? w : h)
              : 1.0;
      body = RotatedBox(
        quarterTurns: turns,
        child: SizedBox(
          width: boxW,
          height: boxH,
          child: body,
        ),
      );
    }

    // 💡 横屏锁定防熄屏状态同步（幂等：仅在"应持有/应释放"状态翻转时调用插件）
    _updateWakeLock();

    return PopScope(
      canPop: !_isLocked,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
      },
      child: body,
    );
  }

  // 💡 歌词区域（加载中 / 暂无歌词 / 横屏单行视图 / 横屏多行纯展示列表 / 竖屏滚动列表），横竖屏共用
  Widget _buildLyricArea({required bool isLandscape}) {
    if (_isLoadingLyrics) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }
    if (_lyricLines.isEmpty) {
      return const Center(
        child: Text(
          "暂无歌词",
          style: TextStyle(color: Colors.white54, fontSize: 16),
        ),
      );
    }
    if (isLandscape) {
      final LandscapeLyricStyleConfig landscapeConfig =
          _effectiveLandscapeConfig;

      // 💡 横屏多行模式：用横屏配置里独立的多行样式字段组装 LyricStyleConfig，
      // 复用竖屏的 CanvasLyricView 渲染滚动列表外观；但为【纯展示】——
      // isLocked = true 禁止点击与拖动（点击手势透传给上层用于唤出/收起控件区），
      // 歌词只随播放进度自动滚动跟随当前行；
      // 样式（选中/未选中字号、透明度、块间距、焦点位置等）与竖屏完全独立配置
      if (landscapeConfig.displayMode == LandscapeLyricDisplayMode.multiLine) {
        final LyricStyleConfig multiLineStyle = LyricStyleConfig(
          activePrimaryFontSize: landscapeConfig.multiLineActivePrimaryFontSize,
          activeSecondaryFontSize:
              landscapeConfig.multiLineActiveSecondaryFontSize,
          inactiveMinPrimaryFontSize:
              landscapeConfig.multiLineInactiveMinPrimaryFontSize,
          inactiveMinSecondaryFontSize:
              landscapeConfig.multiLineInactiveMinSecondaryFontSize,
          lineSpacing: landscapeConfig.lineSpacing,
          blockPadding: landscapeConfig.multiLineBlockPadding,
          horizontalPadding: landscapeConfig.horizontalPadding,
          activeOpacity: landscapeConfig.activeOpacity,
          activeSecondaryOpacity: landscapeConfig.activeSecondaryOpacity,
          inactiveBaseOpacity: landscapeConfig.multiLineInactiveBaseOpacity,
          opacityDecayFactor: landscapeConfig.multiLineOpacityDecayFactor,
          animationDurationMs: landscapeConfig.animationDurationMs,
          viewportFocusRatio: landscapeConfig.multiLineViewportFocusRatio,
          filterHeaderMetadata: widget.styleConfig.filterHeaderMetadata,
          customMetadataKeywords: widget.styleConfig.customMetadataKeywords,
          lyricAlignment: landscapeConfig.lyricAlignment,
          displayOrder: landscapeConfig.displayOrder,
          karaokeEnabled: landscapeConfig.karaokeEnabled,
          karaokeHighlightColor: landscapeConfig.karaokeHighlightColor,
          karaokeHighlightFontWeight:
              landscapeConfig.karaokeHighlightFontWeight,
          karaokeTranslationEnabled: landscapeConfig.karaokeTranslationEnabled,
          lyricGapLoadingThreshold: landscapeConfig.lyricGapLoadingThreshold,
        );

        return CanvasLyricView(
          lyricLines: _lyricLines,
          currentIndex: _currentLyricIndex,
          isLocked: true, // 💡 横屏多行纯展示：禁止点击与拖动
          displayOrder: landscapeConfig.displayOrder,
          styleConfig: multiLineStyle,
          position: widget.position, // 💡 播放进度（卡拉OK逐字高亮）
          onLyricTap: (time) {
            widget.onSeek?.call(time);
          },
        );
      }

      // 💡 横屏单行模式：只渲染当前播放行（新行从底部滑入）；支持卡拉OK逐字；
      // 点击不触发 Seek，用于唤出/收起 Header 与控件区
      return LandscapeLyricView(
        lyricLines: _lyricLines,
        currentIndex: _currentLyricIndex,
        displayOrder: landscapeConfig.displayOrder,
        styleConfig: landscapeConfig,
        position: widget.position, // 💡 播放进度（卡拉OK逐字高亮）
        onTap: _onLandscapeTap, // 💡 点击非控件区域：唤出 Header、切换控件区显隐
      );
    }
    return CanvasLyricView(
      lyricLines: _lyricLines,
      currentIndex: _currentLyricIndex,
      isLocked: _isLocked,
      displayOrder: widget.styleConfig.displayOrder,
      styleConfig: widget.styleConfig,
      position: widget.position, // 💡 传入播放进度，用于卡拉OK逐字高亮
      onLyricTap: (time) {
        widget.onSeek?.call(time);
      },
    );
  }

  // 💡 横屏歌词位置微调：按 lockToPortrait 两种模式各选一套四向内缩参数
  // （lockToPortrait=true 用 manualRotationPosition，false 用 systemRotationPosition），
  // 歌词在"扣除内缩后的剩余盒子"内居中；内缩之和超过可用尺寸时按比例收敛，
  // 保证歌词始终可见。调试范围覆盖整个屏幕（安全区内）。
  EdgeInsets _landscapeLyricPositionInsets(Size area) {
    final LandscapeLyricPosition p = widget.styleConfig.lockToPortrait
        ? _effectiveLandscapeConfig.manualRotationPosition
        : _effectiveLandscapeConfig.systemRotationPosition;
    double left = p.left;
    double top = p.top;
    double right = p.right;
    double bottom = p.bottom;
    if (left + right > area.width - 8 && left + right > 0) {
      final double f = (area.width - 8) / (left + right);
      left *= f;
      right *= f;
    }
    if (top + bottom > area.height - 8 && top + bottom > 0) {
      final double f = (area.height - 8) / (top + bottom);
      top *= f;
      bottom *= f;
    }
    return EdgeInsets.only(left: left, top: top, right: right, bottom: bottom);
  }

  Widget _buildHeader(LyricSongInfo? song) {
    // 💡 按当前生效方向读取配置：横屏/竖屏可独立控制是否隐藏歌曲信息、Header 边距等
    final bool isLandscape = _effectiveOrientation == Orientation.landscape;
    final LandscapeLyricStyleConfig landscapeConfig = _effectiveLandscapeConfig;
    // 💡 歌曲开头强制展示期间无视 hideSongInfo（封面+标题始终展示）；
    // 其余横屏状态仍受 hideSongInfo 控制；竖屏沿用基础配置
    final bool hideSongInfo = isLandscape
        ? (landscapeConfig.hideSongInfo && !_songHeaderForceShow)
        : widget.styleConfig.hideSongInfo;

    // 💡 lockToPortrait=false 且横屏：状态栏已被 build 中的逻辑自动隐藏，
    // Header 改用配置的三个边距值（默认整体收紧），消除状态栏隐藏后的顶部空白；
    // 其他情况沿用原有布局：顶 12.0 / 底 0.0 / 左右 20.0
    final bool statusBarHidden =
        !widget.styleConfig.lockToPortrait &&
        MediaQuery.of(context).orientation == Orientation.landscape;
    final double headerTop = statusBarHidden
        ? (isLandscape
              ? landscapeConfig.headerTopPaddingWhenStatusBarHidden
              : widget.styleConfig.headerTopPaddingWhenStatusBarHidden)
        : 12.0;
    final double headerBottom = statusBarHidden
        ? (isLandscape
              ? landscapeConfig.headerBottomPaddingWhenStatusBarHidden
              : widget.styleConfig.headerBottomPaddingWhenStatusBarHidden)
        : 0.0;
    final double headerHorizontal = statusBarHidden
        ? (isLandscape
              ? landscapeConfig.headerHorizontalPaddingWhenStatusBarHidden
              : widget.styleConfig.headerHorizontalPaddingWhenStatusBarHidden)
        : 20.0;

    return Padding(
      padding: EdgeInsets.only(
        left: headerHorizontal,
        right: headerHorizontal,
        top: headerTop,
        bottom: headerBottom,
      ),
      child: Row(
        children: [
          // 💡 歌曲信息（封面 + 标题/歌手）：受 hideSongInfo 控制
          if (!hideSongInfo) ...[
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
            // 保证右侧按钮位置不随隐藏而移动
            const SizedBox(width: 44 + 12),
            const Expanded(child: SizedBox.shrink()),
          ],

          // 💡 手动旋转按钮：仅 lockToPortrait=true（固定竖屏）且页面未锁定时显示；
          // lockToPortrait=false 时隐藏（方向交由系统物理旋转控制）；
          // 单击按横屏配置的 rotationMode 旋转（0→90→180→270→0 循环 或 两步往返）；
          // 长按：两步往返模式（竖屏&90°/270°横屏）在 90° 与 270° 之间对翻
          // （竖屏-》90°-》长按-》270°-》长按-》90°…）；
          // 循环/翻转模式长按复位回到 0°（竖屏）
          if (widget.styleConfig.lockToPortrait && !_isLocked)
            GestureDetector(
              onLongPress: () {
                final int next;
                switch (_effectiveLandscapeConfig.rotationMode) {
                  case LandscapeRotationMode.portraitToLandscape90:
                  case LandscapeRotationMode.portraitToLandscape270:
                    // 💡 两步往返模式：长按不在回竖屏，改为在 90° 与 270°
                    // 横屏之间对翻（当前 90° → 270°；否则 → 90°）
                    next = _manualQuarterTurns == 1 ? 3 : 1;
                  case LandscapeRotationMode.clockwiseCycle:
                  case LandscapeRotationMode.counterClockwiseCycle:
                  case LandscapeRotationMode.flip180:
                    // 💡 循环/翻转模式：长按保持原有行为——复位回 0°（竖屏）
                    next = 0;
                }
                if (next == _manualQuarterTurns) return;
                setState(() {
                  _manualQuarterTurns = next;
                });
                _applySystemUiMode();
              },
              child: IconButton(
                icon: const Icon(
                  Icons.screen_rotation,
                  color: Colors.white54,
                  size: 22,
                ),
                onPressed: _rotateNext,
              ),
            ),

          IconButton(
            icon: Icon(
              _isLocked ? Icons.lock : Icons.lock_open,
              color: _isLocked ? Colors.white : Colors.white54,
              size: 22,
            ),
            onPressed: () {
              final bool nowLocked = !_isLocked;
              setState(() {
                _isLocked = nowLocked;
                // 💡 手动切换锁定后，歌曲开头强制展示结束，Header 回归基础显隐规则
                _songHeaderForceShow = false;
                if (!nowLocked) {
                  // 💡 解锁：横屏 Header 恢复常显（配合下方取消隐藏倒计时）
                  _landscapeHeaderVisible = true;
                } else {
                  // 💡 锁定瞬间：控件区立即隐藏并清理挂起状态（锁定后控件永不出现）
                  _landscapeControlsVisible = false;
                  _controlsHidePending = false;
                }
              });
              widget.onLockChanged?.call(nowLocked);
              if (nowLocked) {
                // 💡 横屏下锁定后：Header（锁/旋转两个图标）按 landscapeHeaderHideMs
                // 自动隐藏；未锁定状态下不隐藏，保持常显
                _armLandscapeHeaderHide();
                _landscapeControlsHideTimer?.cancel();
              } else {
                _landscapeHeaderHideTimer?.cancel();
              }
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
    with TickerProviderStateMixin {
  final List<double> _lineHeights = [];
  final List<double> _lineOffsets = [];
  double _totalContentHeight = 0.0;

  late AnimationController _scrollController;
  Animation<double>? _scrollAnimation;
  double _currentOffsetY = 0.0;

  // 💡 三点占位行弹跳相位（当前行是 isGapLoading 时循环）
  late AnimationController _gapDotController;

  bool _isUserDragging = false;
  Timer? _resumeTimer;

  Size? _lastMeasuredSize; // 💡 最近一次测量时的布局尺寸（用于检测宽高变化后重新测量）

  bool get _currentIsGapLoading {
    final int i = widget.currentIndex;
    return i >= 0 &&
        i < widget.lyricLines.length &&
        widget.lyricLines[i].isGapLoading;
  }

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
    _gapDotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (_currentIsGapLoading) {
      _gapDotController.repeat();
    }
  }

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _scrollController.dispose();
    _gapDotController.dispose();
    super.dispose();
  }

  void _syncGapDotAnimation() {
    if (_currentIsGapLoading) {
      if (!_gapDotController.isAnimating) {
        _gapDotController.repeat();
      }
    } else {
      if (_gapDotController.isAnimating) {
        _gapDotController.stop();
        _gapDotController.value = 0;
      }
    }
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
      _syncGapDotAnimation();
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

    // 💡 三点占位行高度：按选中主字号一行 + blockPadding（列表内固定存在）
    final double gapLineHeight =
        widget.styleConfig.activePrimaryFontSize * 1.25 +
        widget.styleConfig.blockPadding;

    for (final line in widget.lyricLines) {
      double itemHeight = 0;

      if (line.isGapLoading) {
        itemHeight = gapLineHeight;
      } else {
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
      }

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
        // 💡 三点占位行不触发 seek
        if (i < widget.lyricLines.length &&
            widget.lyricLines[i].isGapLoading) {
          break;
        }
        if (i < widget.lyricLines.length) {
          widget.onLyricTap!(widget.lyricLines[i].time);
        }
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
      // 💡 锁定（或无回调）时不注册点按识别器：点击手势直接透传给上层
      // （横屏多行纯展示模式下，由上层接收点击以唤出/收起 Header/控件区）；
      // 未锁定时点击仍由本视图消费，用于点击歌词行跳转
      onTapUp: (widget.isLocked || widget.onLyricTap == null)
          ? null
          : _handleTapUp,
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _gapDotController,
        builder: (context, _) {
          return CustomPaint(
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
              gapDotPhase: _gapDotController.value,
            ),
          );
        },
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
  /// 💡 三点占位行动画相位 0.0~1.0（当前行为 isGapLoading 时使用）
  final double gapDotPhase;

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
    this.gapDotPhase = 0.0,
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
      if (i >= lineOffsets.length || i >= lineHeights.length) break;
      final lineY = lineOffsets[i];
      final lineHeight = lineHeights[i];

      if (lineY + lineHeight < offsetY || lineY > offsetY + size.height) {
        continue;
      }

      final line = lyricLines[i];
      final isSelected = i == currentIndex;
      final isIntroStage = currentIndex == -1;

      // 💡 三点占位行：列表内固定存在的一行，画弹跳点（选中用满透明度，非选中淡一些）
      if (line.isGapLoading) {
        final double opacity = isSelected
            ? styleConfig.activeOpacity
            : math.max(0.08, styleConfig.inactiveBaseOpacity);
        _paintGapLoadingDots(
          canvas: canvas,
          centerY: lineY + lineHeight / 2,
          canvasWidth: size.width,
          fontSize: isSelected
              ? styleConfig.activePrimaryFontSize
              : styleConfig.inactiveMinPrimaryFontSize,
          opacity: opacity,
          phase: isSelected ? gapDotPhase : 0.35,
        );
        continue;
      }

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

      // 💡 卡拉OK逐字：顶/底行时间轴按"顶行实际显示的文本"选择（声明在分支外供两行共用）——
      // ① 原文在上 → 顶行是原文，用原文逐字（words）；
      // ② 译文在上且该行有译文 → 顶行是译文，用译文逐字（translationWords，
      //    受 karaokeTranslationEnabled 控制），否则错用原文时间轴会导致
      //    "顶行画出原文、与底行原文重复"（上下都显示原文）；
      // ③ 译文在上但该行【无译文】→ 顶行回退显示原文，仍用原文逐字（words），
      //    否则无译文的歌曲逐字高亮会整体失效
      final bool lineHasTranslation =
          line.translation != null && line.translation!.isNotEmpty;
      final bool topIsOriginal = isOriginalFirst || !lineHasTranslation;

      if (topText != null && topText.isNotEmpty) {
        final List<LyricWord>? karaokeWords = styleConfig.karaokeEnabled
            ? (topIsOriginal
                  ? line.words
                  : (styleConfig.karaokeTranslationEnabled
                        ? line.translationWords
                        : null))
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
        // 💡 底行逐字时间轴与顶行互补：顶行是原文时底行是译文
        // （受 karaokeTranslationEnabled 控制，沿用原规则）；
        // 顶行是译文（译文在上）时底行是原文，直接用原文逐字。
        // 注意：无译文时 bottomText 为 null，不会进入本分支
        final List<LyricWord>? karaokeBottomWords = styleConfig.karaokeEnabled
            ? (topIsOriginal
                  ? (styleConfig.karaokeTranslationEnabled
                        ? line.translationWords
                        : null)
                  : line.words)
            : null;

        // 💡 译文行同样：仅当前正在播放时逐字高亮，已播完则按普通样式绘制
        final bool isBottomLinePlaying =
            karaokeBottomWords != null &&
            karaokeBottomWords.isNotEmpty &&
            currentPosition >= line.time &&
            currentPosition < _karaokeLineEnd(karaokeBottomWords, nextLineTime);

        if (isBottomLinePlaying) {
          _paintKaraokeText(
            canvas: canvas,
            words: karaokeBottomWords,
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

    final highlightTp = buildPainter(highlightStyle);

    // 💡 多行换行处理：已唱宽度（按字测量累积）先换算成 0~1 比例，
    // 再映射到实际排版的每一行——前面的行整行填满，正在唱的行按剩余量
    // 从左向右部分填充，后面的行不填；不能用整段宽度做整高度的竖向裁剪，
    // 否则多行换行时会一起高亮所有行的左侧（与横屏同一套修复）
    double wordTotalWidth = 0;
    for (final LyricWord w in words) {
      wordTotalWidth += _measureTextWidth(w.text, baseStyle);
    }
    final metrics = baseTp.computeLineMetrics();
    double totalLineWidth = 0;
    for (final m in metrics) {
      totalLineWidth += m.width;
    }
    if (wordTotalWidth > 0 && totalLineWidth > 0) {
      final double sungFraction = (highlightX / wordTotalWidth).clamp(0.0, 1.0);
      final double target = sungFraction * totalLineWidth;

      final double alignFactor = styleConfig.lyricAlignment == TextAlign.center
          ? 0.5
          : (styleConfig.lyricAlignment == TextAlign.right ? 1.0 : 0.0);

      double consumed = 0;
      double yOff = 0;
      for (final m in metrics) {
        final double fill = (target - consumed).clamp(0.0, m.width);
        if (fill > 0) {
          final double lineX = drawX + (baseTp.width - m.width) * alignFactor;
          canvas.save();
          canvas.clipRect(
            Rect.fromLTRB(
              lineX,
              drawY + yOff - 1,
              lineX + fill,
              drawY + yOff + m.height + 1,
            ),
          );
          highlightTp.paint(canvas, Offset(drawX, drawY));
          canvas.restore();
        }
        consumed += m.width;
        yOff += m.height;
      }
    }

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

  /// 💡 在焦点行中心绘制三点弹跳（与 KohaneLoading 同相位逻辑，颜色跟选中歌词）
  void _paintGapLoadingDots({
    required Canvas canvas,
    required double centerY,
    required double canvasWidth,
    required double fontSize,
    required double opacity,
    required double phase,
  }) {
    final double dotSize = (fontSize * 0.28).clamp(6.0, 14.0);
    final double spacing = dotSize * 0.9;
    final double totalWidth = dotSize * 3 + spacing * 2;
    final double startX = (canvasWidth - totalWidth) / 2;
    final Paint paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 3; i++) {
      final double t = (phase + i / 3.0) % 1.0;
      final double wave = t < 0.5 ? (t * 2) : (2 - t * 2);
      final double scale = 0.65 + 0.35 * wave;
      final double dotOpacity = (0.35 + 0.65 * wave) * opacity;
      final double cx = startX + i * (dotSize + spacing) + dotSize / 2;
      final double cy = centerY - 4 * wave;
      paint.color = Colors.white.withOpacity(dotOpacity.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(cx, cy), (dotSize / 2) * scale, paint);
    }
  }

  @override
  bool shouldRepaint(covariant LyricPainter oldDelegate) {
    return oldDelegate.currentIndex != currentIndex ||
        oldDelegate.offsetY != offsetY ||
        oldDelegate.displayOrder != displayOrder ||
        oldDelegate.styleConfig != styleConfig ||
        oldDelegate.lyricLines != lyricLines ||
        oldDelegate.isUserDragging != isUserDragging ||
        oldDelegate.currentPosition != currentPosition || // 💡 播放进度变化需重绘
        oldDelegate.gapDotPhase != gapDotPhase;
  }
}

/// 💡 横屏歌词视图：只渲染"当前播放行"的单行歌词视图（横屏重构版）。
///
/// 与竖屏 CanvasLyricView（整列滚动列表）不同，本视图：
/// 1. 只渲染当前播放的一行，其余行【完全不创建、不渲染】（退场中的上一行
///    仅在换行动画期间短暂存在，动画结束立即从树上移除）；
/// 2. 无副歌词：主歌词用 ScreenTextFontSizer 在整块可用区域内自适应字号，直接渲染；
///    有副歌词：副歌词按配置固定字号（activeSecondaryFontSize），
///    剩余空间全部留给主歌词继续自适应；
/// 3. 播放到下一句时：新行从底部滑入、旧行向上滑出淡出（与竖屏滚动一致的
///    "上移"观感），动画时长取横屏配置的 animationDurationMs；
/// 4. 支持卡拉OK逐字高亮：按"顶行实际显示的文本"选时间轴
///    （译文在上且无译文时顶行回退原文、仍用原文逐字），
///    仅正在播放的行高亮，与竖屏同一套规则；
/// 5. 横屏纯展示：点击【不】触发 Seek，点击屏幕由上层用于重新显示 Header/控件区。
class LandscapeLyricView extends StatefulWidget {
  final List<LyricLine> lyricLines;
  final int currentIndex;
  final LyricDisplayOrder displayOrder;
  final LandscapeLyricStyleConfig styleConfig;
  final Duration position; // 💡 当前播放进度（卡拉OK逐字高亮用）
  final VoidCallback? onTap; // 💡 点击屏幕（上层用于重新显示横屏 Header/控件区；横屏不触发 Seek）

  const LandscapeLyricView({
    super.key,
    required this.lyricLines,
    required this.currentIndex,
    required this.styleConfig,
    required this.position,
    this.displayOrder = LyricDisplayOrder.translationFirst,
    this.onTap,
  });

  @override
  State<LandscapeLyricView> createState() => _LandscapeLyricViewState();
}

class _LandscapeLyricViewState extends State<LandscapeLyricView>
    with SingleTickerProviderStateMixin {
  // 💡 正在进场（当前应显示）的行下标；-1 表示当前无播放行（前奏/间奏/进度回退），整屏留空
  int _incomingIndex = -1;
  // 💡 正在退场（上一行）的行下标；动画播完后从树上移除，不再渲染
  int _outgoingIndex = -1;

  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.styleConfig.animationDurationMs),
    );
    // 💡 进入页面时直接显示当前行（切歌/首次加载不做滑入动画）
    _incomingIndex = widget.currentIndex;
    _controller.value = 1.0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LandscapeLyricView oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 💡 切歌/歌词重载：重置到直接显示状态，不做滑入动画
    if (oldWidget.lyricLines != widget.lyricLines) {
      _incomingIndex = widget.currentIndex;
      _outgoingIndex = -1;
      _controller.value = 1.0;
      return;
    }

    // 💡 动画时长随配置更新（横屏配置热切换时生效）
    if (oldWidget.styleConfig != widget.styleConfig &&
        oldWidget.styleConfig.animationDurationMs !=
            widget.styleConfig.animationDurationMs) {
      _controller.duration = Duration(
        milliseconds: widget.styleConfig.animationDurationMs,
      );
    }

    // 💡 播放进度变化：刷新重绘（卡拉OK逐字高亮需要随进度逐帧更新）
    if (oldWidget.position != widget.position) {
      setState(() {});
    }

    // 💡 显示顺序热切换（配置改了 displayOrder）：立即重建行内容
    if (oldWidget.displayOrder != widget.displayOrder) {
      setState(() {});
    }

    if (widget.currentIndex == oldWidget.currentIndex) return;

    // 💡 进度回到第一行之前（如用户拖动到开头）：旧行向上滑出，不显示新行
    if (widget.currentIndex < 0) {
      if (_incomingIndex >= 0) {
        setState(() {
          _outgoingIndex = _incomingIndex;
          _incomingIndex = -1;
        });
        _controller.forward(from: 0);
      }
      return;
    }

    // 💡 播放行切换：旧行向上滑出淡出，新行从底部滑入（与竖屏一致的上移观感）
    if (widget.currentIndex != _incomingIndex) {
      setState(() {
        _outgoingIndex = _incomingIndex;
        _incomingIndex = widget.currentIndex;
      });
      if (_outgoingIndex >= 0) {
        _controller.forward(from: 0);
      } else {
        // 💡 上一状态无显示行（如前奏结束进第一句）：直接显示，不做滑入
        _controller.value = 1.0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = [];

    // 💡 退场行：仅在换行动画进行中渲染，动画结束后立即移除（不渲染任何非当前行）
    if (_outgoingIndex >= 0 &&
        _outgoingIndex < widget.lyricLines.length &&
        _controller.value < 1.0) {
      children.add(
        _buildAnimatedLine(
          index: _outgoingIndex,
          from: Offset.zero,
          to: const Offset(0, -0.6),
          opacityFrom: 1.0,
          opacityTo: 0.0,
        ),
      );
    }

    // 💡 进场行：从底部（下方 60% 屏幕高度的位置）滑入到居中位置
    // 三点占位行同样作为「一句歌词」参与滑入/滑出
    if (_incomingIndex >= 0 && _incomingIndex < widget.lyricLines.length) {
      children.add(
        _buildAnimatedLine(
          index: _incomingIndex,
          from: const Offset(0, 0.6),
          to: Offset.zero,
          opacityFrom: 1.0,
          opacityTo: 1.0,
        ),
      );
    }

    return Stack(children: children);
  }

  Widget _buildAnimatedLine({
    required int index,
    required Offset from,
    required Offset to,
    required double opacityFrom,
    required double opacityTo,
  }) {
    final LyricLine line = widget.lyricLines[index];
    // 💡 下一行开始时间：用于计算逐行最后一个字的结束时间（卡拉OK判定用）
    final Duration? nextLineTime = (index + 1 < widget.lyricLines.length)
        ? widget.lyricLines[index + 1].time
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        return AnimatedBuilder(
          animation: _controller,
          // 💡 child（行内容）只构建一次，动画每帧只重算位移/透明度；
          // 播放进度变化由父级 rebuild 传入新的 position/child
          child: _LandscapeLineContent(
            line: line,
            displayOrder: widget.displayOrder,
            styleConfig: widget.styleConfig,
            position: widget.position,
            nextLineTime: nextLineTime,
          ),
          builder: (context, child) {
            final double t = Curves.easeOutCubic.transform(_controller.value);
            final Offset fraction = Offset.lerp(from, to, t)!;
            final double opacity = lerpDouble(opacityFrom, opacityTo, t)!;
            return Transform.translate(
              offset: Offset(
                fraction.dx * constraints.maxWidth,
                fraction.dy * constraints.maxHeight,
              ),
              child: Opacity(opacity: opacity, child: child),
            );
          },
        );
      },
    );
  }
}

/// 💡 横屏卡拉OK：计算"已唱部分"占整行文本宽度的比例（0.0 ~ 1.0）。
/// 按字测量宽度（与竖屏 LyricPainter 同一套口径：字结束时间取下字开始时间，
/// 末字取下一行开始时间，取不到用前序字间隔均值兜底）。
double _karaokeSungFraction({
  required List<LyricWord> words,
  required Duration position,
  required Duration? nextLineTime,
  required TextStyle style,
}) {
  if (position < words.first.start) return 0.0;

  final List<double> widths = [];
  double totalWidth = 0;
  for (final LyricWord w in words) {
    final tp = TextPainter(
      text: TextSpan(text: w.text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    widths.add(tp.width);
    totalWidth += tp.width;
  }
  if (totalWidth <= 0) return 1.0;

  double prefixWidth = 0;
  for (int i = 0; i < words.length; i++) {
    final Duration wordEnd = (i + 1 < words.length)
        ? words[i + 1].start
        : ((nextLineTime != null && nextLineTime > words[i].start)
              ? nextLineTime
              : words[i].start + _karaokeFallbackWordDuration(words, i));
    final int wordMs = wordEnd.inMilliseconds - words[i].start.inMilliseconds;
    if (position < wordEnd) {
      final double f = wordMs <= 0
          ? 1.0
          : ((position.inMilliseconds - words[i].start.inMilliseconds) / wordMs)
                .clamp(0.0, 1.0);
      return (prefixWidth + widths[i] * f) / totalWidth;
    }
    prefixWidth += widths[i];
  }
  return 1.0;
}

/// 💡 横屏卡拉OK：逐行最后一个字的结束时间（判定该行是否正在播放）
Duration _karaokeEndTime(List<LyricWord> words, Duration? nextLineTime) {
  final LyricWord lastWord = words.last;
  if (nextLineTime != null && nextLineTime > lastWord.start) {
    return nextLineTime;
  }
  return lastWord.start + _karaokeFallbackWordDuration(words, words.length - 1);
}

/// 💡 横屏卡拉OK：逐行最后一个字取不到结束时间时，用前序字间隔的均值兜底
Duration _karaokeFallbackWordDuration(List<LyricWord> words, int index) {
  if (index <= 0) return const Duration(milliseconds: 300);
  int sumMs = 0;
  for (int i = 0; i < index; i++) {
    sumMs += (words[i + 1].start - words[i].start).inMilliseconds;
  }
  return Duration(milliseconds: (sumMs / index).round());
}

/// 💡 卡拉OK逐字高亮绘制层：child 负责绘制整行基础样式文本，
/// 本 painter 在同一区域内按 sungFraction（已唱宽度占比）裁剪绘制高亮样式。
/// ⚠️ 必须作为 CustomPaint 的 foregroundPainter 使用（画在文字上面）；
/// 若用 painter 会画在文字底下，被不透明文字完全遮盖。
/// 💡 多行换行时按"逐行填满"分配高亮：前面的行整行高亮，正在唱的行
/// 部分高亮，后面的行不亮，不会出现多行左侧一起高亮的竖条问题。
/// 布局尺寸与 child 完全一致（CustomPaint 跟随 child 尺寸）。
class _KaraokeHighlightPainter extends CustomPainter {
  final String text;
  final TextStyle highlightStyle;
  final TextAlign textAlign;
  final double sungFraction; // 💡 已唱部分占整行文本宽度的比例 0.0 ~ 1.0

  _KaraokeHighlightPainter({
    required this.text,
    required this.highlightStyle,
    required this.textAlign,
    required this.sungFraction,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double fraction = sungFraction.clamp(0.0, 1.0);
    if (fraction <= 0 || text.isEmpty) return;

    final tp = TextPainter(
      text: TextSpan(text: text, style: highlightStyle),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width);

    final metrics = tp.computeLineMetrics();
    if (metrics.isEmpty) return;

    // 💡 多行换行处理：把"已唱比例"映射到实际排版的每一行——
    // 前面的行整行填满，正在唱的行按剩余量从左向右部分填充，后面的行不填；
    // 不能用"整段宽度 × 比例"做整高度的竖向裁剪，否则多行换行时会一起
    // 高亮所有行的左侧（每行因居中/右对齐起始 x 不同，需逐行计算）
    double totalLineWidth = 0;
    for (final m in metrics) {
      totalLineWidth += m.width;
    }
    if (totalLineWidth <= 0) return;

    final double target = fraction * totalLineWidth;

    final double fullX = textAlign == TextAlign.center
        ? (size.width - tp.width) / 2
        : (textAlign == TextAlign.right ? size.width - tp.width : 0.0);

    double consumed = 0;
    double yOff = 0;
    for (final m in metrics) {
      final double fill = (target - consumed).clamp(0.0, m.width);
      if (fill > 0) {
        final double lineX =
            fullX +
            (tp.width - m.width) *
                (textAlign == TextAlign.center
                    ? 0.5
                    : (textAlign == TextAlign.right ? 1.0 : 0.0));
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(lineX, yOff - 1, lineX + fill, yOff + m.height + 1),
        );
        tp.paint(canvas, Offset(fullX, 0));
        canvas.restore();
      }
      consumed += m.width;
      yOff += m.height;
    }
  }

  @override
  bool shouldRepaint(covariant _KaraokeHighlightPainter oldDelegate) {
    return oldDelegate.sungFraction != sungFraction ||
        oldDelegate.text != text ||
        oldDelegate.highlightStyle != highlightStyle ||
        oldDelegate.textAlign != textAlign;
  }
}

/// 💡 横屏单行歌词内容：
/// - 无副歌词：主歌词用 ScreenTextFontSizer 在整块可用区域内自适应字号，直接渲染；
/// - 有副歌词：副歌词按配置固定字号（activeSecondaryFontSize），先量出实际高度，
///   主歌词在剩余空间内继续用 ScreenTextFontSizer 自适应（剩余空间全部给主歌词）；
/// - 卡拉OK逐字高亮：顶/底行时间轴按"顶行实际显示的文本"选择
///   （译文在上且无译文时顶行回退原文、仍用原文逐字，避免"上下都显示原文"
///   的同时保证无译文歌曲逐字高亮不失效），仅正在播放的行高亮；
///   译文行是否逐字由 karaokeTranslationEnabled 控制。
/// 测量与渲染共用同一份样式（inherit: false + 显式字体族），
/// 避免 TextPainter 与 Text 因默认字体解析不同而"量窄画宽"。
class _LandscapeLineContent extends StatelessWidget {
  final LyricLine line;
  final LyricDisplayOrder displayOrder;
  final LandscapeLyricStyleConfig styleConfig;
  final Duration position; // 💡 当前播放进度（卡拉OK逐字高亮用）
  final Duration? nextLineTime; // 💡 下一行开始时间（卡拉OK判定用）

  const _LandscapeLineContent({
    required this.line,
    required this.displayOrder,
    required this.styleConfig,
    required this.position,
    required this.nextLineTime,
  });

  @override
  Widget build(BuildContext context) {
    // 💡 三点占位行：与普通歌词同列进入横屏单行视图，居中三点弹跳
    if (line.isGapLoading) {
      return Center(
        child: KohaneLoading(
          color: Colors.white.withOpacity(
            styleConfig.activeOpacity.clamp(0.0, 1.0),
          ),
          dotSize: 12,
          spacing: 10,
        ),
      );
    }

    final bool isOriginalFirst =
        displayOrder == LyricDisplayOrder.originalFirst;
    final rawPrimary = isOriginalFirst ? line.text : line.translation;
    final rawSecondary = isOriginalFirst ? line.translation : line.text;

    final String? topText = (rawPrimary != null && rawPrimary.isNotEmpty)
        ? rawPrimary
        : rawSecondary;
    final String? bottomText = (rawPrimary != null && rawPrimary.isNotEmpty)
        ? rawSecondary
        : null;

    if (topText == null || topText.isEmpty) {
      return const SizedBox.shrink();
    }

    final defaults = DefaultTextStyle.of(context).style;
    final TextScaler textScaler = MediaQuery.textScalerOf(context);
    final TextHeightBehavior? textHeightBehavior = DefaultTextStyle.of(
      context,
    ).textHeightBehavior;
    final Locale? locale = Localizations.maybeLocaleOf(context);

    // 💡 测量与渲染共用同一份样式（inherit: false + 显式字体族），
    // 避免 TextPainter 与 Text 因默认字体解析不同而量窄画宽
    TextStyle buildBaseStyle({
      required Color color,
      required FontWeight fontWeight,
      required double height,
    }) {
      return TextStyle(
        inherit: false,
        color: color,
        fontFamily: defaults.fontFamily,
        fontFamilyFallback: defaults.fontFamilyFallback,
        fontWeight: fontWeight,
        height: height,
      );
    }

    final TextStyle primaryBase = buildBaseStyle(
      color: Colors.white.withOpacity(styleConfig.activeOpacity),
      fontWeight: FontWeight.bold,
      height: 1.25,
    );
    final TextStyle secondaryBase = buildBaseStyle(
      color: Colors.white.withOpacity(styleConfig.activeSecondaryOpacity),
      fontWeight: FontWeight.w600,
      height: 1.2,
    );

    // 💡 卡拉OK逐字：顶/底行时间轴按"顶行实际显示的文本"选择，不能只看 displayOrder——
    // ① 原文在上 → 顶行原文用 words；② 译文在上且该行有译文 → 顶行译文用
    // translationWords（受 karaokeTranslationEnabled 控制，否则错用原文时间轴会导致
    // 上下都显示原文）；③ 译文在上但该行【无译文】→ 顶行回退为原文，仍用 words，
    // 否则无译文歌曲的逐字高亮会整体失效。底行与顶行互补（与竖屏规则一致）。
    final bool lineHasTranslation =
        line.translation != null && line.translation!.isNotEmpty;
    final bool topIsOriginal = isOriginalFirst || !lineHasTranslation;
    final List<LyricWord>? topWords = styleConfig.karaokeEnabled
        ? (topIsOriginal
              ? line.words
              : (styleConfig.karaokeTranslationEnabled
                    ? line.translationWords
                    : null))
        : null;
    final List<LyricWord>? bottomWords = styleConfig.karaokeEnabled
        ? (topIsOriginal
              ? (styleConfig.karaokeTranslationEnabled
                    ? line.translationWords
                    : null)
              : line.words)
        : null;

    // 💡 渲染一行文本：仅"正在播放"（进度落在该行时间范围内）且带逐字时间轴时
    // 启用逐字高亮，否则按普通文本渲染（与竖屏规则一致）
    Widget buildLineWidget(
      String text,
      TextStyle base,
      double fontSize,
      List<LyricWord>? words,
    ) {
      final TextStyle baseSized = base.copyWith(fontSize: fontSize);
      final bool isPlaying =
          words != null &&
          words.isNotEmpty &&
          position >= line.time &&
          position < _karaokeEndTime(words, nextLineTime);
      if (isPlaying) {
        final double fraction = _karaokeSungFraction(
          words: words,
          position: position,
          nextLineTime: nextLineTime,
          style: baseSized,
        );
        final TextStyle highlightSized = baseSized.copyWith(
          color: styleConfig.karaokeHighlightColor,
          fontWeight: styleConfig.karaokeHighlightFontWeight,
        );
        // 💡 必须用 foregroundPainter：高亮绘制在 child 文本【之上】；
        // 若用 painter 会画在文字底下，被不透明的主歌词（opacity 1.0）完全遮盖，
        // 只有半透明的副歌词能透出一丝混色——这就是"有时逐字有效有时无效"的根因
        return CustomPaint(
          foregroundPainter: _KaraokeHighlightPainter(
            text: text,
            highlightStyle: highlightSized,
            textAlign: styleConfig.lyricAlignment,
            sungFraction: fraction,
          ),
          child: Text(
            text,
            textAlign: styleConfig.lyricAlignment,
            style: baseSized,
          ),
        );
      }
      return Text(
        text,
        textAlign: styleConfig.lyricAlignment,
        style: baseSized,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxTextWidth =
            constraints.maxWidth - styleConfig.horizontalPadding * 2;

        // 💡 主歌词自适应字号器：下限取横屏配置 minPrimaryFontSize
        final ScreenTextFontSizer primarySizer = ScreenTextFontSizer(
          minFontSize: styleConfig.minPrimaryFontSize,
        );

        if (bottomText == null || bottomText.isEmpty) {
          // 💡 无副歌词：整块可用区域全部给主歌词，能放多大放多大
          final FontSizeFit fit = primarySizer.fit(
            text: topText,
            box: Size(maxTextWidth, constraints.maxHeight),
            style: primaryBase,
            textScaler: textScaler,
            textHeightBehavior: textHeightBehavior,
            locale: locale,
            textAlign: styleConfig.lyricAlignment,
          );
          return Center(
            child: buildLineWidget(
              topText,
              primaryBase,
              fit.fontSize,
              topWords,
            ),
          );
        }

        // 💡 有副歌词：副歌词按配置固定字号，先量出实际排版高度，
        // 主歌词用剩余空间自适应（剩余空间全部给主歌词）
        final TextPainter secondaryPainter = TextPainter(
          text: TextSpan(
            text: bottomText,
            style: secondaryBase.copyWith(
              fontSize: styleConfig.activeSecondaryFontSize,
            ),
          ),
          textAlign: styleConfig.lyricAlignment,
          textDirection: TextDirection.ltr,
          textScaler: textScaler,
          textHeightBehavior: textHeightBehavior,
          locale: locale,
        )..layout(maxWidth: maxTextWidth);

        final double primaryBoxHeight = math.max(
          8.0,
          constraints.maxHeight -
              secondaryPainter.height -
              styleConfig.lineSpacing,
        );

        final FontSizeFit fit = primarySizer.fit(
          text: topText,
          box: Size(maxTextWidth, primaryBoxHeight),
          style: primaryBase,
          textScaler: textScaler,
          textHeightBehavior: textHeightBehavior,
          locale: locale,
          textAlign: styleConfig.lyricAlignment,
        );

        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildLineWidget(topText, primaryBase, fit.fontSize, topWords),
              SizedBox(height: styleConfig.lineSpacing),
              buildLineWidget(
                bottomText,
                secondaryBase,
                styleConfig.activeSecondaryFontSize,
                bottomWords,
              ),
            ],
          ),
        );
      },
    );
  }
}
