// ==========================================
// FILE: lib/core/utils/responsive_helper.dart (1/1)
// ==========================================
import 'package:flutter/material.dart';

/// 📐 SOHO LIFE レスポンシブ・ブレイクポイント定数 ＆ 役割ベース判定ヘルパー
enum SohoBreakpoint {
  compact, // < 600pt (スマホ縦・狭幅表示)
  medium, // 600pt <= width < 900pt (スマホ横・タブレット縦)
  expanded, // >= 900pt (タブレット横・PCデスクトップ)
}

class ResponsiveHelper {
  ResponsiveHelper._();

  // ==========================================
  // ブレイクポイント定数（アプリ全体の単一ソース）
  // ==========================================
  static const double compactMaxWidth = 600.0;
  static const double expandedMinWidth = 900.0;
  static const double twoPaneMinWidth = 760.0;
  static const double wideSheetMinWidth = 720.0;
  static const double narrowTileMaxWidth = 420.0;

  /// 現在の画面幅からブレイクポイント区分を判定
  static SohoBreakpoint of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < compactMaxWidth) return SohoBreakpoint.compact;
    if (width < expandedMinWidth) return SohoBreakpoint.medium;
    return SohoBreakpoint.expanded;
  }

  /// スマホ縦・狭幅表示（< 600pt）か判定
  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compactMaxWidth;

  /// 詳細画面の Master-Detail 2ペイン表示（>= 760pt）が可能か判定
  static bool isTwoPane(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= twoPaneMinWidth;

  /// 大画面マルチカラムグリッド（>= 900pt）か判定
  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expandedMinWidth;

  /// ワイドモーダル内で左右2カラム分割（>= 720pt）が可能か判定
  static bool isWideSheet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideSheetMinWidth;

  /// OSアクセシビリティ文字サイズのクランプガード（0.85〜1.30倍に制限してUI破綻を防止）
  static TextScaler clampTextScaler(BuildContext context) {
    final rawScale = MediaQuery.textScalerOf(context).scale(1.0);
    final clamped = rawScale.clamp(0.85, 1.30);
    return TextScaler.linear(clamped);
  }
}
