import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../player/presentation/pages/lyrics_page.dart';
import '../../../data/settings_database.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../../../../core/theme/app_colors.dart';

/// 歌词样式配置 Provider。
///
/// PlayerMainPage 通过 watch 本 Provider 给 LyricsPage 供配置；
/// 歌词设置页每次保存成功后 invalidate，播放器侧自动重新读库刷新，
/// 无需重启播放器即可生效。
///
/// 未保存过 / 读取失败时，Codec 内部兜底返回默认配置。
final lyricSettingsProvider = FutureProvider<LyricSettingsData>((ref) {
  return LyricSettingsCodec.load(SettingsDatabase());
});

/// 歌词设置页。
///
/// 覆盖 LyricStyleConfig（竖屏）与 LandscapeLyricStyleConfig（横屏）
/// 的全部配置项，通过 SettingsDatabase 以单个 JSON 条目持久化：
///
/// key: 'lyric_style_config'
/// value: {
///   "portrait": { ...竖屏全部字段（含 lockToPortrait，横竖屏共用的行为开关）... },
///   "landscape": { ...横屏全部字段（不含 lockToPortrait）... }
/// }
///
/// 修改后自动保存（400ms 防抖），也可点「恢复默认设置」重置。
/// 歌词页读取方式见 [LyricSettingsCodec.load] 与 [lyricSettingsProvider]。
class LyricSettingsPage extends StatefulWidget {
  const LyricSettingsPage({super.key});

  @override
  State<LyricSettingsPage> createState() => _LyricSettingsPageState();
}

class _LyricSettingsPageState extends State<LyricSettingsPage> {
  final SettingsDatabase _db = SettingsDatabase();

  /// 竖屏配置（key 与 LyricStyleConfig 字段名一一对应，
  /// 含 lockToPortrait——横屏方式，横竖屏共用的行为开关）
  late Map<String, dynamic> _portrait;

  /// 横屏配置（key 与 LandscapeLyricStyleConfig 字段名一一对应）
  late Map<String, dynamic> _landscape;

  /// 是否已从数据库加载完成（加载前不渲染表单，避免默认值闪烁）
  bool _loaded = false;

  /// 保存防抖计时器
  Timer? _debounce;

  /// 文本配置项的控制器缓存（按 sectionKey.key 缓存，避免重建丢失输入）
  final Map<String, TextEditingController> _textControllers = {};

  // ─────────────────────────────────────────────────────────────
  // 高级配置字段规格（竖屏/横屏字段集不同，分开定义；
  // 卡拉OK开关/高亮颜色/隐藏歌曲信息/横屏锁定常亮 已上移至"基础配置"卡片）
  // ─────────────────────────────────────────────────────────────

