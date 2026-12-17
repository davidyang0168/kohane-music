import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../core/widgets/kohane_cover_flight.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../../../core/widgets/kohane_track_scrollbar.dart';
import '../../../player/data/models/play_request.dart';
import '../../data/models/song_source.dart';
import '../../../player/presentation/providers/player_provider.dart';
import '../../data/models/song_model.dart';
import '../../data/repositories/music_repository.dart';
import '../widgets/song_action_sheet.dart';
import '../widgets/song_tile.dart';
import '../providers/song_list_style_provider.dart';
import '../providers/song_list_provider.dart';
import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/presentation/providers/media_source_provider.dart';
import '../../../settings/library/presentation/providers/openlist_reachability_provider.dart';
import '../widgets/song_tile_style.dart';
import '../../../../core/theme/app_colors.dart';

///歌曲列表页
class SongListScreen extends ConsumerStatefulWidget {
  /// 顶部 Card 标题（如："全部歌曲" 或 "流行精选辑 Vol.1"）
  final String title;

  /// 顶部 Card 副标题/描述
  final String description;

  /// 歌曲列表数据
  final List<SongModel> songList;

  /// 播放来源（必传）
  final SongSource source;

  /// 是否显示返回按钮
  final bool showBackButton;

  /// 封面图标（当没有歌曲封面时使用）
  final IconData headerIcon;

  /// 点击排序或其他操作的回调
  final VoidCallback? onSortPressed;

  /// 歌单页面移除歌曲的回调。
  final Future<void> Function(SongModel song)? onRemoveSong;

  /// 歌单页面添加歌曲。
  final VoidCallback? onAddSongPressed;

  /// 当前排序规则的显示文案。
  ///
  /// 为 null 时保持原有「歌曲列表」显示。
  final String? sortLabel;

  /// 当前排序规则的图标。
  ///
  /// 与排序菜单中对应选项的图标一致。
  /// 为 null 时保持原有图标显示。
  final IconData? sortIcon;

  /// 顶部卡片「换源」点击（仅全部歌曲页使用）。
  final VoidCallback? onSourcePressed;

  /// 当前媒体来源显示文案（如「本地音乐」）。
  final String? sourceLabel;

  const SongListScreen({
    super.key,
    required this.title,
    required this.description,
    required this.songList,
    required this.source,
    this.showBackButton = false,
    this.headerIcon = Icons.library_music_rounded,
    this.onSortPressed,
    this.onRemoveSong,
    this.onAddSongPressed,
    this.sortLabel,
    this.sortIcon,
    this.onSourcePressed,
    this.sourceLabel,
  });

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  late final ScrollController _scrollController;

  final Map<String, int> _fallbackGradientIndexes = {};
  final Set<int> _usedFallbackGradientIndexes = {};
  final Random _random = Random();

  /// 批量编辑模式。
  bool _isBatchMode = false;

  /// 批量编辑模式下已选中的歌曲 id。
  final Set<String> _selectedSongIds = {};

  /// 是否展开搜索输入框。
  bool _isSearchMode = false;

  /// 当前搜索关键词（歌名 / 歌手，实时过滤）。
  String _searchQuery = '';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  /// 各行封面 GlobalKey，按歌曲 id 缓存，
  /// 点击播放时用于读取封面起点矩形。
  final Map<String, GlobalKey> _songCoverKeys = {};

  /// 列表数据的本地副本；单曲元数据更新时只替换对应项，避免整页重载。
  late List<SongModel> _displaySongs;

  GlobalKey _coverKeyFor(String songId) {
    return _songCoverKeys.putIfAbsent(
      songId,
      () => GlobalKey(debugLabel: 'song-cover-$songId'),
    );
  }

