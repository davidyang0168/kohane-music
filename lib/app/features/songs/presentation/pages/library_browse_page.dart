import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../../settings/library/data/models/media_source_model.dart';
import '../../../settings/library/presentation/providers/media_source_provider.dart';
import '../../data/models/library_group.dart';
import '../../data/models/song_source.dart';
import '../providers/library_groups_provider.dart';

/// 乐库分组浏览页：文件夹 / 专辑 / 歌手。
///
/// 点击某一组进入 [SongListScreen]（经 `/home/library_group` 路由）。
class LibraryBrowsePage extends ConsumerWidget {
  const LibraryBrowsePage({super.key, required this.kind});

  final LibraryBrowseKind kind;

  IconData get _headerIcon {
    switch (kind) {
      case LibraryBrowseKind.folder:
        return Icons.folder_rounded;
      case LibraryBrowseKind.album:
        return Icons.album_rounded;
      case LibraryBrowseKind.artist:
        return Icons.person_rounded;
    }
  }

  Color get _accent {
    switch (kind) {
      case LibraryBrowseKind.folder:
        return const Color(0xFF00B894);
      case LibraryBrowseKind.album:
        return const Color(0xFF6C5CE7);
      case LibraryBrowseKind.artist:
        return const Color(0xFF0984E3);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(libraryGroupsProvider(kind));
    final mediaSources =
        ref.watch(mediaSourcesProvider).value ?? const <MediaSourceModel>[];
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          kind.pageTitle,
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: KohaneLoading.page()),
        error: (e, _) => Center(
          child: Text(
            '加载失败：$e',
            style: TextStyle(color: colors.secondaryText, fontSize: 14),
          ),
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return Center(
              child: Text(
                '暂无${kind.pageTitle}',
                style: TextStyle(
                  color: colors.tertiaryText,
                  fontSize: 14.sp,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              KohaneBottomInset.ofContext(ref, context),
            ),
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final group = groups[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _GroupTile(
                  group: group,
                  accent: _accent,
                  kind: kind,
                  headerIcon: _headerIcon,
                  originLabel: _originLabel(group, mediaSources),
                  onTap: () => _openGroup(context, group),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// 文件夹列表展示媒体来源：本地 / OpenList 源名 / 混合。
  String? _originLabel(
    LibraryGroup group,
    List<MediaSourceModel> mediaSources,
  ) {
    if (kind != LibraryBrowseKind.folder) return null;
    if (group.originMixed) return '混合';
    if (group.originSourceType == 'local') return '本地';
    if (group.originSourceType == 'openlist') {
      final id = group.originSourceId;
      if (id == null || id.isEmpty) return 'OpenList';
      final match = mediaSources.where((s) => s.id == id);
      return match.isEmpty ? 'OpenList' : match.first.name;
    }
    return null;
  }

  void _openGroup(BuildContext context, LibraryGroup group) {
    context.push(
      '/home/library_group',
      extra: <String, dynamic>{
        'title': group.title,
        'description': group.subtitle ?? kind.pageDescription,
        'songList': group.songs,
        'sourceType': kind.sourceType,
        'sourceId': group.id,
        'sourceName': group.title,
        'headerIcon': _headerIcon,
      },
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.group,
    required this.accent,
    required this.kind,
    required this.headerIcon,
    required this.onTap,
    this.originLabel,
  });

  final LibraryGroup group;
  final Color accent;
  final LibraryBrowseKind kind;
  final IconData headerIcon;
  final VoidCallback onTap;

  /// 文件夹媒体来源文案（本地 / OpenList 名 / 混合）。
  final String? originLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cover = group.coverThumbnailPath;

    final subtitleParts = <String>['${group.songCount} 首'];
    if (originLabel != null && originLabel!.isNotEmpty) {
      subtitleParts.add(originLabel!);
    }
    if (group.subtitle != null &&
        kind == LibraryBrowseKind.folder &&
        group.subtitle!.isNotEmpty) {
      subtitleParts.add(group.subtitle!);
    }

    return Material(
      color: colors.cardBg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              _buildLeading(cover, colors),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.tertiaryText,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeading(String? coverPath, AppColors colors) {
    final hasCover =
        coverPath != null &&
        coverPath.isNotEmpty &&
        File(coverPath).existsSync();

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasCover
          ? Image.file(
              File(coverPath),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(headerIcon, color: accent),
            )
          : Icon(headerIcon, color: accent),
    );
  }
}
