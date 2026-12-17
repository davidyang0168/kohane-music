import 'dart:async';
import 'dart:io';
import '../../../../core/widgets/kohane_loading.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kohane/app/core/widgets/kohane_action_sheet.dart';
import 'package:kohane/app/core/widgets/kohane_bottom_inset.dart';
import 'package:kohane/app/features/settings/backup/data/services/local_backup_flow.dart';
import 'package:kohane/app/core/widgets/kohane_toast.dart';
import 'package:kohane/app/features/settings/data/settings_database.dart';
import 'package:kohane/app/features/songs/data/repositories/music_repository.dart';
import 'package:kohane/app/features/songs/presentation/providers/song_list_provider.dart';
import 'package:kohane/app/features/home/data/repositories/home_repository.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import 'package:kohane/app/features/settings/statistics/presentation/pages/statistics_page.dart';
import 'package:kohane/app/features/settings/sync/data/models/sync_config.dart';
import 'package:kohane/app/features/settings/sync/data/repositories/sync_repository.dart';
import 'package:kohane/app/features/settings/sync/presentation/providers/sync_provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/hide_status_bar_provider.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../songs/presentation/providers/song_list_style_provider.dart';
import '../../../../core/widgets/kohane_dialog.dart';
import '../../../../core/widgets/kohane_edge_sidebar.dart';
import '../../../user/data/models/user_profile.dart';
import '../../../user/presentation/providers/user_profile_provider.dart';
import '../providers/ui_preset_provider.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with SingleTickerProviderStateMixin {
  /// 同步按钮旋转动画控制器
  late final AnimationController _syncAnimController;

  /// 同步按钮是否正在执行备份
  bool _syncing = false;

  /// 上次点击同步按钮的时间，用于 5 秒节流
  DateTime? _lastSyncTapAt;

  @override
  void initState() {
    super.initState();

    // 同步按钮转一圈 1 秒，只在同步过程中转动
    _syncAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
  }

  @override
  void dispose() {
    _syncAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 用边缘手势侧边栏包裹：
    // 左右边缘滑动可拖出侧边栏，
    // 子页面（统计、同步设置等）没有此手势。
    final colors = context.appColors;
    final themeMode =
        ref.watch(themeModeProvider).value ?? ThemeMode.system;
    final listStyle =
        ref.watch(songListStyleProvider).value ?? SongListStyle.colorful;
    final hideStatusBar =
        ref.watch(hideStatusBarProvider).value ?? true;

    return KohaneEdgeSidebar(
      child: Scaffold(
        backgroundColor: colors.scaffoldBg,
        // 标题放入滚动内容，随页面滑动，不固定置顶。
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    '设置',
                    style: TextStyle(
                      color: colors.primaryText,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // 1. 用户个人头部区域
                  _buildUserProfileCard(context),
                  const SizedBox(height: 16),

                  // 2. 我的音乐 (网格快捷入口)
                  _buildSectionHeader('我的音乐'),
                  const SizedBox(height: 8),
                  _buildQuickAccessGrid(context),
                  const SizedBox(height: 20),
                  // 💡 界面预设：传统 / 简约（与外观、歌词、导航栏设置联动）
                  _buildSectionHeader('界面模式'),
                  const SizedBox(height: 8),
                  _buildUiPresetCard(context),
                  const SizedBox(height: 20),

                  // 3. 音乐库管理
                  _buildSectionHeader('音乐库管理'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.phone_android_rounded,
                      iconBgColor: const Color(0xFF6C5CE7),
                      title: '本地音乐',
                      subtitle: '扫描、外置歌词封面、修复索引与封面缓存',
                      onTap: () {
                        context.push('/settings/local_music');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.cloud_rounded,
                      iconBgColor: const Color(0xFF0984E3),
                      title: '媒体库服务器',
                      subtitle: '添加 OpenList 等远程乐库来源',
                      onTap: () {
                        context.push('/settings/media_sources');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.cloud_download_rounded,
                      iconBgColor: const Color(0xFF00CEC9),
                      title: '远程音频缓存',
                      subtitle: '边播边缓存、容量与清理（不入库为本地曲）',
                      onTap: () {
                        context.push('/settings/remote_cache');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.cleaning_services_rounded,
                      iconBgColor: const Color(0xFFE17055),
                      title: '清理数据',
                      subtitle: '重置本地数据与清理缓存',
                      onTap: () => _showClearDatabaseDialog(context),
                    ),
                  ]),
                  const SizedBox(height: 20),


                  // 4. 设置
                  _buildSectionHeader('应用设置'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.play_circle_outline_rounded,
                      iconBgColor: const Color(0xFF0984E3),
                      title: '播放设置',
                      subtitle: '有效播放阈值与首页推荐数量',
                      onTap: () {
                        // 打开播放设置页（内联滑杆直接修改配置）
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PlaybackSettingsPage(),
                          ),
                        );
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.palette_outlined,
                      iconBgColor: const Color(0xFFFD79A8),
                      title: '外观设置',
                      subtitle:
                          '${ThemeModeNotifier.labelOf(themeMode)} · ${SongListStyleNotifier.labelOf(listStyle)} · 状态栏${HideStatusBarNotifier.labelOf(hideStatusBar)}',
                      trailingText: ThemeModeNotifier.labelOf(themeMode),
                      onTap: () => _showThemeModePicker(context),
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.subtitles_outlined,
                      iconBgColor: const Color(0xFF6C5CE7),
                      title: '歌词设置',
                      subtitle: '设置播放页的歌词展示样式',
                      onTap: () {
                        context.push('/settings/lyrics');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.sync_rounded,
                      iconBgColor: const Color(0xFF00B894),
                      title: '同步设置',
                      subtitle: 'WebDAV 备份与恢复数据',
                      onTap: () {
                        context.push('/settings/sync');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.navigation_rounded,
                      iconBgColor: const Color(0xFFFDCB6E),
                      title: '导航栏',
                      subtitle: '配置底部导航显示的页面、顺序与数量',
                      onTap: () {
                        context.push('/settings/nav_bar');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.security_rounded,
                      iconBgColor: const Color(0xFFE84393),
                      title: '权限管理',
                      subtitle: '查看已申请权限，并可跳转系统设置',
                      onTap: () {
                        context.push('/settings/permissions');
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 数据分析（放在备份与恢复前面）
                  _buildSectionHeader('数据分析'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.bar_chart_rounded,
                      iconBgColor: const Color(0xFFFF7675),
                      title: '数据统计',
                      subtitle: '查看你的听歌偏好与时长统计',
                      onTap: () {
                        context.push('/settings/statistics');
                      },
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 备份与恢复
                  _buildSectionHeader('备份与恢复'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.archive_outlined,
                      iconBgColor: const Color(0xFF00B894),
                      title: '备份到文件',
                      subtitle: '将数据库与头像、卡片背景打包为 zip 保存',
                      onTap: () => LocalBackupFlow.backupToFile(context, ref),
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.restore_rounded,
                      iconBgColor: const Color(0xFFE17055),
                      title: '从文件恢复',
                      subtitle: '选择备份 zip，覆盖恢复当前数据',
                      onTap: () =>
                          LocalBackupFlow.restoreFromFile(context, ref),
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // 关于
                  _buildSectionHeader('其他'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.info_outline_rounded,
                      iconBgColor: context.appColors.tertiaryText,
                      title: '关于',
                      trailingText: 'v1.0.0',
                      onTap: () {
                        context.push('/settings/about');
                      },
                    ),
                  ]),

                  const KohaneBottomInsetSpace(),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 头部个人信息卡片。
  ///
  /// - 头像：点击可更换（相册 / 网络图片 / 恢复默认），加载失败显示默认图标
  /// - 昵称：点击可修改，保存到 user_profile 表
  /// - 显示服务器连接状态（绿点=在线，红点=离线，灰点=未配置/检查中）
  ///   与最后一次同步时间
  /// - 右侧同步按钮：备份时旋转，5 秒内最多点击一次
  Widget _buildUserProfileCard(BuildContext context) {
    final status = ref.watch(serverStatusProvider);
    final lastBackupAt = ref.watch(lastBackupProvider);

    // 用户资料未加载完成前使用默认值
    final profile = ref.watch(userProfileProvider).value ?? const UserProfile();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFA29BFE), Color(0xFF6C5CE7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C5CE7).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // 头像：点击进入更换菜单
          GestureDetector(
            onTap: _showAvatarActionSheet,
            child: _buildAvatarImage(profile.avatar),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 昵称：点击进入修改
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _editNickname,
                  child: Text(
                    profile.nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '享受纯粹的本地音乐体验',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _buildStatusDot(status),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _syncStatusText(status, lastBackupAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 立即同步按钮：同步中显示旋转动画，5 秒节流
          GestureDetector(
            onTap: _syncing ? null : _syncNow,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: _syncing
                  ? RotationTransition(
                      turns: _syncAnimController,
                      child: const Icon(
                        Icons.sync_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.sync_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// 头像显示：支持本地文件与网络图片，加载失败显示默认人形图标
  Widget _buildAvatarImage(String avatar) {
    const double size = 56;

    Widget fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.person_rounded, size: 32, color: Colors.white),
    );

    if (avatar.isEmpty) {
      return fallback;
    }

    final isNetwork =
        avatar.startsWith('http://') || avatar.startsWith('https://');

    // 本地文件不存在时直接显示默认头像
    if (!isNetwork && !File(avatar).existsSync()) {
      return fallback;
    }

    final Widget image;
    if (isNetwork) {
      image = Image.network(
        avatar,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    } else {
      image = Image.file(
        File(avatar),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        shape: BoxShape.circle,
      ),
      child: ClipOval(child: image),
    );
  }

  /// 头像更换菜单
  Future<void> _showAvatarActionSheet() async {
    await KohaneActionSheet.show(
      context: context,
      title: '更换头像',
      items: [
        KohaneActionSheetItem(
          id: 'gallery',
          icon: Icons.photo_library_outlined,
          title: '从相册选择',
          onTap: _pickAvatarFromGallery,
        ),
        KohaneActionSheetItem(
          id: 'network',
          icon: Icons.link_rounded,
          title: '使用网络图片',
          onTap: _setAvatarFromNetwork,
        ),
        KohaneActionSheetItem(
          id: 'default',
          icon: Icons.person_outline_rounded,
          title: '恢复默认头像',
          onTap: _resetAvatar,
        ),
      ],
    );
  }

  /// 当前用户资料（未加载完成时用默认值）
  UserProfile _currentProfile() {
    return ref.read(userProfileProvider).value ?? const UserProfile();
  }

  /// 从相册选择头像
  Future<void> _pickAvatarFromGallery() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery);

      if (file == null) {
        return;
      }

      await ref
          .read(userProfileProvider.notifier)
          .updateProfile(_currentProfile().copyWith(avatar: file.path));

      if (mounted) {
        KohaneToast.success(context, '头像已更新');
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '选择图片失败：$e');
      }
    }
  }

  /// 输入网络图片地址作为头像
  Future<void> _setAvatarFromNetwork() async {
    final current = _currentProfile();

    final url = await KohaneInputDialog.show(
      context: context,
      title: '网络头像',
      subtitle: '输入图片链接（http:// 或 https:// 开头）',
      initialValue: current.avatar.startsWith('http') ? current.avatar : null,
      hintText: 'https://example.com/avatar.jpg',
      topIcon: Icons.link_rounded,
    );

    if (url == null) {
      return;
    }

    final trimmed = url.trim();

    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      if (mounted) {
        KohaneToast.warning(context, '图片链接须以 http:// 或 https:// 开头');
      }
      return;
    }

    await ref
        .read(userProfileProvider.notifier)
        .updateProfile(current.copyWith(avatar: trimmed));

    if (mounted) {
      KohaneToast.success(context, '头像已更新');
    }
  }

  /// 恢复默认头像
  Future<void> _resetAvatar() async {
    await ref
        .read(userProfileProvider.notifier)
        .updateProfile(_currentProfile().copyWith(avatar: ''));

    if (mounted) {
      KohaneToast.success(context, '已恢复默认头像');
    }
  }

  /// 修改昵称
  Future<void> _editNickname() async {
    final current = _currentProfile();

    final name = await KohaneInputDialog.show(
      context: context,
      title: '修改昵称',
      initialValue: current.nickname,
      hintText: '输入新的昵称',
      maxLength: 20,
      topIcon: Icons.edit_outlined,
    );

    if (name == null) {
      return;
    }

    final trimmed = name.trim();

    if (trimmed.isEmpty) {
      if (mounted) {
        KohaneToast.warning(context, '昵称不能为空');
      }
      return;
    }

    try {
      await ref
          .read(userProfileProvider.notifier)
          .updateProfile(current.copyWith(nickname: trimmed));

      if (mounted) {
        KohaneToast.success(context, '昵称已保存');
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '昵称保存失败：$e');
      }
    }
  }

  /// 服务器状态点：绿=在线，红=离线，灰=未配置/检查中/未知
  Widget _buildStatusDot(SyncServerStatus status) {
    final Color color;
    switch (status) {
      case SyncServerStatus.online:
        color = const Color(0xFF55EFC4);
        break;
      case SyncServerStatus.offline:
        color = const Color(0xFFFF7675);
        break;
      case SyncServerStatus.checking:
      case SyncServerStatus.notConfigured:
      case SyncServerStatus.unknown:
        color = context.appColors.iconMuted;
        break;
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color.withOpacity(0.6), blurRadius: 4)],
      ),
    );
  }

  /// 用户卡片上的同步状态文案
  String _syncStatusText(SyncServerStatus status, int? lastBackupAt) {
    final time = lastBackupAt == null ? null : _formatSyncTime(lastBackupAt);

    switch (status) {
      case SyncServerStatus.online:
        return time == null ? '服务器在线' : '服务器在线 · 最后同步 $time';
      case SyncServerStatus.offline:
        return time == null ? '服务器离线' : '服务器离线 · 最后同步 $time';
      case SyncServerStatus.checking:
        return '正在检查服务器…';
      case SyncServerStatus.notConfigured:
        return '未配置同步';
      case SyncServerStatus.unknown:
        return time == null ? '同步状态未知' : '最后同步 $time';
    }
  }

  /// 格式化同步时间为相对时间：刚刚 / n分钟前 / n小时前 / n天前 / n个月前 / n年前
  String _formatSyncTime(int timestamp) {
    final diff = DateTime.now().millisecondsSinceEpoch - timestamp;

    // 未来时间或一分钟内都算"刚刚"
    if (diff < 60 * 1000) {
      return '刚刚';
    }

    final minutes = diff ~/ (60 * 1000);
    if (minutes < 60) {
      return '$minutes分钟前';
    }

    final hours = minutes ~/ 60;
    if (hours < 24) {
      return '$hours小时前';
    }

    final days = hours ~/ 24;
    if (days < 30) {
      return '$days天前';
    }

    final months = days ~/ 30;
    if (months < 12) {
      return '$months个月前';
    }

    return '${months ~/ 12}年前';
  }

  /// 用户卡片上的立即同步按钮：上传备份当前数据。
  ///
  /// 同步过程中按钮显示旋转动画，且 5 秒内最多触发一次。
  Future<void> _syncNow() async {
    // 5 秒节流：距离上次点击不足 5 秒时直接忽略
    final now = DateTime.now();
    if (_lastSyncTapAt != null &&
        now.difference(_lastSyncTapAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastSyncTapAt = now;

    setState(() {
      _syncing = true;
    });
    _syncAnimController.repeat();

    try {
      final timestamp = await ref.read(syncRepositoryProvider).backupNow();

      ref.read(lastBackupProvider.notifier).update(timestamp);
      ref.read(serverStatusProvider.notifier).state = SyncServerStatus.online;

      if (mounted) {
        KohaneToast.success(context, '备份成功');
      }
    } catch (e) {
      // 备份失败大概率是服务器不可用，同步刷新为红点
      ref.read(serverStatusProvider.notifier).state = SyncServerStatus.offline;

      if (mounted) {
        KohaneToast.error(context, '备份失败：$e');
      }
    } finally {
      _syncAnimController.stop();
      _syncAnimController.reset();

      if (mounted) {
        setState(() {
          _syncing = false;
        });
      }
    }
  }

  /// 组标题
  Widget _buildSectionHeader(String title) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: colors.secondaryText,
        ),
      ),
    );
  }

  /// 外观：主题模式 + 歌曲列表配色 + 状态栏显隐。
  Future<void> _showThemeModePicker(BuildContext context) async {
    final currentMode = ref.read(themeModeProvider).value ?? ThemeMode.system;
    final currentStyle =
        ref.read(songListStyleProvider).value ?? SongListStyle.colorful;
    final hideStatusBar = ref.read(hideStatusBarProvider).value ?? true;
    await KohaneActionSheet.show<void>(
      context: context,
      title: '外观设置',
      subtitle: '主题、列表配色与状态栏切换后立即生效',
      items: [
        for (final mode in const [
          ThemeMode.system,
          ThemeMode.light,
          ThemeMode.dark,
        ])
          KohaneActionSheetItem(
            id: 'theme_${mode.name}',
            icon: mode == ThemeMode.system
                ? Icons.brightness_auto_rounded
                : mode == ThemeMode.light
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
            title: ThemeModeNotifier.labelOf(mode),
            subtitle: mode == currentMode ? '主题 · 当前' : '主题',
            onTap: () async {
              await ref.read(themeModeProvider.notifier).setMode(mode);
            },
          ),
        KohaneActionSheetItem(
          id: 'list_colorful_switch',
          icon: Icons.palette_rounded,
          title: '炫彩模式',
          subtitle: '开启后列表使用封面提取色渲染文字',
          closeOnTap: false,
          trailing: Switch.adaptive(
            value: currentStyle == SongListStyle.colorful,
            activeColor: const Color(0xFF6C5CE7),
            onChanged: (enabled) async {
              await ref.read(songListStyleProvider.notifier).setStyle(
                    enabled ? SongListStyle.colorful : SongListStyle.simple,
                  );
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          onTap: () async {
            final next = currentStyle == SongListStyle.colorful
                ? SongListStyle.simple
                : SongListStyle.colorful;
            await ref.read(songListStyleProvider.notifier).setStyle(next);
          },
        ),
        KohaneActionSheetItem(
          id: 'hide_status_bar_switch',
          icon: Icons.vertical_align_top_rounded,
          title: '隐藏系统状态栏',
          subtitle: '开启后全应用隐藏；下滑唤出约 2 秒后会再藏',
          closeOnTap: false,
          trailing: Switch.adaptive(
            value: hideStatusBar,
            activeColor: const Color(0xFF6C5CE7),
            onChanged: (enabled) async {
              await ref
                  .read(hideStatusBarProvider.notifier)
                  .setEnabled(enabled);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          onTap: () async {
            await ref
                .read(hideStatusBarProvider.notifier)
                .setEnabled(!hideStatusBar);
          },
        ),
      ],
    );
    if (mounted) {
      setState(() {});
    }
  }

  /// 传统 / 简约界面预设（互斥选中，点选后同步到各独立设置项）。
  Widget _buildUiPresetCard(BuildContext context) {
    final colors = context.appColors;
    final UiPresetMode? selected = ref.watch(uiPresetModeProvider).value;

    return _buildCardGroup([
      Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            Expanded(
              child: _buildUiPresetSegment(
                context: context,
                mode: UiPresetMode.traditional,
                selected: selected == UiPresetMode.traditional,
              ),
            ),
            Expanded(
              child: _buildUiPresetSegment(
                context: context,
                mode: UiPresetMode.simple,
                selected: selected == UiPresetMode.simple,
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _buildUiPresetSegment({
    required BuildContext context,
    required UiPresetMode mode,
    required bool selected,
  }) {
    final colors = context.appColors;
    return Material(
      color: selected ? colors.brandSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          if (selected) return;
          await applyUiPreset(ref, mode);
          if (context.mounted) {
            KohaneToast.success(context, '已切换为${mode.label}');
          }
        },
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            mode.label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? colors.brand : colors.secondaryText,
            ),
          ),
        ),
      ),
    );
  }

  /// 我的音乐：三列网格快捷入口（我喜欢、最近播放、我的歌单）
  Widget _buildQuickAccessGrid(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _buildGridCard(
            icon: Icons.favorite_rounded,
            color: const Color(0xFFFF758C),
            title: '我的收藏',
            onTap: () {
              context.push('/home/favorites');
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.history_rounded,
            color: const Color(0xFFA29BFE),
            title: '最近播放',
            onTap: () => _openRecentPlayed(context),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGridCard(
            icon: Icons.queue_music_rounded,
            color: const Color(0xFF6C5CE7),
            title: '我的歌单',
            onTap: () {
              // 走设置分支子路由，返回仍回到「设置」；
              // 不要 push('/playlists')，那会切到歌单 Tab 根页。
              context.push('/settings/playlists');
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGridCard({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.primaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 打开最近播放。
  ///
  /// 复用首页系统歌单详情页（/home/system_playlist），
  /// 与参考文件 HomePage._openSystemPlaylist 的
  /// recentPlayed 分支保持一致。
  Future<void> _openRecentPlayed(BuildContext context) async {
    final repository = HomeRepository();

    final count = await repository.getRuleCount('recentPlayed');

    final songs = await repository.getRecentPlayed(count);

    if (!context.mounted) {
      return;
    }

    context.push(
      '/home/system_playlist',
      extra: {
        'title': '最近播放',
        'description': '播放记录',
        'songList': songs,
        'sourceType': SongSourceType.systemRecentPlayed,
        'sourceName': '最近播放',
        'headerIcon': Icons.history,
      },
    );
  }

  /// 卡片外框组
  Widget _buildCardGroup(List<Widget> children) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: colors.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.25 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // 裁剪 ListTile 矩形水波纹，避免圆角处溢出三角
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  /// 通用列表项 ListTile
  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    final colors = context.appColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconBgColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colors.primaryText,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: colors.secondaryText),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null)
            Text(
              trailingText,
              style: TextStyle(fontSize: 13, color: colors.secondaryText),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            color: colors.iconMuted,
            size: 22,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  /// 通用分割线
  Widget _buildDivider() {
    final colors = context.appColors;
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 56,
      endIndent: 16,
      color: colors.divider,
    );
  }

  /// 清理数据提示框
  void _showClearDatabaseDialog(BuildContext context) {
    // 确认输入框控制器
    final inputController = TextEditingController();

    // 允许清理操作前必须输入的确认文字
    const confirmText = '我了解';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => KohaneDialog(
          topIcon: Icons.cleaning_services_rounded,
          title: '清理数据',
          subtitle:
              '将清空歌曲列表、播放历史和统计（收藏、自建歌单会保留），'
              '清理后需要重新扫描音乐。不会删除设备上的音乐文件。',
          confirmText: '清理',
          cancelText: '取消',
          isDestructive: true,
          // 只有输入完全匹配确认文字时按钮才可点击
          onConfirm: inputController.text.trim() == confirmText
              ? () async {
                  Navigator.pop(dialogContext);

                  try {
                    await MusicRepository().clearMusicLibrary();

                    // 封面文件已删除，清掉图片缓存，
                    // 避免界面继续显示旧封面
                    PaintingBinding.instance.imageCache
                      ..clear()
                      ..clearLiveImages();

                    // 通知歌曲列表刷新
                    ref.invalidate(songsProvider);

                    if (context.mounted) {
                      KohaneToast.success(context, '已清理数据，请重新扫描音乐');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      KohaneToast.error(context, '清理失败：$e');
                    }
                  }
                }
              : null,
          body: TextField(
            controller: inputController,
            onChanged: (_) {
              // 输入变化时刷新按钮可用状态
              setDialogState(() {});
            },
            decoration: InputDecoration(
              hintText: '请输入「$confirmText」以确认操作',
              hintStyle: TextStyle(color: context.appColors.secondaryText, fontSize: 13),
              filled: true,
              fillColor: context.appColors.divider,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 播放设置页。
///
/// 直接内联展示并可拖动修改以下配置（无弹窗、无保存按钮，
/// 手指抬起时立即写入 app_settings）：
///
/// - play_count_threshold：有效播放判定阈值（0~1）
/// - home_count_smartRecommend / recentPlayed / recentAdded /
///   mostPlayed / leastPlayed：首页系统歌单推荐数量
/// - home_todayRadar_count：今日雷达候选歌曲数量
///
/// 实时生效说明：
/// 以上配置的消费方（首页系统歌单生成、播放统计判定）
/// 都是在实际用到时才读取 app_settings，因此这里保存后
/// 下一次生成歌单 / 下一次播放统计即使用新值，无需重启 App。
class PlaybackSettingsPage extends StatefulWidget {
  const PlaybackSettingsPage({super.key});

  @override
  State<PlaybackSettingsPage> createState() => _PlaybackSettingsPageState();
}

class _PlaybackSettingsPageState extends State<PlaybackSettingsPage> {
  /// 数量类配置滑杆的最小值
  static const double _countMin = 1;

  /// 数量类配置滑杆的最大值
  static const double _countMax = 100;

  /// 有效播放判定阈值默认值
  static const double _defaultThreshold = 0.5;

  /// 首页推荐数量默认值
  static const int _defaultCount = 20;

  /// 配置写入防抖定时器。
  ///
  /// 滑杆停止变化 500ms 后才真正写库，
  /// 避免拖动过程中高频写数据库。
  Timer? _saveDebounce;

  /// 有效播放判定阈值（0~1）。
  ///
  /// null 表示尚未从数据库加载完成。
  double? _playCountThreshold;

  /// 首页推荐数量配置（key -> 数量）。
  ///
  /// 包含 home_count_smartRecommend / home_count_recentPlayed /
  /// home_count_recentAdded / home_count_mostPlayed /
  /// home_count_leastPlayed / home_todayRadar_count。
  final Map<String, int> _homeCounts = {};

  /// 配置是否已从数据库加载完成。
  ///
  /// 加载完成前显示加载中，避免滑杆用默认值闪现。
  bool _loaded = false;

  @override
  void initState() {
    super.initState();

    // 加载配置当前值
    _loadSettings();
  }

  @override
  void dispose() {
    // 页面销毁时取消未完成的防抖写入，
    // 避免页面已销毁后回调写库
    _saveDebounce?.cancel();
    super.dispose();
  }

  /// 防抖写入：滑杆停止变化 500ms 后落库。
  void _persistDebounced({required String key, required String value}) {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), () {
      SettingsDatabase().updateSettingValue(key: key, value: value);
    });
  }

  /// 立即写入（手指抬起时调用，并取消未完成的防抖）。
  void _persistNow({required String key, required String value}) {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    SettingsDatabase().updateSettingValue(key: key, value: value);
  }

  /// 恢复默认值：全部配置重置为 AppDatabase 初始值
  /// （阈值 0.5，各数量 20），并立即写入数据库。
  Future<void> _restoreDefaults() async {
    // 取消可能未完成的防抖写入，避免旧值覆盖默认值
    _saveDebounce?.cancel();
    _saveDebounce = null;

    setState(() {
      _playCountThreshold = _defaultThreshold;

      for (final key in _homeCounts.keys.toList()) {
        _homeCounts[key] = _defaultCount;
      }
    });

    final settings = SettingsDatabase();

    await settings.updateSettingValue(
      key: 'play_count_threshold',
      value: '$_defaultThreshold',
    );

    for (final key in _homeCounts.keys) {
      await settings.updateSettingValue(key: key, value: '$_defaultCount');
    }

    if (mounted) {
      KohaneToast.success(context, '已恢复默认设置');
    }
  }

  /// 从 app_settings 读取配置当前值。
  ///
  /// key 缺失或内容非法时回退到 AppDatabase 中的默认值
  /// （阈值 0.5，各数量 20）。
  Future<void> _loadSettings() async {
    const countKeys = [
      'home_count_smartRecommend',
      'home_count_recentPlayed',
      'home_count_recentAdded',
      'home_count_mostPlayed',
      'home_count_leastPlayed',
      'home_todayRadar_count',
    ];

    final settings = SettingsDatabase();

    final thresholdRaw = await settings.getSetting('play_count_threshold');
    final countRaws = await Future.wait([
      for (final key in countKeys) settings.getSetting(key),
    ]);

    if (!mounted) {
      return;
    }

    setState(() {
      // 阈值：解析失败回退默认值
      _playCountThreshold =
          double.tryParse(thresholdRaw ?? '') ?? _defaultThreshold;

      // 数量：解析失败回退默认值
      for (var i = 0; i < countKeys.length; i++) {
        _homeCounts[countKeys[i]] =
            int.tryParse(countRaws[i] ?? '') ?? _defaultCount;
      }

      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '播放设置',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: !_loaded
          ? const Center(child: KohaneLoading.page())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // 提示
                      Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 4),
                        child: Text(
                          '修改后自动保存到本地，无需手动确认',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.appColors.secondaryText,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 1. 播放行为
                      _buildSectionHeader('播放行为'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildSliderItem(
                          title: '有效播放阈值',
                          subtitle: '单曲播放进度达到该比例时计入播放统计',
                          value: _playCountThreshold ?? 0.5,
                          min: 0,
                          max: 1,
                          // 0 ~ 1 之间分 20 格，步进 0.05
                          divisions: 20,
                          formatValue: (value) => '${(value * 100).round()}%',
                          onChanged: (value) {
                            setState(() {
                              _playCountThreshold = value;
                            });
                            // 拖动过程中防抖落库
                            _persistDebounced(
                              key: 'play_count_threshold',
                              value: value.toString(),
                            );
                          },
                          // 手指抬起立即落库，无需再等防抖
                          onChangeEnd: (value) => _persistNow(
                            key: 'play_count_threshold',
                            value: value.toString(),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 20),

                      // 2. 首页推荐数量
                      _buildSectionHeader('首页推荐数量'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildCountSlider(
                          title: '智能推荐数量',
                          key: 'home_count_smartRecommend',
                        ),
                        _buildDivider(),
                        _buildCountSlider(
                          title: '最近播放数量',
                          key: 'home_count_recentPlayed',
                        ),
                        _buildDivider(),
                        _buildCountSlider(
                          title: '最近添加数量',
                          key: 'home_count_recentAdded',
                        ),
                        _buildDivider(),
                        _buildCountSlider(
                          title: '最多播放数量',
                          key: 'home_count_mostPlayed',
                        ),
                        _buildDivider(),
                        _buildCountSlider(
                          title: '最少播放数量',
                          key: 'home_count_leastPlayed',
                        ),
                      ]),
                      const SizedBox(height: 20),

                      // 3. 今日雷达
                      _buildSectionHeader('今日雷达'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildCountSlider(
                          title: '今日雷达数量',
                          key: 'home_todayRadar_count',
                          subtitle: '首页「今日雷达」推荐的候选歌曲数量',
                        ),
                      ]),
                      const SizedBox(height: 20),

                      // 4. 其他（恢复默认设置）
                      _buildSectionHeader('其他'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildListTile(
                          icon: Icons.restart_alt_rounded,
                          iconBgColor: const Color(0xFFE17055),
                          title: '恢复默认设置',
                          subtitle: '将播放设置恢复为默认配置',
                          onTap: _restoreDefaults,
                        ),
                      ]),

                      const KohaneBottomInsetSpace(),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  /// 首页推荐数量配置的滑杆项（通用）。
  ///
  /// 拖动实时刷新显示，手指抬起时写入数据库。
  Widget _buildCountSlider({
    required String title,
    required String key,
    String subtitle = '首页系统歌单允许生成的最大歌曲数量',
  }) {
    final value = (_homeCounts[key] ?? _defaultCount).toDouble();

    return _buildSliderItem(
      title: title,
      subtitle: subtitle,
      value: value,
      min: _countMin,
      max: _countMax,
      divisions: (_countMax - _countMin).round(),
      formatValue: (v) => '${v.round()} 首',
      onChanged: (v) {
        setState(() {
          _homeCounts[key] = v.round();
        });
        // 拖动过程中防抖落库
        _persistDebounced(key: key, value: v.round().toString());
      },
      // 手指抬起立即落库，无需再等防抖
      onChangeEnd: (v) => _persistNow(key: key, value: v.round().toString()),
    );
  }

  /// 内联滑杆配置项（样式与歌词设置页 _sliderTile 保持一致）。
  ///
  /// - 拖动过程中实时刷新本地显示（[onChanged]）
  /// - 手指抬起时持久化到 app_settings（[onChangeEnd]），
  ///   避免拖动过程中高频写数据库
  /// - 消费方下次读取配置时即生效
  Widget _buildSliderItem({
    required String title,
    String? subtitle,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String Function(double value) formatValue,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：标题 + 当前值
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.primaryText,
                  ),
                ),
              ),
              Text(
                formatValue(value),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6C5CE7),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
          // 滑杆（细轨道 + 紫色主题，与歌词设置页一致）
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: const Color(0xFF6C5CE7),
              inactiveTrackColor: context.appColors.divider,
              thumbColor: const Color(0xFF6C5CE7),
              overlayColor: const Color(0xFF6C5CE7).withOpacity(0.12),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ],
      ),
    );
  }

  /// 组标题（样式与歌词设置页保持一致）
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.bold,
          color: Color.fromARGB(255, 164, 1, 1),
        ),
      ),
    );
  }

  /// 通用列表项 ListTile（用于"恢复默认设置"等非表单项入口，
  /// 样式与歌词设置页保持一致）
  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconBgColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.appColors.iconMuted,
        size: 22,
      ),
      onTap: onTap,
    );
  }

  /// 卡片外框组
  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // 裁剪 ListTile 矩形水波纹，避免圆角处溢出三角
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  /// 通用分割线（样式与歌词设置页保持一致）
  Widget _buildDivider() {
    return Divider(
      height: 16,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: context.appColors.divider,
    );
  }
}
