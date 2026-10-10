import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/music_file_scanner.dart';
import '../../../core/widget/kohane_toast.dart';
import '../../permission/full_disk_scan.dart';
import '../../songs/data/repositories/music_repository.dart';
import '../../songs/presentation/providers/song_list_provider.dart';
import 'scan_settings.dart';

class ScanFile {
  /// 默认排除的目录（相对目录名）。
  static const Set<String> defaultExcludedDirectories = {
    'Android',
    'DCIM',
    'Pictures',
    'Movies',
    '.thumbnails',
  };

  /// 按用户配置的目录执行增量扫描。
  static Future<void> handle(BuildContext context, WidgetRef ref) async {
    final directories = await ScanSettings.getDirectories();

    final config = MusicScannerConfig(
      rootPaths: directories,
      excludedDirectories: defaultExcludedDirectories,
    );

    await _runScan(context, ref, config, tip: '扫描完成');
  }

  /// 全盘扫描。
  ///
  /// 高级选项：扫描整个设备存储，用于兜底
  /// 自定义目录可能漏掉的音乐，耗时较长。
  static Future<void> handleFullDisk(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final config = MusicScannerConfig(
      rootPath: '/storage/emulated/0',
      excludedDirectories: defaultExcludedDirectories,
    );

    await _runScan(context, ref, config, tip: '全盘扫描完成');
  }

  /// 扫描执行流程。
  static Future<void> _runScan(
    BuildContext context,
    WidgetRef ref,
    MusicScannerConfig config, {
    required String tip,
  }) async {
    // 重置进度状态
    _ScanProgressController.reset();

    // 创建扫描器并接上进度回调
    final scanner = MusicFileScanner(
      config: config,
      onProgress: _ScanProgressController.update,
    );

    _ScanProgressController.attachScanner(scanner);

    if (!context.mounted) return;

    // 显示扫描进度窗口
    _showProgressDialog(context);

    try {
      // 1. 申请全盘扫描所需权限
      final hasPermission = await FullDiskScanPermission().handle(context);

      if (!hasPermission) {
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        return;
      }

      // 2. 扫描音乐文件（时长解析等重活只对新增/变更文件发生）
      _ScanProgressController.message.value = '正在扫描本地音乐文件...';

      final result = await scanner.scan();

      if (result.isCancelled) {
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();

          KohaneToast.info(context, '已取消扫描');
        }
        return;
      }

      // 3. 增量同步到 SQLite + 缓存封面
      _ScanProgressController.message.value = '正在同步音乐库，请勿关闭...';

      final syncResult = await MusicRepository().syncMusicLibrary(result.files);

      // 封面文件路径不变但内容可能已更新
      // （变更的歌会重新保存封面到同一路径），
      // 而 Flutter 图片缓存以路径为 key，不清理会继续显示旧封面。
      // 这里主动清空缓存 + 正在显示的实时图片，强制界面重新从磁盘加载。
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();

      // 4. 通知UI更新信息
      ref.invalidate(songsProvider);

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        KohaneToast.success(
          context,
          '$tip：共 ${syncResult.total} 首，'
          '新增 ${syncResult.inserted}，'
          '更新 ${syncResult.updated}，'
          '移除 ${syncResult.removed}',
          duration: Duration(seconds: 5),
        );
      }
    } catch (e) {
      // 发生异常
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        KohaneToast.error(context, '扫描失败：$e');
      }
    } finally {
      _ScanProgressController.detachScanner();
    }
  }

  /// 显示扫描进度窗口。
  static void _showProgressDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return const _ScanProgressDialog();
      },
    );
  }
}

/// 扫描进度控制器。
class _ScanProgressController {
  static final message = ValueNotifier<String>('准备扫描...');
  static final scannedFiles = ValueNotifier<int>(0);
  static final matchedFiles = ValueNotifier<int>(0);

  static MusicFileScanner? _scanner;

  static void reset() {
    message.value = '准备扫描...';
    scannedFiles.value = 0;
    matchedFiles.value = 0;
  }

  static void attachScanner(MusicFileScanner scanner) {
    _scanner = scanner;
  }

  static void detachScanner() {
    _scanner = null;
  }

  /// 取消扫描。
  static void cancel() {
    _scanner?.cancel();
  }

  /// 接收扫描器进度回调。
  static void update(MusicScanProgress progress) {
    scannedFiles.value = progress.scannedFiles;
    matchedFiles.value = progress.matchedFiles;
  }
}

/// 扫描进度 Dialog（优化了圆角和主题色）
class _ScanProgressDialog extends StatelessWidget {
  const _ScanProgressDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        '扫描本地音乐',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: ValueListenableBuilder<String>(
        valueListenable: _ScanProgressController.message,
        builder: (context, message, child) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LinearProgressIndicator(
                color: Color(0xFF6C5CE7),
                backgroundColor: Color(0xFFF1F2F6),
              ),
              const SizedBox(height: 16),
              // 实时扫描统计
              ValueListenableBuilder<int>(
                valueListenable: _ScanProgressController.scannedFiles,
                builder: (context, scanned, _) {
                  return ValueListenableBuilder<int>(
                    valueListenable: _ScanProgressController.matchedFiles,
                    builder: (context, matched, _) {
                      return Text(
                        '已发现音乐文件 $scanned 个 · 符合要求 $matched 首',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF636E72),
                        ),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: const TextStyle(fontSize: 14, color: Color(0xFF2D3436)),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => _ScanProgressController.cancel(),
          child: const Text('取消', style: TextStyle(color: Colors.grey)),
        ),
      ],
    );
  }
}
