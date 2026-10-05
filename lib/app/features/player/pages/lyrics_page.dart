// import 'dart:io';
// import 'dart:math' as math;
// import 'dart:typed_data';
// import 'dart:ui';
// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:mesh_gradient/mesh_gradient.dart';
// import 'package:palette_generator/palette_generator.dart';
// import 'package:taglib_dart/taglib_dart.dart';

// import '../../../../core/constants/lyric_style_config.dart';
// import '../../../../core/utils/audio_format_type.dart';
// import '../../../music_source/data/models/d_y_song_model.dart';
// import '../../../music_source/data/services/audio_artwork_service.dart';
// import '../providers/player_provider.dart';

// /// 歌词语言显示顺序枚举
// enum LyricDisplayOrder {
//   originalFirst, // 原文在上，译文在下
//   translationFirst, // 译文在上，原文在下
// }

// /// 单句歌词模型（支持原文与译文）
// class LyricLine {
//   final Duration time;
//   final String text; // 原文
//   final String? translation; // 译文

//   LyricLine({required this.time, required this.text, this.translation});

//   LyricLine copyWith({Duration? time, String? text, String? translation}) {
//     return LyricLine(
//       time: time ?? this.time,
//       text: text ?? this.text,
//       translation: translation ?? this.translation,
//     );
//   }
// }

// class LyricsPage extends ConsumerStatefulWidget {
//   /// 原文在上还是译文在上，默认译文在上
//   final LyricDisplayOrder displayOrder;

//   /// 💡 歌词样式配置
//   final LyricStyleConfig styleConfig;

//   /// 锁定状态回调通知
//   final ValueChanged<bool>? onLockChanged;

//   const LyricsPage({
//     super.key,
//     this.displayOrder = LyricDisplayOrder.translationFirst,
//     this.styleConfig = const LyricStyleConfig(),
//     this.onLockChanged,
//   });

//   @override
//   ConsumerState<LyricsPage> createState() => _LyricsPageState();
// }

// class _LyricsPageState extends ConsumerState<LyricsPage>
//     with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
//   @override
//   bool get wantKeepAlive => true;

//   bool _isLocked = false;
//   final ScrollController _lyricScrollController = ScrollController();

//   List<LyricLine> _lyricLines = [];
//   int _currentLyricIndex = -1;
//   bool _isLoadingLyrics = true;

//   Uint8List? _blurArtworkBytes;

//   List<Color> _meshColors = const [
//     Color(0xFF1E1E2C),
//     Color(0xFF2D2B55),
//     Color(0xFF14131A),
//     Color(0xFF4A4E69),
//   ];

//   int _currentLoadingSongId = -1;

//   late AnimationController _meshAnimationController;

//   @override
//   void initState() {
//     super.initState();

//     _meshAnimationController = AnimationController(
//       vsync: this,
//       duration: const Duration(seconds: 6),
//     );

//     _loadLyricsForCurrentSong();
//   }

//   @override
//   void dispose() {
//     _meshAnimationController.dispose();
//     _lyricScrollController.dispose();
//     super.dispose();
//   }

//   /// 读取歌词与提取封面调色板
//   Future<void> _loadLyricsForCurrentSong() async {
//     final currentSong = ref.read(playerProvider).currentSong;
//     if (currentSong == null) return;

//     final songId = currentSong.id;
//     _currentLoadingSongId = songId;

//     setState(() {
//       _isLoadingLyrics = true;
//       _lyricLines = [];
//       _currentLyricIndex = -1;
//       _blurArtworkBytes = null;
//     });

//     // 1. 提取封面调色板
//     AudioArtworkService.getBlurArtwork(songId).then((bytes) async {
//       if (mounted && _currentLoadingSongId == songId) {
//         setState(() {
//           _blurArtworkBytes = bytes;
//         });

//         if (bytes != null && bytes.isNotEmpty) {
//           final extractedColors = await _extractColorsFromBytes(bytes);
//           if (mounted && _currentLoadingSongId == songId) {
//             setState(() {
//               _meshColors = extractedColors;
//             });
//           }
//         }
//       }
//     });

