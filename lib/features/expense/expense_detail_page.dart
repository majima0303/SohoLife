import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'expense_quick_sheet.dart';

/// 🧾 経費明細 ＆ 証憑管理一覧画面（1カラム / 2ペイン自動切替）
class ExpenseDetailPage extends ConsumerStatefulWidget {
  const ExpenseDetailPage({super.key});

  @override
  ConsumerState<ExpenseDetailPage> createState() => _ExpenseDetailPageState();
}

class _ExpenseDetailPageState extends ConsumerState<ExpenseDetailPage> {
  String _searchQuery = '';
  String? _selectedCategory;
  int _selectedSegment = 0; // 0: すべて, 1: 事業決済, 2: 立替(未精算), 3: 立替(精算済)
  String? _selectedRecordId;

  late int _selectedFiscalYear;
  int _startMonthIndex = 0;
  int _endMonthIndex = 11;
  bool _initializedPeriod = false;

  void _initPeriodIfNeeded(int fiscalEndMonth) {
    if (_initializedPeriod) return;
    _selectedFiscalYear = FiscalYearHelper.getCurrentFiscalYear(
      now: DateTime.now(),
      fiscalEndMonth: fiscalEndMonth,
    );
    _startMonthIndex = 0;
    _endMonthIndex = 11;
    _initializedPeriod = true;
  }

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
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
    final expensesMap = ref.watch(expenseProvider);
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final fiscalEndMonth = appSettings.effectiveFiscalEndMonth;
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    _initPeriodIfNeeded(fiscalEndMonth);

    final isClosedYear = accSettings.isFiscalYearClosed(_selectedFiscalYear);

    final fiscalMonths = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: _selectedFiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final rangeStart = DateTime(
      fiscalMonths[_startMonthIndex].year,
      fiscalMonths[_startMonthIndex].month,
      1,
    );
    final rangeEnd = DateTime(
      fiscalMonths[_endMonthIndex].year,
      fiscalMonths[_endMonthIndex].month + 1,
      0,
      23,
      59,
      59,
    );

    final allExpenses =
        expensesMap.values
            .where(
              (e) =>
                  !e.isDeleted &&
                  !e.date.isBefore(rangeStart) &&
                  !e.date.isAfter(rangeEnd),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    final filtered = allExpenses.where((e) {
      if (_selectedSegment == 1 && e.isReimbursable) return false;
      if (_selectedSegment == 2 &&
          (!e.isReimbursable ||
              e.settlementStatus != SettlementStatus.unsettled)) {
        return false;
      }
      if (_selectedSegment == 3 &&
          (!e.isReimbursable ||
              e.settlementStatus != SettlementStatus.settled)) {
        return false;
      }
      if (_selectedCategory != null && e.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = e.title.toLowerCase().contains(q);
        final matchVendor = e.vendor.toLowerCase().contains(q);
        final matchCode = e.displayCode.toLowerCase().contains(q);
        if (!matchTitle && !matchVendor && !matchCode) return false;
      }
      return true;
    }).toList();

    final totalAmount = filtered.fold<double>(0.0, (sum, e) => sum + e.amount);
    final unsettledTotal = allExpenses
        .where(
          (e) =>
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled,
        )
        .fold<double>(0.0, (sum, e) => sum + e.amount);

    ExpenseRecord? selectedRecord;
    if (filtered.isNotEmpty) {
      selectedRecord = filtered.firstWhere(
        (r) => r.id == _selectedRecordId,
        orElse: () => filtered.first,
      );
    }

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      fiscalEndMonth: fiscalEndMonth,
      isClosedYear: isClosedYear,
      totalAmount: totalAmount,
      unsettledTotal: unsettledTotal,
      categories: expenseSettings.categories,
      filtered: filtered,
      isTwoPane: isTwoPane,
      selectedRecord: selectedRecord,
    );

