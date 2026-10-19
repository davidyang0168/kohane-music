import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/widgets/kohane_loading.dart';

import '../../../songs/data/models/song_source.dart';
import '../../../songs/presentation/widgets/song_list_screen.dart';
import '../providers/favorite_provider.dart';
import '../../../../core/theme/app_colors.dart';

/// 我的收藏页面。
class FavoritePage extends ConsumerWidget {
  const FavoritePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(favoriteSongsProvider);

    return songsAsync.when(
      loading: () {
        return Scaffold(
          backgroundColor: context.appColors.scaffoldBg,
          body: Center(child: KohaneLoading.page()),
        );
      },
      error: (error, stack) {
        return Scaffold(
          backgroundColor: context.appColors.scaffoldBg,
          appBar: AppBar(title: const Text('我的收藏'), elevation: 0),
          body: Center(
            child: Text(
              '加载收藏失败：$error',
              style: TextStyle(color: context.appColors.secondaryText),
            ),
          ),
        );
      },
      data: (songs) {
        return SongListScreen(
          title: '我的收藏',
          description: '收藏绑定具体歌曲条目（含本地 / 远程来源）',
          songList: songs,
          source: SongSource(type: SongSourceType.favorites),
          showBackButton: true,
          headerIcon: Icons.favorite_rounded,
        );
      },
    );
  }
}