//     // 2. 读取音频文件内置歌词
//     try {
//       final String filePath = currentSong.filePath ?? '';

//       if (filePath.isNotEmpty) {
//         final file = File(filePath);
//         if (file.existsSync()) {
//           final Uint8List bytes = file.readAsBytesSync();
//           final AudioFormatType formatType = detectAudioFormat(bytes);

//           AudioFile? audioFile;

//           switch (formatType) {
//             case AudioFormatType.flac:
//               audioFile = AudioFile(bytes, Format.flac);
//               break;
//             case AudioFormatType.mp3:
//               audioFile = AudioFile(bytes, Format.mp3);
//               break;
//             case AudioFormatType.unknown:
//               // 可以根据扩展名兜底或直接跳过
//               if (filePath.toLowerCase().endsWith('.flac')) {
//                 audioFile = AudioFile(bytes, Format.flac);
//               } else if (filePath.toLowerCase().endsWith('.mp3')) {
//                 audioFile = AudioFile(bytes, Format.mp3);
//               }
//               break;
//           }

//           if (audioFile != null && _currentLoadingSongId == songId) {
//             final String? rawLyrics = audioFile.getLyric();

//             if (rawLyrics != null && rawLyrics.trim().isNotEmpty) {
//               _parseLrc(rawLyrics);
//             }
//           }
//         }
//       }
//     } catch (e) {
//       debugPrint("读取内置歌词失败: $e");
//     } finally {
//       if (mounted && _currentLoadingSongId == songId) {
//         setState(() {
//           _isLoadingLyrics = false;
//         });

//         WidgetsBinding.instance.addPostFrameCallback((_) {
//           if (mounted) {
//             final currentPosition = ref.read(playerProvider).position;
//             _updateLyricIndex(currentPosition);
//           }
//         });
//       }
//     }
//   }

//   /// 提取调色板颜色
//   Future<List<Color>> _extractColorsFromBytes(Uint8List bytes) async {
//     try {
//       final imageProvider = MemoryImage(bytes);
//       final paletteGenerator = await PaletteGenerator.fromImageProvider(
//         imageProvider,
//         maximumColorCount: 16,
//       );

//       final Color dominant =
//           paletteGenerator.dominantColor?.color ?? const Color(0xFF1E1E2C);
//       final Color vibrant =
//           paletteGenerator.vibrantColor?.color ?? const Color(0xFF2D2B55);
//       final Color darkVibrant =
//           paletteGenerator.darkVibrantColor?.color ?? const Color(0xFF14131A);
//       final Color muted =
//           paletteGenerator.mutedColor?.color ?? const Color(0xFF4A4E69);

//       final rawColors = [dominant, vibrant, darkVibrant, muted];

//       return rawColors.map(_adjustColorForBackground).toList();
//     } catch (e) {
//       debugPrint("PaletteGenerator 提取失败: $e");
//       return _meshColors;
//     }
//   }

//   Color _adjustColorForBackground(Color color) {
//     final hsl = HSLColor.fromColor(color);
//     final adjustedLightness = hsl.lightness.clamp(0.18, 0.42);
//     final adjustedSaturation = (hsl.saturation * 1.25).clamp(0.40, 0.90);

//     return hsl
//         .withLightness(adjustedLightness)
//         .withSaturation(adjustedSaturation)
//         .toColor();
//   }

//   /// LRC 歌词解析
//   void _parseLrc(String lrcContent) {
//     final Map<Duration, LyricLine> lyricMap = {};
//     final lines = lrcContent.split('\n');

//     final RegExp timeRegExp = RegExp(r'\[(\d{2}):(\d{2})\.(\d{2,3})\]');

//     for (var line in lines) {
//       if (line.trim().isEmpty) continue;

