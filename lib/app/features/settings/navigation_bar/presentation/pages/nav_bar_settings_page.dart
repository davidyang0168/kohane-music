import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kohane/app/core/widgets/kohane_bottom_inset.dart';
import 'package:kohane/app/core/widgets/kohane_toast.dart';
import 'package:kohane/app/features/shell/presentation/providers/nav_config_provider.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../../../../core/theme/app_colors.dart';

/// 导航栏配置页。
///
/// - 调整底部导航显示的页面、顺序与数量（1 ~ 4 个），
///   每次操作立即生效并持久化，无需保存按钮
/// - 圆盘尺寸、垂直偏移、纯圆盘吸边露出比例
/// - 恢复默认设置（页面配置、圆盘位置 / 尺寸 / 偏移 / 吸边）
class NavBarSettingsPage extends ConsumerStatefulWidget {
  const NavBarSettingsPage({super.key});

  @override
  ConsumerState<NavBarSettingsPage> createState() => _NavBarSettingsPageState();
}

class _NavBarSettingsPageState extends ConsumerState<NavBarSettingsPage> {
  /// 底部导航配置的本地编辑状态：
  /// 首次从 Provider 读到配置后初始化。
  ///
  /// 每次修改后立即写入数据库（实时生效），
  /// 不再需要保存按钮。
  List<String>? _navEdit;

  /// 吸边露出比例的本地显示值：
  /// 拖动过程中实时刷新，手指抬起时落库。
  double? _edgeRatio;

  /// 圆盘直径本地显示值。
  double? _discSize;

  /// 圆盘垂直偏移本地显示值。
  double? _discCenterOffset;

  double? _barHeight;
  double? _barBlur;
  double? _barMarginH;
  double? _barMarginB;
  double? _indicatorMaxWidth;
  double? _indicatorExpand;
  double? _iconExpand;
  double? _slideDurationMs;
  double? _swipeSensitivity;

  @override
  Widget build(BuildContext context) {
    // 首次读到配置后初始化本地状态。
    final navConfigAsync = ref.watch(bottomNavConfigProvider);
    _navEdit ??= navConfigAsync.value;

    final edgeRatioAsync = ref.watch(bottomNavDiscEdgeRatioProvider);
    _edgeRatio ??= edgeRatioAsync.value;

    final discSizeAsync = ref.watch(bottomNavDiscSizeProvider);
    _discSize ??= discSizeAsync.value;

    final discOffsetAsync = ref.watch(bottomNavDiscCenterOffsetProvider);
    _discCenterOffset ??= discOffsetAsync.value;

    _barHeight ??= ref.watch(bottomNavBarHeightProvider).value;
    _barBlur ??= ref.watch(bottomNavBarBlurProvider).value;
    _barMarginH ??= ref.watch(bottomNavBarMarginHProvider).value;
    _barMarginB ??= ref.watch(bottomNavBarMarginBProvider).value;
    _indicatorMaxWidth ??=
        ref.watch(bottomNavIndicatorMaxWidthProvider).value;
    _indicatorExpand ??= ref.watch(bottomNavIndicatorExpandProvider).value;
    _iconExpand ??= ref.watch(bottomNavIconExpandProvider).value;
    _slideDurationMs ??= ref.watch(bottomNavSlideDurationMsProvider).value;
    _swipeSensitivity ??= ref.watch(pageSwipeSensitivityProvider).value;

    final navEdit = _navEdit;

    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '导航栏',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: navEdit == null
          ? const Center(child: KohaneLoading.page())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  // 底部留白：多 Tab = 高度+底边距；纯圆盘按位置/吸边计算。
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    KohaneBottomInset.ofContext(ref, context),
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // 提示
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '底部导航显示 1 ~ 4 个页面，修改立即生效，顺序即显示顺序',
                            textAlign: TextAlign.left,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.appColors.secondaryText,
                            ),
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

