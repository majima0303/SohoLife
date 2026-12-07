import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';
import 'sales_quick_sheet.dart';

/// 💰 販売・売上管理 詳細一覧画面 (SalesDetailPage)
class SalesDetailPage extends ConsumerStatefulWidget {
  const SalesDetailPage({super.key});

  @override
  ConsumerState<SalesDetailPage> createState() => _SalesDetailPageState();
}

class _SalesDetailPageState extends ConsumerState<SalesDetailPage> {
  String _searchQuery = '';

  /// 画面表示ステータスラベル（見積中 / 受注済 / 請求待ち / 請求済 / 入金完了 / 取消済 / 貸倒済）でフィルタ
  String? _selectedStatusLabelFilter;

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.fromMode(appSettings.themeMode);
    final fiscalYear = ref.watch(selectedSalesFiscalYearProvider);
    final fiscalEndMonth = ref.watch(effectiveFiscalEndMonthProvider);
    final monthRange = ref.watch(selectedSalesMonthRangeProvider);

    final isFiscalYearClosed = accSettings.closedFiscalYears.contains(
      fiscalYear,
    );

    final fiscalYearRecords = ref.watch(fiscalYearSalesProvider);
    final periodRecords = ref.watch(periodFilteredSalesProvider);

    double confirmedSales = 0.0;
    double outstandingReceivable = 0.0;
    double actualReceived = 0.0;
    double withholdingTotal = 0.0;

    for (final r in fiscalYearRecords) {
      if (r.salesStatus == SalesStatus.billed ||
          r.salesStatus == SalesStatus.received) {
        confirmedSales += r.totalClaimAmount;
      }
      if (r.salesStatus == SalesStatus.billed) {
        outstandingReceivable += r.remainingReceivableBalance;
      }
      actualReceived += r.actualReceivedAmount;
      withholdingTotal += r.withholdingTaxAmount;
    }

