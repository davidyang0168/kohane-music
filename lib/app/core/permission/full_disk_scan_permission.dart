import 'package:flutter/material.dart';

import '../widgets/kohane_dialog.dart';

import '../widgets/kohane_toast.dart';
import 'permission_service.dart';

class FullDiskScanPermission {
  Future<bool> handle(BuildContext context) async {
    // 1. 申请全盘扫描所需权限
    final hasPermission = await _ensurePermission(context);

    if (!hasPermission) {
      if (context.mounted) {
        KohaneToast.error(context, '读取文件权限被拒绝，无法扫描');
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
      // 权限被永久拒绝或未授权时，提示跳转「所有文件访问」开关页
      // （勿用 openAppSettings，那会进到应用信息页）
      final open = await KohaneAlertDialog.show(
        context: context,
        topIcon: Icons.folder_open_rounded,
        title: '需要文件访问权限',
        message: '需要访问设备存储，请在设置中开启「所有文件访问」权限。',
        confirmText: '去设置',
        cancelText: '取消',
      );

      if (open == true) {
        return permissionService.openManageStorageSettings();
      }
    }

    return granted;
  }
}
