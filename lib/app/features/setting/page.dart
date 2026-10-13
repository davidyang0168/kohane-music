import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kohane/app/core/widget/kohane_action_sheet_item.dart';
import 'package:kohane/app/features/setting/backup/local_backup_flow.dart';
import 'package:kohane/app/features/setting/music_library_management/scan_directories_page.dart';
import 'package:kohane/app/core/widget/kohane_toast.dart';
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
    return Scaffold(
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
                  // _buildListTile(
                  //   icon: Icons.play_circle_outline_rounded,
                  //   iconBgColor: const Color(0xFF0984E3),
                  //   title: '播放设置',
                  //   onTap: () {},
                  // ),
                  // _buildDivider(),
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

                // 5. 备份与恢复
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
                    onTap: () => LocalBackupFlow.restoreFromFile(context, ref),
                  ),
                ]),
                const SizedBox(height: 20),

                // 6. 音乐库管理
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

                // 7. 关于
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
