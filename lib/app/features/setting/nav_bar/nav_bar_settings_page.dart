import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widget/kohane_toast.dart';
import '../../bottom_navigation_bar/nav_config_provider.dart';



/// 导航栏配置页。
///
/// 调整底部导航显示的页面、顺序与数量（2 个或 4 个）。
///
/// 编辑的是本地状态 [_navEdit]，点保存才写入数据库。
class NavBarSettingsPage extends ConsumerStatefulWidget {
  const NavBarSettingsPage({super.key});

  @override
  ConsumerState<NavBarSettingsPage> createState() => _NavBarSettingsPageState();
}

class _NavBarSettingsPageState extends ConsumerState<NavBarSettingsPage> {
  /// 本地编辑状态：
  /// 首次从 Provider 读到配置后初始化。
  List<String>? _navEdit;

  @override
  Widget build(BuildContext context) {
    // 底部导航配置：首次读到后初始化本地编辑状态。
    final navConfigAsync = ref.watch(bottomNavConfigProvider);
    _navEdit ??= navConfigAsync.value;

    final navEdit = _navEdit;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F9FC),
        elevation: 0,
        centerTitle: false,
        title: const Text(
          '导航栏',
          style: TextStyle(
            color: Color(0xFF2D3436),
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: navEdit == null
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
                          '底部导航显示 1 个、2 个或 4 个页面，顺序即显示顺序',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF636E72),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      _buildCardGroup([
                        // 已选页面（按当前顺序）。
                        for (var i = 0; i < navEdit.length; i++)
                          _buildNavEditItem(i),

                        // 未选页面（可添加）。
                        if (navEdit.length < 4) ...[
                          const Divider(height: 16, indent: 16, endIndent: 16),
                          for (final id in kBottomNavBranchOrder.where(
                            (e) => !navEdit.contains(e),
                          ))
                            _buildNavAddItem(id),
                        ],
                      ]),
                      const SizedBox(height: 20),

                      // 保存按钮
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6C5CE7),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: _saveNavConfig,
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('保存导航配置'),
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  /// 卡片外框组（样式与设置页保持一致）。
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
          // 移除（至少保留 1 个）。
          //
          // 数量约束（1 个、2 个或 4 个）在保存时校验，
          // 这里只保证不会删光。
          IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            color: const Color(0xFFFF7675),
            onPressed: navEdit.length <= 1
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
  /// 数量必须是 1 个、2 个或 4 个，否则提示且不保存。
  Future<void> _saveNavConfig() async {
    final config = List<String>.of(_navEdit!);

    if (config.length != 1 && config.length != 2 && config.length != 4) {
      KohaneToast.warning(context, '导航数量只能是 1 个、2 个或 4 个');
      return;
    }

    await ref.read(bottomNavConfigProvider.notifier).save(config);

    if (mounted) {
      KohaneToast.success(context, '导航配置已保存');
    }
  }
}
