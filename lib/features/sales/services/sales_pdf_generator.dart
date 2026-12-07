import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/tax_rounding_helper.dart';
import '../../../core/vault/receipt_storage_repository.dart';
import '../../settings/settings_provider.dart';
import '../sales_model.dart';

/// 📄 見積書・適格請求書 PDF 動的生成サービス (`spec_sales-v5.md` 3.5 準拠)
///
/// テキストスナップショット（SalesRecord / IssuerSnapshot / ClientSnapshot）と
/// 分離ストレージの自社印影画像、アセット同梱 Noto Sans JP フォントから
/// 完全オフラインで A4 サイズの帳票 PDF バイナリ (`Uint8List`) を生成します。
class SalesPdfGenerator {
  final ReceiptStorageRepository _receiptStorage;

  SalesPdfGenerator(this._receiptStorage);

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  final NumberFormat _yenFmt = NumberFormat('#,##0');
  final DateFormat _dateFmt = DateFormat('yyyy年MM月dd日');

  Future<void> _ensureFontsLoaded() async {
    if (_cachedRegularFont != null && _cachedBoldFont != null) return;
    final regularData = await rootBundle.load(
      'assets/fonts/NotoSansJP-Regular.ttf',
    );
    final boldData = await rootBundle.load('assets/fonts/NotoSansJP-Bold.ttf');
    _cachedRegularFont = pw.Font.ttf(regularData);
    _cachedBoldFont = pw.Font.ttf(boldData);
  }