//       final matches = timeRegExp.allMatches(line);
//       if (matches.isNotEmpty) {
//         final lastMatch = matches.last;
//         final String rawText = line.substring(lastMatch.end).trim();

//         for (var match in matches) {
//           final int minutes = int.parse(match.group(1)!);
//           final int seconds = int.parse(match.group(2)!);
//           final String millisecondsStr = match.group(3)!;
//           final int milliseconds = int.parse(millisecondsStr.padRight(3, '0'));

//           final time = Duration(
//             minutes: minutes,
//             seconds: seconds,
//             milliseconds: milliseconds,
//           );

//           String mainText = rawText;
//           String? transText;

//           if (rawText.contains(' | ')) {
//             final parts = rawText.split(' | ');
//             mainText = parts[0].trim();
//             transText = parts.sublist(1).join(' | ').trim();
//           } else if (rawText.contains(' / ')) {
//             final parts = rawText.split(' / ');
//             mainText = parts[0].trim();
//             transText = parts.sublist(1).join(' / ').trim();
//           }

//           if (lyricMap.containsKey(time)) {
//             final existing = lyricMap[time]!;
//             lyricMap[time] = existing.copyWith(translation: mainText);
//           } else {
//             lyricMap[time] = LyricLine(
//               time: time,
//               text: mainText,
//               translation: transText,
//             );
//           }
//         }
//       }
//     }

//     final List<LyricLine> parsedLines = lyricMap.values.toList()
//       ..sort((a, b) => a.time.compareTo(b.time));

//     setState(() {
//       _lyricLines = parsedLines;
//     });
//   }

//   /// 更新歌词索引
//   void _updateLyricIndex(Duration position) {
//     if (_lyricLines.isEmpty) return;

//     int newIndex = -1;
//     for (int i = 0; i < _lyricLines.length; i++) {
//       if (position >= _lyricLines[i].time) {
//         newIndex = i;
//       } else {
//         break;
//       }
//     }

//     if (newIndex != -1 && newIndex != _currentLyricIndex) {
//       setState(() {
//         _currentLyricIndex = newIndex;
//       });
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     super.build(context);

//     ref.listen<Duration>(
//       playerProvider.select((s) => s.position),
//       (_, position) => _updateLyricIndex(position),
//     );

//     ref.listen<DYSongModel?>(playerProvider.select((s) => s.currentSong), (
//       previous,
//       current,
//     ) {
//       if (previous?.id != current?.id) {
//         _loadLyricsForCurrentSong();
//       }
//     });

//     final playerState = ref.watch(playerProvider);
//     final isPlaying = playerState.isPlaying;
//     final currentSong = playerState.currentSong;

//     if (isPlaying) {
//       if (!_meshAnimationController.isAnimating) {
//         _meshAnimationController.repeat(reverse: true);
//       }
//     } else {
//       if (_meshAnimationController.isAnimating) {
//         _meshAnimationController.stop();
//       }
//     }

//     // 💡 关键拦截：锁定时通过 PopScope 禁用系统的侧滑返回手势与物理返回按键
//     return PopScope(
//       canPop: !_isLocked,
//       onPopInvokedWithResult: (didPop, result) {
//         if (didPop) return;
//         // 如果处于锁定状态，可在此处提示用户已锁定
//       },
//       child: Scaffold(
//         backgroundColor: Colors.black,
//         body: Stack(
//           children: [
//             // 1. 底层：高斯模糊封面原图
//             Positioned.fill(
//               child: _blurArtworkBytes != null
//                   ? AnimatedSwitcher(
//                       duration: const Duration(milliseconds: 600),
//                       child: Image.memory(
//                         _blurArtworkBytes!,
//                         key: ValueKey(_currentLoadingSongId),
//                         fit: BoxFit.cover,
//                         width: double.infinity,
//                         height: double.infinity,
//                       ),
//                     )
//                   : Container(color: const Color(0xFF121212)),
//             ),

//             // 2. 磨砂玻璃过滤
//             Positioned.fill(
//               child: ClipRect(
//                 child: BackdropFilter(
//                   filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
//                   child: Container(color: Colors.black.withOpacity(0.2)),
//                 ),
//               ),
//             ),

