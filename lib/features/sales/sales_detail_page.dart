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
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';
import 'sales_quick_sheet.dart';

/// 💰 販売・売上管理 詳細一覧画面（1カラム / 2ペイン自動切替）
class SalesDetailPage extends ConsumerStatefulWidget {
  const SalesDetailPage({super.key});

  @override
  ConsumerState<SalesDetailPage> createState() => _SalesDetailPageState();
}

class _SalesDetailPageState extends ConsumerState<SalesDetailPage> {
  String _searchQuery = '';
  String? _selectedStatusLabelFilter;
  String? _selectedRecordId;

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
      hintText: hintText,
      hintStyle: TextStyle(
        color: palette.textSecondary.withValues(alpha: 0.65),
        fontSize: 12,
      ),
      prefixIcon: prefixIcon,
      isDense: true,
      filled: true,
      fillColor: palette.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.flightOrange, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final fiscalYear = ref.watch(selectedSalesFiscalYearProvider);
    final fiscalEndMonth = ref.watch(effectiveFiscalEndMonthProvider);
    final monthRange = ref.watch(selectedSalesMonthRangeProvider);
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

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

    SalesRecord? selectedRecord;
    if (filteredRecords.isNotEmpty) {
      if (_selectedRecordId != null) {
        selectedRecord = filteredRecords
            .where((r) => r.id == _selectedRecordId)
            .firstOrNull;
      }
      selectedRecord ??= filteredRecords.first;
    }

