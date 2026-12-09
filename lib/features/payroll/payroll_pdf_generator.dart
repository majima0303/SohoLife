import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/currency_formatter.dart';
import '../settings/settings_provider.dart';
import 'payroll_model.dart';

/// 🧾 給与支払明細書 PDF 生成エンジン (`PayrollPdfGenerator`)
class PayrollPdfGenerator {
  PayrollPdfGenerator._();

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  static Future<({pw.Font regular, pw.Font bold})> _loadJapaneseFonts() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) {
      return (regular: _cachedRegularFont!, bold: _cachedBoldFont!);
    }
    try {
      final regData = await rootBundle.load(
        'assets/fonts/NotoSansJP-Regular.ttf',
      );
      final boldData = await rootBundle.load(
        'assets/fonts/NotoSansJP-Bold.ttf',
      );
      _cachedRegularFont = pw.Font.ttf(regData);
      _cachedBoldFont = pw.Font.ttf(boldData);
    } catch (_) {
      final fallback = pw.Font.helvetica();
      _cachedRegularFont = fallback;
      _cachedBoldFont = pw.Font.helveticaBold();
    }
    return (regular: _cachedRegularFont!, bold: _cachedBoldFont!);
  }

  /// A4 縦 1枚完結「給与支払明細書」PDF バイト列を生成する
  static Future<Uint8List> generatePayslipPdf({
    required PayrollRecord record,
    required AppSettings appSettings,
  }) async {
    final fonts = await _loadJapaneseFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );

    final parts = record.monthKey.split('-');
    final yearStr = parts.isNotEmpty ? parts[0] : '';
    final monthStr = parts.length > 1
        ? int.tryParse(parts[1])?.toString() ?? parts[1]
        : '';
    final payDateStr = DateFormat('yyyy年MM月dd日')
        .format(record.scheduledPayDate);

    final companyName = appSettings.companyName.trim().isNotEmpty
        ? appSettings.companyName.trim()
        : '株式会社SOHO';
    final recipientName = record.employeeName.trim().isNotEmpty
        ? record.employeeName.trim()
        : (appSettings.employeeName.trim().isNotEmpty
              ? appSettings.employeeName.trim()
              : '受給者');

    final borderSide = const pw.BorderSide(
      color: PdfColors.grey600,
      width: 0.6,
    );
    final headerBg = PdfColors.grey200;
    final accentBg = PdfColor.fromHex('#FFF3E0');

    pw.Widget cell(
      String text, {
      bool isHeader = false,
      bool isBold = false,
      pw.Alignment align = pw.Alignment.centerLeft,
      PdfColor? bg,
      double fontSize = 9.0,
    }) {
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: pw.BoxDecoration(
          color: bg ?? (isHeader ? headerBg : PdfColors.white),
          border: pw.Border.all(color: PdfColors.grey500, width: 0.5),
        ),
        alignment: align,
        child: pw.Text(
          text,
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: (isHeader || isBold)
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
          ),
        ),
      );
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // ヘッダー
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    '$yearStr年$monthStr月分 給与支払明細書',
                    style: pw.TextStyle(
                      fontSize: 17,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        '明細番号: ${record.displayCode}',
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.Text(
                        '支給年月日: $payDateStr',
                        style: const pw.TextStyle(fontSize: 9.5),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(color: PdfColors.grey800, thickness: 1.0),
              pw.SizedBox(height: 10),

              // 受給者・支給元ボックス
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 240,
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(
                        color: PdfColors.grey600,
                        width: 0.6,
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          '$recipientName 様',
                          style: pw.TextStyle(
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          '税法上の扶養親族等の数: ${record.dependentsCountSnapshot}人（甲欄）',
                          style: const pw.TextStyle(
                            fontSize: 8.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        companyName,
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 16),

              // 差引手取支給額ハイライト
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: pw.BoxDecoration(
                  color: accentBg,
                  border: pw.Border.all(
                    color: PdfColor.fromHex('#FF6D00'),
                    width: 1.0,
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '差引手取支給額（銀行振込支給額）',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      CurrencyFormatter.format(record.netPay),
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),

              // 支給・控除 2列テーブル
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // 支給の部
                  pw.Expanded(
                    child: pw.Column(
                      children: [
                        pw.Row(
                          children: [
                            pw.Expanded(
                              flex: 3,
                              child: cell('支給項目', isHeader: true),
                            ),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                '金額',
                                isHeader: true,
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('基本給・役員報酬')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.baseSalary),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('残業・休日手当')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.overtimePay),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('通勤・各種手当')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.allowances),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('')),
                            pw.Expanded(flex: 2, child: cell('')),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('')),
                            pw.Expanded(flex: 2, child: cell('')),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('')),
                            pw.Expanded(flex: 2, child: cell('')),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(
                              flex: 3,
                              child: cell(
                                '課税総支給額 小計 (A)',
                                isBold: true,
                                bg: headerBg,
                              ),
                            ),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.grossPay),
                                isBold: true,
                                bg: headerBg,
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 10),
                  // 控除の部
                  pw.Expanded(
                    child: pw.Column(
                      children: [
                        pw.Row(
                          children: [
                            pw.Expanded(
                              flex: 3,
                              child: cell('控除項目', isHeader: true),
                            ),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                '金額',
                                isHeader: true,
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('健康保険料')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(
                                  record.healthInsurance,
                                ),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('介護保険料')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(
                                  record.nursingCareInsurance,
                                ),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('厚生年金保険料')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.welfarePension),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('雇用保険料')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(
                                  record.employmentInsurance,
                                ),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('源泉所得税')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.incomeTax),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('住民税（特別徴収）')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(record.residentTax),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(flex: 3, child: cell('その他控除')),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(
                                  record.otherDeductions,
                                ),
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                        pw.Row(
                          children: [
                            pw.Expanded(
                              flex: 3,
                              child: cell(
                                '控除合計 (B)',
                                isBold: true,
                                bg: headerBg,
                              ),
                            ),
                            pw.Expanded(
                              flex: 2,
                              child: cell(
                                CurrencyFormatter.format(
                                  record.totalDeductions,
                                ),
                                isBold: true,
                                bg: headerBg,
                                align: pw.Alignment.centerRight,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
              // 精算・年末調整テーブル
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 4,
                    child: cell('立替経費精算 加算額（非課税） (C)', isHeader: true),
                  ),
                  pw.Expanded(
                    flex: 2,
                    child: cell(
                      CurrencyFormatter.format(record.reimbursedExpenseTotal),
                      isBold: true,
                      align: pw.Alignment.centerRight,
                    ),
                  ),
                ],
              ),
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 4,
                    child: cell('年末調整 還付・徴収過不足額 (D)', isHeader: true),
                  ),
                  pw.Expanded(
                    flex: 2,
                    child: cell(
                      CurrencyFormatter.format(record.yearEndTaxAdjustment),
                      isBold: true,
                      align: pw.Alignment.centerRight,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
              // 備考欄
              pw.Container(
                width: double.infinity,
                height: 64,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  border: pw.Border(
                    top: borderSide,
                    bottom: borderSide,
                    left: borderSide,
                    right: borderSide,
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '【備考・特記事項】',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey700,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      record.memo?.trim() ?? '',
                      style: const pw.TextStyle(fontSize: 9.0),
                    ),
                  ],
                ),
              ),
              pw.Spacer(),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text(
                  'SOHO LIFE // 給与・役員報酬管理システム出力',
                  style: const pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColors.grey600,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }
}
