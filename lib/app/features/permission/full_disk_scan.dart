import 'package:flutter/material.dart';
import '../../core/permission.dart';

class FullDiskScanPermission {
  Future<bool> handle(BuildContext context) async {
    // 1. 申请全盘扫描所需权限
    final hasPermission = await _ensurePermission(context);

    if (!hasPermission) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('读取文件权限被拒绝，无法扫描')));
      }
      return false;
    }
    return true;
  }

  //申请全盘扫描所需权限
  Future<bool> _ensurePermission(BuildContext context) async {
    const permissionService = PermissionService();

    // 获取全盘扫描权限（内部兼容 Android 全版本）
    final granted = await permissionService.ensureFullDiskScanPermission();

    if (!granted && context.mounted) {
      // 权限被永久拒绝或未授权时，提示跳转系统设置
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('需要文件访问权限'),
          content: const Text('扫描本地音乐文件需要访问设备存储，请在设置中开启权限。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('去设置'),
            ),
          ],
        ),
      );

      if (open == true) {
        await permissionService.openSettings();
      }
    }

    return granted;
  }
}
