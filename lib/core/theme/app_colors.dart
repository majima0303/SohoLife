// ==========================================
// FILE: lib/core/theme/app_colors.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';

/// 🎨 SOHO LIFE コックピットカラーシステム ＆ 拡張テーマカタログ
class AppColors {
  AppColors._();

  // ==========================================
  // 1. 共通セマンティック安全色（ライト／ダーク別 高コントラスト定義）
  // ==========================================
  static const Color successGreen = Color(0xFF2E7D32);
  static const Color successGreenDark = Color(0xFF4ADE80);

  static const Color warningOrange = Color(0xFFF18F01);
  static const Color warningOrangeDark = Color(0xFFFBBF24);

  static const Color errorRed = Color(0xFFDC2626);
  static const Color errorRedDark = Color(0xFFFF8A80);

  static const Color infoBlue = Color(0xFF0284C7);
  static const Color infoBlueDark = Color(0xFF38BDF8);

  // ==========================================
  // 2. 後方互換定数（段階リファクタリング完了まで維持）
  // ==========================================
  static const Color deepFlightNavy = Color(0xFF102A43);
  static const Color backgroundNavy = Color(0xFF102A43);
  static const Color flightOrange = Color(0xFFF18F01);

  static const Color cardNavy = Color(0xFF18385C);
  static const Color borderNavy = Color(0xFF244A70);

  static const Color oledBackground = Color(0xFF000000);
  static const Color oledCard = Color(0xFF121212);
  static const Color oledBorder = Color(0xFF48484A);

  static const Color slateBackground = Color(0xFF1E293B);
  static const Color slateCard = Color(0xFF334155);
  static const Color slateBorder = Color(0xFF475569);

  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFCBD5E1);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF829AB1);

  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF475569);
  static const Color textMutedLight = Color(0xFF64748B);

  static Color glassOverlayNavy = const Color(0xFF102A43)
      .withValues(alpha: 0.75);
  static Color glassOverlayLight = const Color(0xFFFFFFFF)
      .withValues(alpha: 0.80);
}

/// 🌓 外観明暗モード Enum（既存互換）
enum AppThemeMode {
  system('システム', 'system'),
  light('ライト', '0xFFF8FAFC'),
  navy('ダーク（ディープネイビー）', '0xFF102A43'),
  oled('ダーク（OLEDブラック）', '0xFF000000'),
  slate('ダーク（スレートグレー）', '0xFF1E293B');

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

/// 🎨 拡張カラーテーマ定義（ここに1項目追加するだけで設定画面の選択肢が自動増殖）
enum SohoColorTheme {
  classic(
    label: 'スタンダード（フライトオレンジ）',
    description: '軽快なコックピット標準配色',
    previewPrimary: Color(0xFFF18F01),
    previewSecondary: Color(0xFF102A43),
  ),
  // ==========================================
  // FILE: lib/core/theme/app_colors.dart (2/3)
  // ==========================================
  raybrig(
    label: 'レイブリックブルー',
    description: '鮮やかなコバルトブルー×シアン配色',
    previewPrimary: Color(0xFF0055D4),
    previewSecondary: Color(0xFF00B4D8),
  ),
  nuGundam(
    label: 'ν（ニュー）ガンダム',
    description: '白×濃紺のハイコントラスト＋サイコフレーム緑',
    previewPrimary: Color(0xFF1B263B),
    previewSecondary: Color(0xFFD92D20),
  ),
  hiNuGundam(
    label: 'Hi-ν（ハイニュー）ガンダム',
    description: '白×シルバー×青紫グラデーション',
    previewPrimary: Color(0xFF4338CA),
    previewSecondary: Color(0xFF7C3AED),
  ),
  unicorn(
    label: 'ユニコーンモード',
    description: '純白×発光クリムゾンピンクのクリア配色',
    previewPrimary: Color(0xFFE11D48),
    previewSecondary: Color(0xFFFB7185),
  ),
  sazabi(
    label: 'サザビーレッド',
    description: '重厚な真紅×ゴールドアンバー配色',
    previewPrimary: Color(0xFFDC2626),
    previewSecondary: Color(0xFFF59E0B),
  );

