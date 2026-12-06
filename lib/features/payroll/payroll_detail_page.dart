import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与管理詳細画面 (`PayrollDetailPage` - spec_core-v5.md 準拠)
class PayrollDetailPage extends ConsumerStatefulWidget {
  final int? fiscalEndMonth;

  const PayrollDetailPage({super.key, this.fiscalEndMonth});

  @override
  ConsumerState<PayrollDetailPage> createState() => _PayrollDetailPageState();
}

class _PayrollDetailPageState extends ConsumerState<PayrollDetailPage> {
  late int _selectedFiscalYear;
  bool _initializedYear = false;

  int _resolveFiscalEndMonth(AppSettings appSettings) {
    return widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final payrollState = ref.watch(payrollProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);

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

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        title: Text(
          '👔 給与・役員報酬管理',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                      closedFiscalYears: accSettings.closedFiscalYears,
                      canEdit: canEdit,
                      expensesMap: expensesMap,
                    ),
                  );
                }),
              ],
            ),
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
            onPressed: () => setState(() => _selectedFiscalYear--),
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
            onPressed: () => setState(() => _selectedFiscalYear++),
            icon: Icon(Icons.chevron_right_rounded, color: palette.textPrimary),
          ),
        ],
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
          Text(
            CurrencyFormatter.format(amount),
            style: TextStyle(
              color: valueColor,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
              fontSize: 15,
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

    return SohoGroupedCard(
      palette: palette,
      borderColor: record?.payrollStatus == PayrollStatus.reserved
          ? AppColors.flightOrange
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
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
                    '未作成（タップでマスタから初期作成）',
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
              if (linkedExpenses.isNotEmpty &&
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
