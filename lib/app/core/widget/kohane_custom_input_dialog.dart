import 'package:flutter/material.dart';

/// 通用生产级输入/新建对话框组件
class CustomInputDialog extends StatefulWidget {
  final IconData topIcon;
  final Gradient? iconGradient;
  final String title;
  final String? subtitle;

  /// 主输入框。
  final String inputHint;

  /// 主输入框初始值。
  final String? initialValue;

  /// 是否显示描述输入框。
  final bool showDescriptionField;

  /// 描述输入框提示。
  final String descriptionHint;

  /// 描述输入框初始值。
  final String? initialDescription;

  /// 是否显示封面选择框。
  final bool showCoverPicker;

  final String? coverHint;
  final VoidCallback? onCoverTap;
  final Widget? coverPreview;

  final String? infoText;
  final String? actionLinkText;
  final VoidCallback? onActionLinkTap;

  final String confirmText;
  final String cancelText;

  /// 原来的确认回调。
  ///
  /// 只返回主输入框内容。
  final Function(String title)? onConfirm;

  /// 带描述的确认回调。
  ///
  /// 用于新建/编辑歌单。
  final Function(String title, String description)? onConfirmWithDescription;

  const CustomInputDialog({
    Key? key,
    this.topIcon = Icons.playlist_add_rounded,
    this.iconGradient,
    required this.title,
    this.subtitle,
    this.inputHint = '请输入内容',
    this.initialValue,
    this.showDescriptionField = false,
    this.descriptionHint = '请输入描述（可选）',
    this.initialDescription,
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
    this.onConfirmWithDescription,
  }) : super(key: key);

  static Future<T?> show<T>({
    required BuildContext context,
    IconData topIcon = Icons.playlist_add_rounded,
    Gradient? iconGradient,
    required String title,
    String? subtitle,
    String inputHint = '请输入内容',
    String? initialValue,
    bool showDescriptionField = false,
    String descriptionHint = '请输入描述（可选）',
    String? initialDescription,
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
    Function(String title, String description)? onConfirmWithDescription,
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
        showDescriptionField: showDescriptionField,
        descriptionHint: descriptionHint,
        initialDescription: initialDescription,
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
        onConfirmWithDescription: onConfirmWithDescription,
      ),
    );
  }

  @override
  State<CustomInputDialog> createState() => _CustomInputDialogState();
}

class _CustomInputDialogState extends State<CustomInputDialog> {
  late TextEditingController _controller;
  late TextEditingController _descriptionController;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.initialValue);

    _descriptionController = TextEditingController(
      text: widget.initialDescription,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _descriptionController.dispose();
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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

              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),

              if (widget.subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  widget.subtitle!,
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],

              const SizedBox(height: 20),

              _buildInput(controller: _controller, hintText: widget.inputHint),

              if (widget.showDescriptionField) ...[
                const SizedBox(height: 12),
                _buildInput(
                  controller: _descriptionController,
                  hintText: widget.descriptionHint,
                  maxLines: 3,
                ),
              ],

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

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF8A8A),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: () {
                    final text = _controller.text.trim();
                    final description = _descriptionController.text.trim();

                    Navigator.pop(context);

                    if (widget.onConfirmWithDescription != null) {
                      widget.onConfirmWithDescription!(text, description);
                      return;
                    }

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
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String hintText,
    int maxLines = 1,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2F6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: controller,
        autofocus: controller == _controller,
        maxLines: maxLines,
        maxLength: maxLines > 1 ? 100 : 50,
        style: const TextStyle(fontSize: 15, color: Color(0xFF2D3436)),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(color: Color(0xFFA4B0BE), fontSize: 14),
          border: InputBorder.none,
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}
