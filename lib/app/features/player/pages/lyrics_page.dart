import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:mesh_gradient/mesh_gradient.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:taglib_dart/taglib_dart.dart';

/// 通用歌词歌曲信息接口模型
class LyricSongInfo {
  final String id;
  final String title;
  final String artist;
  final String? filePath;
  final String? rawLyrics;

  const LyricSongInfo({
    required this.id,
    required this.title,
    required this.artist,
    this.filePath,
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
  });
}

enum AudioFormatType { mp3, flac, unknown }

AudioFormatType detectAudioFormat(Uint8List bytes) {
  if (bytes.length < 4) return AudioFormatType.unknown;

  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return AudioFormatType.flac;
  }

  if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    return AudioFormatType.mp3;
  }

  if (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0) {
    return AudioFormatType.mp3;
  }

  return AudioFormatType.unknown;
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

  @override
  void initState() {
    super.initState();

    _meshAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );

    if (widget.isPlaying) {
      _meshAnimationController.repeat(reverse: true);
    }

    _loadLyricsForCurrentSong();
  }

  @override
  void didUpdateWidget(covariant LyricsPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        if (!_meshAnimationController.isAnimating) {
          _meshAnimationController.repeat(reverse: true);
        }
      } else {
        if (_meshAnimationController.isAnimating) {
          _meshAnimationController.stop();
        }
      }
    }

    if (widget.currentSong?.id != oldWidget.currentSong?.id ||
        widget.currentSong?.rawLyrics != oldWidget.currentSong?.rawLyrics ||
        widget.styleConfig.filterHeaderMetadata !=
            oldWidget.styleConfig.filterHeaderMetadata ||
        widget.styleConfig.customMetadataKeywords !=
            oldWidget.styleConfig.customMetadataKeywords ||
        widget.styleConfig.lyricAlignment !=
            oldWidget.styleConfig.lyricAlignment) {
      _loadLyricsForCurrentSong();
    }

    if (widget.position != oldWidget.position) {
      _updateLyricIndex(widget.position);
    }
  }

  @override
  void dispose() {
    _meshAnimationController.dispose();
    super.dispose();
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
      final String? directLyrics = currentSong.rawLyrics;

      if (directLyrics != null && directLyrics.trim().isNotEmpty) {
        if (_currentLoadingSongId == songId) {
          _parseLrc(directLyrics);
        }
      } else {
        final String filePath = currentSong.filePath ?? '';

        if (filePath.isNotEmpty) {
          final file = File(filePath);
          if (file.existsSync()) {
            final Uint8List bytes = file.readAsBytesSync();
            final AudioFormatType formatType = detectAudioFormat(bytes);

            AudioFile? audioFile;

            switch (formatType) {
              case AudioFormatType.flac:
                audioFile = AudioFile(bytes, Format.flac);
                break;
              case AudioFormatType.mp3:
                audioFile = AudioFile(bytes, Format.mp3);
                break;
              case AudioFormatType.unknown:
                if (filePath.toLowerCase().endsWith('.flac')) {
                  audioFile = AudioFile(bytes, Format.flac);
                } else if (filePath.toLowerCase().endsWith('.mp3')) {
                  audioFile = AudioFile(bytes, Format.mp3);
                }
                break;
            }

            if (audioFile != null && _currentLoadingSongId == songId) {
              final String? rawLyrics = audioFile.getLyric();

              if (rawLyrics != null && rawLyrics.trim().isNotEmpty) {
                _parseLrc(rawLyrics);
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint("加载或解析歌词失败: $e");
    } finally {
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

    return PopScope(
      canPop: !_isLocked,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
      },
      child: Scaffold(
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

            Positioned.fill(
              child: AnimatedBuilder(
                animation: _meshAnimationController,
                builder: (context, child) {
                  final progress = _meshAnimationController.value;

                  final dx1 = math.sin(progress * math.pi * 2) * 0.25;
                  final dy1 = math.cos(progress * math.pi * 2) * 0.20;

                  final dx2 = math.cos(progress * math.pi * 2 + 1.0) * 0.22;
                  final dy2 = math.sin(progress * math.pi * 2 + 1.0) * 0.25;

                  return Opacity(
                    opacity: 0.65,
                    child: MeshGradient(
                      points: [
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
                      ],
                      options: MeshGradientOptions(blend: 4.0),
                    ),
                  );
                },
              ),
            ),

            Positioned.fill(
              child: Container(color: Colors.black.withOpacity(0.25)),
            ),

            SafeArea(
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
                            styleConfig: widget.styleConfig,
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
      ),
    );
  }

  Widget _buildHeader(LyricSongInfo? song) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 12),
      child: Row(
        children: [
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

    final double maxTextWidth =
        MediaQuery.of(context).size.width -
        (widget.styleConfig.horizontalPadding * 2);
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