  final String label;
  final String description;
  final Color previewPrimary;
  final Color previewSecondary;

  const SohoColorTheme({
    required this.label,
    required this.description,
    required this.previewPrimary,
    required this.previewSecondary,
  });

  factory SohoColorTheme.fromJson(String? value) {
    return SohoColorTheme.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SohoColorTheme.classic,
    );
  }

  String toJson() => name;
}

/// 🎨 全画面共通 意味ベース・テーマパレットホルダー
class AppThemePalette {
  final bool isLight;
  final Color background;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color borderSelected;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // ブランド・主操作ボタン
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color secondary;

  // ステータス安全色（通常・情報・警告・異常）
  final Color success;
  final Color info;
  final Color warning;
  final Color critical;

  // グラフ・チャート用トークン
  final Color chartStart;
  final Color chartEnd;
  final Color chartTrack;

  const AppThemePalette({
    required this.isLight,
    required this.background,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.borderSelected,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.secondary,
    required this.success,
    required this.info,
    required this.warning,
    required this.critical,
    required this.chartStart,
    required this.chartEnd,
    required this.chartTrack,
  });

  /// 明暗モード × カラーテーマから最適な意味トークンパレットを生成
  factory AppThemePalette.fromMode(
    AppThemeMode mode, {
    Brightness? brightness,
    SohoColorTheme colorTheme = SohoColorTheme.classic,
  }) {
    final effectiveBrightness = mode == AppThemeMode.system
        ? (brightness ??
              WidgetsBinding.instance.platformDispatcher.platformBrightness)
        : (mode == AppThemeMode.light ? Brightness.light : Brightness.dark);

    final isLight = effectiveBrightness == Brightness.light;
    final base = _resolveCanvasColors(mode, isLight);
    final accent = _resolveAccentColors(colorTheme, isLight);

    return AppThemePalette(
      isLight: isLight,
      background: base.background,
      card: base.card,
      cardElevated: base.cardElevated,
      border: base.border,
      borderSelected: accent.primary,
      textPrimary: base.textPrimary,
      textSecondary: base.textSecondary,
      textMuted: base.textMuted,
      primary: accent.primary,
      onPrimary: accent.onPrimary,
      primaryContainer: accent.primary.withValues(alpha: isLight ? 0.12 : 0.24),
      secondary: accent.secondary,
      success: isLight ? AppColors.successGreen : AppColors.successGreenDark,
      info: isLight ? AppColors.infoBlue : AppColors.infoBlueDark,
      warning: isLight ? AppColors.warningOrange : AppColors.warningOrangeDark,
      critical: isLight ? AppColors.errorRed : AppColors.errorRedDark,
      chartStart: accent.chartStart,
      chartEnd: accent.chartEnd,
      chartTrack: base.border.withValues(alpha: 0.45),
    );
  }
  // ==========================================
  // FILE: lib/core/theme/app_colors.dart (3/3)
  // ==========================================
  /// BuildContext から OS の Brightness を動的取得してパレット解決（既存呼び出し完全互換）
  static AppThemePalette of(
    BuildContext context,
    AppThemeMode mode, {
    SohoColorTheme colorTheme = SohoColorTheme.classic,
  }) {
    final brightness = MediaQuery.platformBrightnessOf(context);
    return AppThemePalette.fromMode(
      mode,
      brightness: brightness,
      colorTheme: colorTheme,
    );
  }