                      // 顶级页横向滑动切换（放在圆盘上方）
                      _buildSectionHeader('页面滑动'),
                      const SizedBox(height: 8),
                      _buildCardGroup([
                        _buildPageSwipeToSwitchTile(),
                      ]),
                      const SizedBox(height: 12),
                      _buildPageSwipeSensitivityCard(),
                      const SizedBox(height: 20),

                      // 圆盘外观与纯圆盘模式
                      _buildSectionHeader('圆盘'),
                      const SizedBox(height: 8),
                      _buildDiscSizeCard(),
                      const SizedBox(height: 12),
                      _buildDiscCenterOffsetCard(),
                      const SizedBox(height: 12),
                      _buildEdgeRatioCard(),
                      const SizedBox(height: 20),

                      // 导航条外观
                      _buildSectionHeader('导航条'),
                      const SizedBox(height: 8),
                      _buildBarHeightCard(),
                      const SizedBox(height: 12),
                      _buildBarBlurCard(),
                      const SizedBox(height: 12),
                      _buildBarMarginHCard(),
                      const SizedBox(height: 12),
                      _buildBarMarginBCard(),
                      const SizedBox(height: 12),
                      _buildIndicatorMaxWidthCard(),
                      const SizedBox(height: 12),
                      _buildIndicatorExpandCard(),
                      const SizedBox(height: 12),
                      _buildIconExpandCard(),
                      const SizedBox(height: 12),
                      _buildSlideDurationCard(),
                      const SizedBox(height: 20),

                      // 恢复默认设置
                      _buildSectionHeader('其他'),
                      const SizedBox(height: 8),
                      _buildCardGroup([_buildRestoreTile()]),
                      const SizedBox(height: 20),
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

