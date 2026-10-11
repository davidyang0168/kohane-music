// import 'dart:async';
// import 'package:flutter/material.dart';

// import '../../player/pages/lyrics_page.dart';
// import '../data/settings_database.dart';
// import '../../../core/widget/kohane_toast.dart';

// /// 歌词设置页。
// ///
// /// 覆盖 LyricStyleConfig（竖屏）与 LandscapeLyricStyleConfig（横屏）
// /// 的全部配置项，通过 SettingsDatabase 以单个 JSON 条目持久化：
// ///
// /// key: 'lyric_style_config'
// /// value: {
// ///   "lockToPortrait": bool,
// ///   "portrait": { ...竖屏全部字段... },
// ///   "landscape": { ...横屏全部字段（不含 lockToPortrait）... }
// /// }
// ///
// /// 修改后自动保存（400ms 防抖），也可点「恢复默认设置」重置。
// /// 歌词页读取方式见 [LyricSettingsCodec.load]。
// class LyricSettingsPage extends StatefulWidget {
//   const LyricSettingsPage({super.key});

//   @override
//   State<LyricSettingsPage> createState() => _LyricSettingsPageState();
// }

// class _LyricSettingsPageState extends State<LyricSettingsPage> {
//   final SettingsDatabase _db = SettingsDatabase();

//   /// 竖屏配置（key 与 LyricStyleConfig 字段名一一对应）
//   late Map<String, dynamic> _portrait;

//   /// 横屏配置（key 与 LandscapeLyricStyleConfig 字段名一一对应）
//   late Map<String, dynamic> _landscape;

//   /// 横屏方式（页面级行为开关，横竖屏共用）
//   bool _lockToPortrait = false;

//   /// 是否已从数据库加载完成（加载前不渲染表单，避免默认值闪烁）
//   bool _loaded = false;

//   /// 保存防抖计时器
//   Timer? _debounce;

//   /// 文本配置项的控制器缓存（按 sectionKey.key 缓存，避免重建丢失输入）
//   final Map<String, TextEditingController> _textControllers = {};

//   // ─────────────────────────────────────────────────────────────
//   // 高级配置字段规格（竖屏/横屏共用，默认值各自来自两个配置类）
//   // ─────────────────────────────────────────────────────────────

//   static const _advancedSpec = <_Spec>[
//     // 字号与间距
//     _Spec.d(
//       'activeSecondaryFontSize',
//       '选中副歌词字号',
//       min: 12,
//       max: 24,
//       divisions: 12,
//       unit: ' sp',
//       fractionDigits: 0,
//     ),
//     _Spec.d(
//       'inactiveMinPrimaryFontSize',
//       '未选中主歌词最小字号',
//       min: 10,
//       max: 18,
//       divisions: 8,
//       unit: ' sp',
//       fractionDigits: 0,
//     ),
//     _Spec.d(
//       'inactiveMinSecondaryFontSize',
//       '未选中副歌词最小字号',
//       min: 8,
//       max: 14,
//       divisions: 6,
//       unit: ' sp',
//       fractionDigits: 0,
//     ),
//     _Spec.d('lineSpacing', '主副歌词行间距', min: 2, max: 16, divisions: 28),
//     _Spec.d(
//       'blockPadding',
//       '歌词块上下间距',
//       min: 12,
//       max: 40,
//       divisions: 28,
//       unit: ' px',
//       fractionDigits: 0,
//     ),
//     _Spec.d(
//       'horizontalPadding',
//       '歌词左右边距',
//       min: 16,
//       max: 48,
//       divisions: 32,
//       unit: ' px',
//       fractionDigits: 0,
//     ),
//     // 透明度
//     _Spec.d(
//       'activeOpacity',
//       '选中行不透明度',
//       min: 0,
//       max: 1,
//       divisions: 20,
//       fractionDigits: 2,
//     ),
//     _Spec.d(
//       'activeSecondaryOpacity',
//       '选中行副歌词不透明度',
//       min: 0,
//       max: 1,
//       divisions: 20,
//       fractionDigits: 2,
//     ),
//     _Spec.d(
//       'inactiveBaseOpacity',
//       '未选中行基础不透明度',
//       min: 0,
//       max: 1,
//       divisions: 20,
//       fractionDigits: 2,
//     ),
//     _Spec.d(
//       'opacityDecayFactor',
//       '不透明度衰减系数',
//       min: 0.03,
//       max: 0.2,
//       divisions: 17,
//       fractionDigits: 2,
//     ),
//     // 动画与焦点
//     _Spec.i(
//       'animationDurationMs',
//       '滚动动画时长',
//       min: 200,
//       max: 800,
//       divisions: 30,
//       unit: ' ms',
//     ),
//     _Spec.d(
//       'viewportFocusRatio',
//       '当前行焦点位置',
//       min: 0.2,
//       max: 0.6,
//       divisions: 40,
//       fractionDigits: 2,
//     ),
//     // 解析与过滤
//     _Spec.sw('filterHeaderMetadata', '自动过滤开头制作人员信息', '过滤歌词开头的作词/作曲等元数据行'),
//     _Spec.tx('customMetadataKeywords', '自定义过滤关键字', '以 "|" 分隔，修改后需重新加载歌词才会生效'),
//     // 卡拉OK逐字
//     _Spec.sw('karaokeEnabled', '启用卡拉OK逐字高亮', '需要歌词原文行带逐字时间轴'),
//     _Spec.cl('karaokeHighlightColor', '已唱部分高亮颜色'),
//     _Spec.wt('karaokeHighlightFontWeight', '已唱部分字重'),
//     _Spec.sw('karaokeTranslationEnabled', '译文行逐字高亮', '译文行同样需要带逐字时间轴'),
//     // 显示
//     _Spec.sw('hideSongInfo', '隐藏顶部歌曲信息', '沉浸模式：Header 只保留右侧操作按钮'),
//     // 边距微调（lockToPortrait=false 系统横屏时生效）
//     _Spec.d(
//       'headerTopPaddingWhenStatusBarHidden',
//       '状态栏隐藏时 Header 顶距',
//       desc: '仅「系统旋转」横屏（状态栏自动隐藏）时生效',
//       min: 0,
//       max: 12,
//       divisions: 24,
//       unit: ' px',
//     ),
//     _Spec.d(
//       'headerBottomPaddingWhenStatusBarHidden',
//       '状态栏隐藏时 Header 底距',
//       desc: '仅「系统旋转」横屏时生效',
//       min: 0,
//       max: 12,
//       divisions: 24,
//       unit: ' px',
//     ),
//     _Spec.d(
//       'headerHorizontalPaddingWhenStatusBarHidden',
//       '状态栏隐藏时 Header 左右边距',
//       desc: '仅「系统旋转」横屏时生效',
//       min: 16,
//       max: 32,
//       divisions: 16,
//       unit: ' px',
//       fractionDigits: 0,
//     ),
//     // 边距微调（lockToPortrait=true 旋转按钮横屏时生效）
//     _Spec.d(
//       'rotatedExtraPaddingTop',
//       '旋转状态额外偏移 - 上',
//       desc: '仅旋转按钮进入 90°/180°/270° 时生效',
//       min: 0,
//       max: 24,
//       divisions: 48,
//       unit: ' px',
//     ),
//     _Spec.d(
//       'rotatedExtraPaddingBottom',
//       '旋转状态额外偏移 - 下',
//       desc: '仅旋转按钮进入 90°/180°/270° 时生效',
//       min: 0,
//       max: 24,
//       divisions: 48,
//       unit: ' px',
//     ),
//     _Spec.d(
//       'rotatedExtraPaddingHorizontal',
//       '旋转状态额外偏移 - 水平',
//       desc: '仅旋转按钮进入 90°/180°/270° 时生效',
//       min: 0,
//       max: 24,
//       divisions: 48,
//       unit: ' px',
//     ),
//   ];

