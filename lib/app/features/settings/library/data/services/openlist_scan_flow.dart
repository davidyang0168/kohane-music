import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../songs/presentation/providers/song_list_provider.dart';
import '../../data/models/media_source_model.dart';
import '../../presentation/providers/media_source_provider.dart';
import 'openlist_sync_service.dart';

/// OpenList 媒体源扫描流程（进度弹窗 + 快扫/深扫）。
class OpenListScanFlow {
  OpenListScanFlow._();

  static Future<void> run(
    BuildContext context,
    WidgetRef ref, {
    required String sourceId,
    bool enableDeepScan = false,
  }) async {
    final cancelled = _CancelFlag();
    _OpenListScanProgressController.reset();
    _OpenListScanProgressController.attachCancel(cancelled);

    if (!context.mounted) return;
    _showProgressDialog(context);

    try {
      final service = ref.read(openListSyncServiceProvider);
      final result = await service.syncSource(
        sourceId,
        enableDeepScan: enableDeepScan,
        isCancelled: () => cancelled.value,
        onProgress: (p) {
          _OpenListScanProgressController.apply(p);
        },
      );

      // 入库可能在取消前已完成：无论成功还是取消都要刷新列表
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      ref.invalidate(songsProvider);
      ref.invalidate(mediaSourcesProvider);

      if (cancelled.value) {
        // 保留用户当前选中的来源；仅刷新 UI，不强制改筛选
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
          final n = result.songCount;
          KohaneToast.info(
            context,
            n > 0 ? '已取消扫描，已入库 $n 首已显示在列表' : '已取消扫描',
          );
        }
        return;
      }

      // 完整同步成功：切到该远程源，避免仍停在「本地」时看不到歌
      await ref.read(librarySourceFilterProvider.notifier).setFilter(
            LibrarySourceFilter.source(sourceId),
          );

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        KohaneToast.success(
          context,
          '同步完成：${result.songCount} 首'
          '${enableDeepScan ? '（元数据 ${result.deepOk}，跳过 ${result.deepSkip}）' : ''}',
          duration: const Duration(seconds: 5),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        KohaneToast.error(
          context,
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      _OpenListScanProgressController.detachCancel();
    }
  }

  static void _showProgressDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _OpenListScanProgressDialog(),
    );
  }
}

class _CancelFlag {
  bool value = false;
}

class _OpenListScanProgressController {
  static final phase = ValueNotifier<String>('listing');
  static final message = ValueNotifier<String>('准备扫描...');
  static final current = ValueNotifier<int>(0);
  static final total = ValueNotifier<int>(0);
  static _CancelFlag? _cancel;

  static void reset() {
    phase.value = 'listing';
    message.value = '准备扫描...';
    current.value = 0;
    total.value = 0;
  }

  static void attachCancel(_CancelFlag flag) {
    _cancel = flag;
  }

  static void detachCancel() {
    _cancel = null;
  }

  static void cancel() {
    _cancel?.value = true;
  }

  static void apply(OpenListSyncProgress p) {
    phase.value = p.phase;
    message.value = p.message;
    current.value = p.current;
    total.value = p.total;
  }
}

class _OpenListScanProgressDialog extends StatelessWidget {
  const _OpenListScanProgressDialog();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return PopScope(
      canPop: false,
      child: KohaneDialog(
        topIcon: Icons.cloud_sync_rounded,
        title: '扫描媒体服务器',
        showConfirmButton: false,
        showCancelButton: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ValueListenableBuilder<String>(
              valueListenable: _OpenListScanProgressController.phase,
              builder: (context, phase, _) {
                final determinate = phase == 'deep' || phase == 'done';
                return ValueListenableBuilder<int>(
                  valueListenable: _OpenListScanProgressController.current,
                  builder: (context, done, _) {
                    return ValueListenableBuilder<int>(
                      valueListenable: _OpenListScanProgressController.total,
                      builder: (context, total, _) {
                        return LinearProgressIndicator(
                          value: determinate && total > 0 ? done / total : null,
                          color: const Color(0xFF6C5CE7),
                          backgroundColor: colors.divider,
                        );
                      },
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<String>(
              valueListenable: _OpenListScanProgressController.message,
              builder: (context, msg, _) {
                return Text(
                  msg,
                  style: TextStyle(fontSize: 13, color: colors.secondaryText),
                );
              },
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder<int>(
              valueListenable: _OpenListScanProgressController.current,
              builder: (context, done, _) {
                return ValueListenableBuilder<int>(
                  valueListenable: _OpenListScanProgressController.total,
                  builder: (context, total, _) {
                    if (total <= 0) return const SizedBox.shrink();
                    return Text(
                      '$done / $total',
                      style: TextStyle(fontSize: 12, color: colors.secondaryText),
                    );
                  },
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextButton(
                onPressed: () {
                  _OpenListScanProgressController.cancel();
                },
                child: Text(
                  '取消',
                  style: TextStyle(color: colors.secondaryText),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
