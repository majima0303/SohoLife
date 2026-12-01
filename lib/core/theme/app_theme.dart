import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_colors.dart';

/// 🎨 SOHO LIFE 共通UIテーマ設定（Apple HIG / iOS風 すりガラス ＆ 4テーマ対応）
class AppTheme {
  AppTheme._();

  /// 指定されたテーマモードと明るさ（brightness）に応じた ThemeData を構築
  static ThemeData buildTheme(AppThemeMode mode, {Brightness? brightness}) {
    final effectiveBrightness = (mode == AppThemeMode.system)
        ? (brightness ?? Brightness.dark)
        : (mode == AppThemeMode.light ? Brightness.light : Brightness.dark);

    final palette = AppThemePalette.fromMode(mode, brightness: effectiveBrightness);
    final isLight = effectiveBrightness == Brightness.light;

    return ThemeData(
      useMaterial3: true,
      brightness: isLight ? Brightness.light : Brightness.dark,
      scaffoldBackgroundColor: palette.background,

      appBarTheme: AppBarTheme(
        backgroundColor: palette.background.withOpacity(0.85),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: palette.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),

      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 1.0),
        ),
      ),

      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
        },
      ),

      cupertinoOverrideTheme: NoDefaultCupertinoThemeData(
        brightness: isLight ? Brightness.light : Brightness.dark,
        primaryColor: AppColors.flightOrange,
        scaffoldBackgroundColor: palette.background,
        barBackgroundColor: palette.card.withOpacity(0.85),
        textTheme: CupertinoTextThemeData(
          primaryColor: palette.textPrimary,
          textStyle: TextStyle(color: palette.textPrimary, fontSize: 16),
        ),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.flightOrange;
            }
            return palette.card;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return palette.textSecondary;
          }),
          side: WidgetStateProperty.all(BorderSide(color: palette.border)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.successGreen;
          }
          return palette.border;
        }),
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.flightOrange,
        inactiveTrackColor: palette.border,
        thumbColor: AppColors.flightOrange,
        overlayColor: AppColors.flightOrange.withOpacity(0.2),
        valueIndicatorTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'Monospace',
          fontWeight: FontWeight.bold,
        ),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),

      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: palette.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
        titleLarge: TextStyle(
          color: palette.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        titleMedium: TextStyle(
          color: palette.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: palette.textPrimary,
          fontSize: 15,
        ),
        bodyMedium: TextStyle(
          color: palette.textSecondary,
          fontSize: 13,
        ),
        labelLarge: TextStyle(
          color: palette.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
