import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../payroll/payroll_model.dart';
import '../../settings/settings_provider.dart';
import '../year_end_tax_model.dart';

/// 📑 年末調整 帳票PDF生成器（給与所得の源泉徴収票 ＋ 源泉徴収簿）
class YearEndTaxPdfService {
  static final NumberFormat _yenFmt = NumberFormat('#,###');

  static Future<pw.ThemeData> _loadJapaneseTheme() async {
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    final regularFont = pw.Font.ttf(regularData);
    final boldFont = pw.Font.ttf(boldData);
    return pw.ThemeData.withFont(base: regularFont, bold: boldFont);
  }

  static String _fmtYen(double value) => '${_yenFmt.format(value.round())} 円';

  /// ① 給与所得の源泉徴収票（A4・受給者交付用レイアウト）PDF生成
  static Future<Uint8List> generateWithholdingSlipPdf({
    required YearEndTaxRecord record,
    required AppSettings settings,
    Uint8List? sealImageBytes,
  }) async {
    final theme = await _loadJapaneseTheme();
    final pdf = pw.Document(theme: theme);
    final recipientName = record.employeeName.isNotEmpty
        ? record.employeeName
        : settings.employeeName;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 12,
                ),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFF102A43),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '${record.yearKey}年分　給与所得の源泉徴収票',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '管理番号: ${record.displayCode}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
              _buildBoxRow([
                _cell(
                  '支払いを受ける者（氏名）',
                  '$recipientName 殿',
                  flex: 3,
                  isBoldValue: true,
                ),
                _cell('種別', '給与・賞与', flex: 1),
              ]),
              pw.SizedBox(height: 8),
              _buildBoxRow([
                _cell(
                  '支払金額',
                  _fmtYen(record.combinedGrossIncome),
                  isBoldValue: true,
                ),
                _cell(
                  '給与所得控除後の金額',
                  _fmtYen(record.afterEmploymentIncomeDeduction),
                  isBoldValue: true,
                ),
                _cell(
                  '所得控除の額の合計額',
                  _fmtYen(record.totalIncomeDeductions),
                  isBoldValue: true,
                ),
                _cell(
                  '源泉徴収税額',
                  _fmtYen(record.calculatedAnnualTax),
                  isBoldValue: true,
                ),
              ]),
              pw.SizedBox(height: 8),
              _buildBoxRow([
                _cell('基礎控除の額', _fmtYen(record.basicDeduction)),
                _cell('配偶者（特別）控除の額', _fmtYen(record.spouseDeduction)),
                _cell('扶養・特定親族控除の額', _fmtYen(record.dependentDeduction)),
                _cell(
                  '本人・障害者等人的控除',
                  _fmtYen(record.personalAttributeDeduction),
                ),
              ]),
              pw.SizedBox(height: 8),
              _buildBoxRow([
                _cell(
                  '社会保険料等の金額',
                  _fmtYen(record.socialInsuranceTotalDeduction),
                ),
                _cell('生命保険料の控除額', _fmtYen(record.lifeInsuranceDeduction)),
                _cell(
                  '地震保険料の控除額',
                  _fmtYen(record.earthquakeInsuranceDeduction),
                ),
                _cell('住宅借入金等特別控除の額', _fmtYen(record.housingLoanTaxCredit)),
              ]),
              pw.SizedBox(height: 8),
              _buildBoxRow([
                _cell(
                  '控除対象配偶者の有無等',
                  record.hasSpouse
                      ? '有（${record.isElderlySpouse ? "老人" : "一般"} / 所得 ${_fmtYen(record.spouseEstimatedIncome)}）'
                      : '無',
                  flex: 2,
                ),
                _cell(
                  '控除対象扶養親族の数',
                  '特定 ${record.specificDependentsCount}人 / 老人 ${record.cohabitingElderlyDependentsCount + record.otherElderlyDependentsCount}人 / 一般 ${record.generalDependentsCount}人 / 16歳未満 ${record.under16DependentsCount}人',
                  flex: 3,
                ),
              ]),
              pw.SizedBox(height: 8),
              _buildBoxRow([
                _cell(
                  '摘要・前職分記載欄',
                  record.previousJobGrossIncome > 0
                      ? '前職分合算（支払者: ${record.previousJobPayerName ?? "前職事業所"} / 支払額 ${_fmtYen(record.previousJobGrossIncome)} / 社保 ${_fmtYen(record.previousJobSocialInsurance)} / 源泉税 ${_fmtYen(record.previousJobWithheldTax)}）'
                      : (record.memo?.isNotEmpty == true
                            ? record.memo!
                            : '年末調整済'),
                ),
              ]),
              pw.SizedBox(height: 14),
              _buildPayerFooter(
                settings,
                recipientName: recipientName,
                sealImageBytes: sealImageBytes,
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  /// ② 給与所得・退職所得に対する源泉徴収簿（A4レポート）PDF生成
  static Future<Uint8List> generateWithholdingLedgerPdf({
    required YearEndTaxRecord record,
    required List<PayrollRecord> yearlyPayrolls,
    required AppSettings settings,
    Uint8List? sealImageBytes,
  }) async {
    final theme = await _loadJapaneseTheme();
    final pdf = pw.Document(theme: theme);
    final recipientName = record.employeeName.isNotEmpty
        ? record.employeeName
        : settings.employeeName;

    final sortedPayrolls = [...yearlyPayrolls]
      ..sort((a, b) => a.scheduledPayDate.compareTo(b.scheduledPayDate));

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                color: PdfColor.fromInt(0xFF102A43),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '${record.yearKey}年分　給与所得・退職所得に対する源泉徴収簿',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '受給者: $recipientName / 税制基準: ${record.appliedTaxRuleVersion}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                '【1. 月別給与・賞与・社会保険料・源泉徴収税額 集計表】',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
                cellStyle: const pw.TextStyle(fontSize: 8),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                headers: [
                  '支給月',
                  '総支給額',
                  '社会保険料計',
                  '社保控除後額',
                  '源泉徴収税額',
                  '年調過不足反映',
                ],
                data: [
                  ...sortedPayrolls.map(
                    (p) => [
                      '${p.scheduledPayDate.month}月',
                      _fmtYen(p.grossPay),
                      _fmtYen(p.totalSocialInsurance),
                      _fmtYen(p.grossPay - p.totalSocialInsurance),
                      _fmtYen(p.incomeTax),
                      _fmtYen(p.yearEndTaxAdjustment),
                    ],
                  ),
                  if (record.previousJobGrossIncome > 0)
                    [
                      '前職合算',
                      _fmtYen(record.previousJobGrossIncome),
                      _fmtYen(record.previousJobSocialInsurance),
                      '-',
                      _fmtYen(record.previousJobWithheldTax),
                      '-',
                    ],
                  [
                    '年間合計',
                    _fmtYen(record.combinedGrossIncome),
                    _fmtYen(
                      record.totalSocialInsurance +
                          record.previousJobSocialInsurance,
                    ),
                    '-',
                    _fmtYen(record.combinedWithheldTax),
                    _fmtYen(record.adjustmentAmount),
                  ],
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                '【2. 年末調整 所得控除・年税額・過不足精算明細】',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              _buildBoxRow([
                _cell(
                  '給与所得控除後の金額',
                  _fmtYen(record.afterEmploymentIncomeDeduction),
                ),
                _cell('所得控除額の合計', _fmtYen(record.totalIncomeDeductions)),
                _cell('課税給与所得金額', _fmtYen(record.taxableIncome)),
              ]),
              pw.SizedBox(height: 4),
              _buildBoxRow([
                _cell('基礎控除', _fmtYen(record.basicDeduction)),
                _cell(
                  '社会保険料等控除(iDeCo含)',
                  _fmtYen(record.socialInsuranceTotalDeduction),
                ),
                _cell(
                  '生命・地震保険料控除',
                  _fmtYen(
                    record.lifeInsuranceDeduction +
                        record.earthquakeInsuranceDeduction,
                  ),
                ),
              ]),
              pw.SizedBox(height: 4),
              _buildBoxRow([
                _cell(
                  '配偶者・扶養・特定親族控除',
                  _fmtYen(record.spouseDeduction + record.dependentDeduction),
                ),
                _cell(
                  '障害者・ひとり親等控除',
                  _fmtYen(record.personalAttributeDeduction),
                ),
                _cell('住宅借入金等特別控除', _fmtYen(record.housingLoanTaxCredit)),
              ]),
              pw.SizedBox(height: 4),
              _buildBoxRow([
                _cell(
                  '年調年税額（復興税込）',
                  _fmtYen(record.calculatedAnnualTax),
                  isBoldValue: true,
                ),
                _cell('既源泉徴収税額合計', _fmtYen(record.combinedWithheldTax)),
                _cell(
                  record.adjustmentAmount >= 0 ? '差引超過額（還付）' : '差引不足額（追加徴収）',
                  '${record.adjustmentAmount >= 0 ? "+" : ""}${_fmtYen(record.adjustmentAmount)}',
                  isBoldValue: true,
                ),
              ]),
              pw.SizedBox(height: 10),
              _buildPayerFooter(
                settings,
                recipientName: recipientName,
                sealImageBytes: sealImageBytes,
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  static pw.Widget _buildBoxRow(List<pw.Widget> children) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: children,
    );
  }

  static pw.Widget _cell(
    String label,
    String value, {
    int flex = 1,
    bool isBoldValue = false,
  }) {
    return pw.Expanded(
      flex: flex,
      child: pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey500, width: 0.6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: const pw.TextStyle(
                fontSize: 7.5,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: isBoldValue
                    ? pw.FontWeight.bold
                    : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildPayerFooter(
    AppSettings settings, {
    required String recipientName,
    Uint8List? sealImageBytes,
  }) {
    final hasSeal = sealImageBytes != null && sealImageBytes.isNotEmpty;
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey600, width: 0.7),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '給与支払者（徴収義務者）',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  '住所・所在地: ${settings.postalCode.isNotEmpty ? "〒${settings.postalCode} " : ""}${settings.address}',
                  style: const pw.TextStyle(fontSize: 8.5),
                ),
                if (settings.phoneNumber.isNotEmpty)
                  pw.Text(
                    '電話番号: ${settings.phoneNumber}',
                    style: const pw.TextStyle(fontSize: 8.5),
                  ),
                pw.Text(
                  '名称・氏名: ${settings.companyName}　受給者: ${settings.employeeName}',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (hasSeal) ...[
            pw.SizedBox(width: 12),
            pw.Container(
              width: 44,
              height: 44,
              alignment: pw.Alignment.center,
              child: pw.Image(
                pw.MemoryImage(sealImageBytes),
                fit: pw.BoxFit.contain,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