//   static const _alignOptions = <MapEntry<String, TextAlign>>[
//     MapEntry('左对齐', TextAlign.left),
//     MapEntry('居中', TextAlign.center),
//     MapEntry('右对齐', TextAlign.right),
//   ];

//   static const _weightOptions = <MapEntry<String, FontWeight>>[
//     MapEntry('常规', FontWeight.normal),
//     MapEntry('中等', FontWeight.w500),
//     MapEntry('粗体', FontWeight.bold),
//   ];

//   static const _colorPresets = <int>[
//     0xFFFFD54F,
//     0xFF74B9FF,
//     0xFF55EFC4,
//     0xFFFF7675,
//     0xFFFFFFFF,
//     0xFF00CEC9,
//     0xFF6C5CE7,
//     0xFFE84393,
//   ];

//   @override
//   void initState() {
//     super.initState();

//     _portrait = LyricSettingsCodec.defaultJson(const LyricStyleConfig());
//     _landscape = LyricSettingsCodec.defaultJson(
//       const LandscapeLyricStyleConfig(),
//     );
//     _lockToPortrait = const LyricStyleConfig().lockToPortrait;

//     _loadSettings();
//   }

//   @override
//   void dispose() {
//     _debounce?.cancel();
//     for (final controller in _textControllers.values) {
//       controller.dispose();
//     }
//     super.dispose();
//   }

//   // ─────────────────────────────────────────────────────────────
//   // 数据加载 / 保存
//   // ─────────────────────────────────────────────────────────────

//   Future<void> _loadSettings() async {
//     final json = await _db.getSettingJson(LyricSettingsCodec.storageKey);

//     if (!mounted) {
//       return;
//     }

//     if (json != null) {
//       _lockToPortrait = json['lockToPortrait'] == true;

//       final p = json['portrait'];
//       if (p is Map) {
//         // 经过 Codec 解析再序列化：未知字段丢弃、类型错误回退默认值
//         _portrait = LyricSettingsCodec.defaultJson(
//           LyricSettingsCodec.portraitConfigFrom(Map<String, dynamic>.from(p)),
//         );
//       }

//       final l = json['landscape'];
//       if (l is Map) {
//         _landscape = LyricSettingsCodec.defaultJson(
//           LyricSettingsCodec.landscapeConfigFrom(Map<String, dynamic>.from(l)),
//         );
//       }
//     }

//     _syncTextControllers();

//     setState(() {
//       _loaded = true;
//     });
//   }

//   Map<String, dynamic> _toJson() {
//     return {
//       'lockToPortrait': _lockToPortrait,
//       'portrait': Map<String, dynamic>.from(_portrait),
//       'landscape': Map<String, dynamic>.from(_landscape),
//     };
//   }

//   void _update(Map<String, dynamic> section, String key, dynamic value) {
//     setState(() {
//       section[key] = value;
//     });
//     _scheduleSave();
//   }

//   /// 400ms 防抖自动保存，避免拖动滑杆时频繁写库
//   void _scheduleSave() {
//     _debounce?.cancel();
//     _debounce = Timer(const Duration(milliseconds: 400), _save);
//   }

//   Future<void> _save() async {
//     try {
//       await _db.setSettingJson(
//         key: LyricSettingsCodec.storageKey,
//         value: _toJson(),
//         shortDescription: '歌词样式配置',
//         fullDescription: '歌词页竖屏/横屏样式、解析过滤与行为配置（JSON）',
//       );
//     } catch (e) {
//       if (mounted) {
//         KohaneToast.error(context, '歌词设置保存失败：$e');
//       }
//     }
//   }

//   /// 恢复默认设置。
//   ///
//   /// 立即保存到数据库（不走防抖），
//   /// 避免用户恢复后立刻退出页面导致定时器被 dispose 取消、保存丢失。
//   void _restoreDefaults() {
//     setState(() {
//       _portrait = LyricSettingsCodec.defaultJson(const LyricStyleConfig());
//       _landscape = LyricSettingsCodec.defaultJson(
//         const LandscapeLyricStyleConfig(),
//       );
//       _lockToPortrait = const LyricStyleConfig().lockToPortrait;
//       _syncTextControllers();
//     });

