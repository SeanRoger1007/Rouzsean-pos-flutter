import 'package:flutter/material.dart';

/// Colour palette carried over from the original layouts and drawables,
/// extended with the modern accent colours of the refreshed design system.
abstract final class AppColors {
  static const Color primaryBlue = Color(0xFF3F51B5);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color violet = Color(0xFF7C3AED);
  static const Color lightBlue = Color(0xFF33B5E5);
  static const Color lightBluePressed = Color(0xFF0099CC);
  static const Color cyan = Color(0xFF0EA5E9);
  static const Color green = Color(0xFF4CAF50);
  static const Color greenPressed = Color(0xFF669900);
  static const Color success = Color(0xFF16A34A);
  static const Color emerald = Color(0xFF10B981);
  static const Color red = Color(0xFFFF4444);
  static const Color redPressed = Color(0xFF992F2F);
  static const Color materialRed = Color(0xFFF44336);
  static const Color danger = Color(0xFFEF4444);
  static const Color rose = Color(0xFFF43F5E);
  static const Color yellow = Color(0xFFFFBB33);
  static const Color yellowPressed = Color(0xFFFF8800);
  static const Color amber = Color(0xFFF59E0B);
  static const Color purple = Color(0xFF6A3AB2);
  static const Color purplePressed = Color(0xFFA276EB);
  static const Color black = Color(0xFF171717);
  static const Color blackPressed = Color(0xFF343434);
  static const Color gold = Color(0xFFD4AF37);
  static const Color pink = Color(0xFFE91E63);

  static const Color darkBackground = Color(0xFF121212);
  static const Color darkCard = Color(0xFF1A1A1A);
  static const Color darkDivider = Color(0xFF333333);

  // Refreshed neutrals
  static const Color lightBg = Color(0xFFF3F5FB);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightField = Color(0xFFF1F5F9);
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate100 = Color(0xFFF1F5F9);

  static const Color darkBg = Color(0xFF0E1015);
  static const Color darkSurface = Color(0xFF181B22);
  static const Color darkField = Color(0xFF232733);
  static const Color darkBorder = Color(0xFF2A3040);
  static const Color darkText = Color(0xFFF1F5F9);
  static const Color darkMuted = Color(0xFF94A3B8);
  static const Color darkPrimary = Color(0xFFA5B4FC);

  static const Color textDark = Color(0xFF333333);
  static const Color textMuted = Color(0xFF666666);
  static const Color textLightGray = Color(0xFF999999);
  static const Color textHint = Color(0xFF888888);
  static const Color screenGray = Color(0xFFF5F5F5);
  static const Color divider = Color(0xFFCCCCCC);
  static const Color softDivider = Color(0xFFEEEEEE);
}

/// Shared gradients used by app bars, primary buttons and highlighted cards.
abstract final class AppGradients {
  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3F51B5), Color(0xFF6C4BD9)],
  );

  static const LinearGradient brandSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F46E5), Color(0xFF8B5CF6)],
  );

  static const LinearGradient green = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF16A34A), Color(0xFF22C55E)],
  );

  static const LinearGradient red = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFDC2626), Color(0xFFF43F5E)],
  );

  static const LinearGradient amber = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
  );

  static const LinearGradient blue = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
  );

  static const LinearGradient pink = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFDB2777), Color(0xFFF472B6)],
  );

  static const LinearGradient dark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
  );

  static const LinearGradient gold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFDE68A), Color(0xFFD4AF37)],
  );

  /// Picks the gradient that matches a legacy flat button colour.
  static LinearGradient forColor(Color color) {
    if (color == AppColors.green || color == AppColors.success) {
      return green;
    }
    if (color == AppColors.red ||
        color == AppColors.materialRed ||
        color == AppColors.danger) {
      return red;
    }
    if (color == AppColors.yellow || color == AppColors.amber) return amber;
    if (color == AppColors.lightBlue || color == AppColors.cyan) return blue;
    if (color == AppColors.pink) return pink;
    if (color == AppColors.purple || color == AppColors.violet) {
      return brandSoft;
    }
    if (color == AppColors.primaryBlue || color == AppColors.indigo) {
      return brand;
    }
    if (color == AppColors.black) return dark;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [color, Color.lerp(color, Colors.black, 0.18)!],
    );
  }
}

