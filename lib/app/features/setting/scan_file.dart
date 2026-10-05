import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kohane/app/features/songs/presentation/providers/song_list_provider.dart';

import '../../core/music_file_scanner.dart';
import '../permission/full_disk_scan.dart';
import '../songs/data/repositories/music_repository.dart';

class ScanFile {
  static Future<void> handle(BuildContext context, WidgetRef ref) async {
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

      // 2. 扫描音乐文件
      _updateProgress(context, message: '正在扫描本地音乐文件...');

      final songLists = await _handleScanMusicFile();

      // 3. 保存到 SQLite + 缓存封面
      _updateProgress(context, message: '正在生成数据库和缓存，请勿关闭...');

      await MusicRepository().rebuildMusicLibrary(songLists);

      // 4. 通知UI更新信息
      _updateProgress(context, message: '页面信息更新中...');
      
      ref.invalidate(songsProvider);

      // 扫描完成
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('扫描完成，共找到 ${songLists.length} 首音乐')),
        );
      }
    } catch (e) {
      // 发生异常
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('扫描失败：$e')));
      }
    }
  }

  /// 扫描音乐文件。
  static Future<List<MusicFile>> _handleScanMusicFile() async {
    final scanner = MusicFileScanner();

    final result = await scanner.scan();

    return result.files;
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

  /// 更新进度文字。
  static void _updateProgress(BuildContext context, {required String message}) {
    _ScanProgressController.message.value = message;
  }
}

/// 扫描进度控制器。
class _ScanProgressController {
  static final message = ValueNotifier<String>('准备扫描...');
}

/// 扫描进度 Dialog。
class _ScanProgressDialog extends StatelessWidget {
  const _ScanProgressDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('扫描本地音乐'),
      content: ValueListenableBuilder<String>(
        valueListenable: _ScanProgressController.message,
        builder: (context, message, child) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LinearProgressIndicator(),
              const SizedBox(height: 20),
              Text(message),
            ],
          );
        },
      ),
    );
  }
}