  /// 组标题（样式与设置页保持一致）。
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: context.appColors.secondaryText,
        ),
      ),
    );
  }

  /// 把当前编辑状态立即持久化（实时生效）。
  ///
  /// Provider 内部会做最终校验
  ///（未知分支丢弃、去重、数量 1 ~ 4），
  /// 非法时自动回退默认配置。
  Future<void> _applyNavConfig() async {
    await ref
        .read(bottomNavConfigProvider.notifier)
        .save(List<String>.of(_navEdit!));
  }

  /// 通用圆盘滑杆卡片（标题 + 说明 + 当前值 + Slider）。
  Widget _buildDiscSliderCard({
    required String title,
    required String subtitle,
    required double value,
    required String valueLabel,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return _buildCardGroup([
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(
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
              valueLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6C5CE7),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            subtitle,
            textAlign: TextAlign.left,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
      ),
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
    ]);
  }

  /// 圆盘直径卡片。
  Widget _buildDiscSizeCard() {
    final size = _discSize ?? BottomNavDiscSizeNotifier.defaultSize;

    return _buildDiscSliderCard(
      title: '圆盘尺寸',
      subtitle: '中央圆盘直径（逻辑像素），多 Tab 与纯圆盘模式共用',
      value: size,
      valueLabel: '${size.round()}',
      min: BottomNavDiscSizeNotifier.minSize,
      max: BottomNavDiscSizeNotifier.maxSize,
      divisions: 10,
      onChanged: (value) {
        setState(() {
          _discSize = value;
        });
      },
      onChangeEnd: (value) {
        ref.read(bottomNavDiscSizeProvider.notifier).save(value);
      },
    );
  }

  /// 圆盘垂直偏移卡片。
  Widget _buildDiscCenterOffsetCard() {
    final offset =
        _discCenterOffset ?? BottomNavDiscCenterOffsetNotifier.defaultOffset;

    return _buildDiscSliderCard(
      title: '圆盘垂直偏移',
      subtitle: '多 Tab 时相对导航条顶部的偏移，负值向上凸出，正值向下压进',
      value: offset,
      valueLabel: offset.round().toString(),
      min: BottomNavDiscCenterOffsetNotifier.minOffset,
      max: BottomNavDiscCenterOffsetNotifier.maxOffset,
      divisions: 25,
      onChanged: (value) {
        setState(() {
          _discCenterOffset = value;
        });
      },
      onChangeEnd: (value) {
        ref.read(bottomNavDiscCenterOffsetProvider.notifier).save(value);
      },
    );
  }

  /// 吸边露出比例卡片。
  ///
  /// 拖动实时刷新显示，手指抬起时写入数据库。
  Widget _buildEdgeRatioCard() {
    final ratio = _edgeRatio ?? BottomNavDiscEdgeRatioNotifier.defaultRatio;

    return _buildDiscSliderCard(
      title: '吸边露出比例',
      subtitle: '圆盘拖到屏幕边缘吸附后露出的比例，仅纯圆盘模式（1 个页面）生效',
      value: ratio,
      valueLabel: '${(ratio * 100).round()}%',
      min: 0.1,
      max: 0.9,
      divisions: 8,
      onChanged: (value) {
        setState(() {
          _edgeRatio = value;
        });
      },
      onChangeEnd: (value) {
        ref.read(bottomNavDiscEdgeRatioProvider.notifier).save(value);
      },
    );
  }

  Widget _buildBarHeightCard() {
    final v = _barHeight ?? BottomNavBarHeightNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '导航条高度',
      subtitle: '胶囊区域高度（逻辑像素）',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavBarHeightNotifier.min,
      max: BottomNavBarHeightNotifier.max,
      divisions: 16,
      onChanged: (value) => setState(() => _barHeight = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavBarHeightProvider.notifier).save(value),
    );
  }

  Widget _buildBarBlurCard() {
    final v = _barBlur ?? BottomNavBarBlurNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '毛玻璃模糊度',
      subtitle: '胶囊背景模糊强度，0 为无模糊',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavBarBlurNotifier.min,
      max: BottomNavBarBlurNotifier.max,
      divisions: 24,
      onChanged: (value) => setState(() => _barBlur = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavBarBlurProvider.notifier).save(value),
    );
  }

  Widget _buildBarMarginHCard() {
    final v = _barMarginH ?? BottomNavBarMarginHNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '左右边距',
      subtitle: '胶囊相对屏幕左右边缘的外边距（纯圆盘模式为 0）',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavBarMarginHNotifier.min,
      max: BottomNavBarMarginHNotifier.max,
      divisions: 16,
      onChanged: (value) => setState(() => _barMarginH = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavBarMarginHProvider.notifier).save(value),
    );
  }

  Widget _buildBarMarginBCard() {
    final v = _barMarginB ?? BottomNavBarMarginBNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '底边距',
      subtitle: '胶囊相对屏幕底边的外边距（纯圆盘模式为 0）',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavBarMarginBNotifier.min,
      max: BottomNavBarMarginBNotifier.max,
      divisions: 16,
      onChanged: (value) => setState(() => _barMarginB = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavBarMarginBProvider.notifier).save(value),
    );
  }

  Widget _buildIndicatorMaxWidthCard() {
    final v =
        _indicatorMaxWidth ?? BottomNavIndicatorMaxWidthNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '选中指示器宽度',
      subtitle: '选中胶囊指示器基础宽度',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavIndicatorMaxWidthNotifier.min,
      max: BottomNavIndicatorMaxWidthNotifier.max,
      divisions: 16,
      onChanged: (value) => setState(() => _indicatorMaxWidth = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavIndicatorMaxWidthProvider.notifier).save(value),
    );
  }

  Widget _buildIndicatorExpandCard() {
    final v =
        _indicatorExpand ?? BottomNavIndicatorExpandNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '指示器纵向鼓出',
      subtitle: '呼吸动画时指示器纵向鼓出的高度增量',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavIndicatorExpandNotifier.min,
      max: BottomNavIndicatorExpandNotifier.max,
      divisions: 12,
      onChanged: (value) => setState(() => _indicatorExpand = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavIndicatorExpandProvider.notifier).save(value),
    );
  }

  Widget _buildIconExpandCard() {
    final v = _iconExpand ?? BottomNavIconExpandNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '选中图标放大',
      subtitle: '选中 Tab 图标呼吸放大的尺寸增量',
      value: v,
      valueLabel: '${v.round()}',
      min: BottomNavIconExpandNotifier.min,
      max: BottomNavIconExpandNotifier.max,
      divisions: 16,
      onChanged: (value) => setState(() => _iconExpand = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavIconExpandProvider.notifier).save(value),
    );
  }

  Widget _buildSlideDurationCard() {
    final v =
        _slideDurationMs ?? BottomNavSlideDurationMsNotifier.defaultValue;
    return _buildDiscSliderCard(
      title: '页面切换滑动时长',
      subtitle: '切换顶级页时，页面与底栏指示器的横向滑动动画时长（毫秒）',
      value: v,
      valueLabel: '${v.round()} ms',
      min: BottomNavSlideDurationMsNotifier.min,
      max: BottomNavSlideDurationMsNotifier.max,
      divisions: 18,
      onChanged: (value) => setState(() => _slideDurationMs = value),
      onChangeEnd: (value) =>
          ref.read(bottomNavSlideDurationMsProvider.notifier).save(value),
    );
  }

  /// 顶级页（首页 / 歌单 / 乐库 / 设置）横向滑动切换。
  Widget _buildPageSwipeToSwitchTile() {
    final enabled =
        ref.watch(pageSwipeToSwitchProvider).value ??
        PageSwipeToSwitchNotifier.defaultValue;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF0984E3).withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.swipe_rounded,
          color: Color(0xFF0984E3),
          size: 20,
        ),
      ),
      titleAlignment: ListTileTitleAlignment.top,
      title: Text(
        '横向滑动切换页面',
        textAlign: TextAlign.left,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: Text(
        '开启后可在顶级页左右滑动切换相邻页面（首页 / 歌单 / 乐库 / 设置）',
        textAlign: TextAlign.left,
        style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
      ),
      trailing: Switch.adaptive(
        value: enabled,
        activeColor: const Color(0xFF6C5CE7),
        onChanged: (v) {
          ref.read(pageSwipeToSwitchProvider.notifier).setEnabled(v);
        },
      ),
      onTap: () {
        ref.read(pageSwipeToSwitchProvider.notifier).setEnabled(!enabled);
      },
    );
  }

  Widget _buildPageSwipeSensitivityCard() {
    final enabled =
        ref.watch(pageSwipeToSwitchProvider).value ??
        PageSwipeToSwitchNotifier.defaultValue;
    final v =
        _swipeSensitivity ?? PageSwipeSensitivityNotifier.defaultValue;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: IgnorePointer(
        ignoring: !enabled,
        child: _buildDiscSliderCard(
          title: '滑动切换灵敏度',
          subtitle: '越大越容易触发横向滑动换页（拖动距离更短）',
          value: v,
          valueLabel: '${(v * 100).round()}%',
          min: PageSwipeSensitivityNotifier.min,
          max: PageSwipeSensitivityNotifier.max,
          divisions: 20,
          onChanged: (value) => setState(() => _swipeSensitivity = value),
          onChangeEnd: (value) =>
              ref.read(pageSwipeSensitivityProvider.notifier).save(value),
        ),
      ),
    );
  }

  /// 恢复默认设置项。
  Widget _buildRestoreTile() {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      titleAlignment: ListTileTitleAlignment.top,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFE17055).withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.restart_alt_rounded,
          color: Color(0xFFE17055),
          size: 20,
        ),
      ),
      title: Text(
        '恢复默认设置',
        textAlign: TextAlign.left,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: const Text(
        '页面、圆盘与导航条外观全部恢复默认',
        textAlign: TextAlign.left,
        style: TextStyle(fontSize: 12, color: Colors.grey),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.appColors.iconMuted,
        size: 22,
      ),
      onTap: _restoreDefaults,
    );
  }

  /// 已选页面行：上移 / 下移 / 移除。
  ///
  /// 每次操作立即生效（[_applyNavConfig]）。
  Widget _buildNavEditItem(int index) {
    final navEdit = _navEdit!;
    final id = navEdit[index];
    final meta = kBottomNavBranchMeta[id]!;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(meta.icon),
      title: Text(
        meta.label,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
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
                    _applyNavConfig();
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
                    _applyNavConfig();
                  },
          ),
          // 移除（至少保留 1 个）。
          IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            color: const Color(0xFFFF7675),
            onPressed: navEdit.length <= 1
                ? null
                : () {
                    setState(() {
                      navEdit.removeAt(index);
                    });
                    _applyNavConfig();
                  },
          ),
        ],
      ),
    );
  }

  /// 未选页面行：点击添加（立即生效）。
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
          _applyNavConfig();
        },
      ),
    );
  }

  /// 恢复默认设置：
  ///
  /// - 页面恢复为全部 4 个
  /// - 圆盘位置 / 尺寸 / 偏移 / 吸边比例恢复默认
  /// - 导航条高度 / 毛玻璃 / 边距 / 指示器 / 滑动时长恢复默认
  Future<void> _restoreDefaults() async {
    await Future.wait([
      ref
          .read(bottomNavConfigProvider.notifier)
          .save(BottomNavConfigNotifier.defaultConfig),
      ref.read(bottomNavDiscPositionProvider.notifier).save(null),
      ref
          .read(bottomNavDiscEdgeRatioProvider.notifier)
          .save(BottomNavDiscEdgeRatioNotifier.defaultRatio),
      ref
          .read(bottomNavDiscSizeProvider.notifier)
          .save(BottomNavDiscSizeNotifier.defaultSize),
      ref
          .read(bottomNavDiscCenterOffsetProvider.notifier)
          .save(BottomNavDiscCenterOffsetNotifier.defaultOffset),
      ref
          .read(bottomNavBarHeightProvider.notifier)
          .save(BottomNavBarHeightNotifier.defaultValue),
      ref
          .read(bottomNavBarBlurProvider.notifier)
          .save(BottomNavBarBlurNotifier.defaultValue),
      ref
          .read(bottomNavBarMarginHProvider.notifier)
          .save(BottomNavBarMarginHNotifier.defaultValue),
      ref
          .read(bottomNavBarMarginBProvider.notifier)
          .save(BottomNavBarMarginBNotifier.defaultValue),
      ref
          .read(bottomNavIndicatorMaxWidthProvider.notifier)
          .save(BottomNavIndicatorMaxWidthNotifier.defaultValue),
      ref
          .read(bottomNavIndicatorExpandProvider.notifier)
          .save(BottomNavIndicatorExpandNotifier.defaultValue),
      ref
          .read(bottomNavIconExpandProvider.notifier)
          .save(BottomNavIconExpandNotifier.defaultValue),
      ref
          .read(bottomNavSlideDurationMsProvider.notifier)
          .save(BottomNavSlideDurationMsNotifier.defaultValue),
      ref
          .read(pageSwipeToSwitchProvider.notifier)
          .setEnabled(PageSwipeToSwitchNotifier.defaultValue),
      ref
          .read(pageSwipeSensitivityProvider.notifier)
          .save(PageSwipeSensitivityNotifier.defaultValue),
    ]);

    // 本地编辑状态重置，下次 build 重新从 Provider 读取。
    setState(() {
      _navEdit = null;
      _edgeRatio = null;
      _discSize = null;
      _discCenterOffset = null;
      _barHeight = null;
      _barBlur = null;
      _barMarginH = null;
      _barMarginB = null;
      _indicatorMaxWidth = null;
      _indicatorExpand = null;
      _iconExpand = null;
      _slideDurationMs = null;
      _swipeSensitivity = null;
    });

    if (mounted) {
      KohaneToast.success(context, '已恢复默认设置');
    }
  }
}
