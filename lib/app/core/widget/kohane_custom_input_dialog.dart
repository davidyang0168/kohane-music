import 'package:flutter/material.dart';

/// 通用生产级输入/新建对话框组件
class CustomInputDialog extends StatefulWidget {
  final IconData topIcon; // 顶部图标
  final Gradient? iconGradient; // 顶部图标背景渐变
  final String title; // 标题
  final String? subtitle; // 副标题
  final String inputHint; // 输入框占位符
  final String? initialValue; // 初始输入值
  final bool showCoverPicker; // 是否显示封面选择框
  final String? coverHint; // 封面选择框提示文字
  final VoidCallback? onCoverTap; // 点击封面选择回调
  final Widget? coverPreview; // 已选封面的预览 Widget
  final String? infoText; // 底部提示文字（如：注册用户封面仅本机显示）
  final String? actionLinkText; // 底部提示右侧链接文字（如：开通赞助）
  final VoidCallback? onActionLinkTap; // 链接点击回调
  final String confirmText; // 确认按钮文字
  final String cancelText; // 取消按钮文字
  final Function(String title)? onConfirm; // 点击确认，返回输入的文本

  const CustomInputDialog({
    Key? key,
    this.topIcon = Icons.playlist_add_rounded,
    this.iconGradient,
    required this.title,
    this.subtitle,
    this.inputHint = '请输入内容',
    this.initialValue,
    this.showCoverPicker = false,
    this.coverHint = '选择封面（可选）',
    this.onCoverTap,
    this.coverPreview,
    this.infoText,
    this.actionLinkText,
    this.onActionLinkTap,
    this.confirmText = '创建',
    this.cancelText = '取消',
    this.onConfirm,
  }) : super(key: key);

  /// 静态快捷调用函数
  static Future<T?> show<T>({
    required BuildContext context,
    IconData topIcon = Icons.playlist_add_rounded,
    Gradient? iconGradient,
    required String title,
    String? subtitle,
    String inputHint = '请输入内容',
    String? initialValue,
    bool showCoverPicker = false,
    String? coverHint = '选择封面（可选）',
    VoidCallback? onCoverTap,
    Widget? coverPreview,
    String? infoText,
    String? actionLinkText,
    VoidCallback? onActionLinkTap,
    String confirmText = '创建',
    String cancelText = '取消',
    Function(String title)? onConfirm,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: true,
      builder: (context) => CustomInputDialog(
        topIcon: topIcon,
        iconGradient: iconGradient,
        title: title,
        subtitle: subtitle,
        inputHint: inputHint,
        initialValue: initialValue,
        showCoverPicker: showCoverPicker,
        coverHint: coverHint,
        onCoverTap: onCoverTap,
        coverPreview: coverPreview,
        infoText: infoText,
        actionLinkText: actionLinkText,
        onActionLinkTap: onActionLinkTap,
        confirmText: confirmText,
        cancelText: cancelText,
        onConfirm: onConfirm,
      ),
    );
  }

  @override
  State<CustomInputDialog> createState() => _CustomInputDialogState();
}

class _CustomInputDialogState extends State<CustomInputDialog> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveIconGradient =
        widget.iconGradient ??
        const LinearGradient(
          colors: [Color(0xFFFF5252), Color(0xFFFF7A7A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );

    return Dialog(
      backgroundColor: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. 顶部圆角红底图标
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: effectiveIconGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF5252).withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(widget.topIcon, color: Colors.white, size: 32),
            ),
            const SizedBox(height: 16),

            // 2. 主标题
            Text(
              widget.title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2D3436),
              ),
            ),

            // 3. 副标题
            if (widget.subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.subtitle!,
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
            ],
            const SizedBox(height: 20),

            // 4. 输入框（圆角浅灰背景）
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F2F6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                style: const TextStyle(fontSize: 15, color: Color(0xFF2D3436)),
                decoration: InputDecoration(
                  hintText: widget.inputHint,
                  hintStyle: const TextStyle(
                    color: Color(0xFFA4B0BE),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
            ),

            // 5. 封面选择区域（可选）
            if (widget.showCoverPicker) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: widget.onCoverTap,
                child: Container(
                  height: 90,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F2F6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child:
                      widget.coverPreview ??
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.add_photo_alternate_rounded,
                            color: Colors.grey,
                            size: 28,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.coverHint ?? '选择封面（可选）',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                ),
              ),
            ],

            // 6. 底部说明与链接区域
            if (widget.infoText != null || widget.actionLinkText != null) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.infoText != null)
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 14,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.infoText!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (widget.actionLinkText != null)
                    GestureDetector(
                      onTap: widget.onActionLinkTap,
                      child: Text(
                        widget.actionLinkText!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFF5252),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // 7. 确认按钮（粉红/主配色）
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF8A8A), // 浅红/粉色调
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                onPressed: () {
                  final text = _controller.text.trim();
                  Navigator.pop(context);
                  if (widget.onConfirm != null) {
                    widget.onConfirm!(text);
                  }
                },
                child: Text(
                  widget.confirmText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // 8. 取消按钮
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                widget.cancelText,
                style: const TextStyle(color: Colors.grey, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
