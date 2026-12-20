import 'package:permission_handler/permission_handler.dart'
    as permission_handler;

/// 应用内部统一的权限状态。
enum AppPermissionStatus {
  denied,
  granted,
  restricted,
  limited,
  permanentlyDenied,
  provisional,
}

extension AppPermissionStatusExtension on AppPermissionStatus {
  bool get isGranted => this == AppPermissionStatus.granted;
  bool get isDenied => this == AppPermissionStatus.denied;
  bool get isRestricted => this == AppPermissionStatus.restricted;
  bool get isLimited => this == AppPermissionStatus.limited;
  bool get isPermanentlyDenied => this == AppPermissionStatus.permanentlyDenied;
  bool get isProvisional => this == AppPermissionStatus.provisional;
}

/// 应用需要的权限类型。
enum AppPermission {
  /// 读取音乐文件（Android 13+ READ_MEDIA_AUDIO）。
  readMusic,

  /// 读取普通外部存储（Android 12 及以下）。
  readStorage,

  /// 写入普通外部存储。
  writeStorage,

  /// 所有文件访问权限（Android 11+ MANAGE_EXTERNAL_STORAGE）。
  /// 用于全盘递归扫描文件。
  manageStorage,
}

/// 应用统一的权限服务。
class PermissionService {
  const PermissionService();

  Future<AppPermissionStatus> status(AppPermission permission) async {
    final nativePermission = _toNativePermission(permission);
    final nativeStatus = await nativePermission.status;
    return _fromNativeStatus(nativeStatus);
  }

  Future<bool> isGranted(AppPermission permission) async {
    final result = await status(permission);
    return result.isGranted;
  }

  Future<bool> isDenied(AppPermission permission) async {
    final result = await status(permission);
    return result.isDenied;
  }

  Future<bool> isPermanentlyDenied(AppPermission permission) async {
    final result = await status(permission);
    return result.isPermanentlyDenied;
  }

  Future<AppPermissionStatus> request(AppPermission permission) async {
    final nativePermission = _toNativePermission(permission);
    final nativeStatus = await nativePermission.request();
    return _fromNativeStatus(nativeStatus);
  }

  Future<bool> requestAndCheck(AppPermission permission) async {
    final result = await request(permission);
    return result.isGranted;
  }

  Future<bool> openSettings() async {
    return permission_handler.openAppSettings();
  }

  /// 打开「所有文件访问」系统设置页（Android 11+ MANAGE_EXTERNAL_STORAGE）。
  ///
  /// 使用 [Permission.manageExternalStorage.request]：系统会进入
  /// 「授予管理所有文件的权限」开关页，而不是普通应用信息页。
  /// 已授权时直接返回 true，不再弹设置。
  Future<bool> openManageStorageSettings() async {
    final current = await status(AppPermission.manageStorage);
    if (current.isGranted) {
      return true;
    }
    final result = await request(AppPermission.manageStorage);
    return result.isGranted;
  }

  // ===========================================================================
  // 全盘扫描辅助函数（自动区分 Android 11+ 与旧版本）
  // ===========================================================================

  /// 针对全盘文件扫描获取权限
  Future<bool> ensureFullDiskScanPermission() async {
    // 优先检查 MANAGE_EXTERNAL_STORAGE 状态
    final manageStatus = await status(AppPermission.manageStorage);
    if (manageStatus.isGranted) return true;

    // 请求全盘管理权限（会打开「所有文件访问」开关页）
    final requestedManage = await request(AppPermission.manageStorage);
    if (requestedManage.isGranted) return true;

    // 备用兜底：请求传统存储或媒体权限
    final storageGranted = await requestAndCheck(AppPermission.readStorage);
    if (storageGranted) return true;

    return requestAndCheck(AppPermission.readMusic);
  }

  permission_handler.Permission _toNativePermission(AppPermission permission) {
    switch (permission) {
      case AppPermission.readMusic:
        return permission_handler.Permission.audio;

      case AppPermission.readStorage:
      case AppPermission.writeStorage:
        return permission_handler.Permission.storage;

      case AppPermission.manageStorage:
        return permission_handler.Permission.manageExternalStorage;
    }
  }

  AppPermissionStatus _fromNativeStatus(
    permission_handler.PermissionStatus status,
  ) {
    switch (status) {
      case permission_handler.PermissionStatus.denied:
        return AppPermissionStatus.denied;
      case permission_handler.PermissionStatus.granted:
        return AppPermissionStatus.granted;
      case permission_handler.PermissionStatus.restricted:
        return AppPermissionStatus.restricted;
      case permission_handler.PermissionStatus.limited:
        return AppPermissionStatus.limited;
      case permission_handler.PermissionStatus.permanentlyDenied:
        return AppPermissionStatus.permanentlyDenied;
      case permission_handler.PermissionStatus.provisional:
        return AppPermissionStatus.provisional;
    }
  }
}