//     // 先取消可能挂起的防抖保存，避免与本次立即保存重复写库
//     _debounce?.cancel();
//     // ignore: discarded_futures
//     _save();

//     KohaneToast.success(context, '已恢复默认设置', bottomOffset: 100);
//   }


//   void _syncTextControllers() {
//     const sections = {'p': 'portrait', 'l': 'landscape'};
//     final maps = {'p': _portrait, 'l': _landscape};

//     for (final entry in sections.entries) {
//       final controller =
//           _textControllers['${entry.key}.customMetadataKeywords'];
//       if (controller != null) {
//         controller.text = maps[entry.key]!['customMetadataKeywords'].toString();
//       }
//     }
//   }

//   // ─────────────────────────────────────────────────────────────
//   // 类型安全取值
//   // ─────────────────────────────────────────────────────────────

//   double _dv(Map<String, dynamic> m, String key) => (m[key] as num).toDouble();

//   int _iv(Map<String, dynamic> m, String key) => (m[key] as num).toInt();

//   bool _bv(Map<String, dynamic> m, String key) => m[key] == true;

//   TextAlign _alignOf(Map<String, dynamic> m) {
//     final v = m['lyricAlignment'];
//     for (final a in TextAlign.values) {
//       if (a.name == v) {
//         return a;
//       }
//     }
//     return TextAlign.center;
//   }

//   // ─────────────────────────────────────────────────────────────
//   // 界面构建
//   // ─────────────────────────────────────────────────────────────

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xFFF7F9FC),
//       appBar: AppBar(
//         backgroundColor: const Color(0xFFF7F9FC),
//         elevation: 0,
//         centerTitle: false,
//         title: const Text(
//           '歌词设置',
//           style: TextStyle(
//             color: Color(0xFF2D3436),
//             fontSize: 24,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//       ),
//       body: !_loaded
//           ? const Center(child: CircularProgressIndicator())
//           : CustomScrollView(
//               slivers: [
//                 SliverPadding(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 16,
//                     vertical: 8,
//                   ),
//                   sliver: SliverList(
//                     delegate: SliverChildListDelegate([
//                       // 提示
//                       const Padding(
//                         padding: EdgeInsets.only(left: 4, bottom: 4),
//                         child: Text(
//                           '修改后自动保存到本地，无需手动确认',
//                           style: TextStyle(
//                             fontSize: 12,
//                             color: Color(0xFF636E72),
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 12),

//                       // 1. 基础配置
//                       _buildSectionHeader('基础配置'),
//                       const SizedBox(height: 8),
//                       _buildCardGroup([
//                         // 横屏方式（系统/按钮）
//                         _choiceTile<bool>(
//                           title: '横屏方式',
//                           desc:
//                               '系统旋转：跟随系统方向，旋转按钮隐藏；'
//                               '旋转按钮：进入页面固定竖屏，由旋转按钮控制横屏',
//                           options: const [
//                             MapEntry('系统旋转', false),
//                             MapEntry('旋转按钮', true),
//                           ],
//                           value: _lockToPortrait,
//                           onChanged: (v) {
//                             setState(() {
//                               _lockToPortrait = v;
//                             });
//                             _scheduleSave();
//                           },
//                         ),
//                         _buildDivider(),
//                         // 选中的主歌词字号（竖屏）
//                         _sliderTile(
//                           title: '选中的主歌词字号（竖屏）',
//                           value: _dv(_portrait, 'activePrimaryFontSize'),
//                           min: 16,
//                           max: 32,
//                           divisions: 16,
//                           unit: ' sp',
//                           fractionDigits: 0,
//                           onChanged: (v) =>
//                               _update(_portrait, 'activePrimaryFontSize', v),
//                         ),
//                         _buildDivider(),
//                         // 选中的主歌词字号（横屏）
//                         _sliderTile(
//                           title: '选中的主歌词字号（横屏）',
//                           value: _dv(_landscape, 'activePrimaryFontSize'),
//                           min: 16,
//                           max: 32,
//                           divisions: 16,
//                           unit: ' sp',
//                           fractionDigits: 0,
//                           onChanged: (v) =>
//                               _update(_landscape, 'activePrimaryFontSize', v),
//                         ),
//                         _buildDivider(),
//                         // 歌词对齐方式（竖屏）
//                         _choiceTile<TextAlign>(
//                           title: '歌词对齐方式（竖屏）',
//                           options: _alignOptions,
//                           value: _alignOf(_portrait),
//                           onChanged: (v) =>
//                               _update(_portrait, 'lyricAlignment', v.name),
//                         ),
//                         _buildDivider(),
//                         // 歌词对齐方式（横屏）
//                         _choiceTile<TextAlign>(
//                           title: '歌词对齐方式（横屏）',
//                           options: _alignOptions,
//                           value: _alignOf(_landscape),
//                           onChanged: (v) =>
//                               _update(_landscape, 'lyricAlignment', v.name),
//                         ),
//                         _buildDivider(),
//                         // 是否开启动态效果（同时作用于横竖屏）
//                         _switchTile(
//                           title: '开启动态网格效果',
//                           desc: '关闭后网格渐变背景静止，省电、降发热、减少眩晕感',
//                           value:
//                               _bv(_portrait, 'disableMeshAnimation') == false,
//                           onChanged: (v) {
//                             setState(() {
//                               _portrait['disableMeshAnimation'] = !v;
//                               _landscape['disableMeshAnimation'] = !v;
//                             });
//                             _scheduleSave();
//                           },
//                         ),
//                       ]),
//                       const SizedBox(height: 20),

//                       // 2. 高级配置 · 竖屏
//                       _buildSectionHeader('高级配置 · 竖屏'),
//                       const SizedBox(height: 8),
//                       _buildCardGroup(
//                         _buildSpecTiles(_portrait, 'p', _advancedSpec),
//                       ),
//                       const SizedBox(height: 20),

