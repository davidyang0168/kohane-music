import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kohane/app/core/widget/kohane_action_sheet_item.dart';
import 'package:kohane/app/features/bottom_navigation_bar/nav_config_provider.dart';
import 'package:kohane/app/features/setting/backup/local_backup_flow.dart';
import 'package:kohane/app/features/setting/music_library_management/scan_directories_page.dart';
import 'package:kohane/app/core/widget/kohane_toast.dart';
import 'package:kohane/app/features/setting/data/settings_database.dart';
import 'package:kohane/app/features/songs/data/repositories/music_repository.dart';
import 'package:kohane/app/features/songs/data/services/cover_rebuild_service.dart';
import 'package:kohane/app/features/songs/presentation/providers/song_list_provider.dart';
import 'package:kohane/app/features/setting/music_library_management/repair_index_page.dart';
import 'package:kohane/app/features/home/data/home_repository.dart';
import 'package:kohane/app/features/songs/data/models/song_source.dart';
import 'package:kohane/app/features/setting/statistics/statistics_page.dart';
import 'package:kohane/app/features/setting/sync/data/models/sync_config.dart';
import 'package:kohane/app/features/setting/sync/data/repositories/sync_repository.dart';
import 'package:kohane/app/features/setting/sync/sync_provider.dart';

import '../../core/widget/kohane_dialog.dart';
import '../../core/widget/kohane_edge_sidebar.dart';
import '../user/data/models/user_profile.dart';
import '../user/user_profile_provider.dart';

class SettingPage extends ConsumerStatefulWidget {
  const SettingPage({super.key});

