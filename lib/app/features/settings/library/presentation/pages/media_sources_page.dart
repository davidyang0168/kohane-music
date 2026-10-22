import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../data/models/media_source_model.dart';
import '../../data/services/openlist_scan_flow.dart';
import '../providers/media_source_provider.dart';

/// 媒体库服务器列表（OpenList 等）。
class MediaSourcesPage extends ConsumerWidget {
  const MediaSourcesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sourcesAsync = ref.watch(mediaSourcesProvider);
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '媒体库服务器',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '添加服务器',
            onPressed: () => _showAddTypeSheet(context),
            icon: Icon(Icons.add_rounded, color: colors.primaryText),
          ),
        ],
      ),
      body: sourcesAsync.when(
        loading: () => const Center(child: KohaneLoading.page()),
        error: (e, _) => Center(
          child: Text('加载失败：$e', style: TextStyle(color: colors.secondaryText)),
        ),
        data: (sources) {
          if (sources.isEmpty) {
            return ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                24,
                16,
                KohaneBottomInset.ofContext(ref, context),
              ),
              children: [
                Icon(
                  Icons.cloud_outlined,
                  size: 48,
                  color: colors.tertiaryText,
                ),
                const SizedBox(height: 12),
                Text(
                  '尚未添加服务器',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.primaryText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '添加 OpenList 服务器后，可在「全部歌曲」页顶部卡片切换来源。\n'
                  '当前版本仅保存配置与换源；远程曲目同步将在后续版本提供。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.secondaryText),
                ),
                const SizedBox(height: 24),
                Center(
                  child: FilledButton.icon(
                    onPressed: () => _showAddTypeSheet(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('添加服务器'),
                  ),
                ),
              ],
            );
          }

          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              KohaneBottomInset.ofContext(ref, context),
            ),
            itemCount: sources.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final source = sources[index];
              return _SourceTile(
                source: source,
                onTap: () => context.push(
                  '/settings/media_sources/edit',
                  extra: source,
                ),
                onSync: () => _syncSource(context, ref, source),
                onDelete: () => _confirmDelete(context, ref, source),
              );
            },
          );
        },
      ),
    );
  }

  /// 先选服务器类型，再进入对应添加页。
  ///
  /// 当前仅支持 OpenList / Alist（同一套 API）。
  Future<void> _showAddTypeSheet(BuildContext context) async {
    await KohaneActionSheet.show<void>(
      context: context,
      title: '添加服务器',
      subtitle: '选择要添加的媒体库类型',
      items: [
        KohaneActionSheetItem(
          id: 'openlist',
          icon: Icons.cloud_outlined,
          title: 'OpenList / Alist',
          subtitle: '兼容 OpenList 与 Alist 的远程媒体库',
          onTap: () {
            context.push('/settings/media_sources/edit');
          },
        ),
      ],
    );
  }

  Future<void> _syncSource(
    BuildContext context,
    WidgetRef ref,
    MediaSourceModel source,
  ) async {
    await OpenListScanFlow.run(
      context,
      ref,
      sourceId: source.id,
      enableDeepScan: source.enableDeepScan,
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    MediaSourceModel source,
  ) async {
    final ok = await KohaneConfirmDialog.show(
      context: context,
      title: '删除服务器',
      subtitle: '确定删除「${source.name}」？不会删除已下载的本地音乐。',
      isDestructive: true,
      confirmText: '删除',
    );
    if (!ok) return;

    await ref.read(mediaSourceRepositoryProvider).deleteSource(source.id);
    ref.invalidate(mediaSourcesProvider);
    if (context.mounted) {
      KohaneToast.success(context, '已删除');
    }
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.source,
    required this.onTap,
    required this.onSync,
    required this.onDelete,
  });

  final MediaSourceModel source;
  final VoidCallback onTap;
  final VoidCallback onSync;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.cardBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF6C5CE7).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.cloud_rounded,
                  color: Color(0xFF6C5CE7),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.name.isEmpty ? source.type.displayName : source.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      source.normalizedBaseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.secondaryText,
                      ),
                    ),
                    Text(
                      source.enabled
                          ? '${source.type.displayName} · 已启用'
                          : '${source.type.displayName} · 已禁用',
                      style: TextStyle(
                        fontSize: 11,
                        color: source.enabled
                            ? const Color(0xFF00B894)
                            : colors.tertiaryText,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '同步曲目',
                onPressed: onSync,
                icon: Icon(
                  Icons.sync_rounded,
                  color: colors.secondaryText,
                ),
              ),
              IconButton(
                tooltip: '删除',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: colors.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
