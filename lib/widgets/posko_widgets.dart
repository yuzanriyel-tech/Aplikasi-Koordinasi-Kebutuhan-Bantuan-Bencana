import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

class PoskoLogo extends StatelessWidget {
  const PoskoLogo({
    super.key,
    this.size = 112,
    this.showName = true,
    this.inBadge = true,
  });

  final double size;
  final bool showName;
  final bool inBadge;

  @override
  Widget build(BuildContext context) {
    final imgSize = inBadge ? size * 0.76 : size;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/images/logo.png',
        width: imgSize,
        height: imgSize,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            _LogoFallback(size: imgSize),
      ),
    );

    if (!inBadge) return image;

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44F26A0D),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: image,
    );
  }
}

class _LogoFallback extends StatelessWidget {
  const _LogoFallback({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Icon(
        Icons.inventory_2_rounded,
        size: size * 0.65,
        color: AppColors.primary,
      ),
    );
  }
}

class PoskoFieldLabel extends StatelessWidget {
  const PoskoFieldLabel(this.label, {super.key, this.optional = false});
  final String label;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: label,
        style: AppTextStyles.fieldLabel,
        children: [
          if (optional)
            const TextSpan(
              text: ' (opsional)',
              style: TextStyle(
                color: AppColors.optional,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }
}

InputDecoration poskoInputDecoration({
  String? hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppDimens.fieldRadius),
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    hintText: hintText,
    hintStyle: AppTextStyles.hint,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: AppColors.surface,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    constraints: const BoxConstraints(minHeight: AppDimens.fieldHeight),
    border: border(AppColors.border),
    enabledBorder: border(AppColors.border),
    focusedBorder: border(AppColors.primary, 1.5),
    errorBorder: border(AppColors.danger),
    focusedErrorBorder: border(AppColors.danger, 1.5),
    errorStyle: const TextStyle(
      color: AppColors.danger,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
  );
}

class PoskoTextField extends StatelessWidget {
  const PoskoTextField({
    required this.controller,
    required this.label,
    super.key,
    this.hintText,
    this.optional = false,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.textInputAction,
    this.prefixIcon,
  });

  final TextEditingController controller;
  final String label;
  final String? hintText;
  final bool optional;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final TextInputAction? textInputAction;
  final Widget? prefixIcon;

  @override
  Widget build(BuildContext context) {
    final lines = obscureText ? 1 : maxLines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PoskoFieldLabel(label, optional: optional),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          onChanged: onChanged,
          minLines: lines,
          maxLines: lines,
          textInputAction: textInputAction,
          style: AppTextStyles.input,
          decoration: poskoInputDecoration(
            hintText: hintText,
            prefixIcon: prefixIcon,
          ),
        ),
      ],
    );
  }
}

class PoskoPrimaryButton extends StatelessWidget {
  const PoskoPrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: AppDimens.buttonHeight,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.45),
          foregroundColor: AppColors.surface,
          disabledForegroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.buttonRadius),
          ),
          elevation: 0,
        ),
        child: Text(label, style: AppTextStyles.button),
      ),
    );
  }
}

class PoskoOutlinedButton extends StatelessWidget {
  const PoskoOutlinedButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.isDanger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final color = isDanger ? AppColors.danger : AppColors.primary;
    return SizedBox(
      width: double.infinity,
      height: AppDimens.buttonHeight,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: color,
          side: BorderSide(color: color),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDimens.buttonRadius),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.button.copyWith(color: color),
        ),
      ),
    );
  }
}

/// Banner bergaya prototipe (.bn / .bn.t)
class PoskoBanner extends StatelessWidget {
  const PoskoBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.tinted = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool tinted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = tinted ? AppColors.primaryTint : AppColors.primary;
    final fg = tinted ? AppColors.primaryDark : AppColors.surface;
    final subFg = tinted
        ? AppColors.primaryDark.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.9);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppDimens.panelRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.panelRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Icon(icon, size: 28, color: fg),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: subFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol aksi bulat (.ab pada prototipe)
class PoskoActionCircle extends StatelessWidget {
  const PoskoActionCircle({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.isDanger = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final button = InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDanger ? AppColors.dangerTint : AppColors.primaryTint,
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 19,
          color: isDanger ? AppColors.danger : AppColors.primary,
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        final style = connectionStyle(AppState.instance.mode);
        // Label status saja (tanpa aksi): status dideteksi otomatis (FR-16).
        return Semantics(
          label: 'Status koneksi',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(style.icon, size: 17, color: style.foreground),
                const SizedBox(width: 6),
                Text(
                  style.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: style.foreground,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

({Color background, Color foreground, IconData icon, String label})
    connectionStyle(ConnectionMode mode) {
  switch (mode) {
    case ConnectionMode.online:
      return (
        background: AppColors.onlineBg,
        foreground: AppColors.onlineFg,
        icon: Icons.wifi_rounded,
        label: 'Online',
      );
    case ConnectionMode.offline:
      return (
        background: AppColors.offlineBg,
        foreground: AppColors.offlineFg,
        icon: Icons.wifi_off_rounded,
        label: 'Offline',
      );
    case ConnectionMode.waitingSync:
      return (
        background: AppColors.waitingBg,
        foreground: AppColors.waitingFg,
        icon: Icons.sync_rounded,
        label: 'Menunggu sinkronisasi',
      );
  }
}
