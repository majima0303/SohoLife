// ==========================================
// FILE: lib/core/theme/app_typography.dart (1/2)
// ==========================================
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 🔠 アプリ内文字サイズ倍率設定（最小文字サイズ底上げ ＋ 3段階スケーリング）
enum SohoFontScale {
  standard('標準', 1.0),
  large('大きめ', 1.12),
  extraLarge('特大', 1.24);

  final String label;
  final double factor;

  const SohoFontScale(this.label, this.factor);

  factory SohoFontScale.fromJson(String? value) {
    return SohoFontScale.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SohoFontScale.standard,
    );
  }

  String toJson() => name;
}

/// 📐 SOHO LIFE 統一タイポグラフィ階層（最小11.5pt保証・等幅数値対応）
class SohoTypography {
  final AppThemePalette palette;
  final SohoFontScale scale;

  const SohoTypography({
    required this.palette,
    this.scale = SohoFontScale.standard,
  });

  double _s(double baseSize) => baseSize * scale.factor;

  /// 強調金額・稼働時間・KPIヒーロー数値（21pt基準・等幅）
  TextStyle get heroAmount => TextStyle(
    color: palette.textPrimary,
    fontSize: _s(21.0),
    fontWeight: FontWeight.w800,
    fontFamily: 'Monospace',
    fontFeatures: const [FontFeature.tabularFigures()],
    letterSpacing: -0.5,
    height: 1.15,
  );

  /// 特大金額・KPI強調用 (32pt基準)
  TextStyle get displayLarge => TextStyle(
    fontSize: 32.0 * scale.factor,
    fontWeight: FontWeight.bold,
    color: palette.textPrimary,
    height: 1.2,
  );

  /// 大金額・詳細トップ表示用 (26pt基準)
  TextStyle get displayMedium => TextStyle(
    fontSize: 26.0 * scale.factor,
    fontWeight: FontWeight.bold,
    color: palette.textPrimary,
    height: 1.25,
  );

  /// 大見出し用 (22pt基準)
  TextStyle get headlineLarge => TextStyle(
    fontSize: 22.0 * scale.factor,
    fontWeight: FontWeight.bold,
    color: palette.textPrimary,
    height: 1.3,
  );

  /// 中見出し用 (18pt基準)
  TextStyle get headlineMedium => TextStyle(
    fontSize: 18.0 * scale.factor,
    fontWeight: FontWeight.bold,
    color: palette.textPrimary,
    height: 1.3,
  );

  /// ページ・詳細画面大見出し（20pt基準）
  TextStyle get titleLarge => TextStyle(
    color: palette.textPrimary,
    fontSize: _s(20.0),
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.25,
  );

  /// カードタイトル・明細件名・セクション見出し（15.5pt基準）
  TextStyle get titleMedium => TextStyle(
    color: palette.textPrimary,
    fontSize: _s(15.5),
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    height: 1.3,
  );

  /// 標準本文・フォーム入力値・ボタンラベル（14pt基準）
  TextStyle get bodyMedium => TextStyle(
    color: palette.textPrimary,
    fontSize: _s(14.0),
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  /// 補足テキスト・摘要・日付ラベル（12.5pt基準・従来の11ptを底上げ）
  TextStyle get bodySmall => TextStyle(
    color: palette.textSecondary,
    fontSize: _s(12.5),
    fontWeight: FontWeight.w500,
    height: 1.35,
  );
  // ==========================================
  // FILE: lib/core/theme/app_typography.dart (2/2)
  // ==========================================
  /// 管理コード・サマリー上部ルビ（最小11.5pt保証・従来の9〜10pt廃止）
  TextStyle get caption => TextStyle(
    color: palette.textSecondary,
    fontSize: _s(11.5),
    fontWeight: FontWeight.w600,
    fontFamily: 'Monospace',
    fontFeatures: const [FontFeature.tabularFigures()],
    height: 1.2,
  );

  /// ステータスバッジ・タグ内テキスト（11.5pt太字）
  TextStyle get badge => TextStyle(
    color: palette.textPrimary,
    fontSize: _s(11.5),
    fontWeight: FontWeight.w700,
    height: 1.1,
  );
}