//                       // 3. 高级配置 · 横屏
//                       _buildSectionHeader('高级配置 · 横屏'),
//                       const SizedBox(height: 8),
//                       _buildCardGroup(
//                         _buildSpecTiles(_landscape, 'l', _advancedSpec),
//                       ),
//                       const SizedBox(height: 20),

//                       // 4. 其他
//                       _buildSectionHeader('其他'),
//                       const SizedBox(height: 8),
//                       _buildCardGroup([
//                         _buildListTile(
//                           icon: Icons.restart_alt_rounded,
//                           iconBgColor: const Color(0xFFE17055),
//                           title: '恢复默认设置',
//                           subtitle: '将歌词样式恢复为默认配置',
//                           onTap: _restoreDefaults,
//                         ),
//                       ]),

//                       // 统一保留底部 100 像素留白
//                       const SizedBox(height: 100),
//                     ]),
//                   ),
//                 ),
//               ],
//             ),
//     );
//   }

//   /// 按规格表渲染高级配置项
//   List<Widget> _buildSpecTiles(
//     Map<String, dynamic> section,
//     String sectionKey,
//     List<_Spec> specs,
//   ) {
//     final tiles = <Widget>[];

//     for (var i = 0; i < specs.length; i++) {
//       final s = specs[i];

//       switch (s.kind) {
//         case _Kind.dslider:
//         case _Kind.islider:
//           tiles.add(
//             _sliderTile(
//               title: s.label,
//               desc: s.desc,
//               value: s.kind == _Kind.islider
//                   ? _iv(section, s.key).toDouble()
//                   : _dv(section, s.key),
//               min: s.min,
//               max: s.max,
//               divisions: s.divisions,
//               unit: s.unit,
//               fractionDigits: s.fractionDigits,
//               onChanged: (v) => _update(
//                 section,
//                 s.key,
//                 s.kind == _Kind.islider ? v.round() : v,
//               ),
//             ),
//           );
//         case _Kind.switch_:
//           tiles.add(
//             _switchTile(
//               title: s.label,
//               desc: s.desc,
//               value: _bv(section, s.key),
//               onChanged: (v) => _update(section, s.key, v),
//             ),
//           );
//         case _Kind.text:
//           tiles.add(_textTile(s, sectionKey, section));
//         case _Kind.color:
//           tiles.add(
//             _colorTile(
//               title: s.label,
//               desc: s.desc,
//               current: Color(_iv(section, s.key)),
//               onChanged: (c) => _update(section, s.key, c.value),
//             ),
//           );
//         case _Kind.weight:
//           tiles.add(
//             _choiceTile<FontWeight>(
//               title: s.label,
//               desc: s.desc,
//               options: _weightOptions,
//               value: LyricSettingsCodec.weightFromValue(_iv(section, s.key)),
//               onChanged: (w) => _update(section, s.key, w.value),
//             ),
//           );
//       }

//       if (i != specs.length - 1) {
//         tiles.add(_buildDivider());
//       }
//     }

//     return tiles;
//   }

//   /// 组标题
//   Widget _buildSectionHeader(String title) {
//     return Padding(
//       padding: const EdgeInsets.only(left: 4),
//       child: Text(
//         title,
//         style: const TextStyle(
//           fontSize: 14,
//           fontWeight: FontWeight.bold,
//           color: Color(0xFF636E72),
//         ),
//       ),
//     );
//   }

//   /// 卡片外框组
//   Widget _buildCardGroup(List<Widget> children) {
//     return Container(
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.02),
//             blurRadius: 10,
//             offset: const Offset(0, 2),
//           ),
//         ],
//       ),
//       child: Column(children: children),
//     );
//   }

//   /// 通用分割线
//   Widget _buildDivider() {
//     return const Divider(
//       height: 1,
//       thickness: 0.6,
//       indent: 16,
//       endIndent: 16,
//       color: Color(0xFFF1F2F6),
//     );
//   }

//   /// 通用列表项 ListTile（沿用 SettingPage 风格，用于非表单项入口）
//   Widget _buildListTile({
//     required IconData icon,
//     required Color iconBgColor,
//     required String title,
//     String? subtitle,
//     required VoidCallback onTap,
//   }) {
//     return ListTile(
//       contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
//       leading: Container(
//         padding: const EdgeInsets.all(8),
//         decoration: BoxDecoration(
//           color: iconBgColor.withOpacity(0.12),
//           borderRadius: BorderRadius.circular(12),
//         ),
//         child: Icon(icon, color: iconBgColor, size: 20),
//       ),
//       title: Text(
//         title,
//         style: const TextStyle(
//           fontSize: 15,
//           fontWeight: FontWeight.w600,
//           color: Color(0xFF2D3436),
//         ),
//       ),
//       subtitle: subtitle != null
//           ? Text(
//               subtitle,
//               style: const TextStyle(fontSize: 12, color: Colors.grey),
//             )
//           : null,
//       trailing: const Icon(
//         Icons.chevron_right_rounded,
//         color: Color(0xFFDFE6E9),
//         size: 22,
//       ),
//       onTap: onTap,
//     );
//   }

//   // ─────────────────────────────────────────────────────────────
//   // 通用表单控件
//   // ─────────────────────────────────────────────────────────────

