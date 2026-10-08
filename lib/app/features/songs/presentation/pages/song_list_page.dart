import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/song_source.dart';
import '../providers/song_list_provider.dart';
import '../widgets/song_list_screen.dart';

class SongListPage extends ConsumerWidget {
  const SongListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songsProvider);

    return songs.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFFF7F9FC),
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        body: Center(
          child: Text(
            '加载失败：$error',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF636E72)),
          ),
        ),
      ),
      data: (list) {
        return SongListScreen(
          title: '全部歌曲',
          description: '本地音乐库与高品质音频收藏',
          source: SongSource(type: SongSourceType.library), // 本地音乐库类型
          songList: list,
          showBackButton: false,
          headerIcon: Icons.library_music_rounded,
        );
      },
    );
  }
}
