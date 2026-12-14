import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The app's look. It shares the member portal's palette and typeface (warm ivory, dark slate text,
/// IBM Plex Sans, the institution's own colour as the primary) but not its shapes: a phone app
/// has soft rounded surfaces that sit on the page without borders, bottom sheets, large touch
/// targets and motion, where the web has flat square boxes.
abstract final class AppColors {
  static const platformPrimary = Color(0xFF2563EB);
  // Darker than the web's page so white surfaces stand out without borders.
  static const background = Color(0xFFF2F0EA);
  static const surface = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF1E293B);
  static const muted = Color(0xFFF0EEE8);
  static const mutedForeground = Color(0xFF667085);

  // Borders are the foreground at three strengths, so importance never needs a shadow.
  static const borderSubtle = Color(0x121E293B); // 7%
  static const border = Color(0x1F1E293B); // 12%
  static const borderEmphasis = Color(0x381E293B); // 22%

  // Status colours are fixed in every institution: a brand colour must never change what
  // "paid" or "overdue" looks like.
  static const destructive = Color(0xFFB94A48);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const warningForeground = Color(0xFF422006);
}

/// Spacing steps, so screens line up with each other.
abstract final class Gap {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// The horizontal margin of every screen.
  static const page = 20.0;
}

/// Corner radii: soft, but never pills.
abstract final class Corner {
  static const small = 8.0; // tags, skeletons, thumbnails
  static const control = 14.0; // buttons, fields
  static const card = 18.0; // panels
  static const sheet = 26.0; // dialogs and sheets
}

/// Figures that line up in columns (amounts, counts, dates).
const tabularFigures = [FontFeature.tabularFigures()];

/// Parses `#RRGGBB` (or `RRGGBB`); null when missing or malformed.
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  final digits = hex.trim().replaceFirst('#', '');
  if (digits.length != 6) return null;
  final value = int.tryParse(digits, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// Text on top of [color]: white on dark colours, slate on light ones.
Color foregroundOn(Color color) => ThemeData.estimateBrightnessForColor(color) == Brightness.dark
    ? Colors.white
    : AppColors.foreground;

const _font = 'IBMPlexSans';

TextTheme _textTheme() {
  TextStyle s(double size, FontWeight weight, {double height = 1.35, Color? color}) => TextStyle(
    fontFamily: _font,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: 0,
    color: color ?? AppColors.foreground,
  );

  return TextTheme(
    displaySmall: s(36, FontWeight.w700, height: 1.1),
    headlineMedium: s(30, FontWeight.w700, height: 1.15),
    headlineSmall: s(25, FontWeight.w700, height: 1.2),
    titleLarge: s(20, FontWeight.w700, height: 1.3),
    titleMedium: s(16, FontWeight.w600),
    titleSmall: s(14, FontWeight.w600),
    bodyLarge: s(16, FontWeight.w400, height: 1.5),
    bodyMedium: s(15, FontWeight.w400, height: 1.45),
    bodySmall: s(13, FontWeight.w400, color: AppColors.mutedForeground),
    labelLarge: s(15, FontWeight.w600, height: 1.2),
    labelMedium: s(13, FontWeight.w500, height: 1.2),
    labelSmall: s(12, FontWeight.w500, height: 1.2, color: AppColors.mutedForeground),
  );
}

ThemeData buildAppTheme({String? primaryColorHex}) {
  final primary = parseHexColor(primaryColorHex) ?? AppColors.platformPrimary;
  final onPrimary = foregroundOn(primary);

  final scheme = ColorScheme.fromSeed(seedColor: primary).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.foreground,
    onSurfaceVariant: AppColors.mutedForeground,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.background,
    surfaceContainer: AppColors.muted,
    surfaceContainerHigh: AppColors.muted,
    surfaceContainerHighest: AppColors.muted,
    outline: AppColors.borderEmphasis,
    outlineVariant: AppColors.border,
    error: AppColors.destructive,
  );

  final control = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.control));
  final card = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.card));
  const sheetTop = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(Corner.sheet)),
  );
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Corner.control),
    borderSide: BorderSide.none,
  );
  final ios = defaultTargetPlatform == TargetPlatform.iOS;
  final text = _textTheme();
  const buttonText = TextStyle(fontFamily: _font, fontSize: 15, fontWeight: FontWeight.w600);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: _font,
    textTheme: text,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      titleSpacing: Gap.page, // level with the page's content
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    // On iOS a tap darkens the row, as in Settings; there is no ripple.
    splashFactory: ios ? NoSplash.splashFactory : InkSparkle.splashFactory,
    highlightColor: ios ? AppColors.foreground.withValues(alpha: 0.06) : null,
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: card,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: control,
        minimumSize: const Size.fromHeight(54),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: control,
        minimumSize: const Size.fromHeight(54),
        foregroundColor: AppColors.foreground,
        backgroundColor: AppColors.surface,
        side: BorderSide.none,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: control, textStyle: buttonText),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: text.bodyLarge?.copyWith(color: AppColors.mutedForeground),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      disabledBorder: fieldBorder,
      errorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.destructive, width: 1.5),
      ),
      focusedErrorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.destructive, width: 1.5),
      ),
      focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: primary, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      // No pill behind the selected tab: its filled icon and bold label say enough.
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: _font,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? AppColors.foreground
              : AppColors.mutedForeground,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected) ? primary : AppColors.mutedForeground,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: control,
        side: BorderSide.none,
        backgroundColor: AppColors.surface,
        selectedBackgroundColor: AppColors.foreground,
        selectedForegroundColor: Colors.white,
        foregroundColor: AppColors.foreground,
        textStyle: const TextStyle(fontFamily: _font, fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.control)),
      backgroundColor: AppColors.surface,
      labelStyle: text.labelMedium,
      side: BorderSide.none,
    ),
    listTileTheme: ListTileThemeData(
      shape: const RoundedRectangleBorder(),
      titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: text.bodySmall,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: AppColors.muted,
      linearMinHeight: 6,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: control,
      elevation: 0,
      backgroundColor: AppColors.foreground,
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
    ),
    // Dialogs and sheets sit on a dimmed screen: the scrim separates them, not a shadow.
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.sheet)),
      elevation: 0,
      backgroundColor: AppColors.surface,
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: sheetTop,
      elevation: 0,
      modalElevation: 0,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
  );
}
