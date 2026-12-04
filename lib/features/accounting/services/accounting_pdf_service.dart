import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/widgets/fiscal_period_selector.dart';
import '../../settings/settings_provider.dart';
import '../accounting_model.dart';

/// 📄 会計・決算 帳票 PDF 生成サービス (`AccountingPdfService`)
///
/// アセット同梱 Noto Sans JP フォントを使用し、完全オフラインで A4 サイズの
/// ① 決算報告書 PDF（損益計算書 P/L・貸借対照表 B/S・12ヶ月資金繰り推移表）
/// ② 仕訳帳 PDF（全仕訳明細一覧）
/// のバイナリ (`Uint8List`) を生成します。
class AccountingPdfService {
  const AccountingPdfService();

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  static final NumberFormat _yenFmt = NumberFormat('#,##0');
  static final DateFormat _dateFmt = DateFormat('yyyy/MM/dd');

  Future<void> _ensureFontsLoaded() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) return;
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    _cachedRegularFont = pw.Font.ttf(regularData);
    _cachedBoldFont = pw.Font.ttf(boldData);
  }

  /// ① 決算報告書 PDF（損益計算書 P/L・貸借対照表 B/S・12ヶ月資金繰り推移）を生成
  Future<Uint8List> generateFinancialStatementPdf({
    required int fiscalYear,
    required int fiscalEndMonth,
    required FinancialStatements statements,
    required List<MonthlyPassbookRow> passbookRows,
    required AppSettings settings,
    required bool isCorporate,
    required bool isTaxExcluded,
  }) async {
    await _ensureFontsLoaded();

    final periodLabel = FiscalYearHelper.formatFiscalYearLabel(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final companyName = settings.companyName.trim().isEmpty
        ? '事業者名未設定'
        : settings.companyName;

    final doc = pw.Document(
      title: '決算報告書_${fiscalYear}年度_$companyName',
      author: companyName,
    );

    final baseStyle = pw.TextStyle(
      font: _cachedRegularFont,
      fontSize: 9,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: _cachedBoldFont,
      fontSize: 9,
      color: PdfColors.grey900,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 34, vertical: 30),
        theme: pw.ThemeData.withFont(
          base: _cachedRegularFont!,
          bold: _cachedBoldFont!,
        ),
        build: (context) => [
          _buildHeaderBanner(
            title: '決 算 報 告 書 （P/L ・ B/S）',
            subtitle: periodLabel,
            companyName: companyName,
            invoiceNumber: settings.invoiceNumber,
            taxModeLabel: isTaxExcluded ? '税抜経理方式' : '税込経理方式',
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 14),
          _buildPlTable(
            statements: statements,
            isCorporate: isCorporate,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 14),
          _buildBsTable(
            statements: statements,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 14),
          _buildPassbookSummaryTable(
            passbookRows: passbookRows,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
        ],
      ),
    );

    return doc.save();
  }

  /// ② 仕訳帳 PDF（全仕訳明細一覧）を生成
  Future<Uint8List> generateJournalPdf({
    required int fiscalYear,
    required int fiscalEndMonth,
    required List<LedgerEntry> entries,
    required AppSettings settings,
    required bool isTaxExcluded,
  }) async {
    await _ensureFontsLoaded();

    final periodLabel = FiscalYearHelper.formatFiscalYearLabel(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final companyName = settings.companyName.trim().isEmpty
        ? '事業者名未設定'
        : settings.companyName;

    final doc = pw.Document(
      title: '仕訳帳_${fiscalYear}年度_$companyName',
      author: companyName,
    );

    final baseStyle = pw.TextStyle(
      font: _cachedRegularFont,
      fontSize: 8.5,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: _cachedBoldFont,
      fontSize: 8.5,
      color: PdfColors.grey900,
    );

    final rows = entries.map((e) {
      return [
        _dateFmt.format(e.date),
        e.sourceModule.toUpperCase(),
        e.debitAccount,
        e.creditAccount,
        '¥${_yenFmt.format(e.debitAmount.round())}',
        e.taxCategory,
        e.description,
      ];
    }).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        theme: pw.ThemeData.withFont(
          base: _cachedRegularFont!,
          bold: _cachedBoldFont!,
        ),
        build: (context) => [
          _buildHeaderBanner(
            title: '仕 訳 帳 （全取引明細）',
            subtitle: '$periodLabel  （全 ${entries.length} 件）',
            companyName: companyName,
            invoiceNumber: settings.invoiceNumber,
            taxModeLabel: isTaxExcluded ? '税抜経理方式' : '税込経理方式',
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 12),
          if (rows.isEmpty)
            pw.Text('対象の仕訳データはありません。', style: baseStyle)
          else
            pw.TableHelper.fromTextArray(
              headers: ['日付', '発生元', '借方科目', '貸方科目', '金額', '税区分', '摘要'],
              data: rows,
              headerStyle: boldStyle.copyWith(
                color: PdfColors.white,
                fontSize: 8,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF102A43),
              ),
              cellStyle: baseStyle.copyWith(fontSize: 7.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 3.5,
              ),
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.3),
                1: const pw.FlexColumnWidth(0.9),
                2: const pw.FlexColumnWidth(1.6),
                3: const pw.FlexColumnWidth(1.6),
                4: const pw.FlexColumnWidth(1.4),
                5: const pw.FlexColumnWidth(0.9),
                6: const pw.FlexColumnWidth(2.8),
              },
              cellAlignments: {
                0: pw.Alignment.center,
                1: pw.Alignment.center,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerRight,
                5: pw.Alignment.center,
                6: pw.Alignment.centerLeft,
              },
            ),
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _buildHeaderBanner({
    required String title,
    required String subtitle,
    required String companyName,
    required String invoiceNumber,
    required String taxModeLabel,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF102A43),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(
                  font: _cachedBoldFont,
                  fontSize: 14,
                  color: PdfColors.white,
                  letterSpacing: 2,
                ),
              ),
              pw.Text(
                '出力日: ${_dateFmt.format(DateTime.now())}',
                style: pw.TextStyle(
                  font: _cachedRegularFont,
                  fontSize: 8.5,
                  color: PdfColors.white,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(subtitle, style: boldStyle.copyWith(fontSize: 10)),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(companyName, style: boldStyle.copyWith(fontSize: 10)),
                pw.Text(
                  '適用: $taxModeLabel${invoiceNumber.isNotEmpty ? ' / 登録番号: $invoiceNumber' : ''}',
                  style: baseStyle.copyWith(fontSize: 8),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildPlTable({
    required FinancialStatements statements,
    required bool isCorporate,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = <List<String>>[
      ['売上高', '¥${_yenFmt.format(statements.totalSales.round())}'],
      [
        isCorporate ? '役員報酬・給与高' : '給料手当高',
        '¥${_yenFmt.format((-statements.totalPayroll).round())}',
      ],
      ...statements.plExpenseBreakdown.entries.map(
        (e) => ['  ・${e.key}', '¥${_yenFmt.format((-e.value).round())}'],
      ),
      if (statements.nonOperatingNet.abs() > 0.01)
        ['営業外損益・貸倒等', '¥${_yenFmt.format(statements.nonOperatingNet.round())}'],
      if (statements.corporateTaxes.abs() > 0.01)
        [
          '法人税、住民税及び事業税',
          '¥${_yenFmt.format((-statements.corporateTaxes).round())}',
        ],
      ['当期純利益', '¥${_yenFmt.format(statements.netIncome.round())}'],
    ];

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('1. 損益計算書 (P/L)', style: boldStyle.copyWith(fontSize: 10.5)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headers: ['勘定科目', '金額'],
          data: rows,
          headerStyle: boldStyle.copyWith(
            color: PdfColors.white,
            fontSize: 8.5,
          ),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF102A43),
          ),
          cellStyle: baseStyle.copyWith(fontSize: 8.5),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(3),
            1: const pw.FlexColumnWidth(1.5),
          },
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerRight,
          },
        ),
      ],
    );
  }

  pw.Widget _buildBsTable({
    required FinancialStatements statements,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = <List<String>>[
      ['【資産の部】', ''],
      ...statements.bsAssets.entries.map(
        (e) => ['  ${e.key}', '¥${_yenFmt.format(e.value.round())}'],
      ),
      ['資産合計', '¥${_yenFmt.format(statements.totalAssets.round())}'],
      ['【負債の部】', ''],
      if (statements.bsLiabilities.isEmpty)
        ['  (負債残高なし)', '¥0']
      else
        ...statements.bsLiabilities.entries.map(
          (e) => ['  ${e.key}', '¥${_yenFmt.format(e.value.round())}'],
        ),
      ['【純資産の部】', ''],
      ...statements.bsEquity.entries.map(
        (e) => ['  ${e.key}', '¥${_yenFmt.format(e.value.round())}'],
      ),
      [
        '負債・純資産合計',
        '¥${_yenFmt.format(statements.totalLiabilitiesAndEquity.round())}',
      ],
    ];

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '2. 貸借対照表 (B/S) 期末残高',
              style: boldStyle.copyWith(fontSize: 10.5),
            ),
            pw.Text(
              statements.isBalanced ? '貸借一致: OK' : '貸借不一致',
              style: boldStyle.copyWith(fontSize: 8.5),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headers: ['勘定科目', '期末残高'],
          data: rows,
          headerStyle: boldStyle.copyWith(
            color: PdfColors.white,
            fontSize: 8.5,
          ),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF102A43),
          ),
          cellStyle: baseStyle.copyWith(fontSize: 8.5),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(3),
            1: const pw.FlexColumnWidth(1.5),
          },
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerRight,
          },
        ),
      ],
    );
  }

  pw.Widget _buildPassbookSummaryTable({
    required List<MonthlyPassbookRow> passbookRows,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = passbookRows.map((r) {
      return [
        '${r.year}/${r.month.toString().padLeft(2, '0')}',
        '¥${_yenFmt.format(r.openingBalance.round())}',
        '¥${_yenFmt.format(r.depositTotal.round())}',
        '¥${_yenFmt.format(r.withdrawalTotal.round())}',
        '¥${_yenFmt.format(r.closingBalance.round())}',
      ];
    }).toList();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('3. 12ヶ月普通預金資金繰り推移', style: boldStyle.copyWith(fontSize: 10.5)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headers: ['年月', '月初残高', '入金合計', '出金合計', '月末残高'],
          data: rows,
          headerStyle: boldStyle.copyWith(color: PdfColors.white, fontSize: 8),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF102A43),
          ),
          cellStyle: baseStyle.copyWith(fontSize: 8),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 3.5,
          ),
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
          cellAlignments: {
            0: pw.Alignment.center,
            1: pw.Alignment.centerRight,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
          },
        ),
      ],
    );
  }
}