//             // 3. 中层：MeshGradient 流体色彩叠加
//             Positioned.fill(
//               child: AnimatedBuilder(
//                 animation: _meshAnimationController,
//                 builder: (context, child) {
//                   final progress = _meshAnimationController.value;

//                   final dx1 = math.sin(progress * math.pi * 2) * 0.25;
//                   final dy1 = math.cos(progress * math.pi * 2) * 0.20;

//                   final dx2 = math.cos(progress * math.pi * 2 + 1.0) * 0.22;
//                   final dy2 = math.sin(progress * math.pi * 2 + 1.0) * 0.25;

//                   return Opacity(
//                     opacity: 0.65,
//                     child: MeshGradient(
//                       points: [
//                         MeshGradientPoint(
//                           position: Offset(0.2 + dx1, 0.2 + dy1),
//                           color: _meshColors[0],
//                         ),
//                         MeshGradientPoint(
//                           position: Offset(0.8 - dx2, 0.2 - dy2),
//                           color: _meshColors[1],
//                         ),
//                         MeshGradientPoint(
//                           position: Offset(0.2 - dy2, 0.8 + dx1),
//                           color: _meshColors[2],
//                         ),
//                         MeshGradientPoint(
//                           position: Offset(0.8 + dy1, 0.8 - dx2),
//                           color: _meshColors[3],
//                         ),
//                       ],
//                       options: MeshGradientOptions(blend: 4.0),
//                     ),
//                   );
//                 },
//               ),
//             ),

//             // 4. 上层暗化遮罩
//             Positioned.fill(
//               child: Container(color: Colors.black.withOpacity(0.25)),
//             ),

//             // 5. SafeArea 布局顶栏与 Canvas 歌词
//             SafeArea(
//               child: Column(
//                 children: [
//                   _buildHeader(currentSong),

//                   Expanded(
//                     child: _isLoadingLyrics
//                         ? const Center(
//                             child: CircularProgressIndicator(
//                               color: Colors.white54,
//                             ),
//                           )
//                         : _lyricLines.isEmpty
//                         ? const Center(
//                             child: Text(
//                               "暂无内置歌词",
//                               style: TextStyle(
//                                 color: Colors.white54,
//                                 fontSize: 16,
//                               ),
//                             ),
//                           )
//                         : CanvasLyricView(
//                             lyricLines: _lyricLines,
//                             currentIndex: _currentLyricIndex,
//                             isLocked: _isLocked,
//                             displayOrder: widget.displayOrder,
//                             styleConfig: widget.styleConfig,
//                             onLyricTap: (time) {
//                               ref.read(playerProvider.notifier).seek(time);
//                             },
//                           ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   /// 构建 Header
//   Widget _buildHeader(DYSongModel? song) {
//     return Padding(
//       padding: const EdgeInsets.only(left: 20, right: 20, top: 12),
//       child: Row(
//         children: [
//           ClipRRect(
//             borderRadius: BorderRadius.circular(8),
//             child: Container(
//               width: 44,
//               height: 44,
//               color: Colors.white10,
//               child: _blurArtworkBytes != null
//                   ? Image.memory(_blurArtworkBytes!, fit: BoxFit.cover)
//                   : const Icon(Icons.music_note, color: Colors.white54),
//             ),
//           ),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   song?.title ?? "未知歌曲",
//                   style: const TextStyle(
//                     color: Colors.white,
//                     fontSize: 16,
//                     fontWeight: FontWeight.bold,
//                   ),
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                 ),
//                 const SizedBox(height: 2),
//                 Text(
//                   song?.artist ?? "未知歌手",
//                   style: const TextStyle(color: Colors.white54, fontSize: 12),
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                 ),
//               ],
//             ),
//           ),