/// Theme-aware surface colours and decoration helpers.
class AppSurface {
  AppSurface.of(BuildContext context)
    : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? AppColors.darkBg : AppColors.lightBg;
  Color get card => isDark ? AppColors.darkSurface : AppColors.lightCard;
  Color get field => isDark ? AppColors.darkField : AppColors.lightField;
  Color get border => isDark ? AppColors.darkBorder : AppColors.lightBorder;
  Color get text => isDark ? AppColors.darkText : AppColors.slate900;
  Color get muted => isDark ? AppColors.darkMuted : AppColors.slate500;
  Color get faint => isDark ? const Color(0xFF64748B) : AppColors.slate400;
  Color get primary => isDark ? AppColors.darkPrimary : AppColors.primaryBlue;

  List<BoxShadow> get shadow => isDark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0F0F172A),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ];

  BoxDecoration cardDecoration({
    double radius = 18,
    Color? color,
    bool shadow = true,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: color ?? card,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? border),
      boxShadow: shadow ? this.shadow : const [],
    );
  }

  /// Soft tinted fill used behind icons, chips and secondary panels.
  Color tint(Color color, [double alpha = 0.12]) =>
      color.withValues(alpha: isDark ? alpha * 0.9 : alpha);

  InputDecoration inputDecoration({
    String? hint,
    String? label,
    IconData? icon,
    Widget? suffix,
    bool dense = false,
  }) {
    final radius = BorderRadius.circular(12);
    return InputDecoration(
      hintText: hint,
      labelText: label,
      hintStyle: TextStyle(color: faint, fontSize: 14),
      labelStyle: TextStyle(color: muted, fontSize: 14),
      prefixIcon: icon == null ? null : Icon(icon, size: 20, color: muted),
      suffixIcon: suffix,
      filled: true,
      fillColor: field,
      isDense: dense,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: dense ? 12 : 14,
      ),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: primary, width: 1.6),
      ),
    );
  }
}

/// Parses "#RRGGBB" (category colours are stored as strings in the DB).
Color parseHexColor(String? value, {Color fallback = const Color(0xFF888888)}) {
  if (value == null) return fallback;
  var hex = value.trim().replaceFirst('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

ThemeData buildLightTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primaryBlue,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.indigo,
        secondary: AppColors.violet,
        surface: AppColors.lightCard,
        onSurface: AppColors.slate900,
        error: AppColors.danger,
      );
  return _baseTheme(scheme, isDark: false);
}

ThemeData buildDarkTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primaryBlue,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.darkPrimary,
        secondary: const Color(0xFFC4B5FD),
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkText,
        error: const Color(0xFFF87171),
      );
  return _baseTheme(scheme, isDark: true);
}

ThemeData _baseTheme(ColorScheme scheme, {required bool isDark}) {
  final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
  final card = isDark ? AppColors.darkSurface : AppColors.lightCard;
  final text = isDark ? AppColors.darkText : AppColors.slate900;
  final muted = isDark ? AppColors.darkMuted : AppColors.slate500;
  final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
  final field = isDark ? AppColors.darkField : AppColors.lightField;
  final primary = isDark ? AppColors.darkPrimary : AppColors.indigo;

  final baseText = ThemeData(
    brightness: isDark ? Brightness.dark : Brightness.light,
  ).textTheme.apply(bodyColor: text, displayColor: text);

  return ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    dividerColor: border,
    splashFactory: InkRipple.splashFactory,
    textTheme: baseText.copyWith(
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      bodyMedium: TextStyle(fontSize: 14, color: text, height: 1.35),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.primaryBlue,
      foregroundColor: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      contentTextStyle: TextStyle(fontSize: 14.5, color: muted, height: 1.45),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: field,
      hintStyle: TextStyle(
        color: isDark ? const Color(0xFF64748B) : AppColors.slate400,
        fontSize: 14,
      ),
      labelStyle: TextStyle(color: muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        minimumSize: const Size(0, 44),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: BorderSide(color: border),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF2A3040) : AppColors.slate900,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      elevation: 6,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: muted, width: 1.6),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? primary : null,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF334155) : AppColors.slate900,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}