//   /// 滑杆配置项
//   Widget _sliderTile({
//     required String title,
//     String? desc,
//     required double value,
//     required double min,
//     required double max,
//     required int divisions,
//     String unit = '',
//     int fractionDigits = 1,
//     required ValueChanged<double> onChanged,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Expanded(
//                 child: Text(
//                   title,
//                   style: const TextStyle(
//                     fontSize: 15,
//                     fontWeight: FontWeight.w600,
//                     color: Color(0xFF2D3436),
//                   ),
//                 ),
//               ),
//               Text(
//                 '${value.toStringAsFixed(fractionDigits)}$unit',
//                 style: const TextStyle(
//                   fontSize: 13,
//                   fontWeight: FontWeight.w600,
//                   color: Color(0xFF6C5CE7),
//                 ),
//               ),
//             ],
//           ),
//           if (desc != null) ...[
//             const SizedBox(height: 2),
//             Text(
//               desc,
//               style: const TextStyle(fontSize: 12, color: Colors.grey),
//             ),
//           ],
//           SliderTheme(
//             data: SliderTheme.of(context).copyWith(
//               trackHeight: 3,
//               thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
//               overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
//               activeTrackColor: const Color(0xFF6C5CE7),
//               inactiveTrackColor: const Color(0xFFEDEEF7),
//               thumbColor: const Color(0xFF6C5CE7),
//               overlayColor: const Color(0xFF6C5CE7).withOpacity(0.12),
//             ),
//             child: Slider(
//               value: value,
//               min: min,
//               max: max,
//               divisions: divisions,
//               onChanged: onChanged,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   /// 开关配置项
//   Widget _switchTile({
//     required String title,
//     String? desc,
//     required bool value,
//     required ValueChanged<bool> onChanged,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   title,
//                   style: const TextStyle(
//                     fontSize: 15,
//                     fontWeight: FontWeight.w600,
//                     color: Color(0xFF2D3436),
//                   ),
//                 ),
//                 if (desc != null) ...[
//                   const SizedBox(height: 2),
//                   Text(
//                     desc,
//                     style: const TextStyle(fontSize: 12, color: Colors.grey),
//                   ),
//                 ],
//               ],
//             ),
//           ),
//           Switch(
//             value: value,
//             activeColor: Colors.white,
//             activeTrackColor: const Color(0xFF6C5CE7),
//             inactiveThumbColor: Colors.white,
//             inactiveTrackColor: const Color(0xFFE4E6F0),
//             onChanged: onChanged,
//           ),
//         ],
//       ),
//     );
//   }

//   /// 选项配置项（横屏方式 / 对齐方式 / 字重）
//   Widget _choiceTile<T>({
//     required String title,
//     String? desc,
//     required List<MapEntry<String, T>> options,
//     required T value,
//     required ValueChanged<T> onChanged,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: const TextStyle(
//               fontSize: 15,
//               fontWeight: FontWeight.w600,
//               color: Color(0xFF2D3436),
//             ),
//           ),
//           if (desc != null) ...[
//             const SizedBox(height: 2),
//             Text(
//               desc,
//               style: const TextStyle(fontSize: 12, color: Colors.grey),
//             ),
//           ],
//           const SizedBox(height: 10),
//           Row(
//             children: [
//               for (final option in options)
//                 Padding(
//                   padding: const EdgeInsets.only(right: 8),
//                   child: _buildChip(
//                     option.key,
//                     option.value == value,
//                     () => onChanged(option.value),
//                   ),
//                 ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildChip(String label, bool selected, VoidCallback onTap) {
//     return GestureDetector(
//       onTap: onTap,
//       child: AnimatedContainer(
//         duration: const Duration(milliseconds: 150),
//         padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
//         decoration: BoxDecoration(
//           color: selected ? const Color(0xFF6C5CE7) : Colors.white,
//           borderRadius: BorderRadius.circular(20),
//           border: Border.all(
//             color: selected ? const Color(0xFF6C5CE7) : const Color(0xFFE4E6F0),
//           ),
//         ),
//         child: Text(
//           label,
//           style: TextStyle(
//             fontSize: 13,
//             fontWeight: FontWeight.w600,
//             color: selected ? Colors.white : const Color(0xFF636E72),
//           ),
//         ),
//       ),
//     );
//   }

//   /// 颜色配置项（预设色板）
//   Widget _colorTile({
//     required String title,
//     String? desc,
//     required Color current,
//     required ValueChanged<Color> onChanged,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Expanded(
//                 child: Text(
//                   title,
//                   style: const TextStyle(
//                     fontSize: 15,
//                     fontWeight: FontWeight.w600,
//                     color: Color(0xFF2D3436),
//                   ),
//                 ),
//               ),
//               Container(
//                 width: 18,
//                 height: 18,
//                 decoration: BoxDecoration(
//                   color: current,
//                   shape: BoxShape.circle,
//                   border: Border.all(color: const Color(0xFFE4E6F0)),
//                 ),
//               ),
//             ],
//           ),
//           if (desc != null) ...[
//             const SizedBox(height: 2),
//             Text(
//               desc,
//               style: const TextStyle(fontSize: 12, color: Colors.grey),
//             ),
//           ],
//           const SizedBox(height: 10),
//           Row(
//             children: [
//               for (final preset in _colorPresets)
//                 Padding(
//                   padding: const EdgeInsets.only(right: 10),
//                   child: GestureDetector(
//                     onTap: () => onChanged(Color(preset)),
//                     child: Container(
//                       width: 24,
//                       height: 24,
//                       decoration: BoxDecoration(
//                         color: Color(preset),
//                         shape: BoxShape.circle,
//                         border: Border.all(
//                           color: preset == current.value
//                               ? const Color(0xFF6C5CE7)
//                               : const Color(0xFFE4E6F0),
//                           width: preset == current.value ? 2.5 : 1,
//                         ),
//                       ),
//                     ),
//                   ),
//                 ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   /// 文本配置项（自定义过滤关键字）
//   Widget _textTile(
//     _Spec spec,
//     String sectionKey,
//     Map<String, dynamic> section,
//   ) {
//     final controller = _controllerFor(
//       '$sectionKey.${spec.key}',
//       section[spec.key].toString(),
//     );

