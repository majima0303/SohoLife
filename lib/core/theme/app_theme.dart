// ==========================================
// FILE: lib/core/theme/app_theme.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// 🎨 SOHO LIFE 共通UIテーマ設定（Apple HIG / iOS風 すりガラス ＆ 拡張カラーテーマ対応）
class AppTheme {
  AppTheme._();

  /// 指定されたテーマモード・カラーテーマ・文字倍率に応じた ThemeData を構築
  static ThemeData buildTheme(
    AppThemeMode mode, {
    Brightness? brightness,
    SohoColorTheme colorTheme = SohoColorTheme.classic,
    SohoFontScale fontScale = SohoFontScale.standard,
  }) {
    final palette = AppThemePalette.fromMode(
      mode,
      brightness: brightness,
      colorTheme: colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final isLight = palette.isLight;

    return ThemeData(
      useMaterial3: true,
      brightness: isLight ? Brightness.light : Brightness.dark,
      scaffoldBackgroundColor: palette.background,
      cardColor: palette.card,
      primaryColor: palette.primary,
      colorScheme: ColorScheme(
        brightness: isLight ? Brightness.light : Brightness.dark,
        primary: palette.primary,
        onPrimary: palette.onPrimary,
        secondary: palette.secondary,
        onSecondary: palette.onPrimary,
        error: palette.critical,
        onError: Colors.white,
        surface: palette.card,
        onSurface: palette.textPrimary,
      ),

      // アプリバー（すりガラス効果前提の透過ヘッダー）
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background.withValues(alpha: 0.85),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: typo.titleLarge.copyWith(letterSpacing: -0.3),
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
        primaryColor: palette.primary,
        scaffoldBackgroundColor: palette.background,
        barBackgroundColor: palette.card.withValues(alpha: 0.85),
        textTheme: CupertinoTextThemeData(
          primaryColor: palette.primary,
          textStyle: typo.bodyMedium,
        ),
      ),

      // SegmentedButton テーマ
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.primary;
            }
            return palette.card;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.onPrimary;
            }
            return palette.textSecondary;
          }),
          side: WidgetStateProperty.all(BorderSide(color: palette.border)),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),

      // ==========================================
      // FILE: lib/core/theme/app_theme.dart (2/2)
      // ==========================================
      // スイッチテーマ（CupertinoStyle カプセル型）
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.success;
          }
          return palette.border;
        }),
      ),

      // スライダーテーマ
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.primary,
        inactiveTrackColor: palette.border,
        thumbColor: palette.primary,
        overlayColor: palette.primary.withValues(alpha: 0.2),
        valueIndicatorTextStyle: typo.caption.copyWith(
          color: palette.onPrimary,
          fontFamily: 'Monospace',
          fontWeight: FontWeight.bold,
        ),
      ),

      // ダイアログ・ボトムシートテーマ
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),

      // テキストテーマ（Monospace & iOS HIG 融合・文字倍率連動）
      textTheme: TextTheme(
        headlineMedium: typo.heroAmount,
        titleLarge: typo.titleLarge,
        titleMedium: typo.titleMedium,
        bodyLarge: typo.bodyMedium,
        bodyMedium: typo.bodySmall,
        labelLarge: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}