  /// 竖屏高级配置（不含基础配置已覆盖的项）
  static const _portraitAdvancedSpec = <_Spec>[
    // 字号与间距
    _Spec.d(
      'activeSecondaryFontSize',
      '选中副歌词字号',
      desc: '当前播放行译文（第二行）的字号',
      min: 12,
      max: 24,
      divisions: 12,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'inactiveMinPrimaryFontSize',
      '未选中主歌词最小字号',
      desc: '歌词远离当前行时缩小到的最小字号',
      min: 10,
      max: 18,
      divisions: 8,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'inactiveMinSecondaryFontSize',
      '未选中副歌词最小字号',
      desc: '译文远离当前行时缩小到的最小字号',
      min: 8,
      max: 14,
      divisions: 6,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'lineSpacing',
      '主副歌词行间距',
      desc: '同一行原文与译文之间的垂直距离',
      min: 2,
      max: 16,
      divisions: 28,
    ),
    _Spec.d(
      'blockPadding',
      '歌词块上下间距',
      desc: '每句歌词上下的留白距离',
      min: 12,
      max: 40,
      divisions: 28,
      unit: ' px',
      fractionDigits: 0,
    ),
    _Spec.d(
      'horizontalPadding',
      '歌词左右边距',
      desc: '歌词距离屏幕左右边缘的距离',
      min: 16,
      max: 48,
      divisions: 32,
      unit: ' px',
      fractionDigits: 0,
    ),
    // 透明度
    _Spec.d(
      'activeOpacity',
      '选中行不透明度',
      desc: '当前播放行歌词的不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    _Spec.d(
      'activeSecondaryOpacity',
      '选中行副歌词不透明度',
      desc: '当前播放行译文的不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    _Spec.d(
      'inactiveBaseOpacity',
      '未选中行基础不透明度',
      desc: '非当前行歌词的基础不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    _Spec.d(
      'opacityDecayFactor',
      '不透明度衰减系数',
      desc: '每远离当前一行，不透明度减少的数值',
      min: 0.03,
      max: 0.2,
      divisions: 17,
      fractionDigits: 2,
    ),
    // 动画与焦点
    _Spec.i(
      'animationDurationMs',
      '滚动动画时长',
      desc: '切换歌词或点击歌词跳转时的滚动动画时长',
      min: 200,
      max: 800,
      divisions: 30,
      unit: ' ms',
    ),
    _Spec.d(
      'viewportFocusRatio',
      '当前行焦点位置',
      desc: '当前播放行位于屏幕高度的比例，0.5 为正中央',
      min: 0.2,
      max: 0.6,
      divisions: 40,
      fractionDigits: 2,
    ),
    // 解析与过滤
    _Spec.sw('filterHeaderMetadata', '自动过滤开头制作人员信息', '过滤歌词开头的作词/作曲等元数据行'),
    _Spec.tx('customMetadataKeywords', '自定义过滤关键字', '以 "|" 分隔，修改后需重新加载歌词才会生效'),
    // 卡拉OK逐字（开关与颜色在"基础配置"中调节）
    _Spec.wt('karaokeHighlightFontWeight', '已唱部分字重', '卡拉OK已唱部分歌词的粗细'),
    _Spec.sw('karaokeTranslationEnabled', '译文行逐行高亮', '译文行同样需要带逐字时间轴'),
    // 边距微调（lockToPortrait=false 系统横屏时生效）
    _Spec.d(
      'headerTopPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 顶距',
      desc: '仅「系统旋转」横屏（状态栏自动隐藏）时生效',
      min: 0,
      max: 12,
      divisions: 24,
      unit: ' px',
    ),
    _Spec.d(
      'headerBottomPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 底距',
      desc: '仅「系统旋转」横屏时生效',
      min: 0,
      max: 12,
      divisions: 24,
      unit: ' px',
    ),
    _Spec.d(
      'headerHorizontalPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 左右边距',
      desc: '仅「系统旋转」横屏时生效',
      min: 16,
      max: 32,
      divisions: 16,
      unit: ' px',
      fractionDigits: 0,
    ),
    // 边距微调（lockToPortrait=true 旋转按钮横屏时生效）
    _Spec.d(
      'rotatedExtraPaddingTop',
      '旋转状态额外偏移 - 上',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
    _Spec.d(
      'rotatedExtraPaddingBottom',
      '旋转状态额外偏移 - 下',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
    _Spec.d(
      'rotatedExtraPaddingHorizontal',
      '旋转状态额外偏移 - 水平',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
  ];

  /// 横屏高级配置（横屏类字段集与竖屏不同，独立定义；
  /// 卡拉OK开关/高亮颜色/隐藏歌曲信息/锁定常亮 已上移至"基础配置"卡片）
  static const _landscapeAdvancedSpec = <_Spec>[
    // 字号与间距
    _Spec.d(
      'activeSecondaryFontSize',
      '副歌词字号',
      desc: '单行模式唯一固定字号；主歌词字号在剩余空间内自适应',
      min: 12,
      max: 24,
      divisions: 12,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'minPrimaryFontSize',
      '主歌词最小字号',
      desc: '主歌词自适应字号下限，超长歌词缩到该值为止',
      min: 8,
      max: 16,
      divisions: 8,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'lineSpacing',
      '主副歌词行间距',
      desc: '同一行原文与译文之间的垂直距离',
      min: 2,
      max: 16,
      divisions: 28,
    ),
    _Spec.d(
      'horizontalPadding',
      '歌词左右边距',
      desc: '歌词距离屏幕左右边缘的距离',
      min: 16,
      max: 48,
      divisions: 32,
      unit: ' px',
      fractionDigits: 0,
    ),
    // 透明度
    _Spec.d(
      'activeOpacity',
      '选中行不透明度',
      desc: '当前播放行歌词的不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    _Spec.d(
      'activeSecondaryOpacity',
      '选中行副歌词不透明度',
      desc: '当前播放行译文的不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    // 动画
    _Spec.i(
      'animationDurationMs',
      '换行动画时长',
      desc: '单行模式换行 / 多行模式滚动的动画时长',
      min: 200,
      max: 800,
      divisions: 30,
      unit: ' ms',
    ),
    // 横屏控件区 / Header / 歌曲开头展示时长
    _Spec.i(
      'controlsAutoHideMs',
      '控件自动隐藏时长',
      desc: '横屏进度条与播放按钮无操作后自动隐藏的等待时间（不管锁没锁都自动隐藏）',
      min: 1000,
      max: 10000,
      divisions: 90,
      unit: ' ms',
    ),
    _Spec.i(
      'landscapeHeaderHideMs',
      '横屏Header隐藏时长',
      desc: '横屏锁定后 Header（锁/旋转按钮）自动隐藏的等待时间',
      min: 500,
      max: 5000,
      divisions: 45,
      unit: ' ms',
    ),
    _Spec.i(
      'songHeaderShowMs',
      '歌曲开头Header显示时长',
      desc: '横屏下每首新歌开始时 Header（封面+标题）强制展示的时长',
      min: 1000,
      max: 10000,
      divisions: 90,
      unit: ' ms',
    ),
    // 多行模式样式（仅横屏歌词模式 = 多行时生效，与竖屏独立配置）
    _Spec.d(
      'multiLineActivePrimaryFontSize',
      '多行·选中主歌词字号',
      desc: '多行模式当前播放行原文的字号',
      min: 16,
      max: 32,
      divisions: 16,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'multiLineActiveSecondaryFontSize',
      '多行·选中副歌词字号',
      desc: '多行模式当前播放行译文的字号',
      min: 12,
      max: 24,
      divisions: 12,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'multiLineInactiveMinPrimaryFontSize',
      '多行·未选中主歌词最小字号',
      desc: '多行模式非当前行原文缩小到的最小字号',
      min: 10,
      max: 18,
      divisions: 8,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'multiLineInactiveMinSecondaryFontSize',
      '多行·未选中副歌词最小字号',
      desc: '多行模式非当前行译文缩小到的最小字号',
      min: 8,
      max: 14,
      divisions: 6,
      unit: ' sp',
      fractionDigits: 0,
    ),
    _Spec.d(
      'multiLineBlockPadding',
      '多行·歌词块上下间距',
      desc: '多行模式每句歌词上下的留白距离',
      min: 12,
      max: 40,
      divisions: 28,
      unit: ' px',
      fractionDigits: 0,
    ),
    _Spec.d(
      'multiLineViewportFocusRatio',
      '多行·当前行焦点位置',
      desc: '多行模式当前播放行位于屏幕高度的比例，0.5 为正中央',
      min: 0.2,
      max: 0.6,
      divisions: 40,
      fractionDigits: 2,
    ),
    _Spec.d(
      'multiLineInactiveBaseOpacity',
      '多行·未选中行不透明度',
      desc: '多行模式非当前行歌词的基础不透明度',
      min: 0,
      max: 1,
      divisions: 20,
      fractionDigits: 2,
    ),
    _Spec.d(
      'multiLineOpacityDecayFactor',
      '多行·不透明度衰减系数',
      desc: '多行模式每远离当前一行，不透明度减少的数值',
      min: 0.03,
      max: 0.2,
      divisions: 17,
      fractionDigits: 2,
    ),
    // 卡拉OK逐字（开关与颜色在"基础配置"中调节）
    _Spec.wt('karaokeHighlightFontWeight', '已唱部分字重', '卡拉OK已唱部分歌词的粗细'),
    _Spec.sw('karaokeTranslationEnabled', '译文行逐字高亮', '译文行同样需要带逐字时间轴'),
    // 歌词位置微调（lockToPortrait=true 手动旋转）
    _Spec.pos(
      'manualRotationPosition',
      '歌词位置微调（旋转按钮横屏）',
      '左/上内缩越大歌词越靠右/下；右/下内缩越大越靠左/上；只移动歌词，不影响 Header',
    ),
    // 歌词位置微调（lockToPortrait=false 系统横屏）
    _Spec.pos('systemRotationPosition', '歌词位置微调（系统旋转横屏）', '语义同上，仅在系统旋转进入横屏时生效'),
    // 边距微调（lockToPortrait=false 系统横屏时生效）
    _Spec.d(
      'headerTopPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 顶距',
      desc: '仅「系统旋转」横屏（状态栏自动隐藏）时生效',
      min: 0,
      max: 12,
      divisions: 24,
      unit: ' px',
    ),
    _Spec.d(
      'headerBottomPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 底距',
      desc: '仅「系统旋转」横屏时生效',
      min: 0,
      max: 12,
      divisions: 24,
      unit: ' px',
    ),
    _Spec.d(
      'headerHorizontalPaddingWhenStatusBarHidden',
      '状态栏隐藏时 Header 左右边距',
      desc: '仅「系统旋转」横屏时生效',
      min: 16,
      max: 32,
      divisions: 16,
      unit: ' px',
      fractionDigits: 0,
    ),
    // 边距微调（lockToPortrait=true 旋转按钮横屏时生效）
    _Spec.d(
      'rotatedExtraPaddingTop',
      '旋转状态额外偏移 - 上',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
    _Spec.d(
      'rotatedExtraPaddingBottom',
      '旋转状态额外偏移 - 下',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
    _Spec.d(
      'rotatedExtraPaddingHorizontal',
      '旋转状态额外偏移 - 水平',
      desc: '仅旋转按钮进入 90°/180°/270° 时生效',
      min: 0,
      max: 24,
      divisions: 48,
      unit: ' px',
    ),
  ];

  static const _alignOptions = <MapEntry<String, TextAlign>>[
    MapEntry('左对齐', TextAlign.left),
    MapEntry('居中', TextAlign.center),
    MapEntry('右对齐', TextAlign.right),
  ];

  static const _orderOptions = <MapEntry<String, String>>[
    MapEntry('译文在上', 'translationFirst'),
    MapEntry('原文在上', 'originalFirst'),
  ];

  static const _landscapeModeOptions = <MapEntry<String, String>>[
    MapEntry('单行模式', 'singleLine'),
    MapEntry('多行模式', 'multiLine'),
  ];

  static const _landscapeRotationModeOptions = <MapEntry<String, String>>[
    MapEntry('竖屏 & 90°横屏', 'portraitToLandscape90'),
    MapEntry('竖屏 & 270°横屏', 'portraitToLandscape270'),
    MapEntry('顺时针循环', 'clockwiseCycle'),
    MapEntry('逆时针循环', 'counterClockwiseCycle'),
    MapEntry('180°翻转', 'flip180'),
  ];

  static const _weightOptions = <MapEntry<String, FontWeight>>[
    MapEntry('常规', FontWeight.normal),
    MapEntry('中等', FontWeight.w500),
    MapEntry('粗体', FontWeight.bold),
  ];

  static const _colorPresets = <int>[
    0xFFFFD54F,
    0xFF74B9FF,
    0xFF55EFC4,
    0xFFFF7675,
    0xFFFFFFFF,
    0xFF00CEC9,
    0xFF6C5CE7,
    0xFFE84393,
  ];

  @override
  void initState() {
    super.initState();

    _portrait = LyricSettingsCodec.defaultPortraitJson(
      const LyricStyleConfig(),
    );
    _landscape = LyricSettingsCodec.defaultLandscapeJson(
      const LandscapeLyricStyleConfig(),
    );

    _loadSettings();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final controller in _textControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────
  // 数据加载 / 保存
  // ─────────────────────────────────────────────────────────────

  Future<void> _loadSettings() async {
    final json = await _db.getSettingJson(LyricSettingsCodec.storageKey);

    if (!mounted) {
      return;
    }

    if (json != null) {
      final p = json['portrait'];
      if (p is Map) {
        // 经过 Codec 解析再序列化：未知字段丢弃、类型错误回退默认值；
        // lockToPortrait 作为 portrait 的字段随之恢复
        _portrait = LyricSettingsCodec.defaultPortraitJson(
          LyricSettingsCodec.portraitConfigFrom(Map<String, dynamic>.from(p)),
        );
      }

      final l = json['landscape'];
      if (l is Map) {
        _landscape = LyricSettingsCodec.defaultLandscapeJson(
          LyricSettingsCodec.landscapeConfigFrom(Map<String, dynamic>.from(l)),
        );
      }
    }

    _syncTextControllers();

    setState(() {
      _loaded = true;
    });
  }

  Map<String, dynamic> _toJson() {
    return {
      'portrait': Map<String, dynamic>.from(_portrait),
      'landscape': Map<String, dynamic>.from(_landscape),
    };
  }

  void _update(Map<String, dynamic> section, String key, dynamic value) {
    setState(() {
      section[key] = value;
    });
    _scheduleSave();
  }

  /// 400ms 防抖自动保存，避免拖动滑杆时频繁写库
  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _save);
  }

  /// 保存到数据库，并通知播放器侧重新读取配置（修改即时生效）。
  ///
  /// 只更新 value；lyric_style_config 记录的初始化
  /// 由 AppDatabase（onCreate / onUpgrade v8）完成。
  Future<void> _save() async {
    try {
      await _db.updateSettingJson(
        key: LyricSettingsCodec.storageKey,
        value: _toJson(),
      );

      if (!mounted) {
        return;
      }

      // 使 watch 了 lyricSettingsProvider 的 PlayerMainPage
      // 自动重新读库，歌词设置修改即时生效
      ProviderScope.containerOf(
        context,
        listen: false,
      ).invalidate(lyricSettingsProvider);
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '歌词设置保存失败：$e');
      }
    }
  }

  /// 恢复默认设置。
  ///
  /// 立即保存到数据库（不走防抖），
  /// 避免用户恢复后立刻退出页面导致定时器被 dispose 取消、保存丢失。
  void _restoreDefaults() {
    setState(() {
      _portrait = LyricSettingsCodec.defaultPortraitJson(
        const LyricStyleConfig(),
      );
      _landscape = LyricSettingsCodec.defaultLandscapeJson(
        const LandscapeLyricStyleConfig(),
      );
      _syncTextControllers();
    });

    // 先取消可能挂起的防抖保存，避免与本次立即保存重复写库
    _debounce?.cancel();
    // ignore: discarded_futures
    _save();

    KohaneToast.success(context, '已恢复默认设置');
  }

  void _syncTextControllers() {
    final controller = _textControllers['p.customMetadataKeywords'];
    if (controller != null) {
      controller.text = _portrait['customMetadataKeywords'].toString();
    }
  }

  // ─────────────────────────────────────────────────────────────
  // 类型安全取值
  // ─────────────────────────────────────────────────────────────

  double _dv(Map<String, dynamic> m, String key) => (m[key] as num).toDouble();

  int _iv(Map<String, dynamic> m, String key) => (m[key] as num).toInt();

  bool _bv(Map<String, dynamic> m, String key) => m[key] == true;

  TextAlign _alignOf(Map<String, dynamic> m) {
    final v = m['lyricAlignment'];
    for (final a in TextAlign.values) {
      if (a.name == v) {
        return a;
      }
    }
    return TextAlign.center;
  }

  // ─────────────────────────────────────────────────────────────
  // 界面构建
  // ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '歌词设置',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: !_loaded
          ? const Center(child: KohaneLoading.page())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // 提示
                      Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 4),
                        child: Text(
                          '修改后自动保存到本地，无需手动确认',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.appColors.secondaryText,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 1. 基础配置
                      _buildSectionHeader('基础配置'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        // 横屏方式（系统/按钮）
                        //
                        // 直接读写 portrait.lockToPortrait，
                        // 该字段是横竖屏共用的行为开关
                        _choiceTile<bool>(
                          title: '横屏方式',
                          desc:
                              '系统旋转：跟随系统方向，旋转按钮隐藏；\n'
                              '旋转按钮：进入页面固定竖屏，由旋转按钮控制横屏\n'
                              'TIPS1：只有手机开启方向锁定，才需要开启旋转按钮\n'
                              'TIPS2：旋转按钮长按可以复位',
                          options: const [
                            MapEntry('系统旋转', false),
                            MapEntry('旋转按钮', true),
                          ],
                          value: _bv(_portrait, 'lockToPortrait'),
                          onChanged: (v) =>
                              _update(_portrait, 'lockToPortrait', v),
                        ),
                        _buildDivider(),
                        // 旋转方式（旋转按钮单击行为）
                        _choiceTile<String>(
                          title: '旋转方式',
                          desc:
                              '仅「旋转按钮」横屏方式生效；\n'
                              '单击按所选方式旋转，长按复位回竖屏',
                          options: _landscapeRotationModeOptions,
                          value: _landscape['rotationMode'].toString(),
                          onChanged: (v) =>
                              _update(_landscape, 'rotationMode', v),
                        ),
                        _buildDivider(),
                        // 选中的主歌词字号（仅竖屏，横屏主歌词字号自适应）
                        _sliderTile(
                          title: '选中的主歌词字号（竖屏）',
                          desc: '横屏主歌词字号在可用空间内自适应，不在此项调节',
                          value: _dv(_portrait, 'activePrimaryFontSize'),
                          min: 16,
                          max: 32,
                          divisions: 16,
                          unit: ' sp',
                          fractionDigits: 0,
                          onChanged: (v) =>
                              _update(_portrait, 'activePrimaryFontSize', v),
                        ),
                        _buildDivider(),
                        // 歌词对齐方式（竖屏）
                        _choiceTile<TextAlign>(
                          title: '歌词对齐方式（竖屏）',
                          desc: '竖屏歌词的水平对齐方式',
                          options: _alignOptions,
                          value: _alignOf(_portrait),
                          onChanged: (v) =>
                              _update(_portrait, 'lyricAlignment', v.name),
                        ),
                        _buildDivider(),
                        // 歌词对齐方式（横屏）
                        _choiceTile<TextAlign>(
                          title: '歌词对齐方式（横屏）',
                          desc: '横屏歌词的水平对齐方式',
                          options: _alignOptions,
                          value: _alignOf(_landscape),
                          onChanged: (v) =>
                              _update(_landscape, 'lyricAlignment', v.name),
                        ),
                        _buildDivider(),
                        // 歌词显示顺序（竖屏）：原文在上 还是 译文在上
                        _choiceTile<String>(
                          title: '歌词显示顺序（竖屏）',
                          desc: '竖屏当前行原文与译文的上下顺序',
                          options: _orderOptions,
                          value: _portrait['displayOrder'].toString(),
                          onChanged: (v) =>
                              _update(_portrait, 'displayOrder', v),
                        ),
                        _buildDivider(),
                        // 歌词显示顺序（横屏）
                        _choiceTile<String>(
                          title: '歌词显示顺序（横屏）',
                          desc: '横屏当前行原文与译文的上下顺序',
                          options: _orderOptions,
                          value: _landscape['displayOrder'].toString(),
                          onChanged: (v) =>
                              _update(_landscape, 'displayOrder', v),
                        ),
                        _buildDivider(),
                        // 横屏歌词模式：单行 / 多行
                        _choiceTile<String>(
                          title: '横屏歌词模式',
                          desc:
                              '单行：大字体只显示当前播放行；\n'
                              '多行：类似竖屏的滚动列表外观（纯展示，不可滑动/点击）',
                          options: _landscapeModeOptions,
                          value: _landscape['displayMode'].toString(),
                          onChanged: (v) =>
                              _update(_landscape, 'displayMode', v),
                        ),
                        _buildDivider(),
                        // 是否开启动态效果（同时作用于横竖屏）
                        _switchTile(
                          title: '开启动态网格效果',
                          desc: '关闭后网格渐变背景静止，省电、降发热、减少眩晕感',
                          value:
                              _bv(_portrait, 'disableMeshAnimation') == false,
                          onChanged: (v) {
                            setState(() {
                              _portrait['disableMeshAnimation'] = !v;
                              _landscape['disableMeshAnimation'] = !v;
                            });
                            _scheduleSave();
                          },
                        ),
                        _buildDivider(),
                        // —— 卡拉OK逐字 · 竖屏（自高级配置上移至基础配置）——
                        _switchTile(
                          title: '启用卡拉OK逐字高亮（竖屏）',
                          desc: '需要歌词原文行带逐字时间轴',
                          value: _bv(_portrait, 'karaokeEnabled'),
                          onChanged: (v) =>
                              _update(_portrait, 'karaokeEnabled', v),
                        ),
                        _buildDivider(),
                        _colorTile(
                          title: '已唱部分高亮颜色（竖屏）',
                          desc: '卡拉OK已唱部分的歌词颜色',
                          current: Color(
                            _iv(_portrait, 'karaokeHighlightColor'),
                          ),
                          onChanged: (c) => _update(
                            _portrait,
                            'karaokeHighlightColor',
                            c.value,
                          ),
                        ),
                        _buildDivider(),
                        _switchTile(
                          title: '隐藏顶部歌曲信息（竖屏）',
                          desc: '沉浸模式：Header 只保留右侧操作按钮',
                          value: _bv(_portrait, 'hideSongInfo'),
                          onChanged: (v) =>
                              _update(_portrait, 'hideSongInfo', v),
                        ),
                        _buildDivider(),
                        // —— 卡拉OK逐字 · 横屏（自高级配置上移至基础配置）——
                        _switchTile(
                          title: '启用卡拉OK逐字高亮（横屏）',
                          desc: '横屏仅当前播放行逐字高亮，需要歌词带逐字时间轴',
                          value: _bv(_landscape, 'karaokeEnabled'),
                          onChanged: (v) =>
                              _update(_landscape, 'karaokeEnabled', v),
                        ),
                        _buildDivider(),
                        _colorTile(
                          title: '已唱部分高亮颜色（横屏）',
                          desc: '卡拉OK已唱部分的歌词颜色',
                          current: Color(
                            _iv(_landscape, 'karaokeHighlightColor'),
                          ),
                          onChanged: (c) => _update(
                            _landscape,
                            'karaokeHighlightColor',
                            c.value,
                          ),
                        ),
                        _buildDivider(),
                        _switchTile(
                          title: '隐藏顶部歌曲信息（横屏）',
                          desc: '横屏沉浸式默认隐藏，Header 只留旋转/锁定按钮',
                          value: _bv(_landscape, 'hideSongInfo'),
                          onChanged: (v) =>
                              _update(_landscape, 'hideSongInfo', v),
                        ),
                        _buildDivider(),
                        // 横屏锁定防熄屏（自高级配置上移至基础配置）
                        _switchTile(
                          title: '横屏锁定后保持屏幕常亮',
                          desc: '依赖 wakelock_plus 插件，防锁定后自动熄屏',
                          value: _bv(_landscape, 'keepScreenOnWhenLocked'),
                          onChanged: (v) =>
                              _update(_landscape, 'keepScreenOnWhenLocked', v),
                        ),
                      ]),
                      const SizedBox(height: 20),

                      // 2. 其他（恢复默认设置，紧随基础配置）
                      _buildSectionHeader('其他'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildListTile(
                          icon: Icons.restart_alt_rounded,
                          iconBgColor: const Color(0xFFE17055),
                          title: '恢复默认设置',
                          subtitle: '将歌词样式恢复为默认配置',
                          onTap: _restoreDefaults,
                        ),
                      ]),
                      const SizedBox(height: 20),

                      // 3. 高级配置 · 竖屏
                      _buildSectionHeader('高级配置 · 竖屏'),
                      const SizedBox(height: 8),
                      _buildCardGroup(
                        _buildSpecTiles(_portrait, 'p', _portraitAdvancedSpec),
                      ),
                      const SizedBox(height: 20),

                      // 4. 高级配置 · 横屏
                      _buildSectionHeader('高级配置 · 横屏'),
                      const SizedBox(height: 8),
                      _buildCardGroup(
                        _buildSpecTiles(
                          _landscape,
                          'l',
                          _landscapeAdvancedSpec,
                        ),
                      ),

                      const KohaneBottomInsetSpace(),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  /// 按规格表渲染高级配置项
  List<Widget> _buildSpecTiles(
    Map<String, dynamic> section,
    String sectionKey,
    List<_Spec> specs,
  ) {
    final tiles = <Widget>[];

    for (var i = 0; i < specs.length; i++) {
      final s = specs[i];

      switch (s.kind) {
        case _Kind.dslider:
        case _Kind.islider:
          tiles.add(
            _sliderTile(
              title: s.label,
              desc: s.desc,
              value: s.kind == _Kind.islider
                  ? _iv(section, s.key).toDouble()
                  : _dv(section, s.key),
              min: s.min,
              max: s.max,
              divisions: s.divisions,
              unit: s.unit,
              fractionDigits: s.fractionDigits,
              onChanged: (v) => _update(
                section,
                s.key,
                s.kind == _Kind.islider ? v.round() : v,
              ),
            ),
          );
        case _Kind.switch_:
          tiles.add(
            _switchTile(
              title: s.label,
              desc: s.desc,
              value: _bv(section, s.key),
              onChanged: (v) => _update(section, s.key, v),
            ),
          );
        case _Kind.text:
          tiles.add(_textTile(s, sectionKey, section));
        case _Kind.color:
          tiles.add(
            _colorTile(
              title: s.label,
              desc: s.desc,
              current: Color(_iv(section, s.key)),
              onChanged: (c) => _update(section, s.key, c.value),
            ),
          );
        case _Kind.weight:
          tiles.add(
            _choiceTile<FontWeight>(
              title: s.label,
              desc: s.desc,
              options: _weightOptions,
              value: LyricSettingsCodec.weightFromValue(_iv(section, s.key)),
              onChanged: (w) => _update(section, s.key, w.value),
            ),
          );
        case _Kind.position:
          tiles.add(_positionTile(s.label, s.desc, section, s.key));
      }

      if (i != specs.length - 1) {
        tiles.add(_buildDivider());
      }
    }

    return tiles;
  }

  /// 组标题
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.bold,
          color: Color.fromARGB(255, 164, 1, 1),
        ),
      ),
    );
  }

  /// 卡片外框组
  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // 裁剪 ListTile 矩形水波纹，避免圆角处溢出三角
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  /// 通用分割线
  Widget _buildDivider() {
    return Divider(
      height: 16,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: context.appColors.divider,
    );
  }

  /// 通用列表项 ListTile（沿用 SettingsPage 风格，用于非表单项入口）
  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconBgColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.appColors.iconMuted,
        size: 22,
      ),
      onTap: onTap,
    );
  }

  // ─────────────────────────────────────────────────────────────
  // 通用表单控件
  // ─────────────────────────────────────────────────────────────

  /// 滑杆配置项
  Widget _sliderTile({
    required String title,
    String? desc,
    required double value,
    required double min,
    required double max,
    required int divisions,
    String unit = '',
    int fractionDigits = 1,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.primaryText,
                  ),
                ),
              ),
              Text(
                '${value.toStringAsFixed(fractionDigits)}$unit',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6C5CE7),
                ),
              ),
            ],
          ),
          if (desc != null) ...[
            const SizedBox(height: 2),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: const Color(0xFF6C5CE7),
              inactiveTrackColor: context.appColors.divider,
              thumbColor: const Color(0xFF6C5CE7),
              overlayColor: const Color(0xFF6C5CE7).withOpacity(0.12),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  /// 开关配置项
  Widget _switchTile({
    required String title,
    String? desc,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.primaryText,
                  ),
                ),
                if (desc != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: Colors.white,
            activeTrackColor: const Color(0xFF6C5CE7),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: context.appColors.divider,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  /// 选项配置项（横屏方式 / 旋转方式 / 对齐方式 / 显示顺序 / 字重 / 横屏歌词模式）
  ///
  /// 选项 chips 用 Wrap 布局：超宽时自动换行（如旋转方式 5 个）；
  /// 外层 SizedBox 撑满整行后由 spaceEvenly 均匀分布，选项少时不会一侧空出大片
  Widget _choiceTile<T>({
    required String title,
    String? desc,
    required List<MapEntry<String, T>> options,
    required T value,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.appColors.primaryText,
            ),
          ),
          if (desc != null) ...[
            const SizedBox(height: 2),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 10),
          // 💡 外层 SizedBox 撑满整行：Wrap 默认按内容收缩宽度，
          // 不撑满的话 spaceEvenly 没有剩余空间可分配（否则修改无效）
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.start,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in options)
                  _buildChip(
                    option.key,
                    option.value == value,
                    () => onChanged(option.value),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF6C5CE7) : context.appColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? const Color(0xFF6C5CE7) : context.appColors.divider,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : context.appColors.secondaryText,
          ),
        ),
      ),
    );
  }

  /// 颜色配置项（预设色板）
  Widget _colorTile({
    required String title,
    String? desc,
    required Color current,
    required ValueChanged<Color> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.primaryText,
                  ),
                ),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: current,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.appColors.divider),
                ),
              ),
            ],
          ),
          if (desc != null) ...[
            const SizedBox(height: 2),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              for (final preset in _colorPresets)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: GestureDetector(
                    onTap: () => onChanged(Color(preset)),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(preset),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: preset == current.value
                              ? const Color(0xFF6C5CE7)
                              : context.appColors.divider,
                          width: preset == current.value ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 歌词位置四向微调配置项（横屏专属）
  Widget _positionTile(
    String title,
    String? desc,
    Map<String, dynamic> section,
    String key,
  ) {
    final position = (section[key] as Map).cast<String, dynamic>();

    Widget subRow(String subKey, String subLabel) {
      final value = (position[subKey] as num).toDouble();

      return Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              subLabel,
              style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: const Color(0xFF6C5CE7),
                inactiveTrackColor: context.appColors.divider,
                thumbColor: const Color(0xFF6C5CE7),
              ),
              child: Slider(
                value: value,
                min: 0,
                max: 200,
                divisions: 40,
                onChanged: (v) {
                  setState(() {
                    position[subKey] = v;
                  });
                  _scheduleSave();
                },
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              '${value.round()} px',
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6C5CE7),
              ),
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.appColors.primaryText,
            ),
          ),
          if (desc != null) ...[
            const SizedBox(height: 2),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 4),
          subRow('left', '左内缩'),
          subRow('top', '顶内缩'),
          subRow('right', '右内缩'),
          subRow('bottom', '底内缩'),
        ],
      ),
    );
  }

  /// 文本配置项（自定义过滤关键字，仅竖屏配置持有）
  Widget _textTile(
    _Spec spec,
    String sectionKey,
    Map<String, dynamic> section,
  ) {
    final controller = _controllerFor(
      '$sectionKey.${spec.key}',
      section[spec.key].toString(),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            spec.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.appColors.primaryText,
            ),
          ),
          if (spec.desc != null) ...[
            const SizedBox(height: 2),
            Text(
              spec.desc!,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            style: TextStyle(fontSize: 13, color: context.appColors.primaryText),
            decoration: InputDecoration(
              hintText: '以 "|" 分隔多个关键字',
              hintStyle: TextStyle(color: context.appColors.secondaryText, fontSize: 13),
              filled: true,
              fillColor: context.appColors.divider,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            onChanged: (v) => _update(section, spec.key, v),
          ),
        ],
      ),
    );
  }

  TextEditingController _controllerFor(String cacheKey, String initialValue) {
    return _textControllers.putIfAbsent(
      cacheKey,
      () => TextEditingController(text: initialValue),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// 高级配置字段规格
// ─────────────────────────────────────────────────────────────────

enum _Kind { dslider, islider, switch_, text, color, weight, position }

class _Spec {
  final String key;
  final String label;
  final String? desc;
  final _Kind kind;
  final double min;
  final double max;
  final int divisions;
  final int fractionDigits;
  final String unit;

  const _Spec._(
    this.key,
    this.label,
    this.kind, {
    this.desc,
    this.min = 0,
    this.max = 1,
    this.divisions = 10,
    this.fractionDigits = 1,
    this.unit = '',
  });

  /// 浮点滑杆
  const _Spec.d(
    String key,
    String label, {
    String? desc,
    required double min,
    required double max,
    required int divisions,
    int fractionDigits = 1,
    String unit = '',
  }) : this._(
         key,
         label,
         _Kind.dslider,
         desc: desc,
         min: min,
         max: max,
         divisions: divisions,
         fractionDigits: fractionDigits,
         unit: unit,
       );

  /// 整型滑杆
  const _Spec.i(
    String key,
    String label, {
    String? desc,
    required double min,
    required double max,
    required int divisions,
    String unit = '',
  }) : this._(
         key,
         label,
         _Kind.islider,
         desc: desc,
         min: min,
         max: max,
         divisions: divisions,
         fractionDigits: 0,
         unit: unit,
       );

  /// 开关
  const _Spec.sw(String key, String label, [String? desc])
    : this._(key, label, _Kind.switch_, desc: desc);

  /// 文本
  const _Spec.tx(String key, String label, [String? desc])
    : this._(key, label, _Kind.text, desc: desc);

  /// 颜色
  const _Spec.cl(String key, String label, [String? desc])
    : this._(key, label, _Kind.color, desc: desc);

  /// 字重
  const _Spec.wt(String key, String label, [String? desc])
    : this._(key, label, _Kind.weight, desc: desc);

  /// 歌词位置四向微调（横屏专属，value 为 {left,top,right,bottom} 嵌套 Map）
  const _Spec.pos(String key, String label, [String? desc])
    : this._(key, label, _Kind.position, desc: desc);
}

// ─────────────────────────────────────────────────────────────────
// JSON 编解码器（歌词页读取侧使用）
// ─────────────────────────────────────────────────────────────────

/// 歌词样式配置持久化结构：
///
/// {
///   "portrait": { ...LyricStyleConfig 全部字段
///                 （含 lockToPortrait——横竖屏共用的行为开关）... },
///   "landscape": { ...LandscapeLyricStyleConfig 全部字段... }
/// }
///
/// 字段名与配置类字段一一对应；特殊类型编码方式：
/// - lyricAlignment: 字符串（"left"/"center"/"right"）
/// - displayOrder: 字符串（"originalFirst"/"translationFirst"）
/// - displayMode: 字符串（"singleLine"/"multiLine"）
/// - rotationMode: 字符串（"clockwiseCycle"/"counterClockwiseCycle"/
///   "flip180"/"portraitToLandscape90"/"portraitToLandscape270"）
/// - karaokeHighlightColor: int（ARGB 值）
/// - karaokeHighlightFontWeight: int（FontWeight.value，如 400/500/700）
/// - manualRotationPosition / systemRotationPosition: 嵌套对象
///   { "left": double, "top": double, "right": double, "bottom": double }
///
/// 旧数据兼容：早期版本存在顶层 lockToPortrait 字段，
/// 现已废弃（权威值为 portrait.lockToPortrait），顶层字段被直接忽略。
/// 新增字段（displayMode / rotationMode / multiLine* / controlsAutoHideMs /
/// landscapeHeaderHideMs / songHeaderShowMs）在旧数据中缺失时
/// 自动回退默认值。
class LyricSettingsCodec {
  LyricSettingsCodec._();

  /// 数据库条目 key（整个歌词样式配置只占用这一个条目）
  static const storageKey = 'lyric_style_config';

  /// 将竖屏配置对象转为可 JSON 化的 Map（含全部字段）
  static Map<String, dynamic> defaultPortraitJson(LyricStyleConfig c) {
    return {
      'activePrimaryFontSize': c.activePrimaryFontSize,
      'activeSecondaryFontSize': c.activeSecondaryFontSize,
      'inactiveMinPrimaryFontSize': c.inactiveMinPrimaryFontSize,
      'inactiveMinSecondaryFontSize': c.inactiveMinSecondaryFontSize,
      'lineSpacing': c.lineSpacing,
      'blockPadding': c.blockPadding,
      'horizontalPadding': c.horizontalPadding,
      'activeOpacity': c.activeOpacity,
      'activeSecondaryOpacity': c.activeSecondaryOpacity,
      'inactiveBaseOpacity': c.inactiveBaseOpacity,
      'opacityDecayFactor': c.opacityDecayFactor,
      'animationDurationMs': c.animationDurationMs,
      'viewportFocusRatio': c.viewportFocusRatio,
      'filterHeaderMetadata': c.filterHeaderMetadata,
      'customMetadataKeywords': c.customMetadataKeywords,
      'lyricAlignment': c.lyricAlignment.name,
      'displayOrder': c.displayOrder.name,
      'karaokeEnabled': c.karaokeEnabled,
      'karaokeHighlightColor': c.karaokeHighlightColor.value,
      'karaokeHighlightFontWeight': c.karaokeHighlightFontWeight.value,
      'karaokeTranslationEnabled': c.karaokeTranslationEnabled,
      'hideSongInfo': c.hideSongInfo,
      'disableMeshAnimation': c.disableMeshAnimation,
      // 💡 句间/开局长间隔三点加载门槛（毫秒，便于 JSON）
      'lyricGapLoadingThresholdMs': c.lyricGapLoadingThreshold.inMilliseconds,
      'lockToPortrait': c.lockToPortrait,
      'headerTopPaddingWhenStatusBarHidden':
          c.headerTopPaddingWhenStatusBarHidden,
      'headerBottomPaddingWhenStatusBarHidden':
          c.headerBottomPaddingWhenStatusBarHidden,
      'headerHorizontalPaddingWhenStatusBarHidden':
          c.headerHorizontalPaddingWhenStatusBarHidden,
      'rotatedExtraPaddingTop': c.rotatedExtraPaddingTop,
      'rotatedExtraPaddingBottom': c.rotatedExtraPaddingBottom,
      'rotatedExtraPaddingHorizontal': c.rotatedExtraPaddingHorizontal,
    };
  }

  /// 将横屏配置对象转为可 JSON 化的 Map（含全部字段）
  static Map<String, dynamic> defaultLandscapeJson(
    LandscapeLyricStyleConfig c,
  ) {
    return {
      'displayMode': c.displayMode.name,
      'rotationMode': c.rotationMode.name,
      'activeSecondaryFontSize': c.activeSecondaryFontSize,
      'minPrimaryFontSize': c.minPrimaryFontSize,
      'lineSpacing': c.lineSpacing,
      'horizontalPadding': c.horizontalPadding,
      'activeOpacity': c.activeOpacity,
      'activeSecondaryOpacity': c.activeSecondaryOpacity,
      'animationDurationMs': c.animationDurationMs,
      'lyricAlignment': c.lyricAlignment.name,
      'displayOrder': c.displayOrder.name,
      'disableMeshAnimation': c.disableMeshAnimation,
      'karaokeEnabled': c.karaokeEnabled,
      'karaokeHighlightColor': c.karaokeHighlightColor.value,
      'karaokeHighlightFontWeight': c.karaokeHighlightFontWeight.value,
      'karaokeTranslationEnabled': c.karaokeTranslationEnabled,
      'manualRotationPosition': {
        'left': c.manualRotationPosition.left,
        'top': c.manualRotationPosition.top,
        'right': c.manualRotationPosition.right,
        'bottom': c.manualRotationPosition.bottom,
      },
      'systemRotationPosition': {
        'left': c.systemRotationPosition.left,
        'top': c.systemRotationPosition.top,
        'right': c.systemRotationPosition.right,
        'bottom': c.systemRotationPosition.bottom,
      },
      'keepScreenOnWhenLocked': c.keepScreenOnWhenLocked,
      'headerTopPaddingWhenStatusBarHidden':
          c.headerTopPaddingWhenStatusBarHidden,
      'headerBottomPaddingWhenStatusBarHidden':
          c.headerBottomPaddingWhenStatusBarHidden,
      'headerHorizontalPaddingWhenStatusBarHidden':
          c.headerHorizontalPaddingWhenStatusBarHidden,
      'rotatedExtraPaddingTop': c.rotatedExtraPaddingTop,
      'rotatedExtraPaddingBottom': c.rotatedExtraPaddingBottom,
      'rotatedExtraPaddingHorizontal': c.rotatedExtraPaddingHorizontal,
      'hideSongInfo': c.hideSongInfo,
      'multiLineActivePrimaryFontSize': c.multiLineActivePrimaryFontSize,
      'multiLineActiveSecondaryFontSize': c.multiLineActiveSecondaryFontSize,
      'multiLineInactiveMinPrimaryFontSize':
          c.multiLineInactiveMinPrimaryFontSize,
      'multiLineInactiveMinSecondaryFontSize':
          c.multiLineInactiveMinSecondaryFontSize,
      'multiLineInactiveBaseOpacity': c.multiLineInactiveBaseOpacity,
      'multiLineOpacityDecayFactor': c.multiLineOpacityDecayFactor,
      'multiLineBlockPadding': c.multiLineBlockPadding,
      'multiLineViewportFocusRatio': c.multiLineViewportFocusRatio,
      'controlsAutoHideMs': c.controlsAutoHideMs,
      'landscapeHeaderHideMs': c.landscapeHeaderHideMs,
      'songHeaderShowMs': c.songHeaderShowMs,
      // 💡 句间/开局长间隔三点加载门槛（毫秒）
      'lyricGapLoadingThresholdMs': c.lyricGapLoadingThreshold.inMilliseconds,
    };
  }

  /// 从 JSON Map 还原竖屏配置（缺字段/类型错误自动回退默认值）
  static LyricStyleConfig portraitConfigFrom(Map<String, dynamic> j) {
    const d = LyricStyleConfig();

    return LyricStyleConfig(
      activePrimaryFontSize: _d(
        j,
        'activePrimaryFontSize',
        d.activePrimaryFontSize,
      ),
      activeSecondaryFontSize: _d(
        j,
        'activeSecondaryFontSize',
        d.activeSecondaryFontSize,
      ),
      inactiveMinPrimaryFontSize: _d(
        j,
        'inactiveMinPrimaryFontSize',
        d.inactiveMinPrimaryFontSize,
      ),
      inactiveMinSecondaryFontSize: _d(
        j,
        'inactiveMinSecondaryFontSize',
        d.inactiveMinSecondaryFontSize,
      ),
      lineSpacing: _d(j, 'lineSpacing', d.lineSpacing),
      blockPadding: _d(j, 'blockPadding', d.blockPadding),
      horizontalPadding: _d(j, 'horizontalPadding', d.horizontalPadding),
      activeOpacity: _d(j, 'activeOpacity', d.activeOpacity),
      activeSecondaryOpacity: _d(
        j,
        'activeSecondaryOpacity',
        d.activeSecondaryOpacity,
      ),
      inactiveBaseOpacity: _d(j, 'inactiveBaseOpacity', d.inactiveBaseOpacity),
      opacityDecayFactor: _d(j, 'opacityDecayFactor', d.opacityDecayFactor),
      animationDurationMs: _i(j, 'animationDurationMs', d.animationDurationMs),
      viewportFocusRatio: _d(j, 'viewportFocusRatio', d.viewportFocusRatio),
      filterHeaderMetadata: _b(
        j,
        'filterHeaderMetadata',
        d.filterHeaderMetadata,
      ),
      customMetadataKeywords: _s(
        j,
        'customMetadataKeywords',
        d.customMetadataKeywords,
      ),
      lyricAlignment: _align(j, 'lyricAlignment', d.lyricAlignment),
      displayOrder: _order(j, 'displayOrder', d.displayOrder),
      karaokeEnabled: _b(j, 'karaokeEnabled', d.karaokeEnabled),
      karaokeHighlightColor: _color(
        j,
        'karaokeHighlightColor',
        d.karaokeHighlightColor,
      ),
      karaokeHighlightFontWeight: _weight(
        j,
        'karaokeHighlightFontWeight',
        d.karaokeHighlightFontWeight,
      ),
      karaokeTranslationEnabled: _b(
        j,
        'karaokeTranslationEnabled',
        d.karaokeTranslationEnabled,
      ),
      hideSongInfo: _b(j, 'hideSongInfo', d.hideSongInfo),
      disableMeshAnimation: _b(
        j,
        'disableMeshAnimation',
        d.disableMeshAnimation,
      ),
      lyricGapLoadingThreshold: Duration(
        milliseconds: _i(
          j,
          'lyricGapLoadingThresholdMs',
          d.lyricGapLoadingThreshold.inMilliseconds,
        ),
      ),
      lockToPortrait: _b(j, 'lockToPortrait', d.lockToPortrait),
      headerTopPaddingWhenStatusBarHidden: _d(
        j,
        'headerTopPaddingWhenStatusBarHidden',
        d.headerTopPaddingWhenStatusBarHidden,
      ),
      headerBottomPaddingWhenStatusBarHidden: _d(
        j,
        'headerBottomPaddingWhenStatusBarHidden',
        d.headerBottomPaddingWhenStatusBarHidden,
      ),
      headerHorizontalPaddingWhenStatusBarHidden: _d(
        j,
        'headerHorizontalPaddingWhenStatusBarHidden',
        d.headerHorizontalPaddingWhenStatusBarHidden,
      ),
      rotatedExtraPaddingTop: _d(
        j,
        'rotatedExtraPaddingTop',
        d.rotatedExtraPaddingTop,
      ),
      rotatedExtraPaddingBottom: _d(
        j,
        'rotatedExtraPaddingBottom',
        d.rotatedExtraPaddingBottom,
      ),
      rotatedExtraPaddingHorizontal: _d(
        j,
        'rotatedExtraPaddingHorizontal',
        d.rotatedExtraPaddingHorizontal,
      ),
    );
  }

  /// 从 JSON Map 还原横屏配置（缺字段/类型错误自动回退默认值）
  static LandscapeLyricStyleConfig landscapeConfigFrom(Map<String, dynamic> j) {
    const d = LandscapeLyricStyleConfig();

    return LandscapeLyricStyleConfig(
      displayMode: _displayMode(j, 'displayMode', d.displayMode),
      rotationMode: _rotationMode(j, 'rotationMode', d.rotationMode),
      activeSecondaryFontSize: _d(
        j,
        'activeSecondaryFontSize',
        d.activeSecondaryFontSize,
      ),
      minPrimaryFontSize: _d(j, 'minPrimaryFontSize', d.minPrimaryFontSize),
      lineSpacing: _d(j, 'lineSpacing', d.lineSpacing),
      horizontalPadding: _d(j, 'horizontalPadding', d.horizontalPadding),
      activeOpacity: _d(j, 'activeOpacity', d.activeOpacity),
      activeSecondaryOpacity: _d(
        j,
        'activeSecondaryOpacity',
        d.activeSecondaryOpacity,
      ),
      animationDurationMs: _i(j, 'animationDurationMs', d.animationDurationMs),
      lyricAlignment: _align(j, 'lyricAlignment', d.lyricAlignment),
      displayOrder: _order(j, 'displayOrder', d.displayOrder),
      disableMeshAnimation: _b(
        j,
        'disableMeshAnimation',
        d.disableMeshAnimation,
      ),
      karaokeEnabled: _b(j, 'karaokeEnabled', d.karaokeEnabled),
      karaokeHighlightColor: _color(
        j,
        'karaokeHighlightColor',
        d.karaokeHighlightColor,
      ),
      karaokeHighlightFontWeight: _weight(
        j,
        'karaokeHighlightFontWeight',
        d.karaokeHighlightFontWeight,
      ),
      karaokeTranslationEnabled: _b(
        j,
        'karaokeTranslationEnabled',
        d.karaokeTranslationEnabled,
      ),
      manualRotationPosition: _position(
        j,
        'manualRotationPosition',
        d.manualRotationPosition,
      ),
      systemRotationPosition: _position(
        j,
        'systemRotationPosition',
        d.systemRotationPosition,
      ),
      keepScreenOnWhenLocked: _b(
        j,
        'keepScreenOnWhenLocked',
        d.keepScreenOnWhenLocked,
      ),
      headerTopPaddingWhenStatusBarHidden: _d(
        j,
        'headerTopPaddingWhenStatusBarHidden',
        d.headerTopPaddingWhenStatusBarHidden,
      ),
      headerBottomPaddingWhenStatusBarHidden: _d(
        j,
        'headerBottomPaddingWhenStatusBarHidden',
        d.headerBottomPaddingWhenStatusBarHidden,
      ),
      headerHorizontalPaddingWhenStatusBarHidden: _d(
        j,
        'headerHorizontalPaddingWhenStatusBarHidden',
        d.headerHorizontalPaddingWhenStatusBarHidden,
      ),
      rotatedExtraPaddingTop: _d(
        j,
        'rotatedExtraPaddingTop',
        d.rotatedExtraPaddingTop,
      ),
      rotatedExtraPaddingBottom: _d(
        j,
        'rotatedExtraPaddingBottom',
        d.rotatedExtraPaddingBottom,
      ),
      rotatedExtraPaddingHorizontal: _d(
        j,
        'rotatedExtraPaddingHorizontal',
        d.rotatedExtraPaddingHorizontal,
      ),
      hideSongInfo: _b(j, 'hideSongInfo', d.hideSongInfo),
      multiLineActivePrimaryFontSize: _d(
        j,
        'multiLineActivePrimaryFontSize',
        d.multiLineActivePrimaryFontSize,
      ),
      multiLineActiveSecondaryFontSize: _d(
        j,
        'multiLineActiveSecondaryFontSize',
        d.multiLineActiveSecondaryFontSize,
      ),
      multiLineInactiveMinPrimaryFontSize: _d(
        j,
        'multiLineInactiveMinPrimaryFontSize',
        d.multiLineInactiveMinPrimaryFontSize,
      ),
      multiLineInactiveMinSecondaryFontSize: _d(
        j,
        'multiLineInactiveMinSecondaryFontSize',
        d.multiLineInactiveMinSecondaryFontSize,
      ),
      multiLineInactiveBaseOpacity: _d(
        j,
        'multiLineInactiveBaseOpacity',
        d.multiLineInactiveBaseOpacity,
      ),
      multiLineOpacityDecayFactor: _d(
        j,
        'multiLineOpacityDecayFactor',
        d.multiLineOpacityDecayFactor,
      ),
      multiLineBlockPadding: _d(
        j,
        'multiLineBlockPadding',
        d.multiLineBlockPadding,
      ),
      multiLineViewportFocusRatio: _d(
        j,
        'multiLineViewportFocusRatio',
        d.multiLineViewportFocusRatio,
      ),
      controlsAutoHideMs: _i(j, 'controlsAutoHideMs', d.controlsAutoHideMs),
      landscapeHeaderHideMs: _i(
        j,
        'landscapeHeaderHideMs',
        d.landscapeHeaderHideMs,
      ),
      songHeaderShowMs: _i(j, 'songHeaderShowMs', d.songHeaderShowMs),
      lyricGapLoadingThreshold: Duration(
        milliseconds: _i(
          j,
          'lyricGapLoadingThresholdMs',
          d.lyricGapLoadingThreshold.inMilliseconds,
        ),
      ),
    );
  }

  /// 从数据库读取完整配置；未保存过时返回默认配置。
  ///
  /// lockToPortrait 的唯一权威来源是 portrait.lockToPortrait：
  /// LyricSettingsData.lockToPortrait 即竖屏配置中的该字段。
  static Future<LyricSettingsData> load(SettingsDatabase db) async {
    final json = await db.getSettingJson(storageKey);

    final portraitJson = <String, dynamic>{};
    final landscapeJson = <String, dynamic>{};

    if (json != null) {
      final p = json['portrait'];
      if (p is Map) {
        portraitJson.addAll(Map<String, dynamic>.from(p));
      }

      final l = json['landscape'];
      if (l is Map) {
        landscapeJson.addAll(Map<String, dynamic>.from(l));
      }
    }

    final portrait = portraitConfigFrom(portraitJson);

    return LyricSettingsData(
      lockToPortrait: portrait.lockToPortrait,
      portrait: portrait,
      landscape: landscapeConfigFrom(landscapeJson),
    );
  }

  /// FontWeight 数值还原（400→normal，500→w500，其余≥700→bold）
  static FontWeight weightFromValue(int value) {
    if (value >= 700) {
      return FontWeight.bold;
    }
    if (value >= 500) {
      return FontWeight.w500;
    }
    return FontWeight.normal;
  }

  // ── 类型安全取值（类型不符时回退默认值）──

  static double _d(Map<String, dynamic> j, String key, double fallback) {
    final v = j[key];
    return v is num ? v.toDouble() : fallback;
  }

  static int _i(Map<String, dynamic> j, String key, int fallback) {
    final v = j[key];
    return v is num ? v.toInt() : fallback;
  }

  static bool _b(Map<String, dynamic> j, String key, bool fallback) {
    final v = j[key];
    return v is bool ? v : fallback;
  }

  static String _s(Map<String, dynamic> j, String key, String fallback) {
    final v = j[key];
    return v is String ? v : fallback;
  }

  static Color _color(Map<String, dynamic> j, String key, Color fallback) {
    final v = j[key];
    return v is num ? Color(v.toInt()) : fallback;
  }

  static FontWeight _weight(
    Map<String, dynamic> j,
    String key,
    FontWeight fallback,
  ) {
    final v = j[key];
    return v is num ? weightFromValue(v.toInt()) : fallback;
  }

  static TextAlign _align(
    Map<String, dynamic> j,
    String key,
    TextAlign fallback,
  ) {
    final v = j[key];
    if (v is String) {
      for (final a in TextAlign.values) {
        if (a.name == v) {
          return a;
        }
      }
    }
    return fallback;
  }

  static LyricDisplayOrder _order(
    Map<String, dynamic> j,
    String key,
    LyricDisplayOrder fallback,
  ) {
    final v = j[key];
    if (v is String) {
      for (final o in LyricDisplayOrder.values) {
        if (o.name == v) {
          return o;
        }
      }
    }
    return fallback;
  }

  static LandscapeLyricDisplayMode _displayMode(
    Map<String, dynamic> j,
    String key,
    LandscapeLyricDisplayMode fallback,
  ) {
    final v = j[key];
    if (v is String) {
      for (final m in LandscapeLyricDisplayMode.values) {
        if (m.name == v) {
          return m;
        }
      }
    }
    return fallback;
  }

  static LandscapeRotationMode _rotationMode(
    Map<String, dynamic> j,
    String key,
    LandscapeRotationMode fallback,
  ) {
    final v = j[key];
    if (v is String) {
      for (final m in LandscapeRotationMode.values) {
        if (m.name == v) {
          return m;
        }
      }
    }
    return fallback;
  }

  static LandscapeLyricPosition _position(
    Map<String, dynamic> j,
    String key,
    LandscapeLyricPosition fallback,
  ) {
    final v = j[key];
    if (v is Map) {
      final m = Map<String, dynamic>.from(v);
      return LandscapeLyricPosition(
        left: _d(m, 'left', fallback.left),
        top: _d(m, 'top', fallback.top),
        right: _d(m, 'right', fallback.right),
        bottom: _d(m, 'bottom', fallback.bottom),
      );
    }
    return fallback;
  }
}

/// 歌词设置读取结果
class LyricSettingsData {
  final bool lockToPortrait;
  final LyricStyleConfig portrait;
  final LandscapeLyricStyleConfig landscape;

  const LyricSettingsData({
    required this.lockToPortrait,
    required this.portrait,
    required this.landscape,
  });
}
