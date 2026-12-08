import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/utils/business_day_helper.dart';
import '../../core/utils/tax_rounding_helper.dart';
import 'expense_model.dart';

/// 📄 OCR解析結果データモデル
class ReceiptOcrResult {
  final OcrStatus status;
  final DateTime? extractedDate;
  final bool isClosedFiscalYearDate;
  final String vendor;
  final String title;
  final double amount;
  final double taxRate;
  final double taxAmount;
  final String invoiceNumber;
  final String suggestedCategory;
  final String? errorMessage;

  const ReceiptOcrResult({
    required this.status,
    this.extractedDate,
    this.isClosedFiscalYearDate = false,
    this.vendor = '',
    this.title = '',
    this.amount = 0.0,
    this.taxRate = 0.10,
    this.taxAmount = 0.0,
    this.invoiceNumber = '',
    this.suggestedCategory = '雑費',
    this.errorMessage,
  });

  /// オフライン・APIキー未設定による未読取結果
  factory ReceiptOcrResult.unprocessed(String reason) {
    return ReceiptOcrResult(
      status: OcrStatus.unprocessed,
      errorMessage: reason,
    );
  }

  /// 読み取りエラー・検証エラー結果
  factory ReceiptOcrResult.error(
    String reason, {
    DateTime? extractedDate,
    bool isClosedFiscalYearDate = false,
    String vendor = '',
    String title = '',
    double amount = 0.0,
    double taxRate = 0.10,
    double taxAmount = 0.0,
    String invoiceNumber = '',
    String suggestedCategory = '雑費',
  }) {
    return ReceiptOcrResult(
      status: OcrStatus.error,
      extractedDate: extractedDate,
      isClosedFiscalYearDate: isClosedFiscalYearDate,
      vendor: vendor,
      title: title,
      amount: amount,
      taxRate: taxRate,
      taxAmount: taxAmount,
      invoiceNumber: invoiceNumber,
      suggestedCategory: suggestedCategory,
      errorMessage: reason,
    );
  }
}

/// 🤖 抽象OCRエンジンインターフェース（将来拡張対応）
abstract class ReceiptOcrEngine {
  Future<ReceiptOcrResult> analyzeReceipt({
    required Uint8List bytes,
    required String fileName,
    required List<String> availableCategories,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  });
}

/// 🤖 Gemini 2.5 Flash 統一OCRエンジン（Windows / iOS / Android / macOS 共通）
class GeminiReceiptOcrEngine implements ReceiptOcrEngine {
  final String apiKey;
  final http.Client _client;

  GeminiReceiptOcrEngine({required this.apiKey, http.Client? client})
    : _client = client ?? http.Client();

