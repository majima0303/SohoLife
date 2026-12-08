import 'package:flutter/widgets.dart';

/// 画面幅基準のレスポンシブブレークポイント定義。
enum SohoBreakpoint { compact, medium, expanded }

/// マルチフォームファクタ対応のための画面サイズ・テキストスケール判定ヘルパー。
class ResponsiveHelper {
  ResponsiveHelper._();

  static const double compactMaxWidth = 600.0;
  static const double expandedMinWidth = 900.0;
  static const double twoPaneMinWidth = 760.0;
  static const double wideSheetMinWidth = 720.0;
  static const double narrowBarMaxWidth = 360.0;

  static const double minTextScaleFactor = 0.85;
  static const double maxTextScaleFactor = 1.30;

  /// 現在の画面幅からブレークポイントを返します。
  static SohoBreakpoint getBreakpoint(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    if (width < compactMaxWidth) {
      return SohoBreakpoint.compact;
    }
    if (width < expandedMinWidth) {
      return SohoBreakpoint.medium;
    }
    return SohoBreakpoint.expanded;
  }

  /// コンパクト幅（600pt未満）かどうかを返します。
  static bool isCompact(BuildContext context) {
    return MediaQuery.sizeOf(context).width < compactMaxWidth;
  }

  /// ミディアム幅（600pt以上900pt未満）かどうかを返します。
  static bool isMedium(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    return width >= compactMaxWidth && width < expandedMinWidth;
  }

  /// エクスパンデッド幅（900pt以上）かどうかを返します。
  static bool isExpanded(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= expandedMinWidth;
  }

  /// Master-Detail 2ペイン分割表示を行う画面幅（760pt以上）かどうかを返します。
  static bool isTwoPane(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= twoPaneMinWidth;
  }

  /// ワイドモーダル内の2カラム表示を行う画面幅（720pt以上）かどうかを返します。
  static bool isWideSheet(BuildContext context) {
    return MediaQuery.sizeOf(context).width >= wideSheetMinWidth;
  }

  /// 12ヶ月バー等でラベル短縮を行う狭幅（360pt未満）かどうかを返します。
  static bool isNarrowBar(BuildContext context) {
    return MediaQuery.sizeOf(context).width < narrowBarMaxWidth;
  }

  /// アクセシビリティ文字倍率を 0.85〜1.30 の範囲にクランプした TextScaler を返します。
  static TextScaler clampTextScaler(BuildContext context) {
    return MediaQuery.textScalerOf(context).clamp(
      minScaleFactor: minTextScaleFactor,
      maxScaleFactor: maxTextScaleFactor,
    );
  }
}
