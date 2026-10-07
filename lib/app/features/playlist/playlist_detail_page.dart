import 'package:flutter/material.dart';

// 假设的 SongModel 数据结构模型
class SongModel {
  final String id;
  final String title;
  final String artist;
  final String album;

  const SongModel({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
  });
}

class PlaylistDetailPage extends StatefulWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  // 模拟歌单元数据
  late final String _playlistName;
  late final String _description;

  // 示例歌曲列表数据
  late final List<SongModel> _mockSongs;

  @override
  void initState() {
    super.initState();
    _playlistName = '流行精选辑 Vol.${widget.playlistId}';
    _description = '包含精选的本地高品质音源与热门收藏';

    // 初始化 5 首示例歌曲数据
    _mockSongs = const [
      SongModel(id: '101', title: '晴天', artist: '周杰伦', album: '叶惠美'),
      SongModel(
        id: '102',
        title: '加州旅馆 (Hotel California)',
        artist: 'Eagles',
        album: 'Hotel California',
      ),
      SongModel(
        id: '103',
        title: '海阔天空',
        artist: 'Beyond',
        album: 'Words & Music Final Collection',
      ),
      SongModel(
        id: '104',
        title: 'Shape of You',
        artist: 'Ed Sheeran',
        album: '÷ (Divide)',
      ),
      SongModel(id: '105', title: '慢冷', artist: '梁静茹', album: '我好吗？- 太阳如常升起'),
      SongModel(id: '106', title: '晴天', artist: '周杰伦', album: '叶惠美'),
      SongModel(
        id: '102',
        title: '加州旅馆 (Hotel California)',
        artist: 'Eagles',
        album: 'Hotel California',
      ),
      SongModel(
        id: '103',
        title: '海阔天空',
        artist: 'Beyond',
        album: 'Words & Music Final Collection',
      ),
      SongModel(
        id: '104',
        title: 'Shape of You',
        artist: 'Ed Sheeran',
        album: '÷ (Divide)',
      ),
      SongModel(id: '105', title: '慢冷', artist: '梁静茹', album: '我好吗？- 太阳如常升起'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: CustomScrollView(
        slivers: [
          // 1. 沉浸式渐变顶栏与歌单 Header
          _buildSliverAppBar(context),

          // 2. 批量操作工具栏（已移除播放控制逻辑）
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: _buildOperationHeader(),
            ),
          ),

          // 3. 示例歌曲列表
          if (_mockSongs.isEmpty)
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 60),
                alignment: Alignment.center,
                child: const Text(
                  '歌单暂无歌曲',
                  style: TextStyle(color: Color(0xFFB2BEC3), fontSize: 14),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final song = _mockSongs[index];
                  final isLast = index == _mockSongs.length - 1;
                  return Column(
                    children: [
                      _buildSongTile(song, index),
                      if (!isLast) _buildDivider(),
                    ],
                  );
                }, childCount: _mockSongs.length),
              ),
            ),

          // 4. 预留 100 像素底部留白
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  /// 1. 沉浸式 SliverAppBar
  Widget _buildSliverAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 240.0,
      pinned: true,
      elevation: 0,
      backgroundColor: const Color(0xFFF7F9FC),
      leading: IconButton(
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          color: Color(0xFF2D3436),
          size: 20,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF2D3436)),
          onPressed: () {},
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Padding(
          padding: const EdgeInsets.fromLTRB(16, 80, 16, 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6C5CE7).withOpacity(0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                // 歌单默认胶片/图章样式封面
                _buildPlaylistCover(),
                const SizedBox(width: 16),
                // 歌单元信息
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _playlistName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_mockSongs.length} 首歌曲',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 封面卡片
  Widget _buildPlaylistCover() {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.queue_music_rounded, size: 44, color: Colors.white),
      ),
    );
  }

  /// 2. 静态顶部工具栏
  Widget _buildOperationHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.music_note_rounded,
            color: Color(0xFF6C5CE7),
            size: 20,
          ),
          const SizedBox(width: 8),
          const Text(
            '歌曲列表',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D3436),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '(${_mockSongs.length})',
            style: const TextStyle(fontSize: 13, color: Color(0xFF636E72)),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(
              Icons.sort_rounded,
              color: Color(0xFF636E72),
              size: 20,
            ),
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  /// 3. 单首歌曲列表 ListTile
  Widget _buildSongTile(SongModel song, int index) {
    return Container(
      decoration: const BoxDecoration(color: Colors.white),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB2BEC3),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildSongCover(),
          ],
        ),
        title: Text(
          song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF2D3436),
          ),
        ),
        subtitle: Text(
          '${song.artist} • ${song.album}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Color(0xFF636E72)),
        ),
        trailing: IconButton(
          icon: const Icon(
            Icons.more_vert_rounded,
            color: Color(0xFFDFE6E9),
            size: 20,
          ),
          onPressed: () {},
        ),
        onTap: () {},
      ),
    );
  }

  /// 歌曲封面占位图
  Widget _buildSongCover() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFF6C5CE7).withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(
        Icons.music_note_rounded,
        color: Color(0xFF6C5CE7),
        size: 20,
      ),
    );
  }

  /// 分割线
  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 0.6,
      indent: 80,
      endIndent: 16,
      color: Color(0xFFF1F2F6),
    );
  }
}