//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             spec.label,
//             style: const TextStyle(
//               fontSize: 15,
//               fontWeight: FontWeight.w600,
//               color: Color(0xFF2D3436),
//             ),
//           ),
//           if (spec.desc != null) ...[
//             const SizedBox(height: 2),
//             Text(
//               spec.desc!,
//               style: const TextStyle(fontSize: 12, color: Colors.grey),
//             ),
//           ],
//           const SizedBox(height: 8),
//           TextField(
//             controller: controller,
//             minLines: 1,
//             maxLines: 3,
//             style: const TextStyle(fontSize: 13, color: Color(0xFF2D3436)),
//             decoration: InputDecoration(
//               hintText: '以 "|" 分隔多个关键字',
//               hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
//               filled: true,
//               fillColor: const Color(0xFFF2F3F7),
//               border: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(12),
//                 borderSide: BorderSide.none,
//               ),
//               contentPadding: const EdgeInsets.symmetric(
//                 horizontal: 12,
//                 vertical: 10,
//               ),
//             ),
//             onChanged: (v) => _update(section, spec.key, v),
//           ),
//         ],
//       ),
//     );
//   }

//   TextEditingController _controllerFor(String cacheKey, String initialValue) {
//     return _textControllers.putIfAbsent(
//       cacheKey,
//       () => TextEditingController(text: initialValue),
//     );
//   }
// }

// // ─────────────────────────────────────────────────────────────────
// // 高级配置字段规格
// // ─────────────────────────────────────────────────────────────────

// enum _Kind { dslider, islider, switch_, text, color, weight }

// class _Spec {
//   final String key;
//   final String label;
//   final String? desc;
//   final _Kind kind;
//   final double min;
//   final double max;
//   final int divisions;
//   final int fractionDigits;
//   final String unit;

//   const _Spec._(
//     this.key,
//     this.label,
//     this.kind, {
//     this.desc,
//     this.min = 0,
//     this.max = 1,
//     this.divisions = 10,
//     this.fractionDigits = 1,
//     this.unit = '',
//   });

//   /// 浮点滑杆
//   const _Spec.d(
//     String key,
//     String label, {
//     String? desc,
//     required double min,
//     required double max,
//     required int divisions,
//     int fractionDigits = 1,
//     String unit = '',
//   }) : this._(
//          key,
//          label,
//          _Kind.dslider,
//          desc: desc,
//          min: min,
//          max: max,
//          divisions: divisions,
//          fractionDigits: fractionDigits,
//          unit: unit,
//        );

//   /// 整型滑杆
//   const _Spec.i(
//     String key,
//     String label, {
//     String? desc,
//     required double min,
//     required double max,
//     required int divisions,
//     String unit = '',
//   }) : this._(
//          key,
//          label,
//          _Kind.islider,
//          desc: desc,
//          min: min,
//          max: max,
//          divisions: divisions,
//          fractionDigits: 0,
//          unit: unit,
//        );

//   /// 开关
//   const _Spec.sw(String key, String label, [String? desc])
//     : this._(key, label, _Kind.switch_, desc: desc);

//   /// 文本
//   const _Spec.tx(String key, String label, [String? desc])
//     : this._(key, label, _Kind.text, desc: desc);

//   /// 颜色
//   const _Spec.cl(String key, String label, [String? desc])
//     : this._(key, label, _Kind.color, desc: desc);

//   /// 字重
//   const _Spec.wt(String key, String label, [String? desc])
//     : this._(key, label, _Kind.weight, desc: desc);
// }

// // ─────────────────────────────────────────────────────────────────
// // JSON 编解码器（歌词页读取侧使用）
// // ─────────────────────────────────────────────────────────────────

// /// 歌词样式配置持久化结构：
// ///
// /// {
// ///   "lockToPortrait": bool,
// ///   "portrait": { ...LyricStyleConfig 全部字段... },
// ///   "landscape": { ...LandscapeLyricStyleConfig 全部字段（不含 lockToPortrait）... }
// /// }
// ///
// /// 字段名与 LyricStyleConfig 一一对应；特殊类型编码方式：
// /// - lyricAlignment: 字符串（"left"/"center"/"right"）
// /// - karaokeHighlightColor: int（ARGB 值）
// /// - karaokeHighlightFontWeight: int（FontWeight.value，如 400/500/700）
// class LyricSettingsCodec {
//   LyricSettingsCodec._();

//   /// 数据库条目 key（整个歌词样式配置只占用这一个条目）
//   static const storageKey = 'lyric_style_config';

//   /// 将配置对象转为可 JSON 化的 Map（含全部字段）
//   static Map<String, dynamic> defaultJson(LyricStyleConfig c) {
//     return {
//       'activePrimaryFontSize': c.activePrimaryFontSize,
//       'activeSecondaryFontSize': c.activeSecondaryFontSize,
//       'inactiveMinPrimaryFontSize': c.inactiveMinPrimaryFontSize,
//       'inactiveMinSecondaryFontSize': c.inactiveMinSecondaryFontSize,
//       'lineSpacing': c.lineSpacing,
//       'blockPadding': c.blockPadding,
//       'horizontalPadding': c.horizontalPadding,
//       'activeOpacity': c.activeOpacity,
//       'activeSecondaryOpacity': c.activeSecondaryOpacity,
//       'inactiveBaseOpacity': c.inactiveBaseOpacity,
//       'opacityDecayFactor': c.opacityDecayFactor,
//       'animationDurationMs': c.animationDurationMs,
//       'viewportFocusRatio': c.viewportFocusRatio,
//       'filterHeaderMetadata': c.filterHeaderMetadata,
//       'customMetadataKeywords': c.customMetadataKeywords,
//       'lyricAlignment': c.lyricAlignment.name,
//       'karaokeEnabled': c.karaokeEnabled,
//       'karaokeHighlightColor': c.karaokeHighlightColor.value,
//       'karaokeHighlightFontWeight': c.karaokeHighlightFontWeight.value,
//       'karaokeTranslationEnabled': c.karaokeTranslationEnabled,
//       'hideSongInfo': c.hideSongInfo,
//       'disableMeshAnimation': c.disableMeshAnimation,
//       'lockToPortrait': c.lockToPortrait,
//       'headerTopPaddingWhenStatusBarHidden':
//           c.headerTopPaddingWhenStatusBarHidden,
//       'headerBottomPaddingWhenStatusBarHidden':
//           c.headerBottomPaddingWhenStatusBarHidden,
//       'headerHorizontalPaddingWhenStatusBarHidden':
//           c.headerHorizontalPaddingWhenStatusBarHidden,
//       'rotatedExtraPaddingTop': c.rotatedExtraPaddingTop,
//       'rotatedExtraPaddingBottom': c.rotatedExtraPaddingBottom,
//       'rotatedExtraPaddingHorizontal': c.rotatedExtraPaddingHorizontal,
//     };
//   }