//           IconButton(
//             icon: Icon(
//               _isLocked ? Icons.lock : Icons.lock_open,
//               color: _isLocked ? Colors.white : Colors.white54,
//               size: 22,
//             ),
//             onPressed: () {
//               setState(() {
//                 _isLocked = !_isLocked;
//               });
//               widget.onLockChanged?.call(_isLocked);
//             },
//           ),
//         ],
//       ),
//     );
//   }
// }

// class CanvasLyricView extends StatefulWidget {
//   final List<LyricLine> lyricLines;
//   final int currentIndex;
//   final bool isLocked;
//   final LyricDisplayOrder displayOrder;
//   final LyricStyleConfig styleConfig;
//   final Function(Duration time)? onLyricTap;

//   const CanvasLyricView({
//     super.key,
//     required this.lyricLines,
//     required this.currentIndex,
//     required this.styleConfig,
//     this.isLocked = false,
//     this.displayOrder = LyricDisplayOrder.originalFirst,
//     this.onLyricTap,
//   });

//   @override
//   State<CanvasLyricView> createState() => _CanvasLyricViewState();
// }

// class _CanvasLyricViewState extends State<CanvasLyricView>
//     with SingleTickerProviderStateMixin {
//   final List<double> _lineHeights = [];
//   final List<double> _lineOffsets = [];
//   double _totalHeight = 0;

//   late AnimationController _scrollController;
//   Animation<double>? _scrollAnimation;
//   double _currentOffsetY = 0.0;

//   @override
//   void initState() {
//     super.initState();
//     _scrollController =
//         AnimationController(
//           vsync: this,
//           duration: Duration(
//             milliseconds: widget.styleConfig.animationDurationMs,
//           ),
//         )..addListener(() {
//           setState(() {
//             _currentOffsetY = _scrollAnimation?.value ?? _currentOffsetY;
//           });
//         });
//   }

//   @override
//   void dispose() {
//     _scrollController.dispose();
//     super.dispose();
//   }

//   @override
//   void didUpdateWidget(covariant CanvasLyricView oldWidget) {
//     super.didUpdateWidget(oldWidget);

//     if (oldWidget.lyricLines != widget.lyricLines ||
//         oldWidget.displayOrder != widget.displayOrder ||
//         oldWidget.styleConfig != widget.styleConfig) {
//       _measureLyrics();
//       setState(() {});
//     }

//     if (oldWidget.currentIndex != widget.currentIndex &&
//         widget.currentIndex >= 0 &&
//         widget.currentIndex < widget.lyricLines.length) {
//       _animateToCurrentIndex();
//     }
//   }

//   /// 测量歌词布局高度（修正为第一行始终使用 Primary FontSize，第二行使用 Secondary FontSize）
//   void _measureLyrics() {
//     _lineHeights.clear();
//     _lineOffsets.clear();
//     double currentY = 0;

//     final double maxTextWidth =
//         MediaQuery.of(context).size.width -
//         (widget.styleConfig.horizontalPadding * 2);
//     final isOriginalFirst =
//         widget.displayOrder == LyricDisplayOrder.originalFirst;

//     for (var line in widget.lyricLines) {
//       double itemHeight = 0;

//       // 第一行与第二行文本确定
//       final topText = isOriginalFirst ? line.text : line.translation;
//       final bottomText = isOriginalFirst ? line.translation : line.text;

//       // 1. 测量第一行（使用 Primary 尺寸）
//       if (topText != null && topText.isNotEmpty) {
//         final tpTop = TextPainter(
//           text: TextSpan(
//             text: topText,
//             style: TextStyle(
//               fontSize: widget.styleConfig.activePrimaryFontSize,
//               fontWeight: FontWeight.bold,
//               height: 1.25,
//             ),
//           ),
//           textDirection: TextDirection.ltr,
//         )..layout(maxWidth: maxTextWidth);
//         itemHeight += tpTop.height;
//       }

