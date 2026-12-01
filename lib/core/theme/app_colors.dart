import 'package:flutter/material.dart';

/// 🎨 SOHO LIFE コックピットカラーシステム ＆ 4パターンUIテーマ定義
class AppColors {
  AppColors._();

  // ==========================================
  // 1. 3軸主要カラー統治 (Primary Governance)
  // ==========================================
  static const Color deepFlightNavy = Color(0xFF102A43);
  static const Color backgroundNavy = Color(0xFF102A43);
  static const Color flightOrange = Color(0xFFF18F01);
  static const Color warningOrange = Color(0xFFF18F01);
  static const Color successGreen = Color(0xFF2E7D32);

  // ==========================================
  // 2. テーマ別 背景・カード・枠線カラー定義
  // ==========================================
  static const Color cardNavy = Color(0xFF18385C);
  static const Color borderNavy = Color(0xFF244A70);

  static const Color oledBackground = Color(0xFF000000);
  static const Color oledCard = Color(0xFF121212);
  static const Color oledBorder = Color(0xFF2C2C2E);

  static const Color slateBackground = Color(0xFF1E293B);
  static const Color slateCard = Color(0xFF334155);
  static const Color slateBorder = Color(0xFF475569);

  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);

  // ==========================================
  // 3. テキスト ＆ 状態アクセントカラー
  // ==========================================
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF829AB1);

  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF475569);
  static const Color textMutedLight = Color(0xFF64748B);

  static const Color errorRed = Color(0xFFEF4444);
  static const Color infoBlue = Color(0xFF38BDF8);

  // ==========================================
  // 4. すりガラス ＆ オーバーレイ定数
  // ==========================================
  static Color glassOverlayNavy = const Color(0xFF102A43).withOpacity(0.75);
  static Color glassOverlayLight = const Color(0xFFFFFFFF).withOpacity(0.80);
}

/// 🎨 UIテーマモード Enum
enum AppThemeMode {
  system('システム', 'system'),
  navy('ディープネイビー', '0xFF102A43'),
  oled('OLEDブラック', '0xFF000000'),
  slate('スレートグレー', '0xFF1E293B'),
  light('クリーンライト', '0xFFF8FAFC');

  final String label;
  final String hexValue;
  const AppThemeMode(this.label, this.hexValue);
}

/// 🎨 テーマパレットホルダー
class AppThemePalette {
  final Color background;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const AppThemePalette({
    required this.background,
    required this.card,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  /// テーマモードに応じたパレットを取得（OSデフォルト選択時は brightness に応じて動的分岐）
  factory AppThemePalette.fromMode(AppThemeMode mode, {Brightness? brightness}) {
    switch (mode) {
      case AppThemeMode.system:
        if (brightness == Brightness.light) {
          return const AppThemePalette(
            background: AppColors.lightBackground,
            card: AppColors.lightCard,
            border: AppColors.lightBorder,
            textPrimary: AppColors.textPrimaryLight,
            textSecondary: AppColors.textSecondaryLight,
          );
        }
        return const AppThemePalette(
          background: AppColors.backgroundNavy,
          card: AppColors.cardNavy,
          border: AppColors.borderNavy,
          textPrimary: AppColors.textPrimary,
          textSecondary: AppColors.textSecondary,
        );
      case AppThemeMode.oled:
        return const AppThemePalette(
          background: AppColors.oledBackground,
          card: AppColors.oledCard,
          border: AppColors.oledBorder,
          textPrimary: AppColors.textPrimary,
          textSecondary: AppColors.textSecondary,
        );
      case AppThemeMode.slate:
        return const AppThemePalette(
          background: AppColors.slateBackground,
          card: AppColors.slateCard,
          border: AppColors.slateBorder,
          textPrimary: AppColors.textPrimary,
          textSecondary: AppColors.textSecondary,
        );
      case AppThemeMode.light:
        return const AppThemePalette(
          background: AppColors.lightBackground,
          card: AppColors.lightCard,
          border: AppColors.lightBorder,
          textPrimary: AppColors.textPrimaryLight,
          textSecondary: AppColors.textSecondaryLight,
        );
      case AppThemeMode.navy:
      default:
        return const AppThemePalette(
          background: AppColors.backgroundNavy,
          card: AppColors.cardNavy,
          border: AppColors.borderNavy,
          textPrimary: AppColors.textPrimary,
          textSecondary: AppColors.textSecondary,
        );
    }
  }
}
