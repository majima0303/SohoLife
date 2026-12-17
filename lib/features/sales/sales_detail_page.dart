// ==========================================
// FILE: lib/features/sales/sales_detail_page.dart (1/7)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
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
import 'sales_edit_sheet.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// 💰 販売・売上管理 詳細一覧画面（1カラム / 2ペイン自動切替）
class SalesDetailPage extends ConsumerStatefulWidget {
  const SalesDetailPage({super.key});

  @override
  ConsumerState<SalesDetailPage> createState() => _SalesDetailPageState();
}

class _SalesDetailPageState extends ConsumerState<SalesDetailPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedStatusLabelFilter;
  String? _selectedRecordId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 指定した見積番号（EST-...）で見積本体＋派生請求書一式を即時絞り込み
  void _filterByEstimateCode(String estimateCode) {
    setState(() {
      _searchQuery = estimateCode;
      _searchController.text = estimateCode;
      _selectedStatusLabelFilter = null;
    });
  }

  InputDecoration _buildInputDecoration(
    AppThemePalette palette,
    SohoTypography typo, {
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
      hintText: hintText,
      hintStyle: typo.bodySmall.copyWith(
        color: palette.textSecondary.withValues(alpha: 0.65),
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
        borderSide: BorderSide(color: palette.primary, width: 1.6),
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (2/7)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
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
    if (_selectedRecordId != null) {
      selectedRecord = filteredRecords
          .where((r) => r.id == _selectedRecordId)
          .firstOrNull;
    }

    final masterPane = _buildMasterPane(
      palette: palette,
      typo: typo,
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
      typo: typo,
      fontScaleFactor: appSettings.fontScale.factor,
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
            icon: Icon(Icons.add_rounded, color: palette.primary),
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

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (3/7)
  // ==========================================
  Widget _buildMasterPane({
    required AppThemePalette palette,
    required SohoTypography typo,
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
          SohoLockBanner(
            palette: palette,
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
        _buildSearchAndFilterSection(palette, typo),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '📋 販売・売上明細一覧 (${filteredRecords.length}件)',
              style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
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
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          )
        else
          ...filteredRecords.map(
            (rec) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildRecordTile(
                palette: palette,
                typo: typo,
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
                palette.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildKpiCard(
                palette,
                '売掛金残高 (未回収)',
                CurrencyFormatter.format(receivable),
                receivable > 0 ? palette.critical : palette.textPrimary,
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
                palette.success,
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
    return SohoSummaryMetricCard(
      palette: palette,
      label: label,
      value: value,
      valueColor: color,
    );
  }

  Widget _buildSearchAndFilterSection(
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    const statusLabels = ['見積中', '受注済', '請求待ち', '請求済', '入金完了', '取消済', '貸倒済'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          decoration:
              _buildInputDecoration(
                palette,
                typo,
                hintText: '件名・取引先・管理コード・見積番号・メモで検索',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ).copyWith(
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: '検索をクリア',
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                      )
                    : null,
              ),
          style: typo.bodyMedium,
          onChanged: (val) => setState(() => _searchQuery = val),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilterChip(
              label: Text(
                'すべて',
                style: typo.caption.copyWith(
                  color: _selectedStatusLabelFilter == null
                      ? palette.primary
                      : palette.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              selected: _selectedStatusLabelFilter == null,
              selectedColor: palette.primaryContainer,
              backgroundColor: palette.card,
              side: BorderSide(
                color: _selectedStatusLabelFilter == null
                    ? palette.primary
                    : palette.border,
              ),
              onSelected: (_) =>
                  setState(() => _selectedStatusLabelFilter = null),
            ),
            ...statusLabels.map((label) {
              final isSel = _selectedStatusLabelFilter == label;
              return FilterChip(
                label: Text(
                  label,
                  style: typo.caption.copyWith(
                    color: isSel ? palette.primary : palette.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                selected: isSel,
                selectedColor: palette.primaryContainer,
                backgroundColor: palette.card,
                side: BorderSide(
                  color: isSel ? palette.primary : palette.border,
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

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (4/7)
  // ==========================================
  Color _statusColor(AppThemePalette palette, SalesRecord record) {
    if (record.salesStatus == SalesStatus.billed) {
      return palette.warning;
    }
    if (record.salesStatus == SalesStatus.received) {
      return palette.success;
    }
    if (record.salesStatus == SalesStatus.cancelled ||
        record.salesStatus == SalesStatus.badDebt) {
      return palette.textSecondary;
    }
    return palette.info;
  }

  Widget _buildRecordTile({
    required AppThemePalette palette,
    required SohoTypography typo,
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
        GestureDetector(
          onTap: () => _filterByEstimateCode(record.sourceEstimateDisplayCode!),
          child: SohoTagBadge(
            label: '親見積: ${record.sourceEstimateDisplayCode}',
            color: palette.primary,
          ),
        ),
      );
    }

    String? inlineWarning;
    if (record.salesStatus == SalesStatus.billed) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final remainingStr = CurrencyFormatter.format(
        record.remainingReceivableBalance,
      );

      if (record.expectedPayDate != null) {
        final due = DateTime(
          record.expectedPayDate!.year,
          record.expectedPayDate!.month,
          record.expectedPayDate!.day,
        );
        if (due.isBefore(today)) {
          final dueStr = DateFormat('yyyy/MM/dd').format(due);
          inlineWarning = '入金期限（$dueStr）を超過しています（未回収残高: $remainingStr）';
        }
      }
      if (inlineWarning == null && record.paymentHistory.isNotEmpty) {
        inlineWarning = '一部入金済です（未回収残高: $remainingStr）';
      } else if (inlineWarning == null && record.expectedPayDate == null) {
        inlineWarning = '入金予定日が設定されていません';
      }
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
      warningMessage: inlineWarning,
      bottomWidget: isTwoPane
          ? null
          : _buildActionRow(
              palette: palette,
              typo: typo,
              record: record,
              isRecordClosed: isRecordClosed,
              compact: true,
            ),
      onTap: () {
        if (isTwoPane) {
          setState(() {
            _selectedRecordId = (_selectedRecordId == record.id)
                ? null
                : record.id;
          });
        } else {
          showSohoAdaptiveSheet<void>(
            context: context,
            palette: palette,
            isWide: true,
            builder: (context) => SalesQuickSheet(editRecord: record),
          );
        }
      },
    );
  }

  Widget _buildActionRow({
    required AppThemePalette palette,
    required SohoTypography typo,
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
              foregroundColor: palette.primary,
              side: BorderSide(color: palette.primary),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (_) => SohoDocumentPreviewPage(
                    title:
                        '${record.isEstimateRecord ? '御見積書' : '適格請求書'} (${record.displayCode})',
                    fileName: '${record.displayCode}.pdf',
                    buildPdf: () => ref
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
              style: typo.caption.copyWith(
                color: palette.primary,
                fontWeight: FontWeight.bold,
              ),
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
            style: typo.caption.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        if (record.isEstimateRecord &&
            record.salesStatus == SalesStatus.ordered &&
            !isRecordClosed) ...[
          const SizedBox(width: 6),
          Builder(
            builder: (context) {
              ref.watch(salesRecordListProvider);
              final canCreate = ref
                  .read(salesRecordListProvider.notifier)
                  .canCreateInvoiceFromEstimate(record);

              return ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  disabledBackgroundColor: palette.border.withValues(
                    alpha: 0.4,
                  ),
                  disabledForegroundColor: palette.textSecondary,
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 10 : 12,
                    vertical: compact ? 6 : 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: canCreate
                    ? () {
                        final draft = ref
                            .read(salesRecordListProvider.notifier)
                            .buildDraftInvoiceFromEstimate(record);
                        showSohoAdaptiveSheet<void>(
                          context: context,
                          palette: palette,
                          isWide: true,
                          builder: (context) => SalesQuickSheet(
                            editRecord: draft,
                            isNewFromEstimate: true,
                          ),
                        );
                      }
                    : null,
                icon: Icon(
                  canCreate
                      ? Icons.post_add_rounded
                      : Icons.check_circle_rounded,
                  size: 14,
                ),
                label: Text(
                  canCreate ? '請求作成' : '全期間請求済',
                  style: typo.caption.copyWith(
                    color: canCreate
                        ? palette.onPrimary
                        : palette.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            },
          ),
        ],
        if (!isRecordClosed && record.salesStatus == SalesStatus.billed)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.success,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () => _showPaymentSheet(palette, typo, record),
            icon: const Icon(Icons.monetization_on_rounded, size: 15),
            label: Text(
              '入金登録',
              style: typo.caption.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        if (!isRecordClosed && record.salesStatus.isCancellable)
          PopupMenuButton(
            color: palette.card,
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: palette.textSecondary,
            ),
            onSelected: (val) {
              if (val == 'cancel') _showRedStubSheet(palette, typo, record);
              if (val == 'badDebt') _showBadDebtSheet(palette, typo, record);
              if (val == 'delete') _showDeleteConfirmDialog(record);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'cancel',
                child: Text('売上取消 (赤伝)', style: typo.bodySmall),
              ),
              PopupMenuItem(
                value: 'badDebt',
                child: Text('貸倒処理', style: typo.bodySmall),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  '削除 (論理削除)',
                  style: typo.bodySmall.copyWith(color: palette.critical),
                ),
              ),
            ],
          ),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (5/7)
  // ==========================================
  Widget _buildDetailPane({
    required AppThemePalette palette,
    required SohoTypography typo,
    required double fontScaleFactor,
    required SalesRecord? record,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) {
    if (record == null) {
      return Center(
        child: Text(
          '左の一覧から販売・売上伝票を選択してください',
          style: typo.bodyMedium.copyWith(color: palette.textSecondary),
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
                  color: palette.info,
                ),
            ],
            actions: [
              _buildActionRow(
                palette: palette,
                typo: typo,
                record: record,
                isRecordClosed: isRecordClosed,
                compact: false,
              ),
            ],
          ),
          const SizedBox(height: 18),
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
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.format(record.totalClaimAmount),
                  style: typo.titleLarge.copyWith(
                    fontFamily: 'Monospace',
                    fontSize: 26 * fontScaleFactor,
                    fontWeight: FontWeight.bold,
                    color: palette.primary,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                if (record.estimateDate != null) ...[
                  _buildDetailRow(
                    palette,
                    typo,
                    '見積発行日',
                    DateFormat('yyyy年MM月dd日').format(record.estimateDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                if (record.invoiceDate != null) ...[
                  _buildDetailRow(
                    palette,
                    typo,
                    '請求発行日',
                    DateFormat('yyyy年MM月dd日').format(record.invoiceDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                if (record.expectedPayDate != null) ...[
                  _buildDetailRow(
                    palette,
                    typo,
                    'お支払期限',
                    DateFormat('yyyy年MM月dd日').format(record.expectedPayDate!),
                  ),
                  const SizedBox(height: 8),
                ],
                _buildDetailRow(
                  palette,
                  typo,
                  '源泉徴収税額',
                  CurrencyFormatter.format(record.withholdingTaxAmount),
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  typo,
                  '入金済累計額',
                  CurrencyFormatter.format(record.actualReceivedAmount),
                  valueColor: palette.success,
                ),
                if (record.salesStatus == SalesStatus.billed) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    typo,
                    '未回収 売掛金残高',
                    CurrencyFormatter.format(record.remainingReceivableBalance),
                    valueColor: record.remainingReceivableBalance > 0
                        ? palette.warning
                        : palette.success,
                  ),
                ],
              ],
            ),
          ),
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
                    style: typo.bodyMedium.copyWith(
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
                                  style: typo.bodySmall.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${item.quantity} ${item.unit} × ${CurrencyFormatter.format(item.unitPrice)} (${item.taxCategory.label})',
                                  style: typo.caption.copyWith(
                                    color: palette.textSecondary,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(item.lineAmount),
                            style: typo.bodyMedium.copyWith(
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
          if (record.isEstimateRecord) ...[
            const SizedBox(height: 14),
            _buildLinkedInvoicesCard(
              palette: palette,
              typo: typo,
              estimate: record,
              isTwoPane: true,
            ),
          ],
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
                  Text(
                    '✅ 入金消込履歴',
                    style: typo.bodyMedium.copyWith(
                      color: palette.success,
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
                            style: typo.bodySmall.copyWith(
                              color: palette.textSecondary,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          Text(
                            '着金 ${CurrencyFormatter.format(p.receivedAmount)} (手数料 ${CurrencyFormatter.format(p.transferFee)})',
                            style: typo.bodySmall.copyWith(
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
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.memo!,
                    style: typo.bodyMedium.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (6/7)
  // ==========================================
  Widget _buildDetailRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: typo.bodySmall.copyWith(color: palette.textSecondary),
        ),
        Text(
          value,
          style: typo.bodyMedium.copyWith(
            color: valueColor ?? palette.textPrimary,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }

  void _showPaymentSheet(
    AppThemePalette palette,
    SohoTypography typo,
    SalesRecord record,
  ) {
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
                  style: typo.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '請求残高: ${CurrencyFormatter.format(remaining)}',
                  style: typo.bodyMedium.copyWith(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    color: palette.primary,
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
                    style: typo.bodySmall,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: receivedController,
                  keyboardType: TextInputType.number,
                  style: typo.bodyMedium.copyWith(fontFamily: 'Monospace'),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
                    labelText: '口座着金額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: feeController,
                  keyboardType: TextInputType.number,
                  style: typo.bodyMedium.copyWith(fontFamily: 'Monospace'),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
                    labelText: '差引振込手数料 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: withholdingController,
                  keyboardType: TextInputType.number,
                  style: typo.bodyMedium.copyWith(fontFamily: 'Monospace'),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
                    labelText: '源泉徴収天引き額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: discountController,
                  keyboardType: TextInputType.number,
                  style: typo.bodyMedium.copyWith(fontFamily: 'Monospace'),
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
                    labelText: '値引き・調整額 (円)',
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Checkbox(
                      value: markAsReceived,
                      activeColor: palette.primary,
                      onChanged: (val) {
                        setSheetState(() => markAsReceived = val ?? true);
                      },
                    ),
                    Text('入金完了 (received) にする', style: typo.bodySmall),
                  ],
                ),
                if (isExceeded)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '⚠️ 消込合計額が請求残高を超過しています',
                      style: typo.caption.copyWith(
                        color: palette.critical,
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.success,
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
                                  SnackBar(
                                    content: const Text(
                                      '確定済みの過年度着金日では入金消込できません',
                                    ),
                                    backgroundColor: palette.critical,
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
                      child: Text(
                        '消込確定',
                        style: typo.bodySmall.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  // ==========================================
  // FILE: lib/features/sales/sales_detail_page.dart (7/7)
  // ==========================================
  Widget _buildLinkedInvoicesCard({
    required AppThemePalette palette,
    required SohoTypography typo,
    required SalesRecord estimate,
    required bool isTwoPane,
  }) {
    final allRecords = ref.watch(salesRecordListProvider);
    final notifier = ref.read(salesRecordListProvider.notifier);

    final linkedInvoices =
        allRecords
            .where((r) => !r.isDeleted && r.sourceEstimateId == estimate.id)
            .toList()
          ..sort((a, b) {
            final keyA = notifier.resolveCoveredBillingMonthKey(a) ?? '';
            final keyB = notifier.resolveCoveredBillingMonthKey(b) ?? '';
            return keyA.compareTo(keyB);
          });

    final validInvoices = linkedInvoices
        .where((r) => r.salesStatus != SalesStatus.cancelled)
        .toList();
    final totalBilledAmount = validInvoices.fold<double>(
      0.0,
      (sum, r) => sum + r.totalClaimAmount,
    );

    int contractMonths = 1;
    if (estimate.contractStartDate != null &&
        estimate.contractEndDate != null) {
      final s = estimate.contractStartDate!;
      final e = estimate.contractEndDate!;
      final diff = (e.year - s.year) * 12 + (e.month - s.month) + 1;
      if (diff >= 1) contractMonths = diff;
    }
    final expectedTotalContract = estimate.totalClaimAmount * contractMonths;
    final remainingContractAmount = (expectedTotalContract - totalBilledAmount)
        .clamp(0.0, double.infinity);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.receipt_long_rounded,
                size: 16,
                color: palette.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '紐づく請求書一覧 (${validInvoices.length} / $contractMonths件)',
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              if (isTwoPane)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: palette.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _filterByEstimateCode(estimate.displayCode),
                  icon: const Icon(Icons.filter_list_rounded, size: 14),
                  label: Text(
                    '一覧で絞り込む',
                    style: typo.caption.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                if (contractMonths > 1) ...[
                  _buildDetailRow(
                    palette,
                    typo,
                    '契約予定総額 ($contractMonthsヶ月分)',
                    CurrencyFormatter.format(expectedTotalContract),
                  ),
                  const SizedBox(height: 6),
                ],
                _buildDetailRow(
                  palette,
                  typo,
                  '請求済合計 (有効${validInvoices.length}件)',
                  CurrencyFormatter.format(totalBilledAmount),
                  valueColor: palette.success,
                ),
                const SizedBox(height: 6),
                _buildDetailRow(
                  palette,
                  typo,
                  '未請求 残契約額',
                  CurrencyFormatter.format(remainingContractAmount),
                  valueColor: remainingContractAmount > 0
                      ? palette.primary
                      : palette.textSecondary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (linkedInvoices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'この見積から作成された請求書はまだありません',
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
              ),
            )
          else
            ...linkedInvoices.map((inv) {
              final monthKey =
                  notifier.resolveCoveredBillingMonthKey(inv) ?? '-';
              final monthLabel = monthKey.contains('-')
                  ? '${monthKey.split('-')[0]}年${int.tryParse(monthKey.split('-')[1]) ?? monthKey.split('-')[1]}月分'
                  : monthKey;
              final invDateStr = inv.invoiceDate != null
                  ? '請求日 ${DateFormat('yyyy/MM/dd').format(inv.invoiceDate!)}'
                  : '請求日未設定';
              final stColor = _statusColor(palette, inv);

              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: isTwoPane
                    ? () => setState(() => _selectedRecordId = inv.id)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  monthLabel,
                                  style: typo.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  inv.displayCode,
                                  style: typo.caption.copyWith(
                                    color: palette.textSecondary,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              invDateStr,
                              style: typo.caption.copyWith(
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SohoStatusBadge(
                        label: inv.displayStatusLabel,
                        color: stColor,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        CurrencyFormatter.format(inv.totalClaimAmount),
                        style: typo.bodyMedium.copyWith(
                          color: inv.salesStatus == SalesStatus.cancelled
                              ? palette.textSecondary
                              : palette.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                          decoration: inv.salesStatus == SalesStatus.cancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (isTwoPane) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  void _showRedStubSheet(
    AppThemePalette palette,
    SohoTypography typo,
    SalesRecord record,
  ) {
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
                Text('売上取消 (赤伝反対仕訳起票)', style: typo.titleMedium),
                const SizedBox(height: 6),
                Text(
                  '対象管理コード: ${record.displayCode}',
                  style: typo.caption.copyWith(
                    fontFamily: 'Monospace',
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
                    style: typo.bodySmall,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonController,
                  style: typo.bodyMedium,
                  decoration: _buildInputDecoration(
                    palette,
                    typo,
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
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
                      child: Text(
                        '赤伝を発行',
                        style: typo.bodySmall.copyWith(
                          color: palette.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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

  void _showBadDebtSheet(
    AppThemePalette palette,
    SohoTypography typo,
    SalesRecord record,
  ) {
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
            Text('貸倒処理 (${record.displayCode})', style: typo.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              style: typo.bodyMedium,
              decoration: _buildInputDecoration(
                palette,
                typo,
                labelText: '貸倒理由',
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
                    style: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.critical,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await ref
                        .read(salesRecordListProvider.notifier)
                        .markBadDebt(record.id, reasonController.text.trim());
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                  child: Text(
                    '貸倒処理を実行',
                    style: typo.bodySmall.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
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