//       // 2. 测量第二行（使用 Secondary 尺寸）
//       if (bottomText != null && bottomText.isNotEmpty) {
//         final tpBottom = TextPainter(
//           text: TextSpan(
//             text: bottomText,
//             style: TextStyle(
//               fontSize: widget.styleConfig.activeSecondaryFontSize,
//               fontWeight: FontWeight.w600,
//               height: 1.2,
//             ),
//           ),
//           textDirection: TextDirection.ltr,
//         )..layout(maxWidth: maxTextWidth);
//         itemHeight += tpBottom.height + widget.styleConfig.lineSpacing;
//       }

//       itemHeight += widget.styleConfig.blockPadding;

//       _lineHeights.add(itemHeight);
//       _lineOffsets.add(currentY);
//       currentY += itemHeight;
//     }

//     _totalHeight = currentY;
//     _animateToCurrentIndex();
//   }

//   /// 自动滚动定位到当前选中的歌词
//   void _animateToCurrentIndex() {
//     if (widget.currentIndex < 0 || widget.currentIndex >= _lineOffsets.length) {
//       return;
//     }

//     final viewportHeight = MediaQuery.of(context).size.height;
//     final targetLineY = _lineOffsets[widget.currentIndex];
//     final currentLineHeight = _lineHeights[widget.currentIndex];

//     double targetOffsetY =
//         targetLineY -
//         (viewportHeight * widget.styleConfig.viewportFocusRatio) +
//         (currentLineHeight / 2);

//     targetOffsetY = targetOffsetY.clamp(0.0, math.max(0.0, _totalHeight));

//     _scrollAnimation = Tween<double>(begin: _currentOffsetY, end: targetOffsetY)
//         .animate(
//           CurvedAnimation(
//             parent: _scrollController,
//             curve: Curves.easeOutCubic,
//           ),
//         );

//     _scrollController.forward(from: 0);
//   }

//   /// 手势点击匹配歌词行
//   void _handleTapUp(TapUpDetails details) {
//     if (widget.isLocked || widget.onLyricTap == null) return;

//     final clickY = details.localPosition.dy + _currentOffsetY;

//     for (int i = 0; i < _lineOffsets.length; i++) {
//       final startY = _lineOffsets[i];
//       final endY = startY + _lineHeights[i];

