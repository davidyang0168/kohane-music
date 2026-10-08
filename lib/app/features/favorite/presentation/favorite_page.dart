import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../player/models/playback_source.dart';
import '../../songs/presentation/widgets/song_list_screen.dart';
import 'providers/favorite_provider.dart';


/// 我的收藏页面。
class FavoritePage extends ConsumerWidget {
  const FavoritePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(favoriteSongsProvider);

    return songsAsync.when(
      loading: () {
        return const Scaffold(
          backgroundColor: Color(0xFFF7F9FC),
          body: Center(child: CircularProgressIndicator()),
        );
      },
      error: (error, stack) {
        return Scaffold(
          backgroundColor: const Color(0xFFF7F9FC),
          appBar: AppBar(title: const Text('我的收藏'), elevation: 0),
          body: Center(
            child: Text(
              '加载收藏失败：$error',
              style: const TextStyle(color: Color(0xFF636E72)),
            ),
          ),
        );
      },
      data: (songs) {
        return SongListScreen(
          title: '我的收藏',
          description: '你收藏的本地音乐',
          songList: songs,
          sourceType: PlaybackSourceType.favorites,
          showBackButton: true,
          headerIcon: Icons.favorite_rounded,
        );
      },
    );
  }
}