    final detailPane = selectedRecord == null
        ? _buildEmptyDetailPlaceholder(palette)
        : _buildDetailPane(
            context: context,
            palette: palette,
            record: selectedRecord,
            isClosedYear: isClosedYear,
          );
    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.expense,
        title: '経費・証憑管理',
        actions: [
          if (!isClosedYear)
            IconButton(
              icon: const Icon(
                Icons.add_circle_rounded,
                color: AppColors.flightOrange,
              ),
              tooltip: '新規経費・証憑を登録',
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const ExpenseQuickSheet(),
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

  Widget _buildEmptyDetailPlaceholder(AppThemePalette palette) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_rounded,
            size: 48,
            color: palette.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Text(
            '左の一覧から経費明細を選択してください',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required int fiscalEndMonth,
    required bool isClosedYear,
    required double totalAmount,
    required double unsettledTotal,
    required List<String> categories,
    required List<ExpenseRecord> filtered,
    required bool isTwoPane,
    required ExpenseRecord? selectedRecord,
  }) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FiscalPeriodSelector(
              palette: palette,
              fiscalYear: _selectedFiscalYear,
              fiscalEndMonth: fiscalEndMonth,
              startMonthIndex: _startMonthIndex,
              endMonthIndex: _endMonthIndex,
              onFiscalYearChanged: (newYear) {
                setState(() {
                  _selectedFiscalYear = newYear;
                  _startMonthIndex = 0;
                  _endMonthIndex = 11;
                  _selectedRecordId = null;
                });
              },
              onRangeChanged: (startIdx, endIdx) {
                setState(() {
                  _startMonthIndex = startIdx;
                  _endMonthIndex = endIdx;
                  _selectedRecordId = null;
                });
              },
            ),
          ),
        ),
        if (isClosedYear)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SohoLockBanner(
                message: '年度末繰越済みの確定年度のため、経費の新規登録・編集・削除はロックされています。',
              ),
            ),
          ),

        // 集計サマリーバー
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '表示中経費 合計 (${filtered.length}件)',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyFormatter.format(totalAmount),
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.flightOrange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 34, color: palette.border),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '個人立替 未精算残高',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyFormatter.format(unsettledTotal),
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: unsettledTotal > 0
                                ? AppColors.flightOrange
                                : AppColors.successGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 決済区分セグメント
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CupertinoSlidingSegmentedControl<int>(
              groupValue: _selectedSegment,
              backgroundColor: palette.card,
              children: {
                0: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'すべて',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                1: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '事業決済',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                2: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '立替(未)',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
                3: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '立替(済)',
                    style: TextStyle(fontSize: 11, color: palette.textPrimary),
                  ),
                ),
              },
              onValueChanged: (v) {
                if (v != null) {
                  setState(() {
                    _selectedSegment = v;
                    _selectedRecordId = null;
                  });
                }
              },
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
        // 検索バー ＆ 勘定科目チップ
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                TextField(
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: _buildInputDecoration(
                    palette,
                    hintText: '摘要・支払先名・管理コードで検索...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: palette.textSecondary,
                      size: 18,
                    ),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text(
                          '全科目',
                          style: TextStyle(fontSize: 11),
                        ),
                        selected: _selectedCategory == null,
                        selectedColor: AppColors.flightOrange.withValues(
                          alpha: 0.2,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                      const SizedBox(width: 6),
                      ...categories.map((cat) {
                        final isSelected = _selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(
                              cat,
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.flightOrange.withValues(
                              alpha: 0.2,
                            ),
                            onSelected: (_) => setState(() {
                              _selectedCategory = isSelected ? null : cat;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),

        // 明細リスト
        if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                '該当する経費・証憑レコードはありません',
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList.builder(
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final item = filtered[index];
                final isSelected = isTwoPane && selectedRecord?.id == item.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildExpenseCard(
                    context: context,
                    palette: palette,
                    item: item,
                    isTwoPane: isTwoPane,
                    isSelected: isSelected,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildExpenseCard({
    required BuildContext context,
    required AppThemePalette palette,
    required ExpenseRecord item,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final statusColor = item.isReimbursable
        ? (item.settlementStatus == SettlementStatus.settled
              ? AppColors.successGreen
              : AppColors.flightOrange)
        : AppColors.infoBlue;

    final statusLabel = item.isReimbursable
        ? (item.settlementStatus == SettlementStatus.settled
              ? '立替精算済'
              : '個人立替(未)')
        : '事業決済';

    final amountStr = CurrencyFormatter.format(item.amount);
    final dateStr = DateFormat('yyyy/MM/dd').format(item.date);
    final vendorStr = item.vendor.trim().isNotEmpty ? '・${item.vendor}' : '';

    return SohoAdaptiveRecordTile(
      palette: palette,
      isSelected: isSelected,
      dateLabel: dateStr,
      displayCode: item.displayCode,
      title: item.title,
      subtitle: '${item.category}$vendorStr',
      amountText: amountStr,
      statusBadge: SohoStatusBadge(label: statusLabel, color: statusColor),
      tags: [
        if (item.receiptBase64 != null && item.receiptBase64!.isNotEmpty)
          const SohoTagBadge(label: '証憑済', color: AppColors.successGreen),
      ],
      onTap: () {
        if (isTwoPane) {
          setState(() => _selectedRecordId = item.id);
        } else {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => ExpenseQuickSheet(initialRecord: item),
          );
        }
      },
    );
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required ExpenseRecord record,
    required bool isClosedYear,
  }) {
    final statusColor = record.isReimbursable
        ? (record.settlementStatus == SettlementStatus.settled
              ? AppColors.successGreen
              : AppColors.flightOrange)
        : AppColors.infoBlue;

    final statusLabel = record.isReimbursable
        ? (record.settlementStatus == SettlementStatus.settled
              ? '立替精算済'
              : '個人立替(未精算)')
        : '事業決済';

    final isSettlementLocked =
        record.isReimbursable &&
        record.settlementStatus != SettlementStatus.unsettled;
    final canEditOrDelete = !isClosedYear && !isSettlementLocked;
    final taxRateLabel = '${(record.taxRate * 100).round()}%';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            displayCode: record.displayCode,
            title: record.title,
            subtitle: [
              DateFormat('yyyy/MM/dd').format(record.date),
              if (record.vendor.trim().isNotEmpty) record.vendor.trim(),
            ].join('  /  '),
            badges: [
              SohoStatusBadge(label: statusLabel, color: statusColor),
              SohoTagBadge(
                label: record.category,
                color: palette.textSecondary,
              ),
            ],
            actions: [
              if (canEditOrDelete) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => ExpenseQuickSheet(initialRecord: record),
                    );
                  },
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text(
                    '編集',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorRed,
                    side: BorderSide(
                      color: AppColors.errorRed.withValues(alpha: 0.5),
                    ),
                  ),
                  onPressed: () => _confirmDelete(record),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('削除', style: TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          // 金額・税率・仕訳情報カード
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
                  '支払金額（税込）',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.format(record.amount),
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                _buildDetailRow(
                  palette,
                  '利用日',
                  DateFormat('yyyy年MM月dd日').format(record.date),
                ),
                const SizedBox(height: 8),
                _buildDetailRow(palette, '勘定科目', record.category),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  '消費税率 / 内消費税額',
                  '$taxRateLabel / ${CurrencyFormatter.format(record.taxAmount)}',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(palette, '電子帳簿保存区分', record.storageType.label),
                if (record.invoiceNumber.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    'インボイス登録番号',
                    record.invoiceNumber,
                    valueColor: record.isValidInvoiceNumber
                        ? palette.textPrimary
                        : AppColors.flightOrange,
                  ),
                ],
                if (record.isReimbursable &&
                    record.linkedSalaryId != null &&
                    record.linkedSalaryId!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    '給与精算紐づけID',
                    record.linkedSalaryId!,
                    valueColor: AppColors.successGreen,
                  ),
                ],
              ],
            ),
          ),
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
                    'メモ・摘要補足',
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

          // 証憑画像プレビュー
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
                Row(
                  children: [
                    Icon(
                      Icons.image_outlined,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '証憑スキャン・領収書画像',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (record.receiptBase64 != null &&
                    record.receiptBase64!.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      base64Decode(record.receiptBase64!),
                      width: double.infinity,
                      height: 300,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => _buildNoReceiptBox(
                        palette,
                        '証憑データをプレビューできません（PDFまたは画像形式を確認してください）',
                      ),
                    ),
                  )
                else
                  _buildNoReceiptBox(palette, '証憑画像は添付されていません'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoReceiptBox(AppThemePalette palette, String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Icon(
            Icons.receipt_outlined,
            size: 30,
            color: palette.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.textSecondary, fontSize: 12),
          ),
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
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? palette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              fontFamily: 'Monospace',
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(ExpenseRecord item) async {
    final appSettings = ref.read(settingsProvider);
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '経費明細の削除',
      itemName: '${item.displayCode} (${item.title})',
      message: 'この経費明細を論理削除しますか？（電帳法監査ログに記録され、設定のゴミ箱管理から復元可能です）',
    );
    if (!ok) return;
    await ref
        .read(expenseProvider.notifier)
        .deleteExpense(
          item.id,
          operatorUserId: appSettings.userId,
          reason: '詳細画面より削除実行',
        );
    if (mounted && _selectedRecordId == item.id) {
      setState(() => _selectedRecordId = null);
    }
  }
}
