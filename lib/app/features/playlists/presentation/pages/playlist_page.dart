import 'dart:io';
import 'dart:math';
import '../../../../core/widgets/kohane_loading.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_edge_sidebar.dart';
import '../../data/models/playlist_model.dart';
import '../providers/playlist_provider.dart';
import '../../../../core/theme/app_colors.dart';

class PlaylistPage extends ConsumerStatefulWidget {
  /// 作为「设置」等页面的子页时显示返回按钮，
  /// 且不再套一层边缘侧边栏（由上级页面负责）。
  final bool showBackButton;

  const PlaylistPage({Key? key, this.showBackButton = false})
      : super(key: key);

  @override
  ConsumerState<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends ConsumerState<PlaylistPage> {
  bool _isBatchMode = false;

  final Set<String> _selectedPlaylistIds = {};

  /// 没有封面时使用的颜色。
  ///
  /// 每个歌单只分配一次，因此不会因为 build 重新执行
  /// 而导致颜色不断变化。
  final Map<String, int> _fallbackGradientIndexes = {};

  @override
  Widget build(BuildContext context) {
    final playlistsAsync = ref.watch(playlistsProvider);

    final scaffold = Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      // 标题与操作栏放入滚动内容，随页面滑动，不固定置顶。
      body: playlistsAsync.when(
          loading: () => const Center(child: KohaneLoading.page()),
          error: (error, stack) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                '歌单加载失败：$error',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.appColors.secondaryText),
              ),
            ),
          ),
          data: (playlists) {
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      // 与下方「我的歌单」分区、设置等顶级页标题一致：左右 16
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          if (widget.showBackButton)
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 40,
                                minHeight: 40,
                              ),
                              icon: const Icon(Icons.arrow_back_rounded),
                              color: context.appColors.primaryText,
                              onPressed: () => context.pop(),
                            ),
                          if (widget.showBackButton) const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.showBackButton ? '我的歌单' : '歌单广场',
                              style: TextStyle(
                                color: context.appColors.primaryText,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (!_isBatchMode)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                // 💡 跟主题 brand / brandSoft，深浅色各自合适
                                backgroundColor: context.appColors.brandSoft,
                                foregroundColor: context.appColors.brand,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              onPressed: () =>
                                  _showCreatePlaylistDialog(context),
                              icon: Icon(
                                Icons.add_rounded,
                                size: 20,
                                color: context.appColors.brand,
                              ),
                              label: Text(
                                '新建歌单',
                                style: TextStyle(
                                  color: context.appColors.brand,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '我的歌单 (${playlists.length})',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.appColors.primaryText,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: context.appColors.brand,
                          ),
                          onPressed: () {
                            setState(() {
                              _isBatchMode = !_isBatchMode;
                              _selectedPlaylistIds.clear();
                            });
                          },
                          icon: Icon(
                            _isBatchMode
                                ? Icons.close
                                : Icons.library_add_check_outlined,
                            size: 18,
                            color: context.appColors.brand,
                          ),
                          label: Text(
                            _isBatchMode ? '完成' : '批量管理',
                            style: TextStyle(
                              color: context.appColors.brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (playlists.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: 100),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.queue_music_rounded,
                              size: 64,
                              color: Color(0xFFD1D5DB),
                            ),
                            SizedBox(height: 16),
                            Text(
                              '还没有歌单',
                              style: TextStyle(
                                fontSize: 16,
                                color: context.appColors.secondaryText,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              '点击右上角创建第一个歌单',
                              style: TextStyle(
                                fontSize: 13,
                                color: context.appColors.tertiaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final playlist = playlists[index];

                        final isSelected = _selectedPlaylistIds.contains(
                          playlist.id,
                        );

                        return _buildPlaylistItemCard(playlist, isSelected);
                      }, childCount: playlists.length),
                    ),
                  ),
                const KohaneBottomInsetSliver(),
              ],
            );
          },
        ),
      bottomSheet: _isBatchMode ? _buildBatchBottomBar() : null,
    );

    // 作为底栏「歌单」Tab 根页时套侧边栏；
    // 从「设置」等入口进入时只显示 Scaffold + 返回按钮。
    if (widget.showBackButton) {
      return scaffold;
    }

    return KohaneEdgeSidebar(child: scaffold);
  }

  // ============================================================
  // 歌单卡片
  // ============================================================

  Widget _buildPlaylistItemCard(PlaylistModel playlist, bool isSelected) {
    final gradient = _adaptPlaylistGradient(context, _gradientForPlaylist(playlist));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient.card,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // 裁剪 ListTile 矩形水波纹，避免圆角处溢出三角
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Stack(
          alignment: Alignment.center,
          children: [
            _buildPlaylistCover(playlist, gradient),

            if (_isBatchMode)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Checkbox(
                    value: isSelected,
                    activeColor: const Color(0xFF6C5CE7),
                    shape: const CircleBorder(),
                    onChanged: (value) {
                      setState(() {
                        if (value == true) {
                          _selectedPlaylistIds.add(playlist.id);
                        } else {
                          _selectedPlaylistIds.remove(playlist.id);
                        }
                      });
                    },
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          playlist.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: context.appColors.primaryText,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            _buildPlaylistSubtitle(playlist),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
          ),
        ),
        trailing: _isBatchMode
            ? null
            : IconButton(
                icon: Icon(Icons.more_vert_rounded, color: context.appColors.secondaryText),
                onPressed: () => _showPlaylistMenu(playlist),
              ),
        onTap: () {
          if (_isBatchMode) {
            setState(() {
              if (isSelected) {
                _selectedPlaylistIds.remove(playlist.id);
              } else {
                _selectedPlaylistIds.add(playlist.id);
              }
            });

            return;
          }

          // go_router 的 push 不支持相对路径（会变成 /detail/:id 顶层匹配失败）。
          // 按当前所在分支拼绝对路径，保证返回栈仍在同一分支内。
          final base = GoRouterState.of(context).uri.path;
          context.push('$base/detail/${playlist.id}');
        },
      ),
    );
  }

  /// 歌单副标题。
  String _buildPlaylistSubtitle(PlaylistModel playlist) {
    final description = playlist.description.trim();

    if (description.isEmpty) {
      return '${playlist.songCount} 首歌曲';
    }

    return '${playlist.songCount} 首歌曲 · $description';
  }

  /// 歌单封面。
  Widget _buildPlaylistCover(
    PlaylistModel playlist,
    _PlaylistGradient gradient,
  ) {
    final coverPath = playlist.firstSongCoverThumbnailPath;

    if (coverPath != null &&
        coverPath.isNotEmpty &&
        File(coverPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          File(coverPath),
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildGradientCover(gradient);
          },
        ),
      );
    }

    return _buildGradientCover(gradient);
  }

  Widget _buildGradientCover(_PlaylistGradient gradient) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient.cover,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.queue_music_rounded, color: Colors.white),
    );
  }

  // ============================================================
  // 歌单操作菜单
  // ============================================================

  void _showPlaylistMenu(PlaylistModel playlist) {
    final gradient = _gradientForPlaylist(playlist);

    KohaneActionSheet.show(
      context: context,
      headerLeading: _buildMenuCover(playlist, gradient),
      title: playlist.name,
      subtitle: _buildPlaylistSubtitle(playlist),
      items: [
        KohaneActionSheetItem(
          id: 'edit',
          icon: Icons.edit_outlined,
          title: '编辑歌单',
          onTap: () {
            _showEditPlaylistDialog(playlist);
          },
        ),
        KohaneActionSheetItem(
          id: 'remove',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除歌单',
          isDestructive: true,
          onTap: () {
            _deletePlaylist(playlist);
          },
        ),
      ],
    );
  }

  Widget _buildMenuCover(PlaylistModel playlist, _PlaylistGradient gradient) {
    final coverPath = playlist.firstSongCoverThumbnailPath;

    if (coverPath != null &&
        coverPath.isNotEmpty &&
        File(coverPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(coverPath),
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildMenuGradientCover(gradient);
          },
        ),
      );
    }

    return _buildMenuGradientCover(gradient);
  }

  Widget _buildMenuGradientCover(_PlaylistGradient gradient) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: gradient.cover),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.queue_music_rounded, color: Colors.white),
    );
  }

  // ============================================================
  // 新建歌单
  // ============================================================

  void _showCreatePlaylistDialog(BuildContext context) {
    final nameController = TextEditingController();
    final descController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogContext) => KohaneDialog(
        topIcon: Icons.playlist_add_rounded,
        title: '新建歌单',
        subtitle: '给自建歌单起个名字和描述',
        confirmText: '创建',
        cancelText: '取消',
        onConfirm: () async {
          final name = nameController.text.trim();
          if (name.isEmpty) return;

          Navigator.pop(dialogContext);

          final repository = ref.read(playlistRepositoryProvider);
          await repository.createPlaylist(
            name,
            description: descController.text.trim(),
          );

          ref.invalidate(playlistsProvider);
        },
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: _buildInputDecoration(context, '请输入歌单名称'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descController,
              maxLines: 2,
              decoration: _buildInputDecoration(context, '请输入歌单描述（可选）'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 编辑歌单
  // ============================================================

  void _showEditPlaylistDialog(PlaylistModel playlist) {
    final nameController = TextEditingController(text: playlist.name);
    final descController = TextEditingController(text: playlist.description);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => KohaneDialog(
        topIcon: Icons.edit_rounded,
        title: '编辑歌单',
        subtitle: '修改歌单名称和描述',
        confirmText: '保存',
        cancelText: '取消',
        onConfirm: () async {
          final name = nameController.text.trim();
          if (name.isEmpty) return;

          Navigator.pop(dialogContext);

          final repository = ref.read(playlistRepositoryProvider);
          await repository.updatePlaylist(
            playlistId: playlist.id,
            name: name,
            description: descController.text.trim(),
          );

          ref.invalidate(playlistsProvider);
        },
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: _buildInputDecoration(context, '请输入歌单名称'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descController,
              maxLines: 2,
              decoration: _buildInputDecoration(context, '请输入歌单描述（可选）'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(BuildContext context, String hintText) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: context.appColors.secondaryText, fontSize: 14),
      filled: true,
      fillColor: context.appColors.divider,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }

  // ============================================================
  // 删除单个歌单
  // ============================================================

  Future<void> _deletePlaylist(PlaylistModel playlist) async {
    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      topIcon: Icons.delete_outline_rounded,
      title: '移除歌单',
      subtitle: '确定要移除“${playlist.name}”吗？\n仅移除歌单关联，不会删除本地音乐文件。',
      confirmText: '移除',
      cancelText: '取消',
      isDestructive: true,
    );

    if (confirmed) {
      final repository = ref.read(playlistRepositoryProvider);
      await repository.deletePlaylist(playlist.id);

      ref.invalidate(playlistsProvider);

      if (mounted) {
        setState(() {
          _selectedPlaylistIds.remove(playlist.id);
          _fallbackGradientIndexes.remove(playlist.id);
        });
      }
    }
  }

  // ============================================================
  // 批量删除
  // ============================================================

  Future<void> _deleteSelectedPlaylists() async {
    if (_selectedPlaylistIds.isEmpty) return;

    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      topIcon: Icons.delete_outline_rounded,
      title: '批量移除歌单',
      subtitle:
          '确定要移除选中的 ${_selectedPlaylistIds.length} 个歌单吗？\n仅移除歌单关联，不会删除本地音乐文件。',
      confirmText: '移除',
      cancelText: '取消',
      isDestructive: true,
    );

    if (confirmed) {
      final repository = ref.read(playlistRepositoryProvider);

      for (final id in _selectedPlaylistIds.toList()) {
        await repository.deletePlaylist(id);
      }

      ref.invalidate(playlistsProvider);

      if (mounted) {
        setState(() {
          _selectedPlaylistIds.clear();
          _isBatchMode = false;
        });
      }
    }
  }

  Widget _buildBatchBottomBar() {
    final playlists = ref.read(playlistsProvider).value ?? [];

    final isAllSelected =
        playlists.isNotEmpty && _selectedPlaylistIds.length == playlists.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 100),
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () {
              final currentPlaylists = ref.read(playlistsProvider).value ?? [];

              setState(() {
                if (_selectedPlaylistIds.length == currentPlaylists.length) {
                  _selectedPlaylistIds.clear();
                } else {
                  _selectedPlaylistIds.clear();
                  _selectedPlaylistIds.addAll(
                    currentPlaylists.map((e) => e.id),
                  );
                }
              });
            },
            icon: Icon(
              isAllSelected ? Icons.select_all_rounded : Icons.deselect_rounded,
              color: const Color(0xFF6C5CE7),
            ),
            label: Text(
              isAllSelected ? '取消全选' : '全选',
              style: const TextStyle(color: Color(0xFF6C5CE7)),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF758C),
              disabledBackgroundColor: const Color(0xFFE0E0E0),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              elevation: 0,
            ),
            onPressed: _selectedPlaylistIds.isEmpty
                ? null
                : _deleteSelectedPlaylists,
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            label: Text(
              '删除 (${_selectedPlaylistIds.length})',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 渐变计算与辅助逻辑
  // ============================================================


  _PlaylistGradient _adaptPlaylistGradient(
    BuildContext context,
    _PlaylistGradient g,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return g;
    final blend = context.appColors.cardBg;
    List<Color> mix(List<Color> cs) =>
        [for (final c in cs) Color.lerp(c, blend, 0.72)!];
    return _PlaylistGradient(card: mix(g.card), cover: g.cover);
  }

  _PlaylistGradient _gradientForPlaylist(PlaylistModel playlist) {
    final index = _fallbackGradientIndexes.putIfAbsent(
      playlist.id,
      () => Random().nextInt(_fallbackGradients.length),
    );

    return _fallbackGradients[index % _fallbackGradients.length];
  }
}

class _PlaylistGradient {
  final List<Color> card;
  final List<Color> cover;

  const _PlaylistGradient({required this.card, required this.cover});
}

final List<_PlaylistGradient> _fallbackGradients = [
  const _PlaylistGradient(
    card: [Color(0xFFFFF0F5), Color(0xFFFFF6F0)],
    cover: [Color(0xFFFF758C), Color(0xFFFF7EB3)],
  ),
  const _PlaylistGradient(
    card: [Color(0xFFEBF8FF), Color(0xFFF0FFF4)],
    cover: [Color(0xFF4834D4), Color(0xFF686DE0)],
  ),
  const _PlaylistGradient(
    card: [Color(0xFFF5F0FF), Color(0xFFFFF0F5)],
    cover: [Color(0xFF6C5CE7), Color(0xFFA29BFE)],
  ),
  const _PlaylistGradient(
    card: [Color(0xFFFFF8E7), Color(0xFFFFF0F0)],
    cover: [Color(0xFFE056FD), Color(0xFF686DE0)],
  ),
];
