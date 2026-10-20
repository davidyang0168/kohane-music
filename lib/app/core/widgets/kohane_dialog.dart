import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

///纯粹的对话框视觉容器
class KohaneDialog extends StatelessWidget {
  final IconData topIcon;
  final List<Color>? iconGradientColors;
  final String title;
  final String? subtitle;
  final Widget? body;
  final String confirmText;
  final String cancelText;
  final Color? confirmButtonColor;
  final bool isDestructive;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  /// 次要的描边操作按钮文案。
  ///
  /// 非空时在主确认按钮上方额外显示一个描边按钮，
  /// 用于需要"两个并列操作"的场景（如：仅停止扫描 / 同时移除）。
  final String? secondaryText;

  /// 次要描边操作按钮的回调。
  final VoidCallback? onSecondary;

  /// 是否显示主确认按钮（进度弹窗可仅保留取消）。
  final bool showConfirmButton;

  /// 是否显示底部取消文字按钮。
  final bool showCancelButton;

  const KohaneDialog({
    Key? key,
    required this.topIcon,
    this.iconGradientColors,
    required this.title,
    this.subtitle,
    this.body,
    this.confirmText = '确定',
    this.cancelText = '取消',
    this.confirmButtonColor,
    this.isDestructive = false,
    this.onConfirm,
    this.onCancel,
    this.secondaryText,
    this.onSecondary,
    this.showConfirmButton = true,
    this.showCancelButton = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // 键盘遮挡兜底处理：
    // 正常情况下 DialogRoute 会依据 MediaQuery 的 viewInsets
    // 自动把弹窗推离键盘；
    // 但某些场景（如 ScreenUtilInit 重建 MediaQuery）viewInsets
    // 可能丢失，导致弹窗停在原位被系统键盘盖住、按钮无法点击。
    // 这里直接读取 FlutterView 层的原始 viewInsets，
    // 只补齐 MediaQuery 缺失的部分，
    // 避免与路由层的自动上移叠加（不会把弹窗推得过高）。
    final mediaQueryBottom = MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0;
    final view = View.of(context);
    final rawBottom = view.viewInsets.bottom / view.devicePixelRatio;
    final extraBottom = rawBottom > mediaQueryBottom
        ? rawBottom - mediaQueryBottom
        : 0.0;

    // 根据主题或危险状态智能决定默认颜色
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final destructiveColor = theme.colorScheme.error;

    final activeColor =
        confirmButtonColor ?? (isDestructive ? destructiveColor : primaryColor);

    final effectiveGradient =
        iconGradientColors ?? [activeColor.withOpacity(0.85), activeColor];

    return Dialog(
      backgroundColor: theme.dialogBackgroundColor,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 100),
        padding: EdgeInsets.only(bottom: extraBottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. 顶部图标卡片
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: effectiveGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: activeColor.withOpacity(0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(topIcon, color: Colors.white, size: 30),
                ),

                const SizedBox(height: 16),

                // 2. 标题
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                // 3. 副标题
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color:
                          theme.textTheme.bodyMedium?.color?.withOpacity(0.6) ??
                          Colors.grey,
                    ),
                  ),
                ],

                // 4. 自定义内容区
                if (body != null) ...[const SizedBox(height: 18), body!],

                const SizedBox(height: 24),

