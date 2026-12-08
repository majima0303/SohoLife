import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart' hide SohoStatusBadge;
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与管理詳細画面（1カラム / 2ペイン自動切替）
class PayrollDetailPage extends ConsumerStatefulWidget {
  final int? fiscalEndMonth;

  const PayrollDetailPage({super.key, this.fiscalEndMonth});

  @override
  ConsumerState<PayrollDetailPage> createState() => _PayrollDetailPageState();
}

class _PayrollDetailPageState extends ConsumerState<PayrollDetailPage> {
  late int _selectedFiscalYear;
  bool _initializedYear = false;
  String? _selectedMonthKey;

  int _resolveFiscalEndMonth(AppSettings appSettings) {
    return widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
  }

  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required int fiscalEndMonth,
    required List<DateTime> fiscalMonths,
    required PayrollState payrollState,
    required String targetUserId,
    required double totalGross,
    required double totalDeductions,
    required double totalReimbursed,
    required double totalNetPay,
    required bool canEdit,
    required List<ExpenseRecord> unsettledReimbursable,
    required List<int> closedFiscalYears,
    required Map<String, ExpenseRecord> expensesMap,
    required bool isTwoPane,
    required String selectedMonthKey,
  }) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _buildFiscalYearHeader(palette, fiscalEndMonth),
        const SizedBox(height: 12),
        _buildKpiGrid(
          palette: palette,
          totalGross: totalGross,
          totalDeductions: totalDeductions,
          totalReimbursed: totalReimbursed,
          totalNetPay: totalNetPay,
        ),
        if (canEdit && unsettledReimbursable.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildUnsettledExpenseBanner(
            context: context,
            palette: palette,
            unsettledExpenses: unsettledReimbursable,
            targetUserId: targetUserId,
          ),
        ],
        const SizedBox(height: 16),
        SohoSectionHeader(
          palette: palette,
          title: '$_selectedFiscalYear年度 月別給与タイムライン（12ヶ月）',
        ),
        const SizedBox(height: 6),
        ...fiscalMonths.map((monthDate) {
          final mk =
              '${monthDate.year}-${monthDate.month.toString().padLeft(2, '0')}';
          final rec = payrollState.findRecord(targetUserId, mk);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildMonthCard(
              context: context,
              palette: palette,
              monthKey: mk,
              record: rec,
              targetUserId: targetUserId,
              fiscalEndMonth: fiscalEndMonth,
              closedFiscalYears: closedFiscalYears,
              canEdit: canEdit,
              expensesMap: expensesMap,
              isTwoPane: isTwoPane,
              isSelected: isTwoPane && selectedMonthKey == mk,
            ),
          );
        }),
      ],
    );
  }

  Widget _buildFiscalYearHeader(AppThemePalette palette, int fiscalEndMonth) {
    final startMonth = (fiscalEndMonth % 12) + 1;
    final endYear = fiscalEndMonth == 12
        ? _selectedFiscalYear
        : _selectedFiscalYear + 1;
    final periodLabel =
        '$_selectedFiscalYear/${startMonth.toString().padLeft(2, '0')} 〜 $endYear/${fiscalEndMonth.toString().padLeft(2, '0')}';

    return SohoGroupedCard(
      palette: palette,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => setState(() {
              _selectedFiscalYear--;
              _selectedMonthKey = null;
            }),
            icon: Icon(Icons.chevron_left_rounded, color: palette.textPrimary),
          ),
          Column(
            children: [
              Text(
                '$_selectedFiscalYear年度（$fiscalEndMonth月決算）',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
              const SizedBox(height: 2),
              Text(
                periodLabel,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: () => setState(() {
              _selectedFiscalYear++;
              _selectedMonthKey = null;
            }),
            icon: Icon(Icons.chevron_right_rounded, color: palette.textPrimary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final payrollState = ref.watch(payrollProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    final fiscalEndMonth = _resolveFiscalEndMonth(appSettings);
    if (!_initializedYear) {
      _selectedFiscalYear = FiscalYearHelper.getCurrentFiscalYear(
        now: DateTime.now(),
        fiscalEndMonth: fiscalEndMonth,
      );
      _initializedYear = true;
    }

    final targetUserId = appSettings.userId;
    final fiscalMonths = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: _selectedFiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );

    final monthKeys = fiscalMonths
        .map((d) => '${d.year}-${d.month.toString().padLeft(2, '0')}')
        .toList();

    final yearRecords = <PayrollRecord>[];
    for (final mk in monthKeys) {
      final rec = payrollState.findRecord(targetUserId, mk);
      if (rec != null) {
        yearRecords.add(rec);
      }
    }

    final totalGross = yearRecords.fold<double>(0.0, (s, r) => s + r.grossPay);
    final totalDeductions = yearRecords.fold<double>(
      0.0,
      (s, r) => s + r.totalDeductions,
    );
    final totalReimbursed = yearRecords.fold<double>(
      0.0,
      (s, r) => s + r.reimbursedExpenseTotal,
    );
    final totalNetPay = yearRecords.fold<double>(0.0, (s, r) => s + r.netPay);
    final isExpenseEnabled = appSettings.isModuleEnabled(ModuleType.expense);
    final expensesMap = isExpenseEnabled
        ? ref.watch(expenseProvider)
        : const <String, ExpenseRecord>{};

    final unsettledReimbursable = expensesMap.values
        .where(
          (e) =>
              !e.isDeleted &&
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled,
        )
        .toList();

    final canEdit =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    final nowKey =
        '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
    final effectiveMonthKey =
        (_selectedMonthKey != null && monthKeys.contains(_selectedMonthKey))
        ? _selectedMonthKey!
        : (monthKeys.contains(nowKey) ? nowKey : monthKeys.first);

    final selectedRecord = payrollState.findRecord(
      targetUserId,
      effectiveMonthKey,
    );

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      fiscalEndMonth: fiscalEndMonth,
      fiscalMonths: fiscalMonths,
      payrollState: payrollState,
      targetUserId: targetUserId,
      totalGross: totalGross,
      totalDeductions: totalDeductions,
      totalReimbursed: totalReimbursed,
      totalNetPay: totalNetPay,
      canEdit: canEdit,
      unsettledReimbursable: unsettledReimbursable,
      closedFiscalYears: accSettings.closedFiscalYears,
      expensesMap: expensesMap,
      isTwoPane: isTwoPane,
      selectedMonthKey: effectiveMonthKey,
    );

    final detailPane = _buildDetailPane(
      context: context,
      palette: palette,
      monthKey: effectiveMonthKey,
      record: selectedRecord,
      targetUserId: targetUserId,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
      canEdit: canEdit,
      expensesMap: expensesMap,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.payroll,
        title: '給与・役員報酬管理',
        actions: [
          if (canEdit)
            TextButton.icon(
              onPressed: () async {
                final count = await ref
                    .read(payrollProvider.notifier)
                    .generateFiscalYearRecords(
                      fiscalYear: _selectedFiscalYear,
                      fiscalEndMonth: fiscalEndMonth,
                      targetUserId: targetUserId,
                    );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      count > 0
                          ? '$_selectedFiscalYear年度の給与枠を $count ヶ月分生成しました'
                          : '$_selectedFiscalYear年度の給与枠は全月作成済みです',
                    ),
                    backgroundColor: AppColors.successGreen,
                  ),
                );
              },
              icon: const Icon(
                Icons.bolt_rounded,
                color: AppColors.flightOrange,
                size: 18,
              ),
              label: const Text(
                '12ヶ月生成',
                style: TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      body: payrollState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : SohoMasterDetailLayout(
              palette: palette,
              masterWidth: 420.0,
              maxDetailWidth: 760.0,
              masterPane: masterPane,
              detailPane: detailPane,
            ),
    );
  }

  Widget _buildKpiGrid({
    required AppThemePalette palette,
    required double totalGross,
    required double totalDeductions,
    required double totalReimbursed,
    required double totalNetPay,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                palette: palette,
                label: '年度 課税総支給累計',
                amount: totalGross,
                valueColor: palette.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKpiCard(
                palette: palette,
                label: '年度 社保・税控除計',
                amount: totalDeductions,
                valueColor: palette.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                palette: palette,
                label: '立替経費精算累計',
                amount: totalReimbursed,
                valueColor: AppColors.successGreen,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildKpiCard(
                palette: palette,
                label: '年度 差引手取支給計',
                amount: totalNetPay,
                valueColor: AppColors.flightOrange,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required AppThemePalette palette,
    required String label,
    required double amount,
    required Color valueColor,
  }) {
    return SohoGroupedCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              CurrencyFormatter.format(amount),
              style: TextStyle(
                color: valueColor,
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnsettledExpenseBanner({
    required BuildContext context,
    required AppThemePalette palette,
    required List<ExpenseRecord> unsettledExpenses,
    required String targetUserId,
  }) {
    final total = unsettledExpenses.fold<double>(0.0, (s, e) => s + e.amount);
    final now = DateTime.now();
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';

    return SohoGroupedCard(
      palette: palette,
      borderColor: AppColors.flightOrange,
      borderWidth: 1.4,
      child: Row(
        children: [
          const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.flightOrange,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '未精算の個人立替経費: ${unsettledExpenses.length}件',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '合計 ${CurrencyFormatter.format(total)}（今月給与と同時精算可）',
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 11,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () async {
              await ref
                  .read(payrollProvider.notifier)
                  .linkExpensesToMonth(
                    targetUserId: targetUserId,
                    monthKey: currentMonthKey,
                    expenseIds: unsettledExpenses.map((e) => e.id).toList(),
                  );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('未精算の立替経費を今月の給与明細へ紐づけました'),
                  backgroundColor: AppColors.successGreen,
                ),
              );
            },
            child: const Text(
              '今月へ合算',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthCard({
    required BuildContext context,
    required AppThemePalette palette,
    required String monthKey,
    required PayrollRecord? record,
    required String targetUserId,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
    required bool canEdit,
    required Map<String, ExpenseRecord> expensesMap,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final linkedExpenses = record == null
        ? const <ExpenseRecord>[]
        : expensesMap.values
              .where((e) => !e.isDeleted && e.linkedSalaryId == record.id)
              .toList();

    final isClosed =
        record != null &&
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: record.scheduledPayDate,
          fiscalEndMonth: fiscalEndMonth,
          closedFiscalYears: closedFiscalYears,
        );

    final borderColor = isSelected
        ? AppColors.flightOrange
        : (record?.payrollStatus == PayrollStatus.reserved
              ? AppColors.flightOrange.withValues(alpha: 0.7)
              : null);

    return Container(
      decoration: isSelected
          ? BoxDecoration(
              color: AppColors.flightOrange.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            )
          : null,
      child: SohoGroupedCard(
        palette: palette,
        borderColor: borderColor,
        borderWidth: isSelected ? 1.6 : 1.0,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            if (isTwoPane) {
              setState(() => _selectedMonthKey = monthKey);
              return;
            }
            if (record == null && !canEdit) return;
            final targetRec =
                record ??
                await ref
                    .read(payrollProvider.notifier)
                    .ensureRecordForMonth(
                      targetUserId: targetUserId,
                      monthKey: monthKey,
                    );
            if (!context.mounted) return;
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => PayrollEditSheet(
                recordId: targetRec.id,
                closedFiscalYears: closedFiscalYears,
                fiscalEndMonth: fiscalEndMonth,
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        '${monthKey.replaceAll('-', '年')}月分',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      if (record != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          record.displayCode,
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ],
                    ],
                  ),
                  _buildStatusBadge(record?.payrollStatus, palette),
                ],
              ),
              const SizedBox(height: 8),
              if (record == null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isTwoPane ? '未作成（右ペインで作成可）' : '未作成（タップでマスタから初期作成）',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    Icon(
                      Icons.add_circle_outline_rounded,
                      color: canEdit
                          ? AppColors.flightOrange
                          : palette.textSecondary,
                      size: 18,
                    ),
                  ],
                )
              else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '支給日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(record.scheduledPayDate)}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    Text(
                      '手取: ${CurrencyFormatter.format(record.netPay)}',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '総支給 ${CurrencyFormatter.format(record.grossPay)} / 控除 ${CurrencyFormatter.format(record.totalDeductions)}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    if (record.reimbursedExpenseTotal > 0)
                      Text(
                        '+立替 ${CurrencyFormatter.format(record.reimbursedExpenseTotal)}',
                        style: const TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                  ],
                ),
                if (!isTwoPane &&
                    linkedExpenses.isNotEmpty &&
                    canEdit &&
                    !isClosed &&
                    record.payrollStatus == PayrollStatus.planned) ...[
                  Divider(color: palette.border, height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: linkedExpenses.map((exp) {
                      return InputChip(
                        label: Text(
                          '${exp.title} (${CurrencyFormatter.format(exp.amount)})',
                          style: const TextStyle(fontSize: 10),
                        ),
                        onDeleted: () async {
                          await ref
                              .read(payrollProvider.notifier)
                              .unlinkExpenseFromMonth(
                                payrollRecordId: record.id,
                                expenseId: exp.id,
                              );
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required String monthKey,
    required PayrollRecord? record,
    required String targetUserId,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
    required bool canEdit,
    required Map<String, ExpenseRecord> expensesMap,
  }) {
    final monthTitle = '${monthKey.replaceAll('-', '年')}月分';

    if (record == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.payments_outlined,
                size: 48,
                color: palette.textSecondary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Text(
                '$monthTitle の給与明細はまだ作成されていません',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '個人給与マスタの標準支給額・社会保険料から明細枠を作成できます。',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
              if (canEdit) ...[
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () async {
                    final targetRec = await ref
                        .read(payrollProvider.notifier)
                        .ensureRecordForMonth(
                          targetUserId: targetUserId,
                          monthKey: monthKey,
                        );
                    if (!context.mounted) return;
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => PayrollEditSheet(
                        recordId: targetRec.id,
                        closedFiscalYears: closedFiscalYears,
                        fiscalEndMonth: fiscalEndMonth,
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: Text(
                    '$monthTitle の給与明細を作成・編集',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final isClosed = BusinessDayHelper.isClosedFiscalYear(
      targetDate: record.scheduledPayDate,
      fiscalEndMonth: fiscalEndMonth,
      closedFiscalYears: closedFiscalYears,
    );

    final linkedExpenses = expensesMap.values
        .where((e) => !e.isDeleted && e.linkedSalaryId == record.id)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            displayCode: record.displayCode,
            title: '$monthTitle 給与・役員報酬明細',
            subtitle:
                '支給予定日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(record.scheduledPayDate)}${record.employeeName.isNotEmpty ? "  /  ${record.employeeName}" : ""}',
            badges: [_buildStatusBadge(record.payrollStatus, palette)],
            actions: [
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
                    builder: (_) => PayrollEditSheet(
                      recordId: record.id,
                      closedFiscalYears: closedFiscalYears,
                      fiscalEndMonth: fiscalEndMonth,
                    ),
                  );
                },
                icon: Icon(
                  (isClosed || !canEdit)
                      ? Icons.visibility_rounded
                      : Icons.edit_rounded,
                  size: 16,
                ),
                label: Text(
                  (isClosed || !canEdit) ? '詳細閲覧' : '金額・ステータス編集',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 差引手取支給額サマリーカード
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
                  '差引手取支給額（銀行振込・支給合計）',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.format(record.netPay),
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                Divider(height: 22, color: palette.border),
                _buildAmountRow(
                  palette,
                  '課税総支給額 (A)',
                  record.grossPay,
                  isBold: true,
                ),
                const SizedBox(height: 6),
                _buildAmountRow(
                  palette,
                  '社保・税金控除合計 (B)',
                  -record.totalDeductions,
                  valueColor: AppColors.errorRed,
                ),
                if (record.reimbursedExpenseTotal != 0) ...[
                  const SizedBox(height: 6),
                  _buildAmountRow(
                    palette,
                    '立替経費精算加算 (C)',
                    record.reimbursedExpenseTotal,
                    valueColor: AppColors.successGreen,
                  ),
                ],
                if (record.yearEndTaxAdjustment != 0) ...[
                  const SizedBox(height: 6),
                  _buildAmountRow(
                    palette,
                    '年末調整還付・徴収額 (D)',
                    record.yearEndTaxAdjustment,
                    valueColor: record.yearEndTaxAdjustment >= 0
                        ? AppColors.successGreen
                        : AppColors.errorRed,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 支給・控除 2カラム内訳テーブル
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 支給の部
              Expanded(
                child: Container(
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
                        '【支給の部】',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Divider(height: 18, color: palette.border),
                      _buildAmountRow(palette, '基本給・役員報酬', record.baseSalary),
                      const SizedBox(height: 8),
                      _buildAmountRow(palette, '残業・休日手当', record.overtimePay),
                      const SizedBox(height: 8),
                      _buildAmountRow(palette, '通勤・各種手当', record.allowances),
                      Divider(height: 18, color: palette.border),
                      _buildAmountRow(
                        palette,
                        '総支給額',
                        record.grossPay,
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // 控除の部
              Expanded(
                child: Container(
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
                        '【控除の部】',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Divider(height: 18, color: palette.border),
                      _buildAmountRow(palette, '健康保険料', record.healthInsurance),
                      const SizedBox(height: 6),
                      _buildAmountRow(
                        palette,
                        '介護保険料',
                        record.nursingCareInsurance,
                      ),
                      const SizedBox(height: 6),
                      _buildAmountRow(
                        palette,
                        '厚生年金保険料',
                        record.welfarePension,
                      ),
                      const SizedBox(height: 6),
                      _buildAmountRow(
                        palette,
                        '雇用保険料',
                        record.employmentInsurance,
                      ),
                      const SizedBox(height: 6),
                      _buildAmountRow(palette, '源泉所得税', record.incomeTax),
                      const SizedBox(height: 6),
                      _buildAmountRow(palette, '住民税（特別徴収）', record.residentTax),
                      if (record.otherDeductions != 0) ...[
                        const SizedBox(height: 6),
                        _buildAmountRow(
                          palette,
                          'その他控除',
                          record.otherDeductions,
                        ),
                      ],
                      Divider(height: 18, color: palette.border),
                      _buildAmountRow(
                        palette,
                        '控除合計',
                        record.totalDeductions,
                        isBold: true,
                        valueColor: AppColors.errorRed,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // 紐づけ済み立替経費一覧
          if (linkedExpenses.isNotEmpty) ...[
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
                    '🧾 給与同時精算 立替経費 (${linkedExpenses.length}件)',
                    style: const TextStyle(
                      color: AppColors.successGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Divider(height: 18, color: palette.border),
                  ...linkedExpenses.map((exp) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${DateFormat('MM/dd').format(exp.date)}  ${exp.title}',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(exp.amount),
                            style: const TextStyle(
                              color: AppColors.successGreen,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          if (canEdit &&
                              !isClosed &&
                              record.payrollStatus ==
                                  PayrollStatus.planned) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: '紐づけ解除',
                              icon: Icon(
                                Icons.remove_circle_outline_rounded,
                                size: 17,
                                color: palette.textSecondary,
                              ),
                              onPressed: () async {
                                await ref
                                    .read(payrollProvider.notifier)
                                    .unlinkExpenseFromMonth(
                                      payrollRecordId: record.id,
                                      expenseId: exp.id,
                                    );
                              },
                            ),
                          ],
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
                    'メモ・特記事項',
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

  Widget _buildAmountRow(
    AppThemePalette palette,
    String label,
    double amount, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: isBold ? palette.textPrimary : palette.textSecondary,
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          CurrencyFormatter.format(amount),
          style: TextStyle(
            color: valueColor ?? palette.textPrimary,
            fontSize: 12.5,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(PayrollStatus? status, AppThemePalette palette) {
    if (status == null) {
      return SohoStatusBadge.neutral('未作成', palette);
    }
    switch (status) {
      case PayrollStatus.paid:
        return SohoStatusBadge.success(status.label);
      case PayrollStatus.reserved:
        return SohoStatusBadge.warning(status.label);
      case PayrollStatus.planned:
        return SohoStatusBadge.neutral(status.label, palette);
    }
  }
}