  static const List<List<Color>> _fallbackGradients = [
    [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
    [Color(0xFFFF9A9E), Color(0xFFFAD0C4)],
    [Color(0xFF74B9FF), Color(0xFF0984E3)],
    [Color(0xFF55EFC4), Color(0xFF00B894)],
    [Color(0xFFFFD86F), Color(0xFFFF9F43)],
    [Color(0xFFFF7675), Color(0xFFD63031)],
    [Color(0xFF81ECEC), Color(0xFF00CEC9)],
    [Color(0xFFA8E063), Color(0xFF56AB2F)],
    [Color(0xFFDDA0DD), Color(0xFF9B59B6)],
    [Color(0xFF89F7FE), Color(0xFF66A6FF)],
    [Color(0xFFF6D365), Color(0xFFFDA085)],
    [Color(0xFF96E6A1), Color(0xFFD4FC79)],
  ];

  /// 列表展示用：有搜索词时按歌名 / 歌手过滤（不改动 [_displaySongs] 源数据）。
  List<SongModel> get _visibleSongs {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _displaySongs;
    return _displaySongs.where((s) {
      final title = (s.title?.trim().isNotEmpty == true ? s.title! : s.fileName)
          .toLowerCase();
      final artist = (s.artist ?? '').toLowerCase();
      return title.contains(q) || artist.contains(q);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _displaySongs = List<SongModel>.from(widget.songList);
    // 进入页时若已有「播放中补全」的修订，从 DB 拉一次，避免仅依赖 listen 漏掉。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyLatestMetadataPatch();
    });
  }

  @override
  void didUpdateWidget(covariant SongListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 仅当父级传入的列表真正变化（换源 / 重扫 / invalidate）时同步。
    // 不要用 _displaySongs 与 widget.songList 的差异去覆盖本地副本：
    // 播放中补全的封面/色板只写在 _displaySongs，父级 songsProvider 仍是旧数据，
    // 若此处覆盖会导致进播放页再返回后封面与颜色丢失。
    if (_displayListNeedsSync(oldWidget.songList, widget.songList)) {
      _displaySongs = _mergeParentWithLocalPatches(
        widget.songList,
        _displaySongs,
      );
    }
  }

  /// 换源 / 元数据刷新后，封面路径或色板变化也要同步到本地副本。
  bool _displayListNeedsSync(List<SongModel> a, List<SongModel> b) {
    if (!identical(a, b) && a.length != b.length) return true;
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id) return true;
      if (x.coverThumbnailPath != y.coverThumbnailPath) return true;
      if (x.lyrics != y.lyrics) return true;
      if (x.duration != y.duration) return true;
      if (x.title != y.title || x.artist != y.artist) return true;
      if (x.palette.primary != y.palette.primary ||
          x.palette.secondary != y.palette.secondary ||
          x.palette.background != y.palette.background) {
        return true;
      }
    }
    return false;
  }

  /// 父级列表为权威顺序与成员；本地已补全但父级仍空的字段予以保留。
  List<SongModel> _mergeParentWithLocalPatches(
    List<SongModel> parent,
    List<SongModel> local,
  ) {
    if (local.isEmpty) return List<SongModel>.from(parent);
    final localById = {for (final s in local) s.id: s};
    return parent.map((p) {
      final l = localById[p.id];
      if (l == null) return p;
      return _preferRicherMetadata(parent: p, local: l);
    }).toList();
  }

  /// 合并单曲：父级有新封面优先父级；否则保留本地补全的封面/色板/歌词/标签。
  SongModel _preferRicherMetadata({
    required SongModel parent,
    required SongModel local,
  }) {
    final parentCover = parent.coverThumbnailPath?.trim();
    final localCover = local.coverThumbnailPath?.trim();
    final parentHasCover = parentCover != null && parentCover.isNotEmpty;
    final localHasCover = localCover != null && localCover.isNotEmpty;

    // 父级已有封面（重建 / 全表重载）→ 用父级
    if (parentHasCover) {
      final parentIsFallbackGray =
          parent.palette.primary.toARGB32() == 0xFF9E9E9E;
      final localIsFallbackGray =
          local.palette.primary.toARGB32() == 0xFF9E9E9E;
      // 同一路径下本地色板已取色、父级仍是灰 → 保留本地（含色板）
      if (parentCover == localCover &&
          parentIsFallbackGray &&
          !localIsFallbackGray) {
        return local;
      }
      return parent;
    }

    // 父级无封面、本地有 → 整段保留本地补全
    if (localHasCover) {
      return local;
    }

    // 都无封面：歌词 / 时长 / 标题等仍可能本地更新过
    final parentIsFallbackGray =
        parent.palette.primary.toARGB32() == 0xFF9E9E9E;
    final localIsFallbackGray =
        local.palette.primary.toARGB32() == 0xFF9E9E9E;
    if (parentIsFallbackGray && !localIsFallbackGray) {
      return local;
    }
    final parentLyrics = parent.lyrics?.trim() ?? '';
    final localLyrics = local.lyrics?.trim() ?? '';
    if (parentLyrics.isEmpty && localLyrics.isNotEmpty) {
      return local;
    }
    final parentDur = int.tryParse(parent.duration) ?? 0;
    final localDur = int.tryParse(local.duration) ?? 0;
    if (parentDur <= 0 && localDur > 0) {
      return local;
    }
    return parent;
  }

  /// 根据 songMetadataLastSongId 从 DB 刷新对应行（listen 与首帧共用）。
  void _applyLatestMetadataPatch() {
    final id = ref.read(songMetadataLastSongIdProvider);
    if (id == null) return;
    final index = _displaySongs.indexWhere((s) => s.id == id);
    if (index < 0) return;
    MusicRepository().getSongById(id).then((updated) {
      if (!mounted || updated == null) return;
      setState(() {
        _displaySongs[index] = updated;
      });
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 当前曲元数据入库后：只替换列表中这一行（不 invalidate 整表，避免闪屏）
    ref.listen<int>(songMetadataRevisionProvider, (prev, next) {
      _applyLatestMetadataPatch();
    });

    final currentSongId = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId),
    );

    final openListReachable =
        ref.watch(openListCurrentSourceReachableProvider);
    final openListChecking =
        ref.watch(openListReachabilityCheckingProvider);
    final offlineCachedAsync = ref.watch(openListOfflineCachedSongIdsProvider);
    final offlineCachedIds = offlineCachedAsync.hasValue
        ? offlineCachedAsync.value!
        : const <String>{};

    final visibleSongs = _visibleSongs;

    final currentPlayIndex = visibleSongs.indexWhere(
      (s) => s.id == currentSongId,
    );

    final currentSong = currentPlayIndex != -1
        ? visibleSongs[currentPlayIndex]
        : null;

    _prepareFallbackGradients();

    // 系统歌单 / 我的收藏：暂时隐藏轨道滚动条（组件保留，后续再修显示）。
    // 覆盖：智能推荐、最近播放、最近添加、最多/最少播放、今日雷达、我的收藏等。
    final bool showTrackScrollbar =
        !widget.source.isFromSystem && !widget.source.isFromFavorites;

    final Widget scrollView = CustomScrollView(
          controller: _scrollController,
          cacheExtent: 300,
          slivers: [
            // =========================================================
            // 1. 顶部渐变卡片 Header（高度随内容自适应）
            // =========================================================
            _buildSliverAppBar(),

            // =========================================================
            // 2. 操作工具栏
            // =========================================================
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.w, 16.w, 8.w),
                child: _buildOperationHeader(),
              ),
            ),

            // =========================================================
            // 3. 歌曲列表
            // =========================================================
            if (visibleSongs.isEmpty)
              SliverToBoxAdapter(
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 60.w),
                  alignment: Alignment.center,
                  child: Text(
                    _searchQuery.trim().isEmpty ? '暂无歌曲' : '无匹配的歌曲',
                    style: TextStyle(
                      color: context.appColors.tertiaryText,
                      fontSize: 14.sp,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverList.builder(
                      itemCount: visibleSongs.length,
                      itemBuilder: (context, index) {
                        final isFirst = index == 0;
                        final isLast = index == visibleSongs.length - 1;
                        final song = visibleSongs[index];

                        return Container(
                          decoration: BoxDecoration(
                            color: context.appColors.cardBg,
                            borderRadius: BorderRadius.vertical(
                              top: isFirst
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                              bottom: isLast
                                  ? Radius.circular(20.r)
                                  : Radius.zero,
                            ),
                          ),
                          // 裁剪 InkWell 矩形水波纹，避免圆角处溢出三角
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SongTileAdapter(
                                index: index,
                                song: song,
                                isUnavailable: isOpenListOfflineUnavailable(
                                  song: song,
                                  sourceReachable: openListReachable,
                                  cachedSongIds: offlineCachedIds,
                                  checking: openListChecking,
                                ),
                                source: widget.source,
                                coverKey: _coverKeyFor(song.id),
                                onTap: () {
                                  _songTileOnTap(index: index);
                                },
                                onRemoveSong: widget.onRemoveSong,
                                showCheckbox: _isBatchMode,
                                isSelected: _selectedSongIds.contains(song.id),
                                onCheckboxChanged: _isBatchMode
                                    ? (_) {
                                        _toggleSongSelected(song.id);
                                      }
                                    : null,
                              ),
                              if (!isLast)
                                Divider(
                                  height: 1.w,
                                  thickness: 0.5,
                                  indent: 12.w,
                                  endIndent: 12.w,
                                  color: context.appColors.divider,
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

            // =========================================================
            // 4. 底部导航 / 圆盘留白
            // =========================================================
            const KohaneBottomInsetSliver(),
          ],
        );

    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      body: showTrackScrollbar
          ? KohaneTrackScrollbar(
              controller: _scrollController,
              themeColor: currentSong?.palette.primary,
              secondaryColor: currentSong?.palette.secondary,
              totalCount: visibleSongs.length,
              playingIndex: currentPlayIndex,
              child: scrollView,
            )
          : scrollView,
    );
  }

  SongModel? get _firstSongWithCover {
    for (final song in _displaySongs) {
      final path = song.coverThumbnailPath;
      if (path != null && path.isNotEmpty) {
        return song;
      }
    }
    return null;
  }

  SongModel? get _headerSong => _firstSongWithCover;

  List<Color> get _headerGradientColors {
    final song = _headerSong;
    if (song != null) {
      final palette = song.palette;
      return [
        palette.primary,
        palette.mesh1,
        palette.secondary,
        palette.mesh3,
        palette.mesh4,
      ];
    }
    return _fallbackGradientForCurrentSource;
  }

  List<Color> get _fallbackGradientForCurrentSource {
    final key =
        widget.source.id ?? '${widget.source.type.name}_${widget.title}';
    final index = _fallbackGradientIndexes[key];

    if (index != null) {
      return _fallbackGradients[index];
    }

    final newIndex = _takeUnusedFallbackGradientIndex();
    _fallbackGradientIndexes[key] = newIndex;
    _usedFallbackGradientIndexes.add(newIndex);

    return _fallbackGradients[newIndex];
  }

  void _prepareFallbackGradients() {
    final key =
        widget.source.id ?? '${widget.source.type.name}_${widget.title}';
    if (_fallbackGradientIndexes.containsKey(key)) return;

    final index = _takeUnusedFallbackGradientIndex();
    _fallbackGradientIndexes[key] = index;
    _usedFallbackGradientIndexes.add(index);
  }

  int _takeUnusedFallbackGradientIndex() {
    final availableIndexes = <int>[];
    for (int i = 0; i < _fallbackGradients.length; i++) {
      if (!_usedFallbackGradientIndexes.contains(i)) {
        availableIndexes.add(i);
      }
    }

    if (availableIndexes.isEmpty) {
      _usedFallbackGradientIndexes.clear();
      for (int i = 0; i < _fallbackGradients.length; i++) {
        availableIndexes.add(i);
      }
    }

    return availableIndexes[_random.nextInt(availableIndexes.length)];
  }

  /// 顶部渐变卡片：高度由内容自适应（不固定 expandedHeight）。
  Widget _buildSliverAppBar() {
    final headerSong = _headerSong;
    final gradientColors = _headerGradientColors;
    final primaryColor = gradientColors.first;
    final secondaryColor = gradientColors.length > 2
        ? gradientColors[2]
        : gradientColors.last;

    return SliverToBoxAdapter(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 8.w, 16.w, 4.w),
          child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22.r),
                // 渐变底色 + 整体透明度调和
                gradient: LinearGradient(
                  colors: [
                    primaryColor.withOpacity(0.78),
                    secondaryColor.withOpacity(0.68),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                // 边缘浅色高光边框 (Glassmorphism Light Border)
                border: Border.all(
                  color: Colors.white.withOpacity(0.35),
                  width: 1.2,
                ),
                // 弥散悬浮阴影
                boxShadow: [
                  BoxShadow(
                    color: primaryColor.withOpacity(0.18),
                    blurRadius: 18.r,
                    spreadRadius: -2.r,
                    offset: Offset(0, 8.w),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  // 1. 背景微光装饰球 (增加层次深度)
                  Positioned(
                    right: -20.w,
                    top: -20.w,
                    child: Container(
                      width: 120.w,
                      height: 120.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.12),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -30.w,
                    bottom: -30.w,
                    child: Container(
                      width: 100.w,
                      height: 100.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withOpacity(0.06),
                      ),
                    ),
                  ),

                  // 2. 主内容区域
                  Padding(
                    padding: EdgeInsets.fromLTRB(14.w, 12.w, 14.w, 12.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                        _buildHeaderArtwork(headerSong),
                        SizedBox(width: 14.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // 给返回按钮留出视觉对齐空隙（若显示返回按键）
                              if (widget.showBackButton) SizedBox(height: 12.w),

                              // 歌单标题 + OpenList 在线/离线
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: context.appColors.cardBg,
                                        fontSize: 18.sp,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black.withOpacity(0.2),
                                            offset: const Offset(0, 1.5),
                                            blurRadius: 3,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  ..._buildTitleStatusTrail(context),
                                ],
                              ),

                              // 副标题/描述
                              if (widget.description.isNotEmpty) ...[
                                SizedBox(height: 3.w),
                                Text(
                                  widget.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.85),
                                    fontSize: 11.sp,
                                    height: 1.2,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],

                              SizedBox(height: 8.w),

                              // 歌曲数量 + 换源（玻璃胶囊）
                              _buildHeaderMetaRow(context),
                            ],
                          ),
                        ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 3. 美化后的返回按钮 (左上角精细圆角/微透胶囊布局)
                  if (widget.showBackButton)
                    Positioned(
                      top: 8.w,
                      left: 8.w,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16.r),
                          onTap: () => Navigator.maybePop(context),
                          child: Container(
                            padding: EdgeInsets.all(6.w),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.25),
                                width: 0.8,
                              ),
                            ),
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: context.appColors.cardBg,
                              size: 14.sp,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    );
  }

  /// 封面部件（高/宽统一采用 .w 尺寸控制）
  Widget _buildHeaderArtwork(SongModel? song) {
    final coverPath = song?.coverThumbnailPath;

    return Container(
      width: 78.w,
      height: 78.w,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: Colors.white.withOpacity(0.4), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 10.r,
            offset: Offset(0, 4.w),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: coverPath != null && coverPath.isNotEmpty
          ? Image.file(
              File(coverPath),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return _buildFallbackHeaderIcon();
              },
            )
          : _buildFallbackHeaderIcon(),
    );
  }

  Widget _buildFallbackHeaderIcon() {
    return Container(
      color: Colors.white.withOpacity(0.15),
      child: Center(
        child: Container(
          padding: EdgeInsets.all(10.w),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.22),
            shape: BoxShape.circle,
          ),
          child: Icon(widget.headerIcon, size: 28.sp, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildOperationHeader() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.w),
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Row(
        children: [
          // 搜索展开：左侧整段变成输入框；收起：排序文案 / 批量已选数
          if (_isSearchMode && !_isBatchMode) ...[
            Icon(
              Icons.search_rounded,
              color: const Color(0xFF6C5CE7),
              size: 20.sp,
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: TextStyle(
                  fontSize: 15.sp,
                  color: context.appColors.primaryText,
                ),
                cursorColor: const Color(0xFF6C5CE7),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜索歌名或歌手',
                  hintStyle: TextStyle(
                    fontSize: 14.sp,
                    color: context.appColors.tertiaryText,
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
              ),
            ),
            // 清空：退格图标（与关闭 × 区分）
            if (_searchQuery.isNotEmpty)
              _headerIconButton(
                icon: Icons.backspace_outlined,
                tooltip: '清空',
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                  });
                },
              ),
            // 关闭搜索
            _headerIconButton(
              icon: Icons.close_rounded,
              tooltip: '关闭搜索',
              onPressed: _exitSearchMode,
            ),
          ] else ...[
            Icon(
              _isBatchMode
                  ? Icons.music_note_rounded
                  : (widget.sortIcon ?? Icons.music_note_rounded),
              color: const Color(0xFF6C5CE7),
              size: 20.sp,
            ),
            SizedBox(width: 8.w),

            // ============================================================
            // 批量编辑模式：
            //   左侧文字显示已选数量。
            //
            // 普通模式：
            //   直接显示当前排序规则（文案 + 图标），
            //   图标与排序菜单中对应选项一致。
            // ============================================================
            if (_isBatchMode) ...[
              Text(
                '已选 ${_selectedSongIds.length} 首',
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                  color: context.appColors.primaryText,
                ),
              ),
              // 批量模式左侧文案短，Spacer 把右侧按钮顶到右边
              const Spacer(),
            ] else ...[
              // 💡 Expanded 吃掉图标左侧全部剩余宽度；
              // 不再与 Spacer 平分，避免「按最近播放…」过早省略
              Expanded(
                child: Text(
                  widget.sortLabel ?? '歌曲列表',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.bold,
                    color: context.appColors.primaryText,
                  ),
                ),
              ),
            ],

            // ============================================================
            // 批量编辑模式：
            //   右侧只保留「批量操作」和「关闭」。
            //
            // 普通模式：
            //   搜索（在排序左侧）+ 原有按钮 + 批量编辑。
            // ============================================================
            if (_isBatchMode) ...[
              // 批量操作按钮：
              //   使用文字按钮，比「⋯」图标更直观，
              //   让用户知道选完歌曲后点击这里执行操作。
              GestureDetector(
                onTap: _openBatchActionSheet,
                child: Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6C5CE7),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                  child: Text(
                    '批量操作',
                    style: TextStyle(
                      color: context.appColors.cardBg,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SizedBox(width: 14.w),
              IconButton(
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.close_rounded,
                  color: context.appColors.secondaryText,
                  size: 21.sp,
                ),
                tooltip: '关闭',
                onPressed: _exitBatchMode,
              ),
            ] else ...[
              // 💡 右侧操作图标：缩小点击区域，间隔更紧凑
              _headerIconButton(
                icon: Icons.search_rounded,
                color: _searchQuery.isNotEmpty
                    ? const Color(0xFF6C5CE7)
                    : context.appColors.secondaryText,
                tooltip: '搜索',
                onPressed: _enterSearchMode,
              ),
              if (widget.onAddSongPressed != null)
                _headerIconButton(
                  icon: Icons.playlist_add_rounded,
                  color: const Color(0xFF6C5CE7),
                  tooltip: '添加歌曲',
                  onPressed: widget.onAddSongPressed,
                ),
              if (widget.onSortPressed != null)
                _headerIconButton(
                  icon: Icons.sort_rounded,
                  color: context.appColors.secondaryText,
                  tooltip: '排序',
                  onPressed: widget.onSortPressed,
                ),
              _headerIconButton(
                icon: Icons.checklist_rounded,
                color: context.appColors.secondaryText,
                tooltip: '批量编辑',
                onPressed: _enterBatchMode,
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// 工具栏紧凑图标按钮（缩小触控框与水平间距，右侧图标更靠拢）。
  Widget _headerIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      visualDensity: const VisualDensity(horizontal: -4, vertical: -2),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(horizontal: 2.w),
        minimumSize: Size(28.w, 28.w),
        fixedSize: Size(28.w, 28.w),
      ),
      icon: Icon(
        icon,
        color: color ?? context.appColors.secondaryText,
        size: 20.sp,
      ),
    );
  }

  /// 展开搜索输入，聚焦输入框。
  void _enterSearchMode() {
    setState(() {
      _isSearchMode = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  /// 关闭搜索并清空关键词（列表恢复完整）。
  void _exitSearchMode() {
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _isSearchMode = false;
      _searchQuery = '';
    });
  }

  // ============================================================
  // 批量编辑模式
  // ============================================================

  /// 进入批量编辑模式。
  void _enterBatchMode() {
    // 批量时收起搜索框，保留关键词过滤结果
    _searchFocusNode.unfocus();
    setState(() {
      _isSearchMode = false;
      _isBatchMode = true;
      _selectedSongIds.clear();
    });
  }

  /// 退出批量编辑模式。
  void _exitBatchMode() {
    setState(() {
      _isBatchMode = false;
      _selectedSongIds.clear();
    });
  }

  /// 切换某首歌曲的选中状态。
  void _toggleSongSelected(String songId) {
    setState(() {
      if (_selectedSongIds.contains(songId)) {
        _selectedSongIds.remove(songId);
      } else {
        _selectedSongIds.add(songId);
      }
    });
  }

  /// 打开批量操作弹窗。
  Future<void> _openBatchActionSheet() async {
    if (_selectedSongIds.isEmpty) {
      KohaneToast.warning(
        context,
        '请先选择歌曲',
        position: KohaneToastPosition.bottom,
      );
      return;
    }

    // 保持列表顺序，而不是选中顺序。
    final selectedSongs = _displaySongs
        .where((song) => _selectedSongIds.contains(song.id))
        .toList();

    // 标记是否真正执行了某个批量操作。
    //
    // 用于区分：
    // - 点击空白区域关闭弹窗 → 不退出批量编辑模式
    // - 点击某个操作项并执行 → 退出批量编辑模式
    var actionExecuted = false;

    await SongActionSheet.showBatch(
      context: context,
      songs: selectedSongs,
      source: widget.source,
      onActionExecuted: () => actionExecuted = true,
    );

    if (!mounted) {
      return;
    }

    // 只有真正执行了批量操作才退出批量编辑模式。
    //
    // 点击空白区域关闭弹窗时 actionExecuted 为 false，
    // 保持批量编辑模式，已选歌曲不清空。
    if (actionExecuted) {
      _exitBatchMode();
    }
  }




  /// 标题右侧：仅 OpenList 源显示在线/离线。
  List<Widget> _buildTitleStatusTrail(BuildContext context) {
    final filter =
        ref.watch(librarySourceFilterProvider).value ?? LibrarySourceFilter.local;
    if (filter.sourceId == null) return const [];

    final reachable = ref.watch(openListCurrentSourceReachableProvider);
    final checking = ref.watch(openListReachabilityCheckingProvider);
    final fg = context.appColors.cardBg;

    late final String text;
    late final Color dot;
    if (checking) {
      text = '检测中';
      dot = Colors.white.withOpacity(0.7);
    } else if (reachable == true) {
      text = '在线';
      dot = const Color(0xFF2ED573);
    } else if (reachable == false) {
      text = '离线';
      dot = const Color(0xFFFF6B6B);
    } else {
      return const [];
    }

    return [
      SizedBox(width: 8.w),
      Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.w),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.20),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: Colors.white.withOpacity(0.35),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5.w,
              height: 5.w,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: dot.withOpacity(0.55),
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
            SizedBox(width: 4.w),
            Text(
              text,
              style: TextStyle(
                color: fg,
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  /// 顶栏元信息行：曲目数 + 换源（玻璃胶囊）。
  Widget _buildHeaderMetaRow(BuildContext context) {
    final filter =
        ref.watch(librarySourceFilterProvider).value ?? LibrarySourceFilter.local;
    final isRemoteSource = filter.sourceId != null;
    final fg = context.appColors.cardBg;

    Widget glassPill({
      required Widget child,
      VoidCallback? onTap,
      bool emphasize = false,
    }) {
      final pill = Container(
        padding: EdgeInsets.symmetric(
          horizontal: emphasize ? 9.w : 8.w,
          vertical: emphasize ? 4.w : 3.w,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(emphasize ? 0.30 : 0.20),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(
            color: Colors.white.withOpacity(emphasize ? 0.50 : 0.35),
            width: 0.8,
          ),
        ),
        child: child,
      );
      if (onTap == null) return pill;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20.r),
          splashColor: Colors.white.withOpacity(0.2),
          highlightColor: Colors.white.withOpacity(0.1),
          child: pill,
        ),
      );
    }

    return Row(
      children: [
        Flexible(
          child: glassPill(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.music_note_rounded, size: 11.sp, color: fg),
                SizedBox(width: 3.w),
                Flexible(
                  child: Text(
                    '${_displaySongs.length} 首',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.onSourcePressed != null) ...[
          SizedBox(width: 6.w),
          Flexible(
            flex: 2,
            child: glassPill(
              onTap: widget.onSourcePressed,
              emphasize: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isRemoteSource
                        ? Icons.cloud_outlined
                        : Icons.phone_android_outlined,
                    size: 12.sp,
                    color: fg,
                  ),
                  SizedBox(width: 4.w),
                  Flexible(
                    child: Text(
                      widget.sourceLabel ?? '来源',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.15,
                      ),
                    ),
                  ),
                  SizedBox(width: 2.w),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 14.sp,
                    color: fg.withOpacity(0.9),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _songTileOnTap({required int index}) async {
    final visible = _visibleSongs;
    if (index < 0 || index >= visible.length) return;
    final clickedSong = visible[index];

    // ============================================================
    // 批量编辑模式：
    //   点击整行只切换选中状态，不触发播放。
    // ============================================================
    if (_isBatchMode) {
      _toggleSongSelected(clickedSong.id);
      return;
    }

    if (clickedSong.isMissingFromLibrary) {
      KohaneToast.info(context, '歌曲已不在库中，可从歌单中移除');
      return;
    }

    final openListReachable =
        ref.read(openListCurrentSourceReachableProvider);
    final openListChecking =
        ref.read(openListReachabilityCheckingProvider);
    final offlineCachedAsync = ref.read(openListOfflineCachedSongIdsProvider);
    final offlineCachedIds = offlineCachedAsync.hasValue
        ? offlineCachedAsync.value!
        : const <String>{};
    if (isOpenListOfflineUnavailable(
      song: clickedSong,
      sourceReachable: openListReachable,
      cachedSongIds: offlineCachedIds,
      checking: openListChecking,
    )) {
      KohaneToast.info(context, '服务器未连接，且本机无完整缓存，无法播放');
      return;
    }

    final controller = ref.read(playerControllerProvider.notifier);
    final playerState = ref.read(playerControllerProvider);

    if (playerState?.currentSongId == clickedSong.id) {
      if (playerState!.isPlaying) {
        await controller.pause();
      } else {
        await controller.resume();
      }
      return;
    }

    // 切换到新歌曲：从左侧封面飞到中央圆盘（无封面则黑色占位）。
    _flySongCoverToDisc(clickedSong);

    await controller.play(
      PlayRequest(
        source: widget.source,
        // 搜索中：队列与可见列表一致，保证 index 对应正确
        songIds: visible.map((e) => e.id).toList(),
        index: index,
      ),
    );
  }

  /// 歌曲列表左侧封面 → 中央圆盘飞行。
  ///
  /// 无封面时由 [KohaneCoverFlight.flyToDisc] 使用黑色占位。
  ///
  /// 必须在 play() 切歌前同步调用：先冻结圆盘旧封面，
  /// 等飞行图接触圆盘后再解冻切换到新曲。
  void _flySongCoverToDisc(SongModel song) {
    final coverPath = song.coverThumbnailPath;
    final coverKey = _songCoverKeys[song.id];

    if (coverKey == null) {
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

      final renderObject = coverKey.currentContext?.findRenderObject();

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
        fromBorderRadius: BorderRadius.circular(12),
      );
    });
  }
}

class _SongTileAdapter extends ConsumerWidget {
  final int index;
  final SongModel song;
  final SongSource source;
  final VoidCallback onTap;
  final bool isUnavailable;
  final Future<void> Function(SongModel song)? onRemoveSong;

  /// 批量编辑模式：左侧显示复选框。
  final bool showCheckbox;

  /// 批量编辑模式：当前项是否选中。
  final bool isSelected;

  /// 批量编辑模式：复选框变化回调。
  final ValueChanged<bool?>? onCheckboxChanged;

  /// 封面 Key，供飞行动画读取起点。
  final Key? coverKey;

  const _SongTileAdapter({
    required this.index,
    required this.song,
    required this.source,
    required this.onTap,
    this.isUnavailable = false,
    this.onRemoveSong,
    this.showCheckbox = false,
    this.isSelected = false,
    this.onCheckboxChanged,
    this.coverKey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrentSong = ref.watch(
      playerControllerProvider.select((s) => s?.currentSongId == song.id),
    );

    final isPlayingState = ref.watch(
      playerControllerProvider.select((s) => s?.isPlaying ?? false),
    );

    final isPlaying = isCurrentSong && isPlayingState;
    final isPaused = isCurrentSong && !isPlayingState;

    final mediaSources =
        ref.watch(mediaSourcesProvider).value ?? const [];
    String? sourceBadge;
    if (song.isMissingFromLibrary) {
      sourceBadge = '已失效';
    } else if (song.isLocalSource) {
      sourceBadge = '本地';
    } else if (song.isOpenListSource) {
      final match = mediaSources.where((s) => s.id == song.sourceId);
      sourceBadge = match.isEmpty ? 'OpenList' : match.first.name;
    }

    return GestureDetector(
      onLongPress: onRemoveSong == null ? null : () => onRemoveSong!(song),
      child: SongTile(
        index: index,
        song: song,
        sourceBadge: sourceBadge,
        isUnavailable: isUnavailable || song.isMissingFromLibrary,
        isPlaying: isPlaying,
        isPaused: isPaused,
        theme: songTileThemeForListStyle(
          ref.watch(songListStyleProvider).value ?? SongListStyle.colorful,
          Theme.of(context).brightness,
        ),
        onTap: onTap,
        // 批量编辑模式下隐藏右侧「三个点」。
        isShowMoreIcon: !showCheckbox,
        onMoreTap: () {
          if (song.isMissingFromLibrary) {
            KohaneToast.info(context, '歌曲已不在库中，可从歌单中移除');
            return;
          }
          SongActionSheet.show(context: context, song: song, source: source);
        },
        showCheckbox: showCheckbox,
        isSelected: isSelected,
        onCheckboxChanged: onCheckboxChanged,
        coverKey: coverKey,
      ),
    );
  }
}