//   /// 从 JSON Map 还原竖屏配置（缺字段/类型错误自动回退默认值）
//   static LyricStyleConfig portraitConfigFrom(Map<String, dynamic> j) {
//     const d = LyricStyleConfig();

//     return LyricStyleConfig(
//       activePrimaryFontSize: _d(
//         j,
//         'activePrimaryFontSize',
//         d.activePrimaryFontSize,
//       ),
//       activeSecondaryFontSize: _d(
//         j,
//         'activeSecondaryFontSize',
//         d.activeSecondaryFontSize,
//       ),
//       inactiveMinPrimaryFontSize: _d(
//         j,
//         'inactiveMinPrimaryFontSize',
//         d.inactiveMinPrimaryFontSize,
//       ),
//       inactiveMinSecondaryFontSize: _d(
//         j,
//         'inactiveMinSecondaryFontSize',
//         d.inactiveMinSecondaryFontSize,
//       ),
//       lineSpacing: _d(j, 'lineSpacing', d.lineSpacing),
//       blockPadding: _d(j, 'blockPadding', d.blockPadding),
//       horizontalPadding: _d(j, 'horizontalPadding', d.horizontalPadding),
//       activeOpacity: _d(j, 'activeOpacity', d.activeOpacity),
//       activeSecondaryOpacity: _d(
//         j,
//         'activeSecondaryOpacity',
//         d.activeSecondaryOpacity,
//       ),
//       inactiveBaseOpacity: _d(j, 'inactiveBaseOpacity', d.inactiveBaseOpacity),
//       opacityDecayFactor: _d(j, 'opacityDecayFactor', d.opacityDecayFactor),
//       animationDurationMs: _i(j, 'animationDurationMs', d.animationDurationMs),
//       viewportFocusRatio: _d(j, 'viewportFocusRatio', d.viewportFocusRatio),
//       filterHeaderMetadata: _b(
//         j,
//         'filterHeaderMetadata',
//         d.filterHeaderMetadata,
//       ),
//       customMetadataKeywords: _s(
//         j,
//         'customMetadataKeywords',
//         d.customMetadataKeywords,
//       ),
//       lyricAlignment: _align(j, 'lyricAlignment', d.lyricAlignment),
//       karaokeEnabled: _b(j, 'karaokeEnabled', d.karaokeEnabled),
//       karaokeHighlightColor: _color(
//         j,
//         'karaokeHighlightColor',
//         d.karaokeHighlightColor,
//       ),
//       karaokeHighlightFontWeight: _weight(
//         j,
//         'karaokeHighlightFontWeight',
//         d.karaokeHighlightFontWeight,
//       ),
//       karaokeTranslationEnabled: _b(
//         j,
//         'karaokeTranslationEnabled',
//         d.karaokeTranslationEnabled,
//       ),
//       hideSongInfo: _b(j, 'hideSongInfo', d.hideSongInfo),
//       disableMeshAnimation: _b(
//         j,
//         'disableMeshAnimation',
//         d.disableMeshAnimation,
//       ),
//       lockToPortrait: _b(j, 'lockToPortrait', d.lockToPortrait),
//       headerTopPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerTopPaddingWhenStatusBarHidden',
//         d.headerTopPaddingWhenStatusBarHidden,
//       ),
//       headerBottomPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerBottomPaddingWhenStatusBarHidden',
//         d.headerBottomPaddingWhenStatusBarHidden,
//       ),
//       headerHorizontalPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerHorizontalPaddingWhenStatusBarHidden',
//         d.headerHorizontalPaddingWhenStatusBarHidden,
//       ),
//       rotatedExtraPaddingTop: _d(
//         j,
//         'rotatedExtraPaddingTop',
//         d.rotatedExtraPaddingTop,
//       ),
//       rotatedExtraPaddingBottom: _d(
//         j,
//         'rotatedExtraPaddingBottom',
//         d.rotatedExtraPaddingBottom,
//       ),
//       rotatedExtraPaddingHorizontal: _d(
//         j,
//         'rotatedExtraPaddingHorizontal',
//         d.rotatedExtraPaddingHorizontal,
//       ),
//     );
//   }

//   /// 从 JSON Map 还原横屏配置
//   /// （lockToPortrait 是页面级行为开关，不在本类声明，见基础配置注释）
//   static LandscapeLyricStyleConfig landscapeConfigFrom(Map<String, dynamic> j) {
//     const d = LandscapeLyricStyleConfig();