//       if (clickY >= startY && clickY <= endY) {
//         widget.onLyricTap!(widget.lyricLines[i].time);
//         break;
//       }
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     if (_lineHeights.isEmpty && widget.lyricLines.isNotEmpty) {
//       WidgetsBinding.instance.addPostFrameCallback((_) => _measureLyrics());
//     }

//     return GestureDetector(
//       onTapUp: _handleTapUp,
//       behavior: HitTestBehavior.opaque,
//       child: CustomPaint(
//         size: Size.infinite,
//         painter: LyricPainter(
//           lyricLines: widget.lyricLines,
//           currentIndex: widget.currentIndex,
//           displayOrder: widget.displayOrder,
//           styleConfig: widget.styleConfig,
//           lineOffsets: _lineOffsets,
//           lineHeights: _lineHeights,
//           offsetY: _currentOffsetY,
//         ),
//       ),
//     );
//   }
// }

// /// 画布绘制器
// class LyricPainter extends CustomPainter {
//   final List<LyricLine> lyricLines;
//   final int currentIndex;
//   final LyricDisplayOrder displayOrder;
//   final LyricStyleConfig styleConfig;
//   final List<double> lineOffsets;
//   final List<double> lineHeights;
//   final double offsetY;

//   LyricPainter({
//     required this.lyricLines,
//     required this.currentIndex,
//     required this.displayOrder,
//     required this.styleConfig,
//     required this.lineOffsets,
//     required this.lineHeights,
//     required this.offsetY,
//   });

//   @override
//   void paint(Canvas canvas, Size size) {
//     if (lyricLines.isEmpty || lineOffsets.isEmpty) return;

//     canvas.save();
//     canvas.translate(0, -offsetY);

//     final double maxTextWidth =
//         size.width - (styleConfig.horizontalPadding * 2);
//     final double leftPadding = styleConfig.horizontalPadding;
//     final isOriginalFirst = displayOrder == LyricDisplayOrder.originalFirst;

//     for (int i = 0; i < lyricLines.length; i++) {
//       final lineY = lineOffsets[i];
//       final lineHeight = lineHeights[i];

//       // 屏幕外裁切优化
//       if (lineY + lineHeight < offsetY || lineY > offsetY + size.height) {
//         continue;
//       }

//       final isSelected = i == currentIndex;
//       final distance = currentIndex >= 0 ? (i - currentIndex).abs() : 999;

//       // 根据距离平滑计算字号大小：距离越远字体越小，衰减至最小字号
//       final double primaryFontSize = distance <= 1
//           ? styleConfig.activePrimaryFontSize
//           : math.max(
//               styleConfig.inactiveMinPrimaryFontSize,
//               styleConfig.activePrimaryFontSize - (distance - 1) * 3.0,
//             );

//       final double secondaryFontSize = distance <= 1
//           ? styleConfig.activeSecondaryFontSize
//           : math.max(
//               styleConfig.inactiveMinSecondaryFontSize,
//               styleConfig.activeSecondaryFontSize - (distance - 1) * 2.0,
//             );

//       // 根据距离平滑计算透明度
//       final double primaryOpacity = isSelected
//           ? styleConfig.activeOpacity
//           : math.max(
//               0.05,
//               styleConfig.inactiveBaseOpacity -
//                   distance * styleConfig.opacityDecayFactor,
//             );

//       final double secondaryOpacity = isSelected
//           ? styleConfig.activeSecondaryOpacity
//           : math.max(
//               0.05,
//               (styleConfig.inactiveBaseOpacity * 0.8) -
//                   distance * styleConfig.opacityDecayFactor,
//             );

//       final Color primaryColor = Colors.white.withOpacity(primaryOpacity);
//       final Color secondaryColor = Colors.white.withOpacity(secondaryOpacity);

//       final line = lyricLines[i];
//       double currentDrawY = lineY + (styleConfig.blockPadding / 2);

//       // 💡 保证第一行永远使用第一行字号与高亮，无论显示原文还是译文
//       final topText = isOriginalFirst ? line.text : line.translation;
//       final bottomText = isOriginalFirst ? line.translation : line.text;

//       // 1. 绘制第一行文本（第一行始终为 Primary 样式）
//       if (topText != null && topText.isNotEmpty) {
//         final tpTop = TextPainter(
//           text: TextSpan(
//             text: topText,
//             style: TextStyle(
//               fontSize: primaryFontSize,
//               fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
//               color: primaryColor,
//               height: 1.25,
//             ),
//           ),
//           textDirection: TextDirection.ltr,
//         )..layout(maxWidth: maxTextWidth);

//         tpTop.paint(canvas, Offset(leftPadding, currentDrawY));
//         currentDrawY += tpTop.height + styleConfig.lineSpacing;
//       }

//       // 2. 绘制第二行文本（第二行始终为 Secondary 样式）
//       if (bottomText != null && bottomText.isNotEmpty) {
//         final tpBottom = TextPainter(
//           text: TextSpan(
//             text: bottomText,
//             style: TextStyle(
//               fontSize: secondaryFontSize,
//               fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
//               color: secondaryColor,
//               height: 1.2,
//             ),
//           ),
//           textDirection: TextDirection.ltr,
//         )..layout(maxWidth: maxTextWidth);

//         tpBottom.paint(canvas, Offset(leftPadding, currentDrawY));
//       }
//     }

//     canvas.restore();
//   }

//   @override
//   bool shouldRepaint(covariant LyricPainter oldDelegate) {
//     return oldDelegate.currentIndex != currentIndex ||
//         oldDelegate.offsetY != offsetY ||
//         oldDelegate.displayOrder != displayOrder ||
//         oldDelegate.styleConfig != styleConfig ||
//         oldDelegate.lyricLines != lyricLines;
//   }
// }
