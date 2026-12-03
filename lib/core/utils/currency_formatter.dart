import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// 💴 全モジュール共通・通貨記号付き金額フォーマット＆編集ユーティリティ (`spec_core-v4.md` 準拠)
class CurrencyFormatter {
  static final NumberFormat _jpyFormat = NumberFormat.currency(
    locale: 'ja_JP',
    symbol: '¥',
    decimalDigits: 0,
  );

  static final NumberFormat _usdFormat = NumberFormat.currency(
    locale: 'en_US',
    symbol: r'$',
    decimalDigits: 2,
  );

  /// 数値を通貨記号付き文字列へフォーマットする
  /// 例: 15000 -> '¥15,000', -5000 -> '-¥5,000', showPlusSign: true -> '+¥15,000'
  static String format(
    num amount, {
    String currencyCode = 'JPY',
    bool showPlusSign = false,
  }) {
    final isUsd = currencyCode.toUpperCase() == 'USD';
    final formatted = isUsd
        ? _usdFormat.format(amount)
        : _jpyFormat.format(amount.round());

    if (showPlusSign && amount > 0) {
      return '+$formatted';
    }
    return formatted;
  }

  /// 通貨記号・カンマ付き文字列 ('¥15,000' や '-¥5,000') から数値 (double) へ逆変換する
  static double parse(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9.\-]'), '');
    if (cleaned.isEmpty || cleaned == '-' || cleaned == '.') {
      return 0.0;
    }
    return double.tryParse(cleaned) ?? 0.0;
  }

  /// フォーム入力用のリアルタイム通貨フォーマッタを取得する
  static TextInputFormatter inputFormatter({
    String symbol = '¥',
    bool allowNegative = false,
  }) {
    return _CurrencyTextInputFormatter(
      symbol: symbol,
      allowNegative: allowNegative,
    );
  }
}

/// ⌨️ 入力中にリアルタイムで '¥15,000' 形式へ整形する内部 TextInputFormatter
class _CurrencyTextInputFormatter extends TextInputFormatter {
  final String symbol;
  final bool allowNegative;

  _CurrencyTextInputFormatter({
    this.symbol = '¥',
    this.allowNegative = false,
  });

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawText = newValue.text;
    if (rawText.isEmpty) {
      return const TextEditingValue(text: '');
    }

    // マイナス許容時（出精値引きや残高調整など）の符号判定
    final isNegative = allowNegative && rawText.contains('-');
    final digitsOnly = rawText.replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.isEmpty) {
      if (isNegative) {
        final prefix = '-$symbol';
        return TextEditingValue(
          text: prefix,
          selection: TextSelection.collapsed(offset: prefix.length),
        );
      }
      return const TextEditingValue(text: '');
    }

    final number = int.parse(digitsOnly);
    final formattedDigits = NumberFormat('#,###', 'ja_JP').format(number);
    final resultText = '${isNegative ? '-' : ''}$symbol$formattedDigits';

    return TextEditingValue(
      text: resultText,
      selection: TextSelection.collapsed(offset: resultText.length),
    );
  }
}
