import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/permission/permission_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../core/widgets/kohane_loading.dart';
import '../../../../core/widgets/kohane_toast.dart';

/// 应用权限列表页（风格对齐设置 / 关于页）。
///
/// - 展示 [AppPermission] 各项当前状态
/// - 未授权时可请求；永久拒绝时引导系统设置
/// - 底部提供「打开系统设置」入口
class PermissionsPage extends ConsumerStatefulWidget {
  const PermissionsPage({super.key});

  @override
  ConsumerState<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends ConsumerState<PermissionsPage>
    with WidgetsBindingObserver {
  static const _service = PermissionService();

  Map<AppPermission, AppPermissionStatus>? _statuses;
  bool _loading = true;
  AppPermission? _requesting;

  static const _items = <_PermissionUiItem>[
    _PermissionUiItem(
      permission: AppPermission.readMusic,
      title: '读取音频',
      subtitle: '扫描与播放设备中的音乐文件（Android 13+）',
      icon: Icons.library_music_rounded,
      iconBg: Color(0xFF6C5CE7),
    ),
    _PermissionUiItem(
      permission: AppPermission.readStorage,
      title: '读取存储',
      subtitle: '访问外部存储中的音乐文件（Android 12 及以下）',
      icon: Icons.folder_open_rounded,
      iconBg: Color(0xFF0984E3),
    ),
    _PermissionUiItem(
      permission: AppPermission.writeStorage,
      title: '写入存储',
      subtitle: '写入缓存、封面等文件到外部存储',
      icon: Icons.save_alt_rounded,
      iconBg: Color(0xFF00B894),
    ),
    _PermissionUiItem(
      permission: AppPermission.manageStorage,
      title: '所有文件访问',
      subtitle: '全盘递归扫描音乐目录（Android 11+）',
      icon: Icons.sd_storage_rounded,
      iconBg: Color(0xFFE17055),
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统设置返回后刷新状态。
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final map = <AppPermission, AppPermissionStatus>{};
    for (final item in _items) {
      map[item.permission] = await _service.status(item.permission);
    }
    if (!mounted) return;
    setState(() {
      _statuses = map;
      _loading = false;
    });
  }

  Future<void> _onItemTap(_PermissionUiItem item) async {
    final status = _statuses?[item.permission];
    if (status == null || _requesting != null) return;

    if (status.isGranted || status.isLimited || status.isProvisional) {
      KohaneToast.info(context, '已授权「${item.title}」');
      return;
    }

    // 所有文件访问：必须进「授予管理所有文件的权限」开关页，
    // 不能用 openAppSettings（那会落到应用信息页）。
    if (item.permission == AppPermission.manageStorage) {
      KohaneToast.info(context, '请在系统设置中开启「${item.title}」');
      setState(() => _requesting = item.permission);
      try {
        await _service.openManageStorageSettings();
      } finally {
        if (mounted) {
          setState(() => _requesting = null);
          await _refresh();
        }
      }
      return;
    }

    // 写入存储：新系统通常没有运行时弹窗；
    // 永久拒绝的权限也只能去系统设置，直接跳转。
    if (status.isPermanentlyDenied ||
        item.permission == AppPermission.writeStorage) {
      KohaneToast.info(context, '请在系统设置中开启「${item.title}」');
      await _openSystemSettings();
      return;
    }

    setState(() => _requesting = item.permission);
    try {
      final result = await _service.request(item.permission);
      if (!mounted) return;
      setState(() => _requesting = null);

      await _refresh();
      if (!mounted) return;

      if (result.isGranted || result.isLimited || result.isProvisional) {
        KohaneToast.success(context, '已授权「${item.title}」');
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _requesting = null);
    }

    // 弹窗未通过或 request 异常：跳转系统设置。
    if (!mounted) return;
    KohaneToast.info(context, '请在系统设置中开启「${item.title}」');
    await _openSystemSettings();
  }

  Future<void> _openSystemSettings() async {
    final opened = await _service.openSettings();
    if (!opened && mounted) {
      KohaneToast.error(context, '无法打开系统设置');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '权限管理',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _refresh,
            icon: Icon(Icons.refresh_rounded, color: colors.primaryText),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: KohaneLoading.page())
          : CustomScrollView(
              slivers: [
                // 使用与设置列表相同的底部留白计算。
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    KohaneBottomInset.ofContext(ref, context),
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          '查看应用已申请的权限状态；未授权时可请求，永久拒绝请前往系统设置开启。',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.secondaryText,
                          ),
                        ),
                      ),
                      _buildCardGroup([
                        for (var i = 0; i < _items.length; i++) ...[
                          if (i > 0) _buildDivider(),
                          _buildPermissionTile(_items[i]),
                        ],
                      ]),
                      const SizedBox(height: 20),
                      _buildSectionHeader('系统'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildListTile(
                          icon: Icons.settings_rounded,
                          iconBgColor: const Color(0xFF636E72),
                          title: '打开系统设置',
                          subtitle: '跳转到本应用的系统权限与详情页',
                          onTap: _openSystemSettings,
                        ),
                      ]),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildPermissionTile(_PermissionUiItem item) {
    final colors = context.appColors;
    final status = _statuses?[item.permission] ?? AppPermissionStatus.denied;
    final busy = _requesting == item.permission;
    final statusLabel = _statusLabel(status);
    final statusColor = _statusColor(status, colors);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy ? null : () => _onItemTap(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: item.iconBg.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, color: item.iconBg, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(AppPermissionStatus status) {
    switch (status) {
      case AppPermissionStatus.granted:
        return '已授权';
      case AppPermissionStatus.denied:
        return '未授权';
      case AppPermissionStatus.permanentlyDenied:
        return '已拒绝';
      case AppPermissionStatus.restricted:
        return '受限制';
      case AppPermissionStatus.limited:
        return '有限授权';
      case AppPermissionStatus.provisional:
        return '临时授权';
    }
  }

  Color _statusColor(AppPermissionStatus status, AppColors colors) {
    switch (status) {
      case AppPermissionStatus.granted:
      case AppPermissionStatus.limited:
      case AppPermissionStatus.provisional:
        return const Color(0xFF00B894);
      case AppPermissionStatus.permanentlyDenied:
      case AppPermissionStatus.restricted:
        return const Color(0xFFE17055);
      case AppPermissionStatus.denied:
        return colors.secondaryText;
    }
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        textAlign: TextAlign.left,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: context.appColors.secondaryText,
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      indent: 56,
      endIndent: 16,
      color: context.appColors.divider,
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final colors = context.appColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBgColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconBgColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.primaryText,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.secondaryText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.tertiaryText,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionUiItem {
  const _PermissionUiItem({
    required this.permission,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
  });

  final AppPermission permission;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
}
