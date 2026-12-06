import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'expense_quick_sheet.dart';

/// 📸 経費詳細 ＆ 複合検索 ＆ 精算管理画面 (ExpenseDetailPage - spec_expense-v6.md 準拠)
class ExpenseDetailPage extends ConsumerStatefulWidget {
  const ExpenseDetailPage({super.key});

  @override
  ConsumerState<ExpenseDetailPage> createState() => _ExpenseDetailPageState();
}

class _ExpenseDetailPageState extends ConsumerState<ExpenseDetailPage> {
  late DateTime _selectedMonth;

  // 電帳法 複合検索条件
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _minAmountController = TextEditingController();
  final TextEditingController _maxAmountController = TextEditingController();
  SettlementStatus? _selectedStatusFilter;
  bool _isSearchExpanded = false;

  // 一括選択用 ID リスト
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(expenseProvider.notifier).loadExpenses();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _minAmountController.dispose();
    _maxAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expenseMap = ref.watch(expenseProvider);
    final settingsState = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.fromMode(settingsState.themeMode);
    final notifier = ref.read(expenseProvider.notifier);

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final isMonthClosed = BusinessDayHelper.isClosedFiscalYear(
      targetDate: _selectedMonth,
      fiscalEndMonth: settingsState.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );

    // 1. 月度フィルター & 有効データ抽出 (isDeleted == false)
    final monthlyExpenses = expenseMap.values.where((e) {
      return !e.isDeleted && e.date.year == year && e.date.month == month;
    }).toList();
    // 2. 電帳法 複合検索フィルタリング
    final keyword = _searchController.text.trim().toLowerCase();
    final minAmt = double.tryParse(_minAmountController.text);
    final maxAmt = double.tryParse(_maxAmountController.text);

    final filteredExpenses = monthlyExpenses.where((e) {
      if (keyword.isNotEmpty) {
        final matchesTitle = e.title.toLowerCase().contains(keyword);
        final matchesVendor = e.vendor.toLowerCase().contains(keyword);
        final matchesMemo = (e.memo ?? '').toLowerCase().contains(keyword);
        final matchesCode = e.displayCode.toLowerCase().contains(keyword);
        if (!matchesTitle && !matchesVendor && !matchesMemo && !matchesCode) {
          return false;
        }
      }
      if (minAmt != null && e.amount < minAmt) return false;
      if (maxAmt != null && e.amount > maxAmt) return false;
      if (_selectedStatusFilter != null &&
          e.settlementStatus != _selectedStatusFilter) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    // KPI 集計 (月全件対象)
    final totalAmount = monthlyExpenses.fold(0.0, (sum, e) => sum + e.amount);
    final totalTax10 = monthlyExpenses
        .where((e) => (e.taxRate - 0.10).abs() < 0.001)
        .fold(0.0, (sum, e) => sum + e.taxAmount);
    final totalTax8 = monthlyExpenses
        .where((e) => (e.taxRate - 0.08).abs() < 0.001)
        .fold(0.0, (sum, e) => sum + e.taxAmount);

    final unsettledExpenses = monthlyExpenses
        .where(
          (e) =>
              !isMonthClosed &&
              isCorporate &&
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled,
        )
        .toList();
    final unsettledAmount = unsettledExpenses.fold(
      0.0,
      (sum, e) => sum + e.amount,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.expense,
        title: '経費詳細',
        actions: [
          IconButton(
            icon: Icon(
              _isSearchExpanded
                  ? Icons.filter_alt_off_rounded
                  : Icons.search_rounded,
              color: AppColors.flightOrange,
            ),
            tooltip: '電帳法 複合検索',
            onPressed: () {
              setState(() => _isSearchExpanded = !_isSearchExpanded);
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.flightOrange),
            tooltip: '新規経費登録',
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const ExpenseQuickSheet(),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 月度切替ヘッダー
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.chevron_left_rounded,
                    color: palette.textPrimary,
                  ),
                  onPressed: () {
                    setState(() {
                      _selectedMonth = DateTime(
                        _selectedMonth.year,
                        _selectedMonth.month - 1,
                        1,
                      );
                      _selectedIds.clear();
                    });
                  },
                ),
                Text(
                  DateFormat('yyyy年MM月度').format(_selectedMonth),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.chevron_right_rounded,
                    color: palette.textPrimary,
                  ),
                  onPressed: () {
                    setState(() {
                      _selectedMonth = DateTime(
                        _selectedMonth.year,
                        _selectedMonth.month + 1,
                        1,
                      );
                      _selectedIds.clear();
                    });
                  },
                ),
              ],
            ),
            if (isMonthClosed) ...[
              const SizedBox(height: 8),
              const SohoLockBanner(
                message: '年度末繰越済みの確定年度のため、精算・編集・削除操作はロックされています。',
              ),
            ],
            const SizedBox(height: 12),

