import 'package:material_ui/material_ui.dart';

/// The member portal's look, so the app and the web feel like one product: square corners, a warm
/// off-white page, dark slate text, and the institution's own colour as the primary.
abstract final class AppColors {
  static const platformPrimary = Color(0xFF2563EB);
  static const background = Color(0xFFF8F6F1);
  static const surface = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF1E293B);
  static const muted = Color(0xFFF0EEE8);
  static const mutedForeground = Color(0xFF667085);
  static const border = Color(0x1F1E293B); // rgba(30, 41, 59, 0.12)
  static const destructive = Color(0xFFB94A48);
}

/// Parses `#RRGGBB` (or `RRGGBB`); null when missing or malformed.
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  final digits = hex.trim().replaceFirst('#', '');
  if (digits.length != 6) return null;
  final value = int.tryParse(digits, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

ThemeData buildAppTheme({String? primaryColorHex}) {
  final primary = parseHexColor(primaryColorHex) ?? AppColors.platformPrimary;
  final onPrimary = ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
      ? Colors.white
      : AppColors.foreground;

  final scheme = ColorScheme.fromSeed(seedColor: primary).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.foreground,
    onSurfaceVariant: AppColors.mutedForeground,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.background,
    surfaceContainer: AppColors.muted,
    outline: AppColors.border,
    outlineVariant: AppColors.border,
    error: AppColors.destructive,
  );

  const square = RoundedRectangleBorder();
  const borderSide = BorderSide(color: AppColors.border);

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = _tight(
    base.textTheme.apply(bodyColor: AppColors.foreground, displayColor: AppColors.foreground),
  );

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(side: borderSide),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: square,
        minimumSize: const Size.fromHeight(50),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: square,
        minimumSize: const Size.fromHeight(50),
        foregroundColor: AppColors.foreground,
        side: borderSide,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: square)),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: borderSide),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: borderSide),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorShape: square,
      indicatorColor: primary.withValues(alpha: 0.12),
      elevation: 0,
    ),
    listTileTheme: const ListTileThemeData(shape: square),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: square),
    dialogTheme: const DialogThemeData(shape: square),
    bottomSheetTheme: const BottomSheetThemeData(shape: square),
  );
}

/// Material's type scale adds letter-spacing (up to 0.5) that reads loose next to the web portal.
TextTheme _tight(TextTheme t) {
  TextStyle? z(TextStyle? s) => s?.copyWith(letterSpacing: 0);
  return t.copyWith(
    displayLarge: z(t.displayLarge),
    displayMedium: z(t.displayMedium),
    displaySmall: z(t.displaySmall),
    headlineLarge: z(t.headlineLarge),
    headlineMedium: z(t.headlineMedium),
    headlineSmall: z(t.headlineSmall),
    titleLarge: z(t.titleLarge),
    titleMedium: z(t.titleMedium),
    titleSmall: z(t.titleSmall),
    bodyLarge: z(t.bodyLarge),
    bodyMedium: z(t.bodyMedium),
    bodySmall: z(t.bodySmall),
    labelLarge: z(t.labelLarge),
    labelMedium: z(t.labelMedium),
    labelSmall: z(t.labelSmall),
  );
}
