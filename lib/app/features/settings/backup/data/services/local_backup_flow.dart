import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../../../songs/data/services/cover_rebuild_service.dart';
import 'backup_service.dart';
import '../../../../../core/theme/app_colors.dart';

/// 本地文件备份/恢复流程。
///
/// 设置页「备份与恢复」组的入口：
///
/// - 备份：打包 zip（数据库 + 用户图片）→
///   调起系统保存对话框，由用户选择保存目录
/// - 恢复：系统文件选择器选 zip → 确认 → 覆盖恢复 →
///   重建缺失封面 → 提示重启应用
class LocalBackupFlow {
  LocalBackupFlow._();

  /// 生成带时间戳的备份文件名，如 kohane_backup_20261013_164000.zip
  static String _buildBackupFileName(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'kohane_backup_${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}.zip';
  }

  /// 备份到文件。
  static Future<void> backupToFile(BuildContext context, WidgetRef ref) async {
    final fileName = _buildBackupFileName(DateTime.now());

    // 1. 打包 zip（内部会关闭并重新打开数据库）
    _showLoading(context, '正在打包备份…');

    final String zipPath;
    try {
      final tempDir = await getTemporaryDirectory();
      zipPath = p.join(tempDir.path, fileName);
      await BackupService.buildBackupZip(outputPath: zipPath);
    } catch (e) {
      _dismissLoading(context);
      if (context.mounted) {
        KohaneToast.error(context, '备份打包失败：$e');
      }
      return;
    }

    _dismissLoading(context);

    // 2. 调起系统保存对话框，由用户选择保存位置
    // （Android 为 SAF 保存对话框，可保存到下载等任意目录；
    //   iOS 为系统文档界面）
    String? savedPath;
    try {
      savedPath = await FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(
          sourceFilePath: zipPath,
          fileName: fileName,
          mimeTypesFilter: ['application/zip'],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        KohaneToast.error(context, '保存失败：$e');
      }
    } finally {
      // 清理本地临时 zip
      try {
        final tempZip = File(zipPath);
        if (await tempZip.exists()) {
          await tempZip.delete();
        }
      } catch (_) {}
    }

    // savedPath 为 null 表示用户取消了保存
    if (savedPath != null && context.mounted) {
      KohaneToast.success(context, '备份已保存');
    }
  }

  /// 从文件恢复。
  static Future<void> restoreFromFile(
    BuildContext context,
    WidgetRef ref,
  ) async {
    // 1. 选择备份文件（系统文件选择器，选中的文件复制到缓存目录）
    //
    // mimeTypesFilter / fileExtensionsFilter 只在 Android 上生效；
    // iOS 不做过滤（需要在 Info.plist 注册文档类型），
    // 选错文件也没关系，BackupService 会校验是否为有效备份包。
    String? pickedPath;
    try {
      pickedPath = await FlutterFileDialog.pickFile(
        params: const OpenFileDialogParams(
          copyFileToCacheDir: true,
          fileExtensionsFilter: ['zip'],
          mimeTypesFilter: ['application/zip'],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        KohaneToast.error(context, '选择文件失败：$e');
      }
      return;
    }

    if (pickedPath == null) {
      return; // 用户取消
    }

    // 2. 确认：覆盖式恢复不可撤销
    if (!context.mounted) {
      return;
    }

    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '恢复数据',
      subtitle:
          '将使用所选备份覆盖当前全部数据'
          '（歌曲、歌单、收藏、统计等），此操作不可撤销。'
          '建议先执行一次「备份到文件」。',
      confirmText: '恢复',
      cancelText: '取消',
      isDestructive: true,
      topIcon: Icons.restore_rounded,
    );

    if (!confirmed) {
      return;
    }

    // 3. 恢复（BackupService 内部校验是否为有效备份包，
    //    不是有效备份包时抛 StateError，不会动本地数据库）
    if (!context.mounted) {
      return;
    }

    _showLoading(context, '正在恢复数据…');

    try {
      await BackupService.restoreFromZip(pickedPath);
    } catch (e) {
      _dismissLoading(context);
      if (context.mounted) {
        KohaneToast.error(context, '恢复失败：$e');
      }
      return;
    }

    _dismissLoading(context);

    // 4. 封面缓存不随备份迁移，恢复后重建缺失封面
    // （与 WebDAV 恢复后的处理保持一致）
    if (!context.mounted) {
      return;
    }

    await CoverRebuildService.run(context, ref);

    if (!context.mounted) {
      return;
    }

    // 5. 提示重启应用，所有数据才会重新加载
    final restart = await KohaneConfirmDialog.show(
      context: context,
      title: '恢复成功',
      subtitle: '数据已恢复，重启应用后生效',
      confirmText: '重启应用',
      cancelText: '稍后手动重启',
      topIcon: Icons.check_circle_outline_rounded,
      iconGradientColors: const [Color(0xFF00B894), Color(0xFF019875)],
    );

    if (restart) {
      await SystemNavigator.pop();
    }
  }

  // ============================================================
  // 加载弹窗
  // ============================================================

  static void _showLoading(BuildContext context, String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Color(0xFF6C5CE7),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                text,
                style: TextStyle(fontSize: 14, color: context.appColors.primaryText),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _dismissLoading(BuildContext context) {
    Navigator.of(context, rootNavigator: true).pop();
  }
}