  /// ファイル名からGemini API用のMIMEタイプを判定
  static String resolveMimeType(String fileName) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.heic')) return 'image/heic';
    if (lower.endsWith('.heif')) return 'image/heif';
    return 'image/jpeg';
  }

  @override
  Future<ReceiptOcrResult> analyzeReceipt({
    required Uint8List bytes,
    required String fileName,
    required List<String> availableCategories,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      return ReceiptOcrResult.unprocessed(
        'Gemini APIキーが未設定のため未読取です。設定画面でAPIキーを登録後、OCRリトライを実行してください。',
      );
    }

    if (bytes.isEmpty) {
      return ReceiptOcrResult.error('証憑ファイルのデータが空のため読み取れませんでした。');
    }

    final mimeType = resolveMimeType(fileName);
    final base64Data = base64Encode(bytes);
    final categoriesText = availableCategories.isEmpty
        ? '旅費交通費, 通信費, 地代家賃, 会議費, 消耗品費, 新聞図書費, 支払手数料, 雑費'
        : availableCategories.join(', ');

    final prompt =
        '''
あなたは日本の経理・電子帳簿保存法の実務エキスパートです。
添付されたレシート・領収書・請求書データ（画像またはPDF）から経費登録に必要な項目を正確に抽出し、指定のJSONスキーマで出力してください。

【抽出ルール】
1. date: 取引年月日を "YYYY-MM-DD" 形式で出力（和暦の場合は西暦へ変換。読み取れない場合は空文字 ""）。
2. vendor: 支払先（店舗名・会社名・サービス名）。
3. title: 購入品目や利用内容の簡潔な摘要（例: 事務用品購入、打合せ飲食代、新幹線代など）。
4. amount: 支払った税込合計金額（数値のみ・日本円整数）。
5. taxRate: 主たる消費税率（軽減税率8%の飲食料品・新聞等は 0.08、標準税率10%は 0.10、非課税・対象外は 0.0）。
6. taxAmount: 記載されている消費税額（数値のみ・記載がない場合は税込額から逆算した整数）。
7. invoiceNumber: 適格請求書発行事業者登録番号（"T" + 13桁の半角数字。ハイフン等は除去して "T1234567890123" 形式に正規化。記載がない場合は空文字 ""）。
8. suggestedCategory: 次の候補リストの中から最も適切な勘定科目を1つだけ選択: [$categoriesText]（該当なし・不明時は "雑費"）。
9. isReceiptValid: 領収書・レシート・明細として判読可能で有効な場合は true。関係ない画像や不鮮明で金額が読み取れない場合は false。
10. errorReason: isReceiptValid が false の場合、その簡潔な日本語理由（有効な場合は空文字 ""）。
''';
    const host =
        'generativelanguage.'
        'googleapis.com';
    final uri = Uri.https(
      host,
      '/v1beta/models/gemini-3.5-flash-lite:generateContent',
    );

    final requestBody = {
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inlineData': {'mimeType': mimeType, 'data': base64Data},
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'date': {'type': 'STRING'},
            'vendor': {'type': 'STRING'},
            'title': {'type': 'STRING'},
            'amount': {'type': 'NUMBER'},
            'taxRate': {'type': 'NUMBER'},
            'taxAmount': {'type': 'NUMBER'},
            'invoiceNumber': {'type': 'STRING'},
            'suggestedCategory': {'type': 'STRING'},
            'isReceiptValid': {'type': 'BOOLEAN'},
            'errorReason': {'type': 'STRING'},
          },
          'required': [
            'date',
            'vendor',
            'title',
            'amount',
            'taxRate',
            'taxAmount',
            'invoiceNumber',
            'suggestedCategory',
            'isReceiptValid',
            'errorReason',
          ],
        },
      },
    };

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 30));

      // オフライン・一時的サーバーエラー・レート制限は「未読取(unprocessed)」としてリトライ対象へ
      if (response.statusCode == 429 || response.statusCode >= 500) {
        return ReceiptOcrResult.unprocessed(
          'サーバー混雑または一時的な通信制限 (HTTP ${response.statusCode}) のため未読取です。時間をおいてOCRリトライを実行してください。',
        );
      }

      if (response.statusCode != 200) {
        String apiMsg = 'HTTP ${response.statusCode}';
        try {
          final errJson = jsonDecode(response.body);
          final m = errJson['error']?['message'] as String?;
          if (m != null && m.isNotEmpty) apiMsg = m;
        } catch (_) {}
        return ReceiptOcrResult.error('Gemini APIエラー: $apiMsg');
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        return ReceiptOcrResult.error('OCR解析結果が返却されませんでした。');
      }

      final text =
          candidates.first['content']?['parts']?.first['text'] as String?;
      if (text == null || text.trim().isEmpty) {
        return ReceiptOcrResult.error('OCR解析テキストが空でした。');
      }

      final parsed = jsonDecode(text) as Map<String, dynamic>;
      return _validateAndBuildResult(
        parsed: parsed,
        availableCategories: availableCategories,
        fiscalEndMonth: fiscalEndMonth,
        closedFiscalYears: closedFiscalYears,
      );
    } on SocketException {
      return ReceiptOcrResult.unprocessed(
        'オフラインのため未読取です。オンライン復帰後にOCRリトライを実行してください。',
      );
    } on TimeoutException {
      return ReceiptOcrResult.unprocessed('通信タイムアウトのため未読取です。OCRリトライで再読取できます。');
    } catch (e) {
      return ReceiptOcrResult.error('OCR解析中に予期しないエラーが発生しました: $e');
    }
  }

  /// 抽出JSONの業務バリデーション（過年度ロック・金額・T番号検証）
  ReceiptOcrResult _validateAndBuildResult({
    required Map<String, dynamic> parsed,
    required List<String> availableCategories,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) {
    final isValid = parsed['isReceiptValid'] as bool? ?? false;
    final rawErrorReason = (parsed['errorReason'] as String? ?? '').trim();
    final rawDateStr = (parsed['date'] as String? ?? '').trim();
    final vendor = (parsed['vendor'] as String? ?? '').trim();
    final title = (parsed['title'] as String? ?? '').trim();
    final amount = (parsed['amount'] as num?)?.toDouble() ?? 0.0;
    final rawTaxRate = (parsed['taxRate'] as num?)?.toDouble() ?? 0.10;
    final normalizedTaxRate = (rawTaxRate == 0.08 || rawTaxRate == 0.0)
        ? rawTaxRate
        : 0.10;

    final rawTaxAmount = (parsed['taxAmount'] as num?)?.toDouble();
    final taxAmount = (rawTaxAmount != null && rawTaxAmount > 0)
        ? rawTaxAmount
        : TaxRoundingHelper.calcConsumptionTax(
            amount: amount,
            rate: normalizedTaxRate,
            isTaxIncluded: true,
          );

    // インボイス番号正規化（ハイフン除去・大文字化）
    final rawInvoice = (parsed['invoiceNumber'] as String? ?? '')
        .trim()
        .toUpperCase()
        .replaceAll('-', '');

    // 勘定科目照合（マスタに存在しない場合は '雑費' へフォールバック）
    final rawCategory = (parsed['suggestedCategory'] as String? ?? '').trim();
    final category = availableCategories.contains(rawCategory)
        ? rawCategory
        : '雑費';

    DateTime? parsedDate;
    if (rawDateStr.isNotEmpty) {
      parsedDate = DateTime.tryParse(rawDateStr);
    }

    // 1. レシート不鮮明・無効判定または金額0円エラー
    if (!isValid || amount <= 0) {
      return ReceiptOcrResult.error(
        rawErrorReason.isNotEmpty
            ? rawErrorReason
            : '画像から有効な金額または領収書内容を読み取れませんでした。画像を確認して手入力または再撮影してください。',
        extractedDate: parsedDate,
        vendor: vendor,
        title: title,
        amount: amount,
        taxRate: normalizedTaxRate,
        taxAmount: taxAmount,
        invoiceNumber: rawInvoice,
        suggestedCategory: category,
      );
    }
    // 2. 確定済み過年度日付の検知ガード（デッドロック防止）
    if (parsedDate != null &&
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: parsedDate,
          fiscalEndMonth: fiscalEndMonth,
          closedFiscalYears: closedFiscalYears,
        )) {
      final y = parsedDate.year;
      final m = parsedDate.month.toString().padLeft(2, '0');
      final d = parsedDate.day.toString().padLeft(2, '0');
      return ReceiptOcrResult.error(
        '確定済みの過年度日付（$y/$m/$d）が読み取られました。原則としてこの仮登録明細を削除してください。過年度計上が必要な場合は先に「会計・決算」画面で確定ロックを解除してください。',
        extractedDate: parsedDate,
        isClosedFiscalYearDate: true,
        vendor: vendor,
        title: title,
        amount: amount,
        taxRate: normalizedTaxRate,
        taxAmount: taxAmount,
        invoiceNumber: rawInvoice,
        suggestedCategory: category,
      );
    }
    // 3. インボイス登録番号（T+13桁）の形式不備チェック
    if (rawInvoice.isNotEmpty && !RegExp(r'^T\d{13}$').hasMatch(rawInvoice)) {
      return ReceiptOcrResult.error(
        'インボイス登録番号（$rawInvoice）の形式が「T+13桁」と一致しません。領収書を確認して修正してください。',
        extractedDate: parsedDate,
        vendor: vendor,
        title: title,
        amount: amount,
        taxRate: normalizedTaxRate,
        taxAmount: taxAmount,
        invoiceNumber: rawInvoice,
        suggestedCategory: category,
      );
    }
    // 4. 正常完了（仮登録・要確認）
    return ReceiptOcrResult(
      status: OcrStatus.completed,
      extractedDate: parsedDate,
      vendor: vendor,
      title: title.isNotEmpty ? title : (vendor.isNotEmpty ? vendor : category),
      amount: amount,
      taxRate: normalizedTaxRate,
      taxAmount: taxAmount,
      invoiceNumber: rawInvoice,
      suggestedCategory: category,
    );
  }
}