  static ({
    Color background,
    Color card,
    Color cardElevated,
    Color border,
    Color textPrimary,
    Color textSecondary,
    Color textMuted,
  })
  _resolveCanvasColors(AppThemeMode mode, bool isLight) {
    if (isLight) {
      return (
        background: const Color(0xFFF4F7FB),
        card: const Color(0xFFFFFFFF),
        cardElevated: const Color(0xFFEEF3FA),
        border: const Color(0xFFCBD5E1),
        textPrimary: const Color(0xFF0F172A),
        textSecondary: const Color(0xFF475569),
        textMuted: const Color(0xFF64748B),
      );
    }
    switch (mode) {
      case AppThemeMode.oled:
        return (
          background: const Color(0xFF000000),
          card: const Color(0xFF11141A),
          cardElevated: const Color(0xFF1A1F29),
          border: const Color(0xFF333B48),
          textPrimary: const Color(0xFFF8FAFC),
          textSecondary: const Color(0xFF94A3B8),
          textMuted: const Color(0xFF64748B),
        );
      case AppThemeMode.slate:
        return (
          background: const Color(0xFF1E293B),
          card: const Color(0xFF2B394E),
          cardElevated: const Color(0xFF36465E),
          border: const Color(0xFF475569),
          textPrimary: const Color(0xFFF8FAFC),
          textSecondary: const Color(0xFFCBD5E1),
          textMuted: const Color(0xFF94A3B8),
        );
      case AppThemeMode.navy:
      case AppThemeMode.system:
      case AppThemeMode.light:
        return (
          background: const Color(0xFF0D2137),
          card: const Color(0xFF153150),
          cardElevated: const Color(0xFF1D4066),
          border: const Color(0xFF28507A),
          textPrimary: const Color(0xFFF8FAFC),
          textSecondary: const Color(0xFF9FB3C8),
          textMuted: const Color(0xFF829AB1),
        );
    }
  }

  static ({
    Color primary,
    Color onPrimary,
    Color secondary,
    Color chartStart,
    Color chartEnd,
  })
  _resolveAccentColors(SohoColorTheme theme, bool isLight) {
    switch (theme) {
      case SohoColorTheme.classic:
        return (
          primary: isLight ? const Color(0xFFF18F01) : const Color(0xFFFBBF24),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: isLight
              ? const Color(0xFF102A43)
              : const Color(0xFF38BDF8),
          chartStart: const Color(0xFFF18F01),
          chartEnd: const Color(0xFFF59E0B),
        );
      case SohoColorTheme.raybrig:
        return (
          primary: isLight ? const Color(0xFF0055D4) : const Color(0xFF60A5FA),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: const Color(0xFF38BDF8),
          chartStart: const Color(0xFF0055D4),
          chartEnd: const Color(0xFF00B4D8),
        );
      case SohoColorTheme.nuGundam:
        return (
          primary: isLight ? const Color(0xFF1B263B) : const Color(0xFF93C5FD),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: isLight
              ? const Color(0xFFD92D20)
              : const Color(0xFFFF8A80),
          chartStart: const Color(0xFF2563EB),
          chartEnd: const Color(0xFF34D399),
        );
      case SohoColorTheme.hiNuGundam:
        return (
          primary: isLight ? const Color(0xFF4338CA) : const Color(0xFFA5B4FC),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: const Color(0xFFC4B5FD),
          chartStart: const Color(0xFF3B82F6),
          chartEnd: const Color(0xFF8B5CF6),
        );
      case SohoColorTheme.unicorn:
        return (
          primary: isLight ? const Color(0xFFE11D48) : const Color(0xFFFDA4AF),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: const Color(0xFFFECDD3),
          chartStart: const Color(0xFFE11D48),
          chartEnd: const Color(0xFFFB7185),
        );
      case SohoColorTheme.sazabi:
        return (
          primary: isLight ? const Color(0xFFDC2626) : const Color(0xFFFCA5A5),
          onPrimary: isLight ? Colors.white : const Color(0xFF0F172A),
          secondary: const Color(0xFFFBBF24),
          chartStart: const Color(0xFFDC2626),
          chartEnd: const Color(0xFFFBBF24),
        );
    }
  }
}