    final masterPane = _buildMasterPane(
      palette: palette,
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
      monthRange: monthRange,
      isFiscalYearClosed: isFiscalYearClosed,
      confirmedSales: confirmedSales,
      outstandingReceivable: outstandingReceivable,
      actualReceived: actualReceived,
      withholdingTotal: withholdingTotal,
      filteredRecords: filteredRecords,
      closedFiscalYears: accSettings.closedFiscalYears,
      isTwoPane: isTwoPane,
      selectedRecordId: selectedRecord?.id,
    );
    final detailPane = _buildDetailPane(
      palette: palette,
      record: selectedRecord,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );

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
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 420.0,
        maxDetailWidth: 760.0,
        masterPane: masterPane,
        detailPane: detailPane,
      ),
    );
  }

  Widget _buildMasterPane({
    required AppThemePalette palette,
    required int fiscalYear,
    required int fiscalEndMonth,
    required ({int start, int end}) monthRange,
    required bool isFiscalYearClosed,
    required double confirmedSales,
    required double outstandingReceivable,
    required double actualReceived,
    required double withholdingTotal,
    required List<SalesRecord> filteredRecords,
    required List<int> closedFiscalYears,
    required bool isTwoPane,
    required String? selectedRecordId,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FiscalPeriodSelector(
          palette: palette,
          fiscalYear: fiscalYear,
          fiscalEndMonth: fiscalEndMonth,
          startMonthIndex: monthRange.start,
          endMonthIndex: monthRange.end,
          onFiscalYearChanged: (newYear) {
            setState(() => _selectedRecordId = null);
            ref.read(selectedSalesFiscalYearProvider.notifier).state = newYear;
            ref.read(selectedSalesMonthRangeProvider.notifier).state = (
              start: 0,
              end: 11,
            );
          },
          onRangeChanged: (startIdx, endIdx) {
            setState(() => _selectedRecordId = null);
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
        const SizedBox(height: 14),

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
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              '該当する販売明細はありません',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          )
        else
          ...filteredRecords.map(
            (rec) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildRecordTile(
                palette: palette,
                record: rec,
                fiscalEndMonth: fiscalEndMonth,
                closedFiscalYears: closedFiscalYears,
                isTwoPane: isTwoPane,
                isSelected: isTwoPane && selectedRecordId == rec.id,
              ),
            ),
          ),
      ],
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
                receivable > 0 ? AppColors.errorRed : palette.textPrimary,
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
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
          decoration: _buildInputDecoration(
            palette,
            hintText: '件名・取引先・管理コード・メモで検索',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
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
              selectedColor: AppColors.flightOrange.withValues(alpha: 0.2),
              backgroundColor: palette.card,
              side: BorderSide(
                color: _selectedStatusLabelFilter == null
                    ? AppColors.flightOrange
                    : palette.border,
              ),
              onSelected: (_) =>
                  setState(() => _selectedStatusLabelFilter = null),
            ),
            ...statusLabels.map((label) {
              final isSel = _selectedStatusLabelFilter == label;
              return FilterChip(
                label: Text(label, style: const TextStyle(fontSize: 11)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                selected: isSel,
                selectedColor: AppColors.flightOrange.withValues(alpha: 0.2),
                backgroundColor: palette.card,
                side: BorderSide(
                  color: isSel ? AppColors.flightOrange : palette.border,
                ),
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

  Color _statusColor(AppThemePalette palette, SalesRecord record) {
    if (record.salesStatus == SalesStatus.billed) {
      return AppColors.flightOrange;
    }
    if (record.salesStatus == SalesStatus.received) {
      return AppColors.successGreen;
    }
    if (record.salesStatus == SalesStatus.cancelled ||
        record.salesStatus == SalesStatus.badDebt) {
      return palette.textSecondary;
    }
    return AppColors.infoBlue;
  }

  Widget _buildRecordTile({
    required AppThemePalette palette,
    required SalesRecord record,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final baseDate =
        record.invoiceDate ?? record.estimateDate ?? record.createdAt;
    final isRecordClosed = BusinessDayHelper.isClosedFiscalYear(
      targetDate: baseDate,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: closedFiscalYears,
    );
    final statusColor = _statusColor(palette, record);

    final dateLabel = record.invoiceDate != null
        ? '請求 ${DateFormat('yyyy/MM/dd').format(record.invoiceDate!)}'
        : record.estimateDate != null
        ? '見積 ${DateFormat('yyyy/MM/dd').format(record.estimateDate!)}'
        : '作成 ${DateFormat('yyyy/MM/dd').format(record.createdAt)}';

    final tags = List<Widget>.empty(growable: true);
    if (record.auditLogs.isNotEmpty) {
      tags.add(
        SohoTagBadge(
          label: '第${record.auditLogs.length + 1}版',
          color: palette.textSecondary,
        ),
      );
    }
    if (record.sourceEstimateDisplayCode != null) {
      tags.add(
        SohoTagBadge(
          label: '親見積: ${record.sourceEstimateDisplayCode}',
          color: AppColors.flightOrange,
        ),
      );
    }
    if (record.salesStatus == SalesStatus.billed &&
        record.paymentHistory.isNotEmpty) {
      tags.add(
        SohoTagBadge(
          label:
              '一部入金済 (残 ${CurrencyFormatter.format(record.remainingReceivableBalance)})',
          color: AppColors.flightOrange,
        ),
      );
    }

    return SohoAdaptiveRecordTile(
      palette: palette,
      dateLabel: dateLabel,
      displayCode: record.displayCode,
      subtitle:
          '${record.clientSnapshot.clientName} ${record.clientSnapshot.honorific}',
      title: record.title,
      amountText: CurrencyFormatter.format(record.totalClaimAmount),
      isSelected: isSelected,
      isDimmed:
          record.salesStatus == SalesStatus.cancelled ||
          record.salesStatus == SalesStatus.badDebt,
      statusBadge: SohoStatusBadge(
        label: record.displayStatusLabel,
        color: statusColor,
      ),
      tags: tags,
      bottomWidget: isTwoPane
          ? null
          : _buildActionRow(
              palette: palette,
              record: record,
              isRecordClosed: isRecordClosed,
              compact: true,
            ),
      onTap: () {
        if (isTwoPane) {
          setState(() => _selectedRecordId = record.id);
        } else {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (context) => SalesQuickSheet(editRecord: record),
          );
        }
      },
    );
  }

  Widget _buildActionRow({
    required AppThemePalette palette,
    required SalesRecord record,
    required bool isRecordClosed,
    required bool compact,
  }) {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (record.salesStatus != SalesStatus.cancelled &&
            record.salesStatus != SalesStatus.badDebt)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.flightOrange,
              side: const BorderSide(color: AppColors.flightOrange),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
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
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
            label: Text(
              record.isEstimateRecord ? '見積書PDF' : '請求書PDF',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.textPrimary,
            side: BorderSide(color: palette.border),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: () {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (context) => SalesQuickSheet(editRecord: record),
            );
          },
          icon: Icon(
            isRecordClosed ? Icons.visibility_rounded : Icons.edit_rounded,
            size: 15,
          ),
          label: Text(
            isRecordClosed ? '詳細閲覧' : '編集',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        if (!isRecordClosed && record.isEstimateRecord)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            icon: const Icon(Icons.post_add_rounded, size: 15),
            label: const Text(
              '請求作成',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        if (!isRecordClosed && record.salesStatus == SalesStatus.billed)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () => _showPaymentSheet(palette, record),
            icon: const Icon(Icons.monetization_on_rounded, size: 15),
            label: const Text(
              '入金登録',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        if (!isRecordClosed && record.salesStatus.isCancellable)
          PopupMenuButton<String>(
            color: palette.card,
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: palette.textSecondary,
            ),
            onSelected: (val) {
              if (val == 'cancel') _showRedStubSheet(palette, record);
              if (val == 'badDebt') _showBadDebtSheet(palette, record);
              if (val == 'delete') _showDeleteConfirmDialog(record);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'cancel',
                child: Text(
                  '売上取消 (赤伝)',
                  style: TextStyle(fontSize: 12, color: palette.textPrimary),
                ),
              ),
              PopupMenuItem(
                value: 'badDebt',
                child: Text(
                  '貸倒処理',
                  style: TextStyle(fontSize: 12, color: palette.textPrimary),
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Text(
                  '削除 (論理削除)',
                  style: TextStyle(fontSize: 12, color: AppColors.errorRed),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildDetailPane({
    required AppThemePalette palette,
    required SalesRecord? record,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) {
    if (record == null) {
      return Center(
        child: Text(
          '左の一覧から販売・売上伝票を選択してください',
          style: TextStyle(color: palette.textSecondary, fontSize: 13),
        ),
      );
    }

    final baseDate =
        record.invoiceDate ?? record.estimateDate ?? record.createdAt;
    final isRecordClosed = BusinessDayHelper.isClosedFiscalYear(
      targetDate: baseDate,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: closedFiscalYears,
    );
    final statusColor = _statusColor(palette, record);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            displayCode: record.displayCode,
            title: record.title,
            subtitle:
                '${record.clientSnapshot.clientName} ${record.clientSnapshot.departmentName} ${record.clientSnapshot.contactPerson} ${record.clientSnapshot.honorific}'
                    .trim(),
            badges: [
              SohoStatusBadge(
                label: record.displayStatusLabel,
                color: statusColor,
              ),
              if (record.sourceEstimateDisplayCode != null)
                SohoTagBadge(
                  label: '親見積: ${record.sourceEstimateDisplayCode}',
                  color: AppColors.infoBlue,
                ),
            ],
            actions: [
              _buildActionRow(
                palette: palette,
                record: record,
                isRecordClosed: isRecordClosed,
                compact: false,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 請求・回収サマリーカード
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.isEstimateRecord ? '御見積合計金額（税込）' : 'ご請求合計金額（税込）',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.format(record.totalClaimAmount),
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                if (record.estimateDate != null) ...[
                  _buildDetailRow(
                    palette,
                    '見積発行日',
                    DateFormat('yyyy年MM月dd日').format(record.estimateDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                if (record.invoiceDate != null) ...[
                  _buildDetailRow(
                    palette,
                    '請求発行日',
                    DateFormat('yyyy年MM月dd日').format(record.invoiceDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                if (record.expectedPayDate != null) ...[
                  _buildDetailRow(
                    palette,
                    'お支払期限',
                    DateFormat('yyyy年MM月dd日').format(record.expectedPayDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                _buildDetailRow(
                  palette,
                  '源泉徴収税額',
                  CurrencyFormatter.format(record.withholdingTaxAmount),
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  '入金済累計額',
                  CurrencyFormatter.format(record.actualReceivedAmount),
                  valueColor: AppColors.successGreen,
                ),
                if (record.salesStatus == SalesStatus.billed) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    '未回収 売掛金残高',
                    CurrencyFormatter.format(record.remainingReceivableBalance),
                    valueColor: record.remainingReceivableBalance > 0
                        ? AppColors.flightOrange
                        : AppColors.successGreen,
                  ),
                ],
              ],
            ),
          ),

          // 明細行リスト
          if (record.items.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '品目明細 (${record.items.length}行)',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Divider(height: 18, color: palette.border),
                  ...record.items.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.itemName,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${item.quantity} ${item.unit} × ${CurrencyFormatter.format(item.unitPrice)} (${item.taxCategory.label})',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(item.lineAmount),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Monospace',
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          // 入金消込履歴
          if (record.paymentHistory.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '✅ 入金消込履歴',
                    style: TextStyle(
                      color: AppColors.successGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Divider(height: 18, color: palette.border),
                  ...record.paymentHistory.map((p) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            DateFormat('yyyy/MM/dd').format(p.paidDate),
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          Text(
                            '着金 ${CurrencyFormatter.format(p.receivedAmount)} (手数料 ${CurrencyFormatter.format(p.transferFee)})',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],

          if (record.memo != null && record.memo!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '備考・特記事項',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.memo!,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    AppThemePalette palette,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? palette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }

  void _showPaymentSheet(AppThemePalette palette, SalesRecord record) {
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    final remaining = record.remainingReceivableBalance;

    final receivedController = TextEditingController(
      text: remaining.toInt().toString(),
    );
    final feeController = TextEditingController(text: '0');
    final withholdingController = TextEditingController(text: '0');
    final discountController = TextEditingController(text: '0');
    DateTime paidDate = DateTime.now();
    bool markAsReceived = true;

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final recAmt = double.tryParse(receivedController.text) ?? 0.0;
          final feeAmt = double.tryParse(feeController.text) ?? 0.0;
          final withAmt = double.tryParse(withholdingController.text) ?? 0.0;
          final discAmt = double.tryParse(discountController.text) ?? 0.0;
          final totalSettled = recAmt + feeAmt + withAmt + discAmt;
          final isExceeded = totalSettled > remaining + 0.1;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💰 入金登録・消込 (${record.displayCode})',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '請求残高: ${CurrencyFormatter.format(remaining)}',
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: paidDate,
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
                      setSheetState(() => paidDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(
                    '着金日: ${DateFormat('yyyy/MM/dd').format(paidDate)}',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: receivedController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                  ),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '口座着金額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: feeController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                  ),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '差引振込手数料 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: withholdingController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                  ),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '源泉徴収天引き額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: discountController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                  ),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '値引き・調整額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Checkbox(
                      value: markAsReceived,
                      activeColor: AppColors.flightOrange,
                      onChanged: (val) {
                        setSheetState(() => markAsReceived = val ?? true);
                      },
                    ),
                    Text(
                      '入金完了 (received) にする',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (isExceeded)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '⚠️ 消込合計額が請求残高を超過しています',
                      style: TextStyle(
                        color: AppColors.errorRed,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: Text(
                        'キャンセル',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                                    closedFiscalYears:
                                        accSettings.closedFiscalYears,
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
                                  .recordPayment(
                                    record.id,
                                    entry,
                                    markAsReceived,
                                  );
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            },
                      child: const Text('消込確定'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showRedStubSheet(AppThemePalette palette, SalesRecord record) {
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    final reasonController = TextEditingController();
    DateTime cancelledAt = DateTime.now();

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '売上取消 (赤伝反対仕訳起票)',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '対象管理コード: ${record.displayCode}',
                  style: TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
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
                      setSheetState(() => cancelledAt = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(
                    '赤伝計上日: ${DateFormat('yyyy/MM/dd').format(cancelledAt)}',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonController,
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: _buildInputDecoration(
                    palette,
                    labelText: '取消理由 (必須)',
                    hintText: '例: 契約内容変更のため赤伝処理',
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: Text(
                        'キャンセル',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      child: const Text('赤伝を発行'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showBadDebtSheet(AppThemePalette palette, SalesRecord record) {
    final reasonController = TextEditingController();
    showSohoAdaptiveSheet(
      context: context,
      palette: palette,
      builder: (sheetCtx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '貸倒処理 (${record.displayCode})',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              style: TextStyle(color: palette.textPrimary, fontSize: 13),
              decoration: _buildInputDecoration(palette, labelText: '貸倒理由'),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetCtx),
                  child: Text(
                    'キャンセル',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.errorRed,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await ref
                        .read(salesRecordListProvider.notifier)
                        .markBadDebt(record.id, reasonController.text.trim());
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                  child: const Text('貸倒処理を実行'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future _showDeleteConfirmDialog(SalesRecord record) async {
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