  /// SalesRecord から帳票 PDF (`Uint8List`) を生成（データ・日付は一切変更しない）
  Future<Uint8List> generateDocumentPdf({
    required SalesRecord record,
    required AppSettings currentSettings,
    int? historyVersionNumber,
  }) async {
    await _ensureFontsLoaded();

    final isEstimate = record.isEstimateRecord;
    final issuer =
        record.issuerSnapshot ??
        IssuerSnapshot(
          companyName: currentSettings.companyName,
          postalCode: currentSettings.postalCode,
          address: currentSettings.address,
          phoneNumber: currentSettings.phoneNumber,
          invoiceNumber: currentSettings.invoiceNumber,
          bankAccountInfo: currentSettings.bankAccountInfo,
          companySealId: currentSettings.companySealId,
        );

    // 見積書（未確定帳票）やスナップショット側に印影IDが未設定の場合は、
    // 最新の共通設定（currentSettings.companySealId）をフォールバックとして使用
    final effectiveSealId =
        (isEstimate ||
            issuer.companySealId == null ||
            issuer.companySealId!.isEmpty)
        ? (currentSettings.companySealId ?? issuer.companySealId)
        : issuer.companySealId;

    final Uint8List? sealBytes = await _receiptStorage.loadBinary(
      tenantId: record.tenantId,
      blobId: effectiveSealId,
    );

    final doc = pw.Document(
      title: '${isEstimate ? '御見積書' : '適格請求書'}_${record.displayCode}',
      author: issuer.companyName,
    );

    final baseStyle = pw.TextStyle(
      font: _cachedRegularFont,
      fontSize: 9.5,
      color: PdfColors.grey900,
    );
    final boldStyle = pw.TextStyle(
      font: _cachedBoldFont,
      fontSize: 9.5,
      color: PdfColors.grey900,
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 34),
        theme: pw.ThemeData.withFont(
          base: _cachedRegularFont!,
          bold: _cachedBoldFont!,
        ),
        build: (context) => [
          _buildTitleBanner(
            isEstimate: isEstimate,
            record: record,
            historyVersionNumber: historyVersionNumber,
          ),
          pw.SizedBox(height: 16),
          _buildPartyHeader(
            isEstimate: isEstimate,
            record: record,
            issuer: issuer,
            sealBytes: sealBytes,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 14),
          _buildSummaryHighlightBox(
            isEstimate: isEstimate,
            record: record,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 14),
          _buildItemsTable(
            record: record,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          pw.SizedBox(height: 12),
          _buildTaxAndTotalsRow(
            isEstimate: isEstimate,
            record: record,
            baseStyle: baseStyle,
            boldStyle: boldStyle,
          ),
          if (!isEstimate && issuer.bankAccountInfo.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _buildBankAccountBox(
              issuer: issuer,
              baseStyle: baseStyle,
              boldStyle: boldStyle,
            ),
          ],
          if (record.memo != null && record.memo!.trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            _buildMemoBox(
              memo: record.memo!,
              baseStyle: baseStyle,
              boldStyle: boldStyle,
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _buildTitleBanner({
    required bool isEstimate,
    required SalesRecord record,
    int? historyVersionNumber,
  }) {
    final titleText = isEstimate ? '御 見 積 書' : '請 求 書';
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
                titleText,
                style: pw.TextStyle(
                  font: _cachedBoldFont,
                  fontSize: 16,
                  color: PdfColors.white,
                  letterSpacing: 4,
                ),
              ),
              pw.Row(
                children: [
                  if (historyVersionNumber != null)
                    pw.Container(
                      margin: const pw.EdgeInsets.only(right: 8),
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: pw.BoxDecoration(
                        color: const PdfColor.fromInt(0xFFF18F01),
                        borderRadius: pw.BorderRadius.circular(3),
                      ),
                      child: pw.Text(
                        '第$historyVersionNumber版 (履歴再現)',
                        style: pw.TextStyle(
                          font: _cachedBoldFont,
                          fontSize: 8,
                          color: PdfColors.white,
                        ),
                      ),
                    ),
                  pw.Text(
                    'No. ${record.displayCode}',
                    style: pw.TextStyle(
                      font: _cachedRegularFont,
                      fontSize: 9.5,
                      color: PdfColors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildPartyHeader({
    required bool isEstimate,
    required SalesRecord record,
    required IssuerSnapshot issuer,
    required Uint8List? sealBytes,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final client = record.clientSnapshot;
    final issueDate = isEstimate
        ? (record.estimateDate ?? record.createdAt)
        : (record.invoiceDate ?? record.createdAt);

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        // 左側：取引先宛名ブロック
        pw.Expanded(
          flex: 5,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (client.postalCode.trim().isNotEmpty)
                pw.Text('〒${client.postalCode}', style: baseStyle),
              if (client.address.trim().isNotEmpty)
                pw.Text(client.address, style: baseStyle),
              pw.SizedBox(height: 4),
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 4),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey800, width: 1),
                  ),
                ),
                child: pw.Text(
                  '${client.clientName}  ${client.honorific}',
                  style: boldStyle.copyWith(fontSize: 13),
                ),
              ),
              if (client.departmentName.trim().isNotEmpty ||
                  client.contactPerson.trim().isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  '${client.departmentName} ${client.contactPerson}'.trim(),
                  style: baseStyle,
                ),
              ],
              pw.SizedBox(height: 10),
              pw.Text(
                isEstimate ? '下記の通り御見積申し上げます。' : '下記の通り御請求申し上げます。',
                style: baseStyle,
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 24),
        // 右側：発行日・発行者情報・印影合成ブロック（印影未登録時は枠非表示で右詰め）
        pw.Expanded(
          flex: 5,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                '${isEstimate ? '見積日' : '請求日'}: ${_dateFmt.format(issueDate)}',
                style: baseStyle,
              ),
              if (!isEstimate && record.expectedPayDate != null)
                pw.Text(
                  'お支払期限: ${_dateFmt.format(record.expectedPayDate!)}',
                  style: boldStyle,
                ),
              if (record.sourceEstimateDisplayCode != null &&
                  record.sourceEstimateDisplayCode!.trim().isNotEmpty)
                pw.Text(
                  '見積番号: ${record.sourceEstimateDisplayCode}',
                  style: baseStyle.copyWith(fontSize: 8.5),
                ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          issuer.companyName,
                          style: boldStyle.copyWith(fontSize: 11),
                          textAlign: pw.TextAlign.right,
                        ),
                        if (issuer.invoiceNumber.trim().isNotEmpty)
                          pw.Text(
                            '登録番号: ${issuer.invoiceNumber}',
                            style: baseStyle.copyWith(fontSize: 8.5),
                          ),
                        if (issuer.postalCode.trim().isNotEmpty)
                          pw.Text(
                            '〒${issuer.postalCode}',
                            style: baseStyle.copyWith(fontSize: 8.5),
                          ),
                        if (issuer.address.trim().isNotEmpty)
                          pw.Text(
                            issuer.address,
                            style: baseStyle.copyWith(fontSize: 8.5),
                            textAlign: pw.TextAlign.right,
                          ),
                        if (issuer.phoneNumber.trim().isNotEmpty)
                          pw.Text(
                            'TEL: ${issuer.phoneNumber}',
                            style: baseStyle.copyWith(fontSize: 8.5),
                          ),
                      ],
                    ),
                  ),
                  if (sealBytes != null) ...[
                    pw.SizedBox(width: 8),
                    pw.Image(
                      pw.MemoryImage(sealBytes),
                      width: 52,
                      height: 52,
                      fit: pw.BoxFit.contain,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildSummaryHighlightBox({
    required bool isEstimate,
    required SalesRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final grossTotal = record.subtotalAmount + record.taxAmount;
    final hasWithholding = record.withholdingTaxAmount > 0;
    final displayAmount = hasWithholding ? record.totalClaimAmount : grossTotal;

    String periodText = '';
    if (record.contractStartDate != null && record.contractEndDate != null) {
      periodText =
          '${_dateFmt.format(record.contractStartDate!)} 〜 ${_dateFmt.format(record.contractEndDate!)}';
    } else if (record.contractStartDate != null) {
      periodText = _dateFmt.format(record.contractStartDate!);
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text('件名: ', style: boldStyle),
              pw.Expanded(child: pw.Text(record.title, style: boldStyle)),
            ],
          ),
          if (periodText.isNotEmpty) ...[
            pw.SizedBox(height: 3),
            pw.Row(
              children: [
                pw.Text('対象期間: ', style: baseStyle.copyWith(fontSize: 8.5)),
                pw.Text(periodText, style: baseStyle.copyWith(fontSize: 8.5)),
              ],
            ),
          ],
          pw.Divider(color: PdfColors.grey400, height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                isEstimate
                    ? '御見積金額（税込）'
                    : (hasWithholding ? '差引ご請求金額（お振込金額）' : 'ご請求金額（税込）'),
                style: boldStyle.copyWith(fontSize: 11),
              ),
              pw.Text(
                '¥ ${_yenFmt.format(displayAmount.round())} -',
                style: boldStyle.copyWith(fontSize: 15),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _buildItemsTable({
    required SalesRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    final amountHeader = record.taxMode == TaxCalculationMode.taxIncluded
        ? '金額（税込）'
        : '金額（税抜）';
    final headers = ['品目・作業内容', '数量', '単位', '単価', '税率', amountHeader];
    final rows = record.items.map((item) {
      final rateLabel = item.taxCategory == SalesTaxCategory.reduced8
          ? '8%※'
          : (item.taxCategory == SalesTaxCategory.standard10 ? '10%' : '対象外');
      final qtyStr = item.quantity % 1 == 0
          ? item.quantity.toInt().toString()
          : item.quantity.toString();

      return [
        item.itemName,
        qtyStr,
        item.unit,
        '¥${_yenFmt.format(item.unitPrice.round())}',
        rateLabel,
        '¥${_yenFmt.format(item.lineAmount.round())}',
      ];
    }).toList();

    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: boldStyle.copyWith(color: PdfColors.white, fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(
        color: PdfColor.fromInt(0xFF102A43),
      ),
      cellStyle: baseStyle.copyWith(fontSize: 8.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: {
        0: const pw.FlexColumnWidth(4.2),
        1: const pw.FlexColumnWidth(1.0),
        2: const pw.FlexColumnWidth(0.9),
        3: const pw.FlexColumnWidth(1.6),
        4: const pw.FlexColumnWidth(1.0),
        5: const pw.FlexColumnWidth(1.8),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerRight,
        2: pw.Alignment.center,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.center,
        5: pw.Alignment.centerRight,
      },
    );
  }

  pw.Widget _buildTaxAndTotalsRow({
    required bool isEstimate,
    required SalesRecord record,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    // SalesCalculator & TaxRoundingHelper を用いて外税・内税どちらでも
    // 税率別（10% / 8% / 0%）の税抜対価合計と消費税額をインボイス要件通りに集計
    final subtotals = SalesCalculator.calculateSubtotalsByTaxCategory(
      record.items,
      record.taxMode,
    );
    final base10 = subtotals[SalesTaxCategory.standard10] ?? 0.0;
    final base8 = subtotals[SalesTaxCategory.reduced8] ?? 0.0;
    final base0 = subtotals[SalesTaxCategory.exempt0] ?? 0.0;

    final tax10 = base10 != 0
        ? TaxRoundingHelper.calcConsumptionTax(
            amount: base10,
            rate: 0.10,
            isTaxIncluded: false,
          )
        : 0.0;
    final tax8 = base8 != 0
        ? TaxRoundingHelper.calcConsumptionTax(
            amount: base8,
            rate: 0.08,
            isTaxIncluded: false,
          )
        : 0.0;
    final grossTotal = record.subtotalAmount + record.taxAmount;
    final hasWithholding = record.withholdingTaxAmount > 0;

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // 左側：インボイス税率別内訳表
        pw.Expanded(
          flex: 5,
          child: pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '【税率別内訳（インボイス記載事項）】',
                  style: boldStyle.copyWith(fontSize: 8),
                ),
                pw.SizedBox(height: 4),
                if (base10 != 0)
                  pw.Text(
                    '10%対象: 税抜 ¥${_yenFmt.format(base10.round())} / 消費税 ¥${_yenFmt.format(tax10.round())}',
                    style: baseStyle.copyWith(fontSize: 8),
                  ),
                if (base8 != 0)
                  pw.Text(
                    ' 8%対象: 税抜 ¥${_yenFmt.format(base8.round())} / 消費税 ¥${_yenFmt.format(tax8.round())}',
                    style: baseStyle.copyWith(fontSize: 8),
                  ),
                if (base0 != 0)
                  pw.Text(
                    '対象外等: 税抜 ¥${_yenFmt.format(base0.round())} / 消費税 ¥0',
                    style: baseStyle.copyWith(fontSize: 8),
                  ),
                if (base8 != 0) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                    '※は軽減税率対象品目です。',
                    style: baseStyle.copyWith(fontSize: 7.5),
                  ),
                ],
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 16),
        // 右側：小計・消費税・源泉徴収・差引合計表
        pw.Expanded(
          flex: 5,
          child: pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            children: [
              _summaryTableRow(
                '小計（税抜）',
                '¥${_yenFmt.format(record.subtotalAmount.round())}',
                baseStyle,
                baseStyle,
              ),
              _summaryTableRow(
                '消費税合計',
                '¥${_yenFmt.format(record.taxAmount.round())}',
                baseStyle,
                baseStyle,
              ),
              _summaryTableRow(
                '合計（税込）',
                '¥${_yenFmt.format(grossTotal.round())}',
                boldStyle,
                boldStyle,
              ),
              if (hasWithholding) ...[
                _summaryTableRow(
                  '源泉徴収税額',
                  '- ¥${_yenFmt.format(record.withholdingTaxAmount.round())}',
                  baseStyle,
                  baseStyle,
                ),
                _summaryTableRow(
                  isEstimate ? '差引御見積額' : '差引ご請求額',
                  '¥${_yenFmt.format(record.totalClaimAmount.round())}',
                  boldStyle,
                  boldStyle,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  pw.TableRow _summaryTableRow(
    String label,
    String value,
    pw.TextStyle labelStyle,
    pw.TextStyle valueStyle,
  ) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(label, style: labelStyle.copyWith(fontSize: 8.5)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Text(
            value,
            style: valueStyle.copyWith(fontSize: 8.5),
            textAlign: pw.TextAlign.right,
          ),
        ),
      ],
    );
  }

  pw.Widget _buildBankAccountBox({
    required IssuerSnapshot issuer,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('【お振込先口座】', style: boldStyle.copyWith(fontSize: 8.5)),
          pw.SizedBox(height: 3),
          pw.Text(
            issuer.bankAccountInfo,
            style: baseStyle.copyWith(fontSize: 8.5),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildMemoBox({
    required String memo,
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('【備考】', style: boldStyle.copyWith(fontSize: 8.5)),
          pw.SizedBox(height: 3),
          pw.Text(memo, style: baseStyle.copyWith(fontSize: 8.5)),
        ],
      ),
    );
  }
}