            // 月次KPIカード
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildKpiTile(
                        palette: palette,
                        label: '今月経費合計',
                        value: '¥${NumberFormat('#,###').format(totalAmount)}',
                        color: AppColors.flightOrange,
                      ),
                      if (isCorporate)
                        _buildKpiTile(
                          palette: palette,
                          label: '未精算立替額',
                          value:
                              '¥${NumberFormat('#,###').format(unsettledAmount)}',
                          color: unsettledAmount > 0
                              ? AppColors.warningOrange
                              : palette.textSecondary,
                        ),
                    ],
                  ),
                  Divider(color: palette.border, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildKpiTile(
                        palette: palette,
                        label: '10%消費税額',
                        value: '¥${NumberFormat('#,###').format(totalTax10)}',
                        color: palette.textPrimary,
                      ),
                      _buildKpiTile(
                        palette: palette,
                        label: '8%軽減税率額',
                        value: '¥${NumberFormat('#,###').format(totalTax8)}',
                        color: palette.textPrimary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 電帳法 複合検索パネル (トグル展開)
            if (_isSearchExpanded) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.flightOrange, width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '🔍 電帳法 複合条件検索',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        color: AppColors.flightOrange,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // キーワード検索 (支払先/件名/メモ/管理コード)
                    TextField(
                      controller: _searchController,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: '支払先、件名、メモ、管理コードで絞り込み',
                        hintStyle: TextStyle(
                          color: palette.textSecondary.withValues(alpha: 0.6),
                          fontSize: 12,
                        ),
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),

                    // 金額範囲
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minAmountController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontSize: 12,
                              color: palette.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              labelText: '最小金額 (円)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '〜',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _maxAmountController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontSize: 12,
                              color: palette.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              labelText: '最大金額 (円)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 精算ステータスフィルタチップ
                    if (isCorporate) ...[
                      Text(
                        '精算ステータス:',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: [
                          _buildStatusFilterChip(null, '全件', palette),
                          _buildStatusFilterChip(
                            SettlementStatus.unsettled,
                            '未精算',
                            palette,
                          ),
                          _buildStatusFilterChip(
                            SettlementStatus.scheduled,
                            '支払予定',
                            palette,
                          ),
                          _buildStatusFilterChip(
                            SettlementStatus.payrollLinked,
                            '給与紐づけ済',
                            palette,
                          ),
                          _buildStatusFilterChip(
                            SettlementStatus.settled,
                            '精算済',
                            palette,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // 1人法人モード時: 選択中の立替経費 一括精算消込ボタン
            if (!isMonthClosed && isCorporate && _selectedIds.isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _showBatchSettleDialog(
                    context,
                    _selectedIds.toList(),
                    monthlyExpenses,
                    palette,
                  ),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 20,
                  ),
                  label: Text(
                    '選択中の個人立替経費 (${_selectedIds.length}件) を個別精算実行',
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            // 日別経費明細一覧
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '📋 経費明細一覧 (${filteredExpenses.length}件)',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (!isMonthClosed &&
                    isCorporate &&
                    unsettledExpenses.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (_selectedIds.length == unsettledExpenses.length) {
                          _selectedIds.clear();
                        } else {
                          _selectedIds.addAll(
                            unsettledExpenses.map((e) => e.id),
                          );
                        }
                      });
                    },
                    child: Text(
                      _selectedIds.length == unsettledExpenses.length
                          ? '全選択解除'
                          : '未精算を全選択',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            if (filteredExpenses.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 40,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '条件に該当する経費データはありません。',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...filteredExpenses.map((rec) {
                final dateStr = DateFormat(
                  'MM/dd (E)',
                  'ja_JP',
                ).format(rec.date);
                final isInvalidInvoice = !rec.isValidInvoiceNumber;
                final isSelected = _selectedIds.contains(rec.id);
                final isRecClosed = BusinessDayHelper.isClosedFiscalYear(
                  targetDate: rec.date,
                  fiscalEndMonth: settingsState.effectiveFiscalEndMonth,
                  closedFiscalYears: accSettings.closedFiscalYears,
                );
                final canSelectForSettle =
                    !isRecClosed &&
                    isCorporate &&
                    rec.isReimbursable &&
                    rec.settlementStatus == SettlementStatus.unsettled;
                final canDelete =
                    !isRecClosed &&
                    (!rec.isReimbursable ||
                        rec.settlementStatus == SettlementStatus.unsettled);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.flightOrange.withValues(alpha: 0.08)
                        : palette.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.flightOrange
                          : (isInvalidInvoice
                                ? AppColors.flightOrange
                                : palette.border),
                      width: isSelected || isInvalidInvoice ? 1.5 : 1.0,
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    leading: canSelectForSettle
                        ? Checkbox(
                            value: isSelected,
                            activeColor: AppColors.flightOrange,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedIds.add(rec.id);
                                } else {
                                  _selectedIds.remove(rec.id);
                                }
                              });
                            },
                          )
                        : CircleAvatar(
                            backgroundColor: AppColors.flightOrange.withValues(
                              alpha: 0.15,
                            ),
                            radius: 18,
                            child: const Icon(
                              Icons.receipt_rounded,
                              color: AppColors.flightOrange,
                              size: 18,
                            ),
                          ),
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              dateStr,
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.flightOrange.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                rec.category,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.flightOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '¥${NumberFormat('#,###').format(rec.amount)}',
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${rec.displayCode} | ${rec.vendor.isNotEmpty ? rec.vendor : rec.title}',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                                fontFamily: 'Monospace',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                margin: const EdgeInsets.only(right: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.background,
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(color: palette.border),
                                ),
                                child: Text(
                                  rec.storageType == ExpenseStorageType.scanner
                                      ? '撮影'
                                      : '電子',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                              if (rec.receiptBase64 != null ||
                                  rec.receiptIds.isNotEmpty)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.attach_file_rounded,
                                    size: 14,
                                    color: AppColors.successGreen,
                                  ),
                                ),
                              if (isInvalidInvoice)
                                Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.flightOrange.withValues(
                                      alpha: 0.2,
                                    ),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: const Text(
                                    'T番号不備',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: AppColors.flightOrange,
                                    ),
                                  ),
                                ),
                              if (isCorporate && rec.isReimbursable)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _statusBadgeColor(
                                      rec.settlementStatus,
                                    ).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(
                                      color: _statusBadgeColor(
                                        rec.settlementStatus,
                                      ).withValues(alpha: 0.5),
                                      width: 0.6,
                                    ),
                                  ),
                                  child: Text(
                                    rec.settlementStatus.label,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: _statusBadgeColor(
                                        rec.settlementStatus,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canDelete)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: Colors.grey,
                            ),
                            onPressed: () => _showDeleteConfirmDialog(
                              context,
                              rec,
                              notifier,
                              settingsState.userId,
                            ),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: Colors.grey,
                            ),
                          ),
                      ],
                    ),
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) =>
                            ExpenseQuickSheet(initialRecord: rec),
                      );
                    },
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusFilterChip(
    SettlementStatus? status,
    String label,
    AppThemePalette palette,
  ) {
    final isSelected = _selectedStatusFilter == status;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: isSelected,
      selectedColor: AppColors.flightOrange,
      backgroundColor: palette.background,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : palette.textPrimary,
      ),
      onSelected: (selected) {
        setState(() {
          _selectedStatusFilter = selected ? status : null;
        });
      },
    );
  }

  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 11,
            fontFamily: 'Monospace',
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    );
  }

  Future<void> _showDeleteConfirmDialog(
    BuildContext context,
    ExpenseRecord record,
    ExpenseNotifier notifier,
    String operatorUserId,
  ) async {
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '経費明細の論理削除',
      itemName: '${record.displayCode} (${record.title})',
      message: 'この経費明細を論理削除しますか？ 電帳法規約に基づき監査ログが記録されます。',
    );
    if (!ok) return;
    await notifier.deleteExpense(
      record.id,
      operatorUserId: operatorUserId,
      reason: '画面手動削除',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('明細を論理削除しました')));
    }
  }

  Color _statusBadgeColor(SettlementStatus status) {
    switch (status) {
      case SettlementStatus.settled:
        return AppColors.successGreen;
      case SettlementStatus.payrollLinked:
        return Colors.lightBlueAccent;
      case SettlementStatus.scheduled:
        return AppColors.warningOrange;
      case SettlementStatus.unsettled:
        return AppColors.flightOrange;
    }
  }

  void _showBatchSettleDialog(
    BuildContext context,
    List<String> targetIds,
    List<ExpenseRecord> allExpenses,
    AppThemePalette palette,
  ) {
    DateTime selectedSettlementDate = DateTime.now();
    final targets = allExpenses.where((e) => targetIds.contains(e.id)).toList();
    final totalAmt = targets.fold(0.0, (sum, e) => sum + e.amount);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: palette.card,
              title: Text(
                '💳 立替経費の個別精算確定',
                style: TextStyle(color: palette.textPrimary, fontSize: 16),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '選択された ${targets.length} 件の個人立替経費を精算処理します。',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '合計消込額:',
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'Monospace',
                          ),
                        ),
                        Text(
                          '¥${NumberFormat('#,###').format(totalAmt)}',
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppColors.successGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '支払日:',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.calendar_today_rounded,
                          size: 14,
                          color: AppColors.flightOrange,
                        ),
                        label: Text(
                          DateFormat(
                            'yyyy/MM/dd',
                            'ja_JP',
                          ).format(selectedSettlementDate),
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () {
                          showCupertinoModalPopup(
                            context: context,
                            builder: (_) => Container(
                              height: 220,
                              color: palette.card,
                              child: CupertinoDatePicker(
                                mode: CupertinoDatePickerMode.date,
                                initialDateTime: selectedSettlementDate,
                                onDateTimeChanged: (dt) {
                                  setDialogState(
                                    () => selectedSettlementDate = dt,
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '※未来の支払日を指定した場合「支払予定」となり、支払日到来時に自動で確定仕訳が起票されます。',
                    style: TextStyle(
                      fontSize: 10,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'キャンセル',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                  ),
                  onPressed: () {
                    ref
                        .read(expenseProvider.notifier)
                        .batchSettleReimbursableExpenses(
                          settlementMethod: 'individual',
                          settlementDate: selectedSettlementDate,
                          targetIds: targetIds,
                        );
                    Navigator.pop(ctx);
                    setState(() => _selectedIds.clear());
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('立替経費 ${targetIds.length}件 の精算処理を実行しました'),
                        backgroundColor: AppColors.successGreen,
                      ),
                    );
                  },
                  child: const Text(
                    '精算処理を実行',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