//     return LandscapeLyricStyleConfig(
//       activePrimaryFontSize: _d(
//         j,
//         'activePrimaryFontSize',
//         d.activePrimaryFontSize,
//       ),
//       activeSecondaryFontSize: _d(
//         j,
//         'activeSecondaryFontSize',
//         d.activeSecondaryFontSize,
//       ),
//       inactiveMinPrimaryFontSize: _d(
//         j,
//         'inactiveMinPrimaryFontSize',
//         d.inactiveMinPrimaryFontSize,
//       ),
//       inactiveMinSecondaryFontSize: _d(
//         j,
//         'inactiveMinSecondaryFontSize',
//         d.inactiveMinSecondaryFontSize,
//       ),
//       lineSpacing: _d(j, 'lineSpacing', d.lineSpacing),
//       blockPadding: _d(j, 'blockPadding', d.blockPadding),
//       horizontalPadding: _d(j, 'horizontalPadding', d.horizontalPadding),
//       activeOpacity: _d(j, 'activeOpacity', d.activeOpacity),
//       activeSecondaryOpacity: _d(
//         j,
//         'activeSecondaryOpacity',
//         d.activeSecondaryOpacity,
//       ),
//       inactiveBaseOpacity: _d(j, 'inactiveBaseOpacity', d.inactiveBaseOpacity),
//       opacityDecayFactor: _d(j, 'opacityDecayFactor', d.opacityDecayFactor),
//       animationDurationMs: _i(j, 'animationDurationMs', d.animationDurationMs),
//       viewportFocusRatio: _d(j, 'viewportFocusRatio', d.viewportFocusRatio),
//       filterHeaderMetadata: _b(
//         j,
//         'filterHeaderMetadata',
//         d.filterHeaderMetadata,
//       ),
//       customMetadataKeywords: _s(
//         j,
//         'customMetadataKeywords',
//         d.customMetadataKeywords,
//       ),
//       lyricAlignment: _align(j, 'lyricAlignment', d.lyricAlignment),
//       karaokeEnabled: _b(j, 'karaokeEnabled', d.karaokeEnabled),
//       karaokeHighlightColor: _color(
//         j,
//         'karaokeHighlightColor',
//         d.karaokeHighlightColor,
//       ),
//       karaokeHighlightFontWeight: _weight(
//         j,
//         'karaokeHighlightFontWeight',
//         d.karaokeHighlightFontWeight,
//       ),
//       karaokeTranslationEnabled: _b(
//         j,
//         'karaokeTranslationEnabled',
//         d.karaokeTranslationEnabled,
//       ),
//       hideSongInfo: _b(j, 'hideSongInfo', d.hideSongInfo),
//       disableMeshAnimation: _b(
//         j,
//         'disableMeshAnimation',
//         d.disableMeshAnimation,
//       ),
//       headerTopPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerTopPaddingWhenStatusBarHidden',
//         d.headerTopPaddingWhenStatusBarHidden,
//       ),
//       headerBottomPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerBottomPaddingWhenStatusBarHidden',
//         d.headerBottomPaddingWhenStatusBarHidden,
//       ),
//       headerHorizontalPaddingWhenStatusBarHidden: _d(
//         j,
//         'headerHorizontalPaddingWhenStatusBarHidden',
//         d.headerHorizontalPaddingWhenStatusBarHidden,
//       ),
//       rotatedExtraPaddingTop: _d(
//         j,
//         'rotatedExtraPaddingTop',
//         d.rotatedExtraPaddingTop,
//       ),
//       rotatedExtraPaddingBottom: _d(
//         j,
//         'rotatedExtraPaddingBottom',
//         d.rotatedExtraPaddingBottom,
//       ),
//       rotatedExtraPaddingHorizontal: _d(
//         j,
//         'rotatedExtraPaddingHorizontal',
//         d.rotatedExtraPaddingHorizontal,
//       ),
//     );
//   }

//   /// 从数据库读取完整配置；未保存过时返回默认配置
//   static Future<LyricSettingsData> load(SettingsDatabase db) async {
//     final json = await db.getSettingJson(storageKey);

//     var lockToPortrait = const LyricStyleConfig().lockToPortrait;
//     final portraitJson = <String, dynamic>{};
//     final landscapeJson = <String, dynamic>{};

//     if (json != null) {
//       lockToPortrait = json['lockToPortrait'] == true;

//       final p = json['portrait'];
//       if (p is Map) {
//         portraitJson.addAll(Map<String, dynamic>.from(p));
//       }

//       final l = json['landscape'];
//       if (l is Map) {
//         landscapeJson.addAll(Map<String, dynamic>.from(l));
//       }
//     }

//     return LyricSettingsData(
//       lockToPortrait: lockToPortrait,
//       portrait: portraitConfigFrom(portraitJson),
//       landscape: landscapeConfigFrom(landscapeJson),
//     );
//   }

//   /// FontWeight 数值还原（400→normal，500→w500，其余≥700→bold）
//   static FontWeight weightFromValue(int value) {
//     if (value >= 700) {
//       return FontWeight.bold;
//     }
//     if (value >= 500) {
//       return FontWeight.w500;
//     }
//     return FontWeight.normal;
//   }

//   // ── 类型安全取值（类型不符时回退默认值）──

//   static double _d(Map<String, dynamic> j, String key, double fallback) {
//     final v = j[key];
//     return v is num ? v.toDouble() : fallback;
//   }

//   static int _i(Map<String, dynamic> j, String key, int fallback) {
//     final v = j[key];
//     return v is num ? v.toInt() : fallback;
//   }

//   static bool _b(Map<String, dynamic> j, String key, bool fallback) {
//     final v = j[key];
//     return v is bool ? v : fallback;
//   }

//   static String _s(Map<String, dynamic> j, String key, String fallback) {
//     final v = j[key];
//     return v is String ? v : fallback;
//   }

//   static Color _color(Map<String, dynamic> j, String key, Color fallback) {
//     final v = j[key];
//     return v is num ? Color(v.toInt()) : fallback;
//   }

//   static FontWeight _weight(
//     Map<String, dynamic> j,
//     String key,
//     FontWeight fallback,
//   ) {
//     final v = j[key];
//     return v is num ? weightFromValue(v.toInt()) : fallback;
//   }

//   static TextAlign _align(
//     Map<String, dynamic> j,
//     String key,
//     TextAlign fallback,
//   ) {
//     final v = j[key];
//     if (v is String) {
//       for (final a in TextAlign.values) {
//         if (a.name == v) {
//           return a;
//         }
//       }
//     }
//     return fallback;
//   }
// }

// /// 歌词设置读取结果
// class LyricSettingsData {
//   final bool lockToPortrait;
//   final LyricStyleConfig portrait;
//   final LandscapeLyricStyleConfig landscape;

//   const LyricSettingsData({
//     required this.lockToPortrait,
//     required this.portrait,
//     required this.landscape,
//   });
// }
