import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Asset paths shared across the UI.
abstract final class AppAssets {
  static const String logo = 'assets/images/logo.png';
  static const String backgroundLogo = 'assets/images/bg_logo.jpg';
}

/// Floating toast (Flutter counterpart of Android's Toast).
void showToast(BuildContext context, String message, {bool long = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: Duration(seconds: long ? 4 : 2),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Rounded gradient button used across the app.
class PosButton extends StatelessWidget {
  const PosButton({
    super.key,
    required this.label,
    required this.color,
    this.onPressed,
    this.textStyle,
    this.height,
    this.width,
    this.radius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.icon,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final TextStyle? textStyle;
  final double? height;
  final double? width;
  final double radius;
  final EdgeInsetsGeometry padding;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(radius);
    final style = const TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.w700,
    ).merge(textStyle).copyWith(color: enabled ? Colors.white : Colors.white70);

    return SizedBox(
      height: height,
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled ? AppGradients.forColor(color) : null,
          color: enabled ? null : color.withValues(alpha: 0.45),
          borderRadius: borderRadius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: isDark ? 0.35 : 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: borderRadius,
            onTap: onPressed,
            child: Padding(
              padding: padding,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 18, color: style.color),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// App logo inside a softly rounded tile.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 36, this.radius = 10});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        AppAssets.logo,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

/// Gradient action bar used by every main screen: menu/back icon, app logo, title.
class PosAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PosAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon = Icons.menu_rounded,
    this.onLeadingTap,
    this.actions = const [],
    this.backgroundColor = AppColors.primaryBlue,
    this.showLogo = true,
  });

  final String title;
  final String? subtitle;
  final IconData leadingIcon;
  final VoidCallback? onLeadingTap;
  final List<Widget> actions;
  final Color backgroundColor;
  final bool showLogo;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final gradient = backgroundColor == AppColors.primaryBlue
        ? AppGradients.brand
        : AppGradients.forColor(backgroundColor);
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: const [
          BoxShadow(
            color: Color(0x331E1B4B),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(leadingIcon, color: Colors.white),
                onPressed:
                    onLeadingTap ?? () => Navigator.of(context).maybePop(),
                tooltip: showLogo ? 'Menu' : 'Back',
              ),
              if (showLogo) ...[
                Container(
                  width: 38,
                  height: 38,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const AppLogo(size: 30, radius: 8),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              ...actions,
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// Title bar used by secondary screens (same gradient as [PosAppBar]).
class PosBackBar extends StatelessWidget implements PreferredSizeWidget {
  const PosBackBar({
    super.key,
    required this.title,
    this.backgroundColor = AppColors.primaryBlue,
    this.actions = const [],
    this.onBack,
  });

  final String title;
  final Color backgroundColor;
  final List<Widget> actions;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(58);

  @override
  Widget build(BuildContext context) {
    final gradient = backgroundColor == AppColors.primaryBlue
        ? AppGradients.brand
        : AppGradients.forColor(backgroundColor);
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: const [
          BoxShadow(
            color: Color(0x331E1B4B),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                tooltip: 'Back',
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              ...actions,
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded surface card that follows the light / dark theme.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = 18,
    this.color,
    this.gradient,
    this.borderColor,
    this.shadow = true,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final Color? borderColor;
  final bool shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final borderRadius = BorderRadius.circular(radius);
    final decoration = BoxDecoration(
      color: gradient == null ? (color ?? surface.card) : null,
      gradient: gradient,
      borderRadius: borderRadius,
      border: Border.all(
        color: gradient != null
            ? Colors.white.withValues(alpha: 0.14)
            : (borderColor ?? surface.border),
      ),
      boxShadow: shadow
          ? (gradient != null
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : surface.shadow)
          : null,
    );
    if (onTap == null) {
      return Container(
        margin: margin,
        decoration: decoration,
        padding: padding,
        child: child,
      );
    }
    return Container(
      margin: margin,
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Tinted (or gradient) rounded icon tile used in headers and list rows.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    this.icon,
    this.emoji,
    required this.color,
    this.size = 44,
    this.radius = 14,
    this.gradient = false,
  });

  final IconData? icon;
  final String? emoji;
  final Color color;
  final double size;
  final double radius;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final child = emoji != null
        ? Text(emoji!, style: TextStyle(fontSize: size * 0.45))
        : Icon(icon, size: size * 0.5, color: gradient ? Colors.white : color);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: gradient ? null : surface.tint(color, 0.14),
        gradient: gradient ? AppGradients.forColor(color) : null,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// Small rounded label ("pill") with optional icon.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.fontSize = 11,
    this.filled = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final double fontSize;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final fg = filled
        ? Colors.white
        : (surface.isDark ? _lighten(color) : color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? null : surface.tint(color, 0.13),
        gradient: filled ? AppGradients.forColor(color) : null,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Color _lighten(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness(math.min(0.72, hsl.lightness + 0.25)).toColor();
  }
}

class PosSegment<T> {
  const PosSegment(this.value, this.label, {this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Modern segmented control (used for periods, expense/income tabs, ...).
class PosSegmented<T> extends StatelessWidget {
  const PosSegmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.height = 40,
    this.color = AppColors.indigo,
    this.gradient,
    this.trackColor,
    this.unselectedColor,
    this.fontSize = 12,
    this.elevated = true,
    this.borderColor,
  });

  final List<PosSegment<T>> items;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;
  final Color color;
  final Gradient? gradient;
  final Color? trackColor;
  final Color? unselectedColor;
  final double fontSize;
  final bool elevated;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final selectedGradient = gradient ?? AppGradients.forColor(color);
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: trackColor ?? surface.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor ?? surface.border),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(item.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: item.value == value ? selectedGradient : null,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: item.value == value && elevated
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.icon != null) ...[
                        Icon(
                          item.icon,
                          size: fontSize + 4,
                          color: item.value == value
                              ? Colors.white
                              : (unselectedColor ?? surface.muted),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: item.value == value
                                ? Colors.white
                                : (unselectedColor ?? surface.muted),
                            fontSize: fontSize,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Dashed rounded border (used for "add" tiles).
class DashedRRectPainter extends CustomPainter {
  DashedRRectPainter({
    required this.color,
    this.radius = 16,
    this.strokeWidth = 1.6,
    this.dash = 6,
    this.gap = 4,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final metrics = path.computeMetrics();
    for (final PathMetric metric in metrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Section label used by the income / expense report tables.
class ReportSectionLabel extends StatelessWidget {
  const ReportSectionLabel(
    this.text, {
    super.key,
    required this.color,
    required this.background,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.all(8),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Table column header used by the income / expense report tables.
class ReportColumnHeader extends StatelessWidget {
  const ReportColumnHeader({
    super.key,
    required this.cells,
    required this.background,
    required this.textColor,
  });

  /// (weight, label, alignment)
  final List<(double, String, TextAlign)> cells;
  final Color background;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        children: [
          for (final cell in cells)
            Expanded(
              flex: (cell.$1 * 100).round(),
              child: Text(
                cell.$2,
                textAlign: cell.$3,
                style: TextStyle(
                  color: textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
