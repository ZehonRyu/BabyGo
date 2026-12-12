import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:babygo_front/theme/app_theme.dart';

/// 移动端友好的输入框。
///
/// 设计要点（针对手机使用）：
/// - 标签放在输入框**上方**，不在框内浮动，避免聚焦时文字跳到边框上；
/// - 单行最小高度 56，双击区足够大，不容易点不中；
/// - 整块区域就是一个输入框，没有嵌套的内缩小框；
/// - 字号 16，iOS / Android 上不会触发浏览器自动放大；
/// - 错误提示放在框体下方，不挤压输入文字。
class AppTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helperText;
  final IconData? prefixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final bool enabled;
  final bool autofocus;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final bool showClear;
  final bool required;

  /// 右侧自定义内容（例如「获取验证码」按钮）。传入后不再显示清空按钮。
  final Widget? suffix;

  /// 儿童模式下使用更圆润的样式。
  final bool kidStyle;
  final Color? accentColor;

  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helperText,
    this.prefixIcon,
    this.obscureText = false,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.textInputAction,
    this.focusNode,
    this.showClear = true,
    this.required = false,
    this.suffix,
    this.kidStyle = false,
    this.accentColor,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscure;
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _ownsController = false;
  bool _ownsFocusNode = false;

  Color get _accent => widget.accentColor ??
      (widget.kidStyle ? AppTokens.kidPrimary : AppTokens.primary);

  double get _radius => widget.kidStyle ? 18 : 14;

  @override
  void initState() {
    super.initState();
    _obscure = widget.obscureText;
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _controller = TextEditingController();
      _ownsController = true;
    }
    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
    } else {
      _focusNode = FocusNode();
      _ownsFocusNode = true;
    }
    _controller.addListener(_onText);
    _focusNode.addListener(_onFocus);
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onText);
    _focusNode.removeListener(_onFocus);
    if (_ownsController) _controller.dispose();
    if (_ownsFocusNode) _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;
    final focused = _focusNode.hasFocus;
    final multiline = !widget.obscureText && widget.maxLines > 1;

    Widget? suffix;
    if (widget.suffix != null) {
      suffix = widget.suffix;
    } else if (widget.obscureText) {
      suffix = IconButton(
        tooltip: _obscure ? '显示密码' : '隐藏密码',
        splashRadius: 22,
        icon: Icon(
          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 21,
          color: AppTokens.textSecondary,
        ),
        onPressed: () => setState(() => _obscure = !_obscure),
      );
    } else if (widget.showClear &&
        hasText &&
        widget.enabled &&
        !multiline) {
      suffix = IconButton(
        tooltip: '清空',
        splashRadius: 22,
        icon: const Icon(Icons.cancel,
            size: 19, color: Color(0xFFBDBDBD)),
        onPressed: () {
          _controller.clear();
          widget.onChanged?.call('');
        },
      );
    }

    final borderColor = widget.errorText != null
        ? AppTokens.danger
        : focused
            ? _accent
            : const Color(0xFFE2E5EF);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Row(
            children: [
              Text(
                widget.label!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTokens.textPrimary,
                ),
              ),
              if (widget.required)
                const Text(
                  ' *',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTokens.danger,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        AnimatedContainer(
          duration: AppTokens.durationFast,
          constraints: BoxConstraints(minHeight: multiline ? 112 : 56),
          decoration: BoxDecoration(
            color: widget.enabled ? const Color(0xFFF7F8FC) : const Color(0xFFF1F2F6),
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(
              color: borderColor,
              width: focused || widget.errorText != null ? 1.8 : 1.2,
            ),
          ),
          padding: EdgeInsets.only(
            left: widget.prefixIcon != null ? 12 : 16,
            right: suffix != null ? 6 : 16,
            top: multiline ? 12 : 0,
            bottom: multiline ? 12 : 0,
          ),
          child: Row(
            crossAxisAlignment:
                multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.prefixIcon != null) ...[
                Padding(
                  padding: EdgeInsets.only(top: multiline ? 3 : 0),
                  child: Icon(
                    widget.prefixIcon,
                    size: 21,
                    color: focused ? _accent : AppTokens.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  obscureText: _obscure,
                  keyboardType: widget.keyboardType,
                  maxLines: widget.obscureText ? 1 : widget.maxLines,
                  minLines: multiline
                      ? (widget.maxLines < 4 ? widget.maxLines : 4)
                      : 1,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  inputFormatters: [
                    ...?widget.inputFormatters,
                    if (widget.maxLength != null)
                      LengthLimitingTextInputFormatter(widget.maxLength),
                  ],
                  textInputAction: widget.textInputAction ??
                      (multiline
                          ? TextInputAction.newline
                          : TextInputAction.next),
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  // 点击输入框以外的地方收起键盘（不再靠外层全屏 GestureDetector，
                  // 那样会让点输入框时先失焦再聚焦，键盘像弹了两次）。
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                  cursorColor: _accent,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.35,
                    color: widget.enabled
                        ? AppTokens.textPrimary
                        : AppTokens.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: const TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: Color(0xFFA2A6B8),
                      fontWeight: FontWeight.w400,
                    ),
                    // 外层的圆角容器已经承担了边框和背景，
                    // 这里必须显式清空，否则会继承主题在框内再画一层边框。
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                  ),
                ),
              ),
              if (suffix != null) suffix,
            ],
          ),
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.error_outline, size: 14, color: AppTokens.danger),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.errorText!,
                  style: const TextStyle(fontSize: 12.5, color: AppTokens.danger),
                ),
              ),
            ],
          ),
        ] else if (widget.helperText != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.helperText!,
            style: const TextStyle(fontSize: 12.5, color: AppTokens.textSecondary),
          ),
        ],
        if (widget.maxLength != null) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_controller.text.characters.length}/${widget.maxLength}',
              style: const TextStyle(fontSize: 12, color: Color(0xFFA2A6B8)),
            ),
          ),
        ],
      ],
    );
  }
}
