import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widget/kohane_action_sheet_item.dart';
import '../../core/widget/kohane_custom_input_dialog.dart';
import 'data/models/playlist_model.dart';
import 'data/repositories/playlist_repository.dart';
import 'playlist_provider.dart';

class PlaylistScreen extends ConsumerStatefulWidget {
  const PlaylistScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends ConsumerState<PlaylistScreen> {
  bool _isBatchMode = false;

  final Set<String> _selectedPlaylistIds = {};

  @override
  Widget build(BuildContext context) {
    final playlistsAsync = ref.watch(playlistsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '歌单广场',
          style: TextStyle(
            color: Color(0xFF2D3436),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (!_isBatchMode)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFF6C5CE7).withOpacity(0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                onPressed: () => _showCreatePlaylistDialog(context),
                icon: const Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: Color(0xFF6C5CE7),
                ),
                label: const Text(
                  '新建歌单',
                  style: TextStyle(
                    color: Color(0xFF6C5CE7),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: playlistsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '歌单加载失败：$error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF636E72)),
            ),
          ),
        ),
        data: (playlists) {
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '我的歌单 (${playlists.length})',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2D3436),
                        ),
                      ),
                      TextButton.icon(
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
                          color: const Color(0xFF6C5CE7),
                        ),
                        label: Text(
                          _isBatchMode ? '完成' : '批量管理',
                          style: const TextStyle(
                            color: Color(0xFF6C5CE7),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (playlists.isEmpty)
                const SliverToBoxAdapter(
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
                              color: Color(0xFF636E72),
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            '点击右上角创建第一个歌单',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFFB2BEC3),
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
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          );
        },
      ),
      bottomSheet: _isBatchMode ? _buildBatchBottomBar() : null,
    );
  }

  // ============================================================
  // 歌单卡片
  // ============================================================

  Widget _buildPlaylistItemCard(PlaylistModel playlist, bool isSelected) {
    final gradient = _gradientForPlaylist(playlist.id);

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
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: gradient.cover),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.queue_music_rounded, color: Colors.white),
            ),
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
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: Color(0xFF2D3436),
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${playlist.songCount} 首歌曲 · 最近更新',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        trailing: _isBatchMode
            ? null
            : IconButton(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.grey),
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

          context.push('/playlist/detail/${playlist.id}');
        },
      ),
    );
  }

  // ============================================================
  // 歌单操作菜单
  // ============================================================

  void _showPlaylistMenu(PlaylistModel playlist) {
    CustomActionSheet.show(
      context: context,
      headerLeading: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _gradientForPlaylist(playlist.id).cover,
          ),
        ),
        child: const Icon(Icons.queue_music_rounded, color: Colors.white),
      ),
      title: playlist.name,
      subtitle: '${playlist.songCount} 首歌曲',
      items: [
        ActionSheetItem(
          id: 'rename',
          icon: Icons.edit_outlined,
          title: '重命名歌单',
          onTap: () {
            _showRenamePlaylistDialog(playlist);
          },
        ),
        ActionSheetItem(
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

  // ============================================================
  // 新建歌单
  // ============================================================

  void _showCreatePlaylistDialog(BuildContext context) {
    CustomInputDialog.show(
      context: context,
      topIcon: Icons.playlist_add_rounded,
      title: '新建歌单',
      subtitle: '给自建歌单起个名字',
      inputHint: '请输入歌单名称',

      // 不做自定义封面。
      showCoverPicker: false,

      confirmText: '创建',
      cancelText: '取消',
      onConfirm: (playlistName) async {
        final name = playlistName.trim();

        if (name.isEmpty) {
          return;
        }

        final repository = ref.read(playlistRepositoryProvider);

        await repository.createPlaylist(name);

        ref.invalidate(playlistsProvider);
      },
    );
  }

  // ============================================================
  // 重命名
  // ============================================================

Future<void> _showRenamePlaylistDialog(PlaylistModel playlist) async {
    String name = playlist.name;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('重命名歌单'),
          content: TextFormField(
            initialValue: playlist.name,
            autofocus: true,
            maxLength: 50,
            decoration: const InputDecoration(hintText: '请输入歌单名称'),
            onChanged: (value) {
              name = value;
            },
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                final value = name.trim();

                if (value.isEmpty) {
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );

    if (result == null || result.trim().isEmpty) {
      return;
    }

    final repository = ref.read(playlistRepositoryProvider);

    await repository.renamePlaylist(playlist.id, result.trim());

    ref.invalidate(playlistsProvider);
  }

  // ============================================================
  // 删除单个歌单
  // ============================================================

  Future<void> _deletePlaylist(PlaylistModel playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('删除歌单'),
          content: Text(
            '确定要删除“${playlist.name}”吗？\n\n'
            '只会删除歌单，不会删除歌曲文件。',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('删除', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    final repository = ref.read(playlistRepositoryProvider);

    await repository.deletePlaylist(playlist.id);

    ref.invalidate(playlistsProvider);

    if (mounted) {
      setState(() {
        _selectedPlaylistIds.remove(playlist.id);
      });
    }
  }

  // ============================================================
  // 批量删除
  // ============================================================

  Widget _buildBatchBottomBar() {
    // 1. 提取变量，避免在 build/回调中反复调用 ref.read
    final playlists = ref.read(playlistsProvider).value ?? [];
    final isAllSelected =
        playlists.isNotEmpty && _selectedPlaylistIds.length == playlists.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 100),
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 18,
            ),
            label: Text(
              '删除 (${_selectedPlaylistIds.length})',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSelectedPlaylists() async {
    if (_selectedPlaylistIds.isEmpty) {
      return;
    }

    final count = _selectedPlaylistIds.length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('删除歌单'),
          content: Text(
            '确定要删除选中的 $count 个歌单吗？\n\n'
            '只会删除歌单，不会删除本地歌曲。',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text('删除', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    final repository = ref.read(playlistRepositoryProvider);

    await repository.deletePlaylists(_selectedPlaylistIds.toList());

    ref.invalidate(playlistsProvider);

    if (mounted) {
      setState(() {
        _selectedPlaylistIds.clear();
        _isBatchMode = false;
      });
    }
  }

  // ============================================================
  // 歌单卡片颜色
  // ============================================================

  _PlaylistGradient _gradientForPlaylist(String playlistId) {
    final index =
        playlistId.codeUnits.fold<int>(0, (sum, value) => sum + value) % 3;

    switch (index) {
      case 0:
        return const _PlaylistGradient(
          card: [Color(0xFFFFF0F5), Color(0xFFFFE4E1)],
          cover: [Color(0xFFFF9A9E), Color(0xFFFECFEF)],
        );

      case 1:
        return const _PlaylistGradient(
          card: [Color(0xFFF0F8FF), Color(0xFFEBF0F8)],
          cover: [Color(0xFFA1C4FD), Color(0xFFC2E9FB)],
        );

      default:
        return const _PlaylistGradient(
          card: [Color(0xFFF8F0FE), Color(0xFFF3E8FF)],
          cover: [Color(0xFFE0C3FC), Color(0xFF8EC5FC)],
        );
    }
  }
}

class _PlaylistGradient {
  final List<Color> card;
  final List<Color> cover;

  const _PlaylistGradient({required this.card, required this.cover});
}
