import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import 'kohane_bottom_inset.dart';

/// 菜单项配置模型。
class KohaneActionSheetItem {
  final String id;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;
  final Color? textColor;
  final bool isDestructive;

  /// 点击菜单项后是否关闭当前 ActionSheet。
  ///
  /// 默认 true，保持原来的行为。
  final bool closeOnTap;

  final VoidCallback? onTap;

  const KohaneActionSheetItem({
    required this.id,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.textColor,
    this.isDestructive = false,
    this.closeOnTap = true,
    this.onTap,
  });
}

class KohaneActionSheet extends StatelessWidget {
  final Widget? headerLeading;
  final String title;
  final String? subtitle;

  /// 普通 ActionSheet 菜单项。
  final List<KohaneActionSheetItem> items;

  /// 自定义内容。
  ///
  /// 用于需要在 KohaneActionSheet UI 中放入复杂内容的场景，
  /// 例如歌曲列表、搜索结果、设置项等。
  ///
  /// 如果 content 不为空，则显示 content，
  /// 不显示 items 列表。
  final Widget? content;

  final bool showCloseButton;
  final VoidCallback? onCloseTap;
  final Color backgroundColor;
  final Color cardBackgroundColor;

  const KohaneActionSheet({
    Key? key,
    this.headerLeading,
    required this.title,
    this.subtitle,
    this.items = const [],
    this.content,
    this.showCloseButton = true,
    this.onCloseTap,
    this.backgroundColor = const Color(0xFFF0F0F0),
    this.cardBackgroundColor = Colors.white,
  }) : super(key: key);

  static Future<T?> show<T>({
    required BuildContext context,
    Widget? headerLeading,
    required String title,
    String? subtitle,
    List<KohaneActionSheetItem> items = const [],
    Widget? content,
    bool showCloseButton = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // 底部安全区由我们按圆盘/导航占用计算，避免与系统 safe area 叠高。
      useSafeArea: false,
      builder: (context) {
        final colors = context.appColors;
        return KohaneActionSheet(
          headerLeading: headerLeading,
          title: title,
          subtitle: subtitle,
          items: items,
          content: content,
          showCloseButton: showCloseButton,
          backgroundColor: colors.scaffoldBg,
          cardBackgroundColor: colors.cardBg,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final destructiveColor = Theme.of(context).colorScheme.error;
    final colors = context.appColors;

    // 底部留白：系统底边与导航/圆盘占用取较大值。
    // 纯圆盘：随位置变化（居中近底 / 左右贴边 / 抬起）。
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    double navInset = 0;
    try {
      navInset = ProviderScope.containerOf(context).read(
        kohaneBottomInsetProvider(MediaQuery.sizeOf(context).width),
      );
    } catch (_) {
      navInset = 0;
    }
    final bottomPad = safeBottom > navInset ? safeBottom : navInset;

    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: bottomPad,
      ),
      decoration: BoxDecoration(
        color: backgroundColor.withOpacity(0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeaderCard(context),
          const SizedBox(height: 12),

          if (content != null)
            content!
          else
            _buildItemsCard(context, destructiveColor),
        ],
      ),
    );
  }

  Widget _buildItemsCard(BuildContext context, Color destructiveColor) {
    final colors = context.appColors;
    // 💡 选项多时限制高度并可滚动，避免底部项被屏幕裁切（如排序菜单 10 项）
    final double maxListHeight =
        MediaQuery.sizeOf(context).height * 0.55;
    return Container(
      decoration: BoxDecoration(
        color: cardBackgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      constraints: BoxConstraints(maxHeight: maxListHeight),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: items.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          indent: 56,
          endIndent: 16,
          color: colors.divider,
        ),
        itemBuilder: (context, index) {
          final item = items[index];

          final effectiveIconColor =
              item.iconColor ??
              (item.isDestructive ? destructiveColor : colors.primaryText);

          final effectiveTextColor =
              item.textColor ??
              (item.isDestructive ? destructiveColor : colors.primaryText);

          return InkWell(
            onTap: item.onTap == null
                ? null
                : () {
                    if (item.closeOnTap) {
                      Navigator.pop(context);
                    }

                    item.onTap!.call();
                  },
            borderRadius: BorderRadius.vertical(
              top: index == 0 ? const Radius.circular(20) : Radius.zero,
              bottom: index == items.length - 1
                  ? const Radius.circular(20)
                  : Radius.zero,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(item.icon, color: effectiveIconColor, size: 22),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: TextStyle(
                            color: effectiveTextColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (item.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.subtitle!,
                            style: TextStyle(
                              color: colors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (item.trailing != null) item.trailing!,
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeaderCard(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBackgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          if (headerLeading != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 44, height: 44, child: headerLeading),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: colors.primaryText,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                ],
              ],
            ),
          ),
          if (showCloseButton)
            GestureDetector(
              onTap: onCloseTap ?? () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close, size: 20, color: colors.secondaryText),
              ),
            ),
        ],
      ),
    );
  }
}
