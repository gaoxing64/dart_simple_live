import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

class NoneBorderCircularTextField extends StatelessWidget {
  final TextEditingController editingController;
  final String? hintText;
  final String? helperText;
  final String? labelText;
  final String? errorText;
  final Widget? prefixIcon;
  final bool obscureText;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final TextAlign textAlign;
  final Widget? trailing;
  final TextInputType? inputType;
  final int? maxLines;
  final bool autoFocus;
  final FocusNode? focusNode;
  final bool? enable;
  final bool readOnly;
  final bool needPadding;

  const NoneBorderCircularTextField({
    super.key,
    required this.editingController,
    this.hintText,
    this.helperText,
    this.labelText,
    this.errorText,
    this.prefixIcon,
    this.textAlign = TextAlign.start,
    this.obscureText = false,
    this.maxLines = 1,
    this.onEditingComplete,
    this.trailing,
    this.autoFocus = false,
    this.focusNode,
    this.inputType,
    this.onChanged,
    this.onTap,
    this.enable,
    this.readOnly = false,
    this.needPadding = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final field = TextField(
      enabled: enable,
      readOnly: readOnly,
      decoration: InputDecoration(
        prefixIcon: prefixIcon,
        hintText: hintText,
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        suffix: trailing,
        errorText: errorText,
        errorMaxLines: 3,
        border: const AppInputBorder(
          borderSide: BorderSide.none,
          borderRadius: AppRadius.sm,
        ),
        enabledBorder: const AppInputBorder(
          borderSide: BorderSide.none,
          borderRadius: AppRadius.sm,
        ),
        focusedBorder: AppInputBorder(
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
          borderRadius: AppRadius.sm,
        ),
      ),
      textAlign: textAlign,
      autofocus: autoFocus,
      keyboardType: inputType,
      maxLines: maxLines,
      controller: editingController,
      obscureText: obscureText,
      onEditingComplete: onEditingComplete,
      onChanged: onChanged,
      onTap: onTap,
      focusNode: focusNode,
    );

    Widget result = field;
    if (labelText != null && labelText!.isNotEmpty) {
      result = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              labelText!,
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
          result,
        ],
      );
    }
    if (helperText != null && helperText!.isNotEmpty) {
      result = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          result,
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(
              helperText!,
              maxLines: 3,
              style: AppTextStyle.caption2.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      );
    }

    if (needPadding) {
      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 10),
        child: result,
      );
    }
    return result;
  }
}
