import 'package:flutter/material.dart';

/// 菜单项配置模型
class ActionSheetItem {
  final String id;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? iconColor;
  final Color? textColor;
  final bool isDestructive; // 是否为危险操作（自动渲染红/粉色）
  final VoidCallback? onTap;

  const ActionSheetItem({
    required this.id,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.textColor,
    this.isDestructive = false,
    this.onTap,
  });
}

/// 通用生产级 BottomSheet 操作菜单组件
class CustomActionSheet extends StatelessWidget {
  final Widget? headerLeading; // 顶部左侧 Widget（如封面图）
  final String title; // 标题
  final String? subtitle; // 副标题
  final List<ActionSheetItem> items; // 菜单列表
  final bool showCloseButton; // 是否显示关闭按钮
  final VoidCallback? onCloseTap; // 点击关闭回调
  final Color backgroundColor; // 整体背景色
  final Color cardBackgroundColor; // 菜单卡片背景色

  const CustomActionSheet({
    Key? key,
    this.headerLeading,
    required this.title,
    this.subtitle,
    required this.items,
    this.showCloseButton = true,
    this.onCloseTap,
    this.backgroundColor = const Color(0xFFF0F0F0),
    this.cardBackgroundColor = Colors.white,
  }) : super(key: key);

  /// 静态快捷调用函数
  static Future<T?> show<T>({
    required BuildContext context,
    Widget? headerLeading,
    required String title,
    String? subtitle,
    required List<ActionSheetItem> items,
    bool showCloseButton = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CustomActionSheet(
        headerLeading: headerLeading,
        title: title,
        subtitle: subtitle,
        items: items,
        showCloseButton: showCloseButton,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destructiveColor = Theme.of(context).colorScheme.error;

    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: backgroundColor.withOpacity(0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 顶部 Header 卡片
          _buildHeaderCard(context),
          const SizedBox(height: 12),

          // 2. 下方菜单选项卡片
          Container(
            decoration: BoxDecoration(
              color: cardBackgroundColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: items.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                indent: 56,
                endIndent: 16,
                color: Colors.grey.withOpacity(0.12),
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                final effectiveIconColor =
                    item.iconColor ??
                    (item.isDestructive ? destructiveColor : Colors.black87);
                final effectiveTextColor =
                    item.textColor ??
                    (item.isDestructive ? destructiveColor : Colors.black87);

                return InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    if (item.onTap != null) item.onTap!();
                  },
                  borderRadius: BorderRadius.vertical(
                    top: index == 0 ? const Radius.circular(20) : Radius.zero,
                    bottom: index == items.length - 1
                        ? const Radius.circular(20)
                        : Radius.zero,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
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
                                  style: const TextStyle(
                                    color: Colors.grey,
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
          ),
        ],
      ),
    );
  }

  /// 构建顶部信息 Header
  Widget _buildHeaderCard(BuildContext context) {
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
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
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
                child: const Icon(Icons.close, size: 20, color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }
}
