import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_colors.dart';

/// 🎨 SOHO LIFE 共通UIテーマ設定（Apple HIG / iOS風 すりガラス ＆ 5テーマ対応）
class AppTheme {
  AppTheme._();

  /// 指定されたテーマモードに応じた ThemeData を構築
  static ThemeData buildTheme(AppThemeMode mode, {Brightness? brightness}) {
    final palette = AppThemePalette.fromMode(mode, brightness: brightness);
    final isLight = palette.background == AppColors.lightBackground;

    return ThemeData(
      useMaterial3: true,
      brightness: isLight ? Brightness.light : Brightness.dark,
      scaffoldBackgroundColor: palette.background,
      cardColor: palette.card,

      // アプリバー（すりガラス効果前提の透過ヘッダー）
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

      // カードテーマ（Inset Grouped 浮遊スタイル）
      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 1.0),
        ),
      ),

      // iOS風 右スワイプ戻りトランジション（CupertinoPageRoute 互換）
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
        },
      ),

      // Cupertino コンポーネント用デザイン同期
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

      // SegmentedButton テーマ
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

      // スイッチテーマ（CupertinoStyle カプセル型）
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.successGreen;
          }
          return palette.border;
        }),
      ),

      // スライダーテーマ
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

      // ダイアログ・ボトムシートテーマ
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),

      // テキストテーマ（Monospace & iOS HIG 融合）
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
