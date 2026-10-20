import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_toast.dart';
import '../../presentation/providers/song_list_provider.dart';
import '../datasources/music_database.dart';
import '../repositories/music_repository.dart';
import '../../../../core/theme/app_colors.dart';

/// 封面缓存重建服务。
///
/// 使用场景：
/// - App 卸载重装后从 WebDAV 恢复数据库：
///   封面文件（App 私有目录 covers/）已被系统清空，
///   但数据库里的封面路径仍然指向已不存在的文件
/// - 封面文件损坏或丢失
///
/// 原理：遍历歌曲表，凡是封面文件不存在的歌曲，
/// 复用 [MusicRepository.refreshSong] 重新读取元数据、
/// 提取封面、生成缩略图与调色板，并更新数据库路径。
class CoverRebuildService {
  CoverRebuildService({MusicDatabase? database, MusicRepository? repository})
    : _database = database ?? MusicDatabase.instance,
      _repository = repository ?? MusicRepository();

  final MusicDatabase _database;
  final MusicRepository _repository;

  /// 重建缺失的封面缓存。
  ///
  /// 封面文件完好（原图和缩略图都存在）的歌曲直接跳过。
  Future<CoverRebuildResult> rebuildMissingCovers({
    void Function(int completed, int total)? onProgress,
  }) async {
    final allSongs = await _database.getAllSongs();
    // 仅处理本地歌曲（OpenList 等远程源不走本地文件重建）
    final songs = allSongs.where((s) => s.isLocalSource).toList();

    var rebuilt = 0;
    var skipped = 0;

    for (var i = 0; i < songs.length; i++) {
      final song = songs[i];

      onProgress?.call(i + 1, songs.length);

      // 仅检查缩略图（大图已不再缓存）。
      if (await _fileExists(song.coverThumbnailPath)) {
        continue;
      }

      try {
        // refreshSong 内部会判断音频文件是否存在，
        // 不存在时返回旧数据（封面路径依然为空/失效），
        // 因此这里通过重建后是否有了封面路径来判断结果
        final refreshed = await _repository.refreshSong(song.id);

        if (refreshed != null && refreshed.coverThumbnailPath != null) {
          rebuilt++;
        } else {
          skipped++;
        }
      } catch (_) {
        // 读取失败（文件损坏、格式不支持等）
        skipped++;
      }
    }

    return CoverRebuildResult(
      total: songs.length,
      rebuilt: rebuilt,
      skipped: skipped,
    );
  }

  Future<bool> _fileExists(String? path) async {
    if (path == null || path.isEmpty) {
      return false;
    }

    return File(path).exists();
  }

  /// 带进度弹窗执行封面重建。
  ///
  /// 完成后清理图片缓存并通知歌曲列表刷新。
  /// 返回重建结果；执行失败返回 null。
  static Future<CoverRebuildResult?> run(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final progress = ValueNotifier<(int, int)>((0, 1));

    // 显示进度弹窗
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CoverRebuildProgressDialog(progress: progress),
    );

    try {
      final service = CoverRebuildService();

      final result = await service.rebuildMissingCovers(
        onProgress: (done, total) => progress.value = (done, total),
      );

      // 封面文件已重新生成，清掉内存中的旧图缓存
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();

      // 通知界面重新加载
      ref.invalidate(songsProvider);

      if (context.mounted) {
        KohaneToast.success(
          context,
          '封面重建完成：重建 ${result.rebuilt} 首，'
          '跳过 ${result.skipped} 首（文件缺失或无内嵌封面）',
          duration: const Duration(seconds: 4),
        );
      }

      return result;
    } catch (e) {
      if (context.mounted) {
        KohaneToast.error(context, '封面重建失败：$e');
      }
      return null;
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      progress.dispose();
    }
  }
}

/// 封面重建结果统计。
class CoverRebuildResult {
  const CoverRebuildResult({
    required this.total,
    required this.rebuilt,
    required this.skipped,
  });

  /// 音乐库歌曲总数。
  final int total;

  /// 成功重建封面的歌曲数。
  final int rebuilt;

  /// 跳过的歌曲数（音频文件缺失、无内嵌封面或读取失败）。
  final int skipped;
}

/// 封面重建进度弹窗。
class CoverRebuildProgressDialog extends StatelessWidget {
  const CoverRebuildProgressDialog({super.key, required this.progress});

  final ValueNotifier<(int, int)> progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return PopScope(
      canPop: false,
      child: KohaneDialog(
        topIcon: Icons.image_rounded,
        title: '重建封面缓存',
        showConfirmButton: false,
        showCancelButton: false,
        body: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (context, value, _) {
            final done = value.$1;
            final total = value.$2;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(
                  value: total == 0 ? null : done / total,
                  color: const Color(0xFF6C5CE7),
                  backgroundColor: colors.divider,
                ),
                const SizedBox(height: 16),
                Text(
                  '正在检查并重建封面 $done / $total',
                  style: TextStyle(fontSize: 13, color: colors.secondaryText),
                ),
                const SizedBox(height: 8),
                Text(
                  '需要从音频文件中重新提取封面，请稍候',
                  style: TextStyle(fontSize: 14, color: colors.primaryText),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
