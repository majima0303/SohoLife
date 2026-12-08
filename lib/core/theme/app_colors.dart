import 'package:flutter/material.dart';

/// 🎨 SOHO LIFE コックピットカラーシステム ＆ 5パターンUIテーマ定義
///
/// `spec_core-v2.md` 確定仕様に100%準拠。
/// - 3軸カラー統治: ディープフライトネイビー, フライトオレンジ, 成功グリーン
/// - 5つのUIテーマ: OSデフォルト(System), ディープネイビー(Navy), OLEDブラック(OLED), スレート(Slate), クリーンライト(Light)
class AppColors {
  AppColors._();

  // ==========================================
  // 1. 3軸主要カラー統治 (Primary Governance)
  // ==========================================
  /// ディープフライトネイビー（主軸背景・基調色）
  static const Color deepFlightNavy = Color(0xFF102A43);
  static const Color backgroundNavy = Color(0xFF102A43);

  /// フライトオレンジ（強調・タスク未完了警告・アクセント）
  static const Color flightOrange = Color(0xFFF18F01);
  static const Color warningOrange = Color(0xFFF18F01);

  /// 成功グリーン（正常・確定・保存・完了ステータス）
  static const Color successGreen = Color(0xFF2E7D32);

  // ==========================================
  // 2. テーマ別 背景・カード・枠線カラー定義
  // ==========================================
  // --- A. ディープネイビーテーマ (Navy / デフォルト) ---
  static const Color cardNavy = Color(0xFF18385C);
  static const Color borderNavy = Color(0xFF244A70);

  // --- B. OLEDブラックテーマ (OLED Dark / 漆黒) ---
  static const Color oledBackground = Color(0xFF000000);
  static const Color oledCard = Color(0xFF121212);
  static const Color oledBorder = Color(0xFF48484A);

  // --- C. スレートグレーテーマ (Slate Dark) ---
  static const Color slateBackground = Color(0xFF1E293B);
  static const Color slateCard = Color(0xFF334155);
  static const Color slateBorder = Color(0xFF475569);

  // --- D. クリーンライトテーマ (Clean Light) ---
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFCBD5E1);

  // ==========================================
  // 3. テキスト ＆ 状態アクセントカラー
  // ==========================================
  /// テキストカラー（ダークモード共通）
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF829AB1);

  /// テキストカラー（ライトモード用）
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF475569);
  static const Color textMutedLight = Color(0xFF64748B);

  /// ステータスカラー
  static const Color errorRed = Color(0xFFEF4444);
  static const Color infoBlue = Color(0xFF38BDF8);

  // ==========================================
  // 4. すりガラス ＆ オーバーレイ定数
  // ==========================================
  /// すりガラス用ブラー背景オーバーレイ（ネイビー調）
  static Color glassOverlayNavy = const Color(0xFF102A43).withOpacity(0.75);

  /// すりガラス用ブラー背景オーバーレイ（ライト調）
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

  factory AppThemeMode.fromJson(String? value) {
    switch (value) {
      case 'system':
        return AppThemeMode.system;
      case 'oled':
        return AppThemeMode.oled;
      case 'slate':
        return AppThemeMode.slate;
      case 'light':
        return AppThemeMode.light;
      case 'navy':
      default:
        return AppThemeMode.navy;
    }
  }

  String toJson() => hexValue == 'system' ? 'system' : name;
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

  /// テーマモードに応じたパレットを取得（OSの Brightness に完全連動）
  factory AppThemePalette.fromMode(
    AppThemeMode mode, {
    Brightness? brightness,
  }) {
    if (mode == AppThemeMode.system) {
      final effectiveBrightness =
          brightness ??
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      return AppThemePalette.fromMode(
        effectiveBrightness == Brightness.dark
            ? AppThemeMode.navy
            : AppThemeMode.light,
      );
    }

    switch (mode) {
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
      case AppThemeMode.system:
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

  /// BuildContext から OS の Brightness を動的に取得して最適なパレットを決定
  static AppThemePalette of(BuildContext context, AppThemeMode mode) {
    final brightness = MediaQuery.platformBrightnessOf(context);
    return AppThemePalette.fromMode(mode, brightness: brightness);
  }
}