                // 5. 次要描边操作按钮（可选）
                if (secondaryText != null) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: activeColor,
                        side: BorderSide(color: activeColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      onPressed: onSecondary,
                      child: Text(
                        secondaryText!,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // 6. 主确认按钮
                if (showConfirmButton) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: activeColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      onPressed: onConfirm,
                      child: Text(
                        confirmText,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (showCancelButton) const SizedBox(height: 4),
                ],

                // 7. 次要取消按钮
                if (showCancelButton)
                  TextButton(
                    onPressed: onCancel ?? () => Navigator.pop(context, false),
                    child: Text(
                      cancelText,
                      style: TextStyle(
                        color: theme.textTheme.bodyMedium?.color
                                ?.withOpacity(0.5) ??
                            Colors.grey,
                        fontSize: 14,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

///通用操作/危险确认弹窗
class KohaneConfirmDialog {
  static Future<bool> show({
    required BuildContext context,
    required String title,
    String? subtitle,
    IconData topIcon = Icons.warning_amber_rounded,
    String confirmText = '确认',
    String cancelText = '取消',
    bool isDestructive = false,
    List<Color>? iconGradientColors,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => KohaneDialog(
        topIcon: topIcon,
        title: title,
        subtitle: subtitle,
        confirmText: confirmText,
        cancelText: cancelText,
        isDestructive: isDestructive,
        iconGradientColors: iconGradientColors,
        onConfirm: () {
          // 先释放输入焦点再关闭弹窗，
          // 避免路由弹出时键盘/焦点竞争导致异常
          FocusManager.instance.primaryFocus?.unfocus();
          // 确认必须返回 true，否则调用方拿不到确认结果
          Navigator.pop(context, true);
        },
      ),
    );
    return result ?? false;
  }
}

///通用基础输入弹窗
class KohaneInputDialog {
  static Future<String?> show({
    required BuildContext context,
    required String title,
    String? subtitle,
    String? initialValue,
    String hintText = '请输入内容',
    IconData topIcon = Icons.edit_outlined,
    String confirmText = '保存',
    String cancelText = '取消',
    int maxLines = 1,
    int? maxLength,
  }) {
    final controller = TextEditingController(text: initialValue);

    return showDialog<String>(
      context: context,
      builder: (context) => KohaneDialog(
        topIcon: topIcon,
        title: title,
        subtitle: subtitle,
        confirmText: confirmText,
        cancelText: cancelText,
        onConfirm: () {
          // 先释放输入焦点再关闭弹窗，
          // 避免路由弹出时键盘/焦点竞争导致异常
          FocusManager.instance.primaryFocus?.unfocus();

          final text = controller.text.trim();
          Navigator.pop(context, text.isEmpty ? null : text);
        },
        onCancel: () {
          // 取消同样先释放焦点
          FocusManager.instance.primaryFocus?.unfocus();
          // 取消必须返回 null，绝不能返回 false：
          // 本弹窗泛型是 String，pop(false) 会在路由内部
          // 抛类型异常并把 Navigator 永久锁定
          Navigator.pop(context);
        },
        body: TextField(
          controller: controller,
          maxLines: maxLines,
          maxLength: maxLength,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(color: context.appColors.secondaryText, fontSize: 14),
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
    );
  }
}

/// 单按钮 / 双按钮信息提示（替代系统 [AlertDialog]）。
class KohaneAlertDialog {
  /// 仅确认（如「知道了」）。
  static Future<void> showInfo({
    required BuildContext context,
    required String title,
    String? message,
    IconData topIcon = Icons.info_outline_rounded,
    String confirmText = '知道了',
    bool barrierDismissible = true,
    List<Color>? iconGradientColors,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => KohaneDialog(
        topIcon: topIcon,
        title: title,
        subtitle: message,
        confirmText: confirmText,
        showCancelButton: false,
        iconGradientColors: iconGradientColors,
        onConfirm: () {
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.pop(ctx);
        },
      ),
    );
  }

  /// 确认 / 取消，返回是否确认（与 [KohaneConfirmDialog] 一致，可指定图标）。
  static Future<bool> show({
    required BuildContext context,
    required String title,
    String? message,
    IconData topIcon = Icons.help_outline_rounded,
    String confirmText = '确定',
    String cancelText = '取消',
    bool isDestructive = false,
    bool barrierDismissible = true,
    List<Color>? iconGradientColors,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) => KohaneDialog(
        topIcon: topIcon,
        title: title,
        subtitle: message,
        confirmText: confirmText,
        cancelText: cancelText,
        isDestructive: isDestructive,
        iconGradientColors: iconGradientColors,
        onConfirm: () {
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.pop(ctx, true);
        },
        onCancel: () {
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.pop(ctx, false);
        },
      ),
    );
    return result ?? false;
  }
}