  @override
  ConsumerState<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends ConsumerState<SettingPage>
    with SingleTickerProviderStateMixin {
  /// 同步按钮旋转动画控制器
  late final AnimationController _syncAnimController;

  /// 同步按钮是否正在执行备份
  bool _syncing = false;

  /// 上次点击同步按钮的时间，用于 5 秒节流
  DateTime? _lastSyncTapAt;

  /// 底部导航配置的本地编辑状态：
  /// 首次从 Provider 读到配置后初始化，
  /// 点击保存前不写入数据库。
  List<String>? _navEdit;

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
    // 底部导航配置：首次读到后初始化本地编辑状态。
    final navConfigAsync = ref.watch(bottomNavConfigProvider);
    _navEdit ??= navConfigAsync.value;

    // 用边缘手势侧边栏包裹：
    // 左右边缘滑动可拖出侧边栏，
    // 子页面（统计、同步设置等）没有此手势。
    return KohaneEdgeSidebar(
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF7F9FC),
          elevation: 0,
          centerTitle: false,
          title: const Text(
            '我的',
            style: TextStyle(
              color: Color(0xFF2D3436),
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: CustomScrollView(
          slivers: [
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

                  // 3. 数据统计 (独立卡片)
                  _buildSectionHeader('数据分析'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.bar_chart_rounded,
                      iconBgColor: const Color(0xFFFF7675),
                      title: '数据统计',
                      subtitle: '查看你的听歌偏好与时长统计',
                      onTap: () {
                        // 跳转数据统计
                        context.push('/setting/statistics');
                      },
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
                    // _buildListTile(
                    //   icon: Icons.color_lens_outlined,
                    //   iconBgColor: const Color(0xFFFD79A8),
                    //   title: '外观设置',
                    //   onTap: () {},
                    // ),
                    // _buildDivider(),
                    _buildListTile(
                      icon: Icons.subtitles_outlined,
                      iconBgColor: const Color(0xFF6C5CE7),
                      title: '歌词设置',
                      subtitle: '设置播放页的歌词展示样式',
                      onTap: () {
                        context.push('/setting/lyrics');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.sync_rounded,
                      iconBgColor: const Color(0xFF00B894),
                      title: '同步设置',
                      subtitle: 'WebDAV 备份与恢复数据',
                      onTap: () {
                        context.push('/setting/sync');
                      },
                    ),
                    // _buildDivider(),
                    // _buildListTile(
                    //   icon: Icons.equalizer_rounded,
                    //   iconBgColor: const Color(0xFF00B894),
                    //   title: '音频设置',
                    //   onTap: () {},
                    // ),
                    // _buildDivider(),
                    // _buildListTile(
                    //   icon: Icons.sd_storage_outlined,
                    //   iconBgColor: const Color(0xFFFDCB6E),
                    //   title: '存储管理',
                    //   onTap: () {},
                    // ),
                    // _buildDivider(),
                    // _buildListTile(
                    //   icon: Icons.security_rounded,
                    //   iconBgColor: const Color(0xFFE84393),
                    //   title: '权限管理',
                    //   onTap: () {},
                    // ),
                  ]),
                  const SizedBox(height: 20),

                  // 5. 导航栏配置
                  _buildSectionHeader('导航栏'),
                  const SizedBox(height: 8),
                  if (_navEdit != null)
                    _buildNavBarCard()
                  else
                    const SizedBox.shrink(),
                  const SizedBox(height: 20),

                  // 6. 备份与恢复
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

                  // 7. 音乐库管理
                  _buildSectionHeader('音乐库管理'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    // 完美保留原有 ScanFile.handle(context, ref) 逻辑
                    _buildListTile(
                      icon: Icons.find_in_page_rounded,
                      iconBgColor: const Color(0xFF6C5CE7),
                      title: '扫描音乐',
                      subtitle: '扫描本地音频文件',
                      onTap: () {
                        // 打开扫描范围页面，在该页面内开始扫描
                        context.push('/setting/scan_directories');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.build_circle_outlined,
                      iconBgColor: const Color(0xFF0984E3),
                      title: '修复索引',
                      subtitle: '文件移动或重命名后，手动重新配对',
                      onTap: () {
                        context.push('/setting/repair_index');
                      },
                    ),
                    _buildDivider(),
                    _buildListTile(
                      icon: Icons.image_outlined,
                      iconBgColor: const Color(0xFFFDCB6E),
                      title: '重建封面缓存',
                      subtitle: '封面丢失或损坏后，从音频文件重新提取',
                      onTap: () => CoverRebuildService.run(context, ref),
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

                  // 8. 关于
                  _buildSectionHeader('其他'),
                  const SizedBox(height: 8),
                  _buildCardGroup([
                    _buildListTile(
                      icon: Icons.info_outline_rounded,
                      iconBgColor: const Color(0xFFB2BEC3),
                      title: '关于',
                      trailingText: 'v1.0.0',
                      onTap: () {
                        context.push('/setting/about');
                      },
                    ),
                  ]),

                  // 统一保留底部 100 像素留白
                  const SizedBox(height: 100),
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
    await CustomActionSheet.show(
      context: context,
      title: '更换头像',
      items: [
        ActionSheetItem(
          id: 'gallery',
          icon: Icons.photo_library_outlined,
          title: '从相册选择',
          onTap: _pickAvatarFromGallery,
        ),
        ActionSheetItem(
          id: 'network',
          icon: Icons.link_rounded,
          title: '使用网络图片',
          onTap: _setAvatarFromNetwork,
        ),
        ActionSheetItem(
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

    final url = await AppInputDialog.show(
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

    final name = await AppInputDialog.show(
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
        color = const Color(0xFFDFE6E9);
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
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Color(0xFF636E72),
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
              context.push('/home/favorite');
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
              context.push('/playlist');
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
        color: Colors.white,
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
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2D3436),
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
  /// 与参考文件 SystemPlaylistPage._openSystemPlaylist 的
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  // ============================================================
  // 导航栏配置
  //
  // 调整底部导航显示的页面、顺序与数量（2 个或 4 个）。
  // 编辑的是本地状态 [_navEdit]，点保存才写入数据库。
  // ============================================================

  /// 导航栏配置卡片。
  Widget _buildNavBarCard() {
    final navEdit = _navEdit!;

    // 还可以添加的页面（未出现在当前编辑配置里）。
    final available = kBottomNavBranchOrder
        .where((id) => !navEdit.contains(id))
        .toList();

    return _buildCardGroup([
      // 说明
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          '底部导航显示 2 个或 4 个页面，顺序即显示顺序',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ),

      // 已选页面（按当前顺序）。
      for (var i = 0; i < navEdit.length; i++) _buildNavEditItem(i),

      // 未选页面（可添加）。
      if (available.isNotEmpty) ...[
        const Divider(height: 16, indent: 16, endIndent: 16),
        for (final id in available) _buildNavAddItem(id),
      ],

      const Divider(height: 16, indent: 16, endIndent: 16),

      // 保存按钮。
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C5CE7),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: _saveNavConfig,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('保存导航配置'),
          ),
        ),
      ),
    ]);
  }

  /// 已选页面行：上移 / 下移 / 移除。
  Widget _buildNavEditItem(int index) {
    final navEdit = _navEdit!;
    final id = navEdit[index];
    final meta = kBottomNavBranchMeta[id]!;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(meta.icon),
      title: Text(
        meta.label,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF2D3436),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 上移
          IconButton(
            icon: const Icon(Icons.arrow_upward_rounded, size: 20),
            color: const Color(0xFF6C5CE7),
            onPressed: index == 0
                ? null
                : () {
                    setState(() {
                      final temp = navEdit[index - 1];
                      navEdit[index - 1] = navEdit[index];
                      navEdit[index] = temp;
                    });
                  },
          ),
          // 下移
          IconButton(
            icon: const Icon(Icons.arrow_downward_rounded, size: 20),
            color: const Color(0xFF6C5CE7),
            onPressed: index == navEdit.length - 1
                ? null
                : () {
                    setState(() {
                      final temp = navEdit[index + 1];
                      navEdit[index + 1] = navEdit[index];
                      navEdit[index] = temp;
                    });
                  },
          ),
          // 移除（至少保留 2 个）。
          //
          // 数量约束（2 个或 4 个）在保存时校验，
          // 这里只保证不会删到 2 个以下。
          IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            color: const Color(0xFFFF7675),
            onPressed: navEdit.length <= 2
                ? null
                : () {
                    setState(() {
                      navEdit.removeAt(index);
                    });
                  },
          ),
        ],
      ),
    );
  }

  /// 未选页面行：点击添加。
  Widget _buildNavAddItem(String id) {
    final meta = kBottomNavBranchMeta[id]!;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(meta.icon, color: Colors.grey),
      title: Text(
        meta.label,
        style: const TextStyle(fontSize: 15, color: Colors.grey),
      ),
      trailing: IconButton(
        icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
        color: const Color(0xFF00B894),
        onPressed: () {
          setState(() {
            _navEdit!.add(id);
          });
        },
      ),
    );
  }

  /// 保存导航配置。
  ///
  /// 数量必须是 2 个或 4 个，否则提示且不保存。
  Future<void> _saveNavConfig() async {
    final config = List<String>.of(_navEdit!);

    if (config.length != 2 && config.length != 4) {
      KohaneToast.warning(context, '导航数量只能是 2 个或 4 个');
      return;
    }

    await ref.read(bottomNavConfigProvider.notifier).save(config);

    if (mounted) {
      KohaneToast.success(context, '导航配置已保存');
    }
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
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF2D3436),
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null)
            Text(
              trailingText,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: Color(0xFFDFE6E9),
            size: 22,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  /// 通用分割线
  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 0.6,
      indent: 56,
      endIndent: 16,
      color: Color(0xFFF1F2F6),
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
        builder: (context, setDialogState) => AppDialogTemplate(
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
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
              filled: true,
              fillColor: const Color(0xFFF2F3F7),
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
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '播放设置',
          style: TextStyle(
            color: Color(0xFF2D3436),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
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
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 4),
                        child: Text(
                          '修改后自动保存到本地，无需手动确认',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF636E72),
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

                      // 统一保留底部 100 像素留白
                      const SizedBox(height: 100),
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
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2D3436),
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
              inactiveTrackColor: const Color(0xFFEDEEF7),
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
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF2D3436),
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: Color(0xFFDFE6E9),
        size: 22,
      ),
      onTap: onTap,
    );
  }

  /// 卡片外框组
  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  /// 通用分割线（样式与歌词设置页保持一致）
  Widget _buildDivider() {
    return const Divider(
      height: 16,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: Color.fromARGB(255, 236, 239, 254),
    );
  }
}