    final filteredRecords = periodRecords.where((r) {
      if (_selectedStatusLabelFilter != null &&
          r.displayStatusLabel != _selectedStatusLabelFilter) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = r.title.toLowerCase().contains(q);
        final matchClient = r.clientSnapshot.clientName.toLowerCase().contains(
          q,
        );
        final matchDept = r.clientSnapshot.departmentName
            .toLowerCase()
            .contains(q);
        final matchContact = r.clientSnapshot.contactPerson
            .toLowerCase()
            .contains(q);
        final matchCode = r.displayCode.toLowerCase().contains(q);
        final matchParentCode =
            r.sourceEstimateDisplayCode?.toLowerCase().contains(q) ?? false;
        final matchMemo = r.memo?.toLowerCase().contains(q) ?? false;
        return matchTitle ||
            matchClient ||
            matchDept ||
            matchContact ||
            matchCode ||
            matchParentCode ||
            matchMemo;
      }
      return true;
    }).toList();
    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.sales,
        title: '販売・売上管理',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.flightOrange),
            tooltip: '新規作成',
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const SalesQuickSheet(),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FiscalPeriodSelector(
            palette: palette,
            fiscalYear: fiscalYear,
            fiscalEndMonth: fiscalEndMonth,
            startMonthIndex: monthRange.start,
            endMonthIndex: monthRange.end,
            onFiscalYearChanged: (newYear) {
              ref.read(selectedSalesFiscalYearProvider.notifier).state =
                  newYear;
              ref.read(selectedSalesMonthRangeProvider.notifier).state = (
                start: 0,
                end: 11,
              );
            },
            onRangeChanged: (startIdx, endIdx) {
              ref.read(selectedSalesMonthRangeProvider.notifier).state = (
                start: startIdx,
                end: endIdx,
              );
            },
          ),
          if (isFiscalYearClosed) ...[
            const SizedBox(height: 10),
            const SohoLockBanner(
              message: '年度末繰越済みの確定年度のため、入金・赤伝取消・削除・金額変更はロックされています。',
            ),
          ],
          const SizedBox(height: 12),

          _buildKpiSection(
            palette,
            confirmedSales,
            outstandingReceivable,
            actualReceived,
            withholdingTotal,
          ),
          const SizedBox(height: 16),

          _buildSearchAndFilterSection(palette),
          const SizedBox(height: 12),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '📋 販売・売上明細一覧 (${filteredRecords.length}件)',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (filteredRecords.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              alignment: Alignment.center,
              child: Text(
                '該当する販売明細はありません',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            )
          else
            ...filteredRecords.map(
              (rec) => _buildRecordCard(
                palette,
                rec,
                fiscalEndMonth: fiscalEndMonth,
                closedFiscalYears: accSettings.closedFiscalYears,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKpiSection(
    AppThemePalette palette,
    double confirmedSales,
    double receivable,
    double actualReceived,
    double withholding,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                palette,
                '売上高 (当年度・発生主義)',
                CurrencyFormatter.format(confirmedSales),
                AppColors.flightOrange,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildKpiCard(
                palette,
                '売掛金残高 (未回収)',
                CurrencyFormatter.format(receivable),
                receivable > 0 ? Colors.redAccent : palette.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                palette,
                '着金額 (当年度・現金主義)',
                CurrencyFormatter.format(actualReceived),
                AppColors.successGreen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildKpiCard(
                palette,
                '源泉徴収累計 (当年度)',
                CurrencyFormatter.format(withholding),
                palette.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiCard(
    AppThemePalette palette,
    String label,
    String value,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: palette.textSecondary, fontSize: 10),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              fontFamily: 'Monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterSection(AppThemePalette palette) {
    const statusLabels = ['見積中', '受注済', '請求待ち', '請求済', '入金完了', '取消済', '貸倒済'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          decoration: InputDecoration(
            hintText: '件名・取引先・管理コード・メモで検索',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            isDense: true,
            filled: true,
            fillColor: palette.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.border),
            ),
          ),
          style: TextStyle(fontSize: 12, color: palette.textPrimary),
          onChanged: (val) => setState(() => _searchQuery = val),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilterChip(
              label: const Text('すべて', style: TextStyle(fontSize: 11)),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              selected: _selectedStatusLabelFilter == null,
              onSelected: (_) =>
                  setState(() => _selectedStatusLabelFilter = null),
            ),
            ...statusLabels.map((label) {
              return FilterChip(
                label: Text(label, style: const TextStyle(fontSize: 11)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                selected: _selectedStatusLabelFilter == label,
                onSelected: (sel) {
                  setState(() {
                    _selectedStatusLabelFilter = sel ? label : null;
                  });
                },
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildRecordCard(
    AppThemePalette palette,
    SalesRecord record, {
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) {
    final baseDate =
        record.invoiceDate ?? record.estimateDate ?? record.createdAt;
    final isRecordClosed = BusinessDayHelper.isClosedFiscalYear(
      targetDate: baseDate,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: closedFiscalYears,
    );

    Color statusColor = palette.textSecondary;
    if (record.salesStatus == SalesStatus.billed) {
      statusColor = AppColors.flightOrange;
    }
    if (record.salesStatus == SalesStatus.received) {
      statusColor = AppColors.successGreen;
    }
    if (record.salesStatus == SalesStatus.cancelled) {
      statusColor = Colors.grey;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              record.remainingReceivableBalance > 0 &&
                  record.salesStatus == SalesStatus.billed
              ? AppColors.flightOrange
              : palette.border,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    record.displayCode,
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (record.auditLogs.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blueGrey.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '第${record.auditLogs.length + 1}版',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 9,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  if (record.sourceEstimateDisplayCode != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.flightOrange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '親見積: ${record.sourceEstimateDisplayCode}',
                        style: const TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 9,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  record.displayStatusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            record.title,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '${record.clientSnapshot.clientName} ${record.clientSnapshot.honorific}',
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                record.invoiceDate != null
                    ? '請求日: ${DateFormat('yyyy/MM/dd').format(record.invoiceDate!)}'
                    : record.estimateDate != null
                    ? '見積日: ${DateFormat('yyyy/MM/dd').format(record.estimateDate!)}'
                    : '作成日: ${DateFormat('yyyy/MM/dd').format(record.createdAt)}',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 10,
                  fontFamily: 'Monospace',
                ),
              ),
              Text(
                CurrencyFormatter.format(record.totalClaimAmount),
                style: const TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          if (record.salesStatus == SalesStatus.billed &&
              record.paymentHistory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '一部入金済 (残売掛金: ${CurrencyFormatter.format(record.remainingReceivableBalance)})',
                style: const TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
            ),
          const Divider(),

          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (record.salesStatus != SalesStatus.cancelled &&
                  record.salesStatus != SalesStatus.badDebt)
                TextButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => SohoDocumentPreviewPage(
                          title:
                              '${record.isEstimateRecord ? '御見積書' : '適格請求書'} (${record.displayCode})',
                          pdfFileName: '${record.displayCode}.pdf',
                          buildPdf: (_) => ref
                              .read(salesPdfGeneratorProvider)
                              .generateDocumentPdf(
                                record: record,
                                currentSettings: ref.read(settingsProvider),
                              ),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 14),
                  label: Text(
                    record.isEstimateRecord ? '見積書PDF' : '請求書PDF',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              TextButton(
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => SalesQuickSheet(editRecord: record),
                  );
                },
                child: Text(
                  isRecordClosed ? '詳細閲覧' : '編集',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              if (!isRecordClosed && record.isEstimateRecord)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () {
                    final draftInvoice = ref
                        .read(salesRecordListProvider.notifier)
                        .buildDraftInvoiceFromEstimate(record);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => SalesQuickSheet(
                        editRecord: draftInvoice,
                        isNewFromEstimate: true,
                      ),
                    );
                  },
                  icon: const Icon(Icons.post_add_rounded, size: 14),
                  label: const Text('請求作成', style: TextStyle(fontSize: 11)),
                ),

              if (!isRecordClosed && record.salesStatus == SalesStatus.billed)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () => _showPaymentDialog(record),
                  icon: const Icon(Icons.monetization_on_rounded, size: 14),
                  label: const Text('入金登録', style: TextStyle(fontSize: 11)),
                ),

              if (!isRecordClosed && record.salesStatus.isCancellable)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, size: 18),
                  onSelected: (val) {
                    if (val == 'cancel') _showRedStubDialog(record);
                    if (val == 'badDebt') _showBadDebtDialog(record);
                    if (val == 'delete') _showDeleteConfirmDialog(record);
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'cancel',
                      child: Text('売上取消 (赤伝)', style: TextStyle(fontSize: 12)),
                    ),
                    const PopupMenuItem(
                      value: 'badDebt',
                      child: Text('貸倒処理', style: TextStyle(fontSize: 12)),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        '削除 (論理削除)',
                        style: TextStyle(fontSize: 12, color: Colors.red),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showPaymentDialog(SalesRecord record) {
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    final palette = AppThemePalette.fromMode(appSettings.themeMode);
    final remaining = record.remainingReceivableBalance;

    final receivedController = TextEditingController(
      text: remaining.toInt().toString(),
    );
    final feeController = TextEditingController(text: '0');
    final withholdingController = TextEditingController(text: '0');
    final discountController = TextEditingController(text: '0');
    DateTime paidDate = DateTime.now();
    bool markAsReceived = true;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final recAmt = double.tryParse(receivedController.text) ?? 0.0;
          final feeAmt = double.tryParse(feeController.text) ?? 0.0;
          final withAmt = double.tryParse(withholdingController.text) ?? 0.0;
          final discAmt = double.tryParse(discountController.text) ?? 0.0;
          final totalSettled = recAmt + feeAmt + withAmt + discAmt;

          final isExceeded = totalSettled > remaining + 0.1;

          return AlertDialog(
            backgroundColor: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              '💰 入金登録・消込 (${record.displayCode})',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '請求残高: ${CurrencyFormatter.format(remaining)}',
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      color: AppColors.flightOrange,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: paidDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                        selectableDayPredicate: (day) =>
                            !BusinessDayHelper.isClosedFiscalYear(
                              targetDate: day,
                              fiscalEndMonth:
                                  appSettings.effectiveFiscalEndMonth,
                              closedFiscalYears: accSettings.closedFiscalYears,
                            ),
                      );
                      if (picked != null) {
                        setDialogState(() => paidDate = picked);
                      }
                    },
                    child: Text(
                      '着金日: ${DateFormat('yyyy/MM/dd').format(paidDate)}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: receivedController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '口座着金額 (円)'),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  TextField(
                    controller: feeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '差引振込手数料 (円)'),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  TextField(
                    controller: withholdingController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '源泉徴収天引き額 (円)',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  TextField(
                    controller: discountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '値引き・調整額 (円)'),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Checkbox(
                        value: markAsReceived,
                        onChanged: (val) {
                          setDialogState(() => markAsReceived = val ?? true);
                        },
                      ),
                      const Text(
                        '入金完了 (received) にする',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                  if (isExceeded)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '⚠️ 消込合計額が請求残高を超過しています',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'キャンセル',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.successGreen,
                  foregroundColor: Colors.white,
                ),
                onPressed: isExceeded
                    ? null
                    : () async {
                        final isClosedPaidDate =
                            BusinessDayHelper.isClosedFiscalYear(
                              targetDate: paidDate,
                              fiscalEndMonth:
                                  appSettings.effectiveFiscalEndMonth,
                              closedFiscalYears: accSettings.closedFiscalYears,
                            );
                        if (isClosedPaidDate) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('確定済みの過年度着金日では入金消込できません'),
                              backgroundColor: AppColors.errorRed,
                            ),
                          );
                          return;
                        }
                        final entry = SalesPaymentEntry(
                          id: RecordHelper.generateRecordId('pay'),
                          paidDate: paidDate,
                          receivedAmount: recAmt,
                          transferFee: feeAmt,
                          withholdingTaxAmount: withAmt,
                          discountAdjustment: discAmt,
                        );
                        await ref
                            .read(salesRecordListProvider.notifier)
                            .recordPayment(record.id, entry, markAsReceived);
                        if (context.mounted) Navigator.pop(context);
                      },
                child: const Text('消込確定'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRedStubDialog(SalesRecord record) {
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    final palette = AppThemePalette.fromMode(appSettings.themeMode);
    final reasonController = TextEditingController();
    DateTime cancelledAt = DateTime.now();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              '売上取消 (赤伝反対仕訳起票)',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '対象管理コード: ${record.displayCode}',
                  style: const TextStyle(fontFamily: 'Monospace', fontSize: 11),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: cancelledAt,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                      selectableDayPredicate: (day) =>
                          !BusinessDayHelper.isClosedFiscalYear(
                            targetDate: day,
                            fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
                            closedFiscalYears: accSettings.closedFiscalYears,
                          ),
                    );
                    if (picked != null) {
                      setDialogState(() => cancelledAt = picked);
                    }
                  },
                  child: Text(
                    '赤伝計上日: ${DateFormat('yyyy/MM/dd').format(cancelledAt)}',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: '取消理由 (必須)',
                    hintText: '例: 契約内容変更のため赤伝処理',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'キャンセル',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.flightOrange,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (reasonController.text.trim().isEmpty) return;
                  await ref
                      .read(salesRecordListProvider.notifier)
                      .cancelSales(
                        record.id,
                        reasonController.text.trim(),
                        cancelledAt,
                      );
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('赤伝を発行'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showBadDebtDialog(SalesRecord record) {
    final palette = AppThemePalette.fromMode(
      ref.read(settingsProvider.select((s) => s.themeMode)),
    );
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          '貸倒処理',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(labelText: '貸倒理由'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'キャンセル',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await ref
                  .read(salesRecordListProvider.notifier)
                  .markBadDebt(record.id, reasonController.text.trim());
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('貸倒処理を実行'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDeleteConfirmDialog(SalesRecord record) async {
    final confirmed = await SohoConfirmDeleteDialog.show(
      context,
      title: '販売・売上明細の削除',
      itemName: '${record.displayCode} / ${record.title}',
      message: 'この明細をゴミ箱へ移動します（設定画面から復元可能です）。削除してよろしいですか？',
    );
    if (confirmed) {
      await ref.read(salesRecordListProvider.notifier).deleteRecord(record.id);
    }
  }
}
