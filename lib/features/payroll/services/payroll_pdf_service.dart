import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/vault/receipt_storage_repository.dart';
import '../../settings/settings_provider.dart';
import '../payroll_model.dart';

/// 📄 給与支払明細書・賞与支払明細書 PDF 動的生成サービス (`PayrollPdfGenerator`)
///
/// `PayrollRecord` と `AppSettings`（事業者情報・自社印影）から
/// 完全オフラインで A4 縦 1枚完結の支払明細書 PDF を生成します。
class PayrollPdfService {
  const PayrollPdfService._();

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  static final NumberFormat _yenFmt = NumberFormat('#,###');
  static final DateFormat _dateFmt = DateFormat('yyyy年MM月dd日');

  static Future<({pw.Font regular, pw.Font bold})> _loadJapaneseFonts() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) {
      return (regular: _cachedRegularFont!, bold: _cachedBoldFont!);
    }
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    _cachedRegularFont = pw.Font.ttf(regularData);
    _cachedBoldFont = pw.Font.ttf(boldData);
    return (regular: _cachedRegularFont!, bold: _cachedBoldFont!);
  }

  /// A4 縦 1枚完結「給与支払明細書 / 賞与支払明細書」PDF バイト列を生成する
  static Future<Uint8List> generatePayslipPdf({
    required PayrollRecord record,
    required AppSettings appSettings,
    Uint8List? companySealBytes,
  }) async {
    final fonts = await _loadJapaneseFonts();
    final isBonus = record.isBonus;

    Uint8List? sealBytes = companySealBytes;
    if (sealBytes == null &&
        appSettings.companySealId != null &&
        appSettings.companySealId!.isNotEmpty) {
      try {
        sealBytes = await ReceiptStorageRepository().loadBinary(
          tenantId: record.tenantId,
          blobId: appSettings.companySealId,
        );
      } catch (_) {
        sealBytes = null;
      }
    }

    final baseStyle = pw.TextStyle(
      font: fonts.regular,
      fontSize: 9.0,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: fonts.bold,
      fontSize: 9.0,
      color: PdfColors.grey900,
    );

    final docTitle = isBonus
        ? '${record.effectiveTitle}_支払明細書_${record.displayCode}'
        : '給与支払明細書_${record.monthKey}_${record.displayCode}';

    final pdf = pw.Document(
      title: docTitle,
      author: appSettings.companyName,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 34, vertical: 30),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBanner(record: record, boldStyle: boldStyle),
              pw.SizedBox(height: 14),
              _buildRecipientAndIssuerRow(
                record: record,
                appSettings: appSettings,
                sealBytes: sealBytes,
                baseStyle: baseStyle,
                boldStyle: boldStyle,
              ),
              pw.SizedBox(height: 14),
              _buildNetPayHighlightBox(
                record: record,
                baseStyle: baseStyle,
                boldStyle: boldStyle,
              ),
              pw.SizedBox(height: 14),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: _buildEarningsTable(
                      record: record,
                      baseStyle: baseStyle,
                      boldStyle: boldStyle,
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: _buildDeductionsTable(
                      record: record,
                      baseStyle: baseStyle,
                      boldStyle: boldStyle,
                    ),
                  ),
                ],
              ),
              if (!isBonus || record.yearEndTaxAdjustment != 0) ...[
                pw.SizedBox(height: 12),
                _buildAdjustmentsAndSettlementTable(
                  record: record,
                  baseStyle: baseStyle,
                  boldStyle: boldStyle,
                ),
              ],
              if ((record.memo ?? '').trim().isNotEmpty) ...[
                pw.SizedBox(height: 12),
                _buildMemoBox(
                  memo: record.memo!.trim(),
                  baseStyle: baseStyle,
                  boldStyle: boldStyle,
                ),
              ],
              pw.Spacer(),
              _buildFooter(record: record, baseStyle: baseStyle),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static String _formatYen(double amount, {bool showPlusSign = false}) {
    final rounded = amount.round();
    final absStr = '¥${_yenFmt.format(rounded.abs())}';
    if (rounded < 0) return '-$absStr';
    if (showPlusSign && rounded > 0) return '+$absStr';
    return absStr;
  }

  static pw.Widget _buildHeaderBanner({
    required PayrollRecord record,
    required pw.TextStyle boldStyle,
  }) {
    final isBonus = record.isBonus;
    final bannerTitle = isBonus ? '賞 与 支 払 明 細 書' : '給 与 支 払 明 細 書';
    final periodLabel = isBonus
        ? '${record.effectiveTitle}（${record.monthKey.replaceAll('-', '年')}月支給）'
        : '${record.monthKey.replaceAll('-', '年')}月分';

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 9, horizontal: 14),
      decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF102A43)),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            bannerTitle,
            style: boldStyle.copyWith(
              fontSize: 15,
              color: PdfColors.white,
              letterSpacing: 3,
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                periodLabel,
                style: boldStyle.copyWith(fontSize: 10, color: PdfColors.white),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '管理番号: ${record.displayCode}',
                style: boldStyle.copyWith(
                  fontSize: 8,
                  color: PdfColors.grey300,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildRecipientAndIssuerRow({
    required PayrollRecord record,
    required AppSettings appSettings,
    required Uint8List? sealBytes,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final recipientName = record.employeeName.trim().isNotEmpty
        ? record.employeeName.trim()
        : (appSettings.employeeName.trim().isNotEmpty
              ? appSettings.employeeName.trim()
              : '受給者');
    final companyName = appSettings.companyName.trim().isNotEmpty
        ? appSettings.companyName.trim()
        : '事業者名未設定';

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // 左側：受給者情報・支給日・扶養親族数
        pw.Expanded(
          flex: 6,
          child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '$recipientName  殿',
                  style: boldStyle.copyWith(fontSize: 12),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  '支給予定日: ${_dateFmt.format(record.scheduledPayDate)}',
                  style: baseStyle,
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '扶養親族等の数: ${record.dependentsCountSnapshot} 人（甲欄適用）',
                  style: baseStyle,
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '支給ステータス: ${record.payrollStatus.label}',
                  style: baseStyle,
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 14),
        // 右側：発行日・会社情報・会社印影合成
        pw.Expanded(
          flex: 5,
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      '発行日: ${_dateFmt.format(DateTime.now())}',
                      style: baseStyle.copyWith(fontSize: 8),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      companyName,
                      style: boldStyle.copyWith(fontSize: 10.5),
                      textAlign: pw.TextAlign.right,
                    ),
                    if (appSettings.postalCode.trim().isNotEmpty)
                      pw.Text(
                        '〒${appSettings.postalCode.trim()}',
                        style: baseStyle.copyWith(fontSize: 8),
                      ),
                    if (appSettings.address.trim().isNotEmpty)
                      pw.Text(
                        appSettings.address.trim(),
                        style: baseStyle.copyWith(fontSize: 8),
                        textAlign: pw.TextAlign.right,
                      ),
                    if (appSettings.phoneNumber.trim().isNotEmpty)
                      pw.Text(
                        'TEL: ${appSettings.phoneNumber.trim()}',
                        style: baseStyle.copyWith(fontSize: 8),
                      ),
                  ],
                ),
              ),
              if (sealBytes != null && sealBytes.isNotEmpty) ...[
                pw.SizedBox(width: 6),
                pw.Image(
                  pw.MemoryImage(sealBytes),
                  width: 46,
                  height: 46,
                  fit: pw.BoxFit.contain,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildNetPayHighlightBox({
    required PayrollRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final label = record.isBonus ? '賞与 差引手取支給額（振込支給額）' : '差引手取支給額（振込支給額）';
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFF0F4F8),
        border: pw.Border.all(
          color: const PdfColor.fromInt(0xFF102A43),
          width: 1.2,
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: boldStyle.copyWith(fontSize: 11)),
          pw.Text(
            _formatYen(record.netPay),
            style: boldStyle.copyWith(
              fontSize: 15,
              color: const PdfColor.fromInt(0xFF102A43),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildKeyValueTable({
    required String headerTitle,
    required List<({String label, String value, bool isTotal})> rows,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(3),
        1: pw.FlexColumnWidth(2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF102A43),
          ),
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              child: pw.Text(
                headerTitle,
                style: boldStyle.copyWith(color: PdfColors.white, fontSize: 9),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              child: pw.Text(
                '金額',
                textAlign: pw.TextAlign.right,
                style: boldStyle.copyWith(color: PdfColors.white, fontSize: 9),
              ),
            ),
          ],
        ),
        ...rows.map((row) {
          return pw.TableRow(
            decoration: row.isTotal
                ? const pw.BoxDecoration(color: PdfColors.grey200)
                : null,
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4.5,
                ),
                child: pw.Text(
                  row.label,
                  style: row.isTotal ? boldStyle : baseStyle,
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4.5,
                ),
                child: pw.Text(
                  row.value,
                  textAlign: pw.TextAlign.right,
                  style: row.isTotal ? boldStyle : baseStyle,
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  static pw.Widget _buildEarningsTable({
    required PayrollRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final isBonus = record.isBonus;
    final rows = <({String label, String value, bool isTotal})>[
      (
        label: isBonus ? '賞与総支給額' : '基本給・役員報酬',
        value: _formatYen(record.baseSalary),
        isTotal: false,
      ),
      if (!isBonus) ...[
        (label: '残業手当', value: _formatYen(record.overtimePay), isTotal: false),
        (label: '各種手当', value: _formatYen(record.allowances), isTotal: false),
      ],
      (
        label: isBonus ? '賞与総支給額 合計' : '課税総支給額 合計',
        value: _formatYen(record.grossPay),
        isTotal: true,
      ),
    ];

    return _buildKeyValueTable(
      headerTitle: isBonus ? '賞与支給の部' : '支給の部',
      rows: rows,
      baseStyle: baseStyle,
      boldStyle: boldStyle,
    );
  }

  static pw.Widget _buildDeductionsTable({
    required PayrollRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = <({String label, String value, bool isTotal})>[
      (
        label: '健康保険料',
        value: _formatYen(record.healthInsurance),
        isTotal: false,
      ),
      (
        label: '介護保険料',
        value: _formatYen(record.nursingCareInsurance),
        isTotal: false,
      ),
      (
        label: '厚生年金保険料',
        value: _formatYen(record.welfarePension),
        isTotal: false,
      ),
      (
        label: '雇用保険料',
        value: _formatYen(record.employmentInsurance),
        isTotal: false,
      ),
      (
        label: record.isBonus ? '賞与源泉所得税' : '源泉所得税',
        value: _formatYen(record.incomeTax),
        isTotal: false,
      ),
      if (!record.isBonus)
        (label: '住民税', value: _formatYen(record.residentTax), isTotal: false),
      (
        label: 'その他控除',
        value: _formatYen(record.otherDeductions),
        isTotal: false,
      ),
      (label: '控除合計', value: _formatYen(record.totalDeductions), isTotal: true),
    ];

    return _buildKeyValueTable(
      headerTitle: '控除の部',
      rows: rows,
      baseStyle: baseStyle,
      boldStyle: boldStyle,
    );
  }

  static pw.Widget _buildAdjustmentsAndSettlementTable({
    required PayrollRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final rows = <({String label, String value, bool isTotal})>[
      if (!record.isBonus)
        (
          label: '立替経費精算（非課税合算分）',
          value: _formatYen(record.reimbursedExpenseTotal, showPlusSign: true),
          isTotal: false,
        ),
      (
        label: '年末調整過不足（+還付 / -徴収）',
        value: _formatYen(record.yearEndTaxAdjustment, showPlusSign: true),
        isTotal: false,
      ),
    ];

    return _buildKeyValueTable(
      headerTitle: '精算・年末調整の部',
      rows: rows,
      baseStyle: baseStyle,
      boldStyle: boldStyle,
    );
  }

  static pw.Widget _buildMemoBox({
    required String memo,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('備考', style: boldStyle.copyWith(fontSize: 8.5)),
          pw.SizedBox(height: 3),
          pw.Text(memo, style: baseStyle.copyWith(fontSize: 8.5)),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter({
    required PayrollRecord record,
    required pw.TextStyle baseStyle,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '※本書は所得税法第231条に基づく支払明細書として発行されています。',
              style: baseStyle.copyWith(
                fontSize: 7.5,
                color: PdfColors.grey600,
              ),
            ),
            pw.Text(
              'SOHO LIFE Payroll System',
              style: baseStyle.copyWith(
                fontSize: 7.5,
                color: PdfColors.grey600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
