import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widget/kohane_action_sheet_item.dart';
import '../../core/widget/kohane_custom_input_dialog.dart';

class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({Key? key}) : super(key: key);

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  bool _isBatchMode = false;
  final Set<String> _selectedPlaylistIds = {};

  List<Map<String, dynamic>> playlists = [
    {
      'id': '1',
      'title': '落日微醺 R&B',
      'subtitle': '24 首歌曲 · 最近更新',
      'cover': 'https://picsum.photos/200/200?random=1',
      'cardGradient': const [Color(0xFFFFF0F5), Color(0xFFFFE4E1)],
      'gradient': const [Color(0xFFFF9A9E), Color(0xFFFECFEF)],
    },
    {
      'id': '2',
      'title': '深夜电子 & 脉冲',
      'subtitle': '18 首歌曲',
      'cover': 'https://picsum.photos/200/200?random=2',
      'cardGradient': const [Color(0xFFF0F8FF), Color(0xEBF0F8FF)],
      'gradient': const [Color(0xFFA1C4FD), Color(0xFFC2E9FB)],
    },
    {
      'id': '3',
      'title': '古典与民谣小调',
      'subtitle': '35 首歌曲',
      'cover': 'https://picsum.photos/200/200?random=3',
      'cardGradient': const [Color(0xFFF8F0FE), Color(0xFFF3E8FF)],
      'gradient': const [Color(0xFFE0C3FC), Color(0xFF8EC5FC)],
    },
  ];

  @override
  Widget build(BuildContext context) {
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
      body: CustomScrollView(
        slivers: [
          // 歌单列表 Header 与 批量操作按钮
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

          // 歌单列表内容
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = playlists[index];
                final isSelected = _selectedPlaylistIds.contains(item['id']);
                return _buildPlaylistItemCard(item, isSelected);
              }, childCount: playlists.length),
            ),
          ),

          // 页面内容整体距离底部预留 100 像素
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      bottomSheet: _isBatchMode ? _buildBatchBottomBar() : null,
    );
  }

  /// 单个歌单卡片（背景渐变样式）
  Widget _buildPlaylistItemCard(Map<String, dynamic> item, bool isSelected) {
    final List<Color> cardGradientColors = item['cardGradient'] != null
        ? (item['cardGradient'] as List<Color>)
        : [const Color(0xFFFFFFFF), const Color(0xFFF0F0F0)];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: cardGradientColors,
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
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                item['cover'] ?? '',
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors:
                            (item['gradient'] as List<Color>?) ??
                            [const Color(0xFF6C5CE7), const Color(0xFFA29BFE)],
                      ),
                    ),
                    child: const Icon(
                      Icons.music_note_rounded,
                      color: Colors.white,
                    ),
                  );
                },
              ),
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
                    onChanged: (val) {
                      setState(() {
                        if (val == true) {
                          _selectedPlaylistIds.add(item['id']);
                        } else {
                          _selectedPlaylistIds.remove(item['id']);
                        }
                      });
                    },
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          item['title'],
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: Color(0xFF2D3436),
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            item['subtitle'],
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        trailing: _isBatchMode
            ? null
            : IconButton(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.grey),
                onPressed: () => _showPlaylistMenu(item),
              ),
        onTap: () {
          if (_isBatchMode) {
            setState(() {
              if (isSelected) {
                _selectedPlaylistIds.remove(item['id']);
              } else {
                _selectedPlaylistIds.add(item['id']);
              }
            });
          }
          
          context.push('/playlist/detail/${item['id']}');
        },
      ),
    );
  }

  /// 弹出通用 CustomActionSheet
  void _showPlaylistMenu(Map<String, dynamic> item) {
    CustomActionSheet.show(
      context: context,
      headerLeading: Image.network(
        item['cover'] ?? '',
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: const Color(0xFF6C5CE7),
          child: const Icon(Icons.music_note, color: Colors.white),
        ),
      ),
      title: item['title'],
      subtitle: item['subtitle'],
      items: [
        ActionSheetItem(
          id: 'next_play',
          icon: Icons.skip_next_rounded,
          title: '下一首播放',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'favorite',
          icon: Icons.favorite_outline_rounded,
          title: '收藏',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'add_queue',
          icon: Icons.queue_music_rounded,
          title: '加入播放队列',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'add_to_playlist',
          icon: Icons.playlist_add_rounded,
          title: '添加到歌单',
          trailing: const Icon(
            Icons.chevron_right,
            color: Colors.grey,
            size: 20,
          ),
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'rename',
          icon: Icons.edit_outlined,
          title: '重命名歌单',
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'remove',
          icon: Icons.remove_circle_outline_rounded,
          title: '移除歌单',
          isDestructive: true,
          onTap: () {},
        ),
        ActionSheetItem(
          id: 'delete_file',
          icon: Icons.delete_outline_rounded,
          title: '删除本地文件',
          isDestructive: true,
          onTap: () {},
        ),
      ],
    );
  }

  /// 使用新的 CustomInputDialog 展示新建歌单弹窗
  void _showCreatePlaylistDialog(BuildContext context) {
    CustomInputDialog.show(
      context: context,
      topIcon: Icons.playlist_add_rounded,
      title: '新建歌单',
      subtitle: '给自建歌单起个名字',
      inputHint: '请输入歌单名称',
      showCoverPicker: true,
      coverHint: '选择封面（可选）',
      onCoverTap: () {
        // 选择封面的业务逻辑
      },
      infoText: '注册用户封面仅本机显示',
      actionLinkText: '开通赞助',
      onActionLinkTap: () {
        // 跳转赞助页面逻辑
      },
      confirmText: '创建',
      cancelText: '取消',
      onConfirm: (playlistName) {
        if (playlistName.isNotEmpty) {
          // 创建歌单逻辑
        }
      },
    );
  }

  /// 底部批量操作栏
  Widget _buildBatchBottomBar() {
    return Container(
      margin: const EdgeInsets.only(bottom: 100),
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () {
              setState(() {
                if (_selectedPlaylistIds.length == playlists.length) {
                  _selectedPlaylistIds.clear();
                } else {
                  _selectedPlaylistIds.addAll(
                    playlists.map((e) => e['id'] as String),
                  );
                }
              });
            },
            icon: Icon(
              _selectedPlaylistIds.length == playlists.length
                  ? Icons.select_all_rounded
                  : Icons.deselect_rounded,
              color: const Color(0xFF6C5CE7),
            ),
            label: Text(
              _selectedPlaylistIds.length == playlists.length ? '取消全选' : '全选',
              style: const TextStyle(color: Color(0xFF6C5CE7)),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF758C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              elevation: 0,
            ),
            onPressed: _selectedPlaylistIds.isEmpty ? null : () {},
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
}
