import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../payroll/payroll_model.dart';
import '../payroll/payroll_provider.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';
import 'accounting_provider.dart';

/// 📊 閲覧専用 12ヶ月通帳ビュー ＆ 実残高一致検証画面 (`AnnualLedgerSheet`)
class AnnualLedgerSheet extends ConsumerStatefulWidget {
  const AnnualLedgerSheet({super.key});

  @override
  ConsumerState<AnnualLedgerSheet> createState() => _AnnualLedgerSheetState();
}

class _AnnualLedgerSheetState extends ConsumerState<AnnualLedgerSheet> {
  final TextEditingController _actualBankController = TextEditingController();
  final Set<String> _expandedMonthKeys = <String>{};
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshLedgerData();
    });
  }

  Future<void> _refreshLedgerData() async {
    await Future.wait([
      ref.read(accountingSettingsProvider.notifier).load(),
      ref.read(manualJournalListProvider.notifier).load(),
      ref.read(salesRecordListProvider.notifier).loadRecords(),
      ref.read(expenseProvider.notifier).loadExpenses(),
      ref.read(payrollProvider.notifier).loadAll(),
    ]);
    ref.invalidate(fiscalYearLedgerEntriesProvider);
    ref.invalidate(fiscalYearFinancialStatementsProvider);
    ref.invalidate(fiscalYearPassbookRowsProvider);
  }

  @override
  void dispose() {
    _actualBankController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
    final fiscalEndMonth = appSettings.effectiveFiscalEndMonth;
    final passbookRows = ref.watch(fiscalYearPassbookRowsProvider);
    final allEntries = ref.watch(fiscalYearLedgerEntriesProvider);
    final expensesMap = ref.watch(expenseProvider);
    final payrollRecords = ref.watch(payrollProvider).records;

    final openingBalance = passbookRows.isNotEmpty
        ? passbookRows.first.openingBalance
        : 0.0;
    final closingBalance = passbookRows.isNotEmpty
        ? passbookRows.last.closingBalance
        : openingBalance;
    final totalDeposits = passbookRows.fold<double>(
      0.0,
      (sum, r) => sum + r.depositTotal,
    );
    final totalWithdrawals = passbookRows.fold<double>(
      0.0,
      (sum, r) => sum + r.withdrawalTotal,
    );

    if (!_initialized && passbookRows.isNotEmpty) {
      _initialized = true;
      _actualBankController.text = closingBalance.round().toString();
    }

    final parsedActual = double.tryParse(
      _actualBankController.text.replaceAll(',', '').trim(),
    );
    final diff = parsedActual != null ? (parsedActual - closingBalance) : null;
    final isMatched = diff != null && diff.abs() < 1.0;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.accounting,
        title: '12ヶ月通帳ビュー（閲覧専用）',
        actions: [
          IconButton(
            tooltip: '最新データ再読込',
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.flightOrange,
            ),
            onPressed: _refreshLedgerData,
          ),
        ],
      ),
      body: SohoResponsiveContainer(
        maxWidth: 840.0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            FiscalPeriodSelector(
              palette: palette,
              fiscalYear: fiscalYear,
              fiscalEndMonth: fiscalEndMonth,
              startMonthIndex: 0,
              endMonthIndex: 11,
              showMonthRangeBar: false,
              onFiscalYearChanged: (nextYear) {
                setState(() {
                  _initialized = false;
                  _expandedMonthKeys.clear();
                });
                ref.read(selectedAccountingFiscalYearProvider.notifier).state =
                    nextYear;
              },
              onRangeChanged: (_, _) {},
            ),
            const SizedBox(height: 12),

            // 1. 共通KPIサマリー 2×2（SohoSummaryMetricCard 統一版）
            Row(
              children: [
                Expanded(
                  child: SohoSummaryMetricCard(
                    palette: palette,
                    label: '期首 普通預金残高',
                    value: CurrencyFormatter.format(openingBalance),
                    valueColor: palette.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SohoSummaryMetricCard(
                    palette: palette,
                    label: '期末 推算普通預金残高',
                    value: CurrencyFormatter.format(closingBalance),
                    isHighlighted: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SohoSummaryMetricCard(
                    palette: palette,
                    label: '年間 入金合計（借方）',
                    value: '+${CurrencyFormatter.format(totalDeposits)}',
                    valueColor: AppColors.successGreen,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SohoSummaryMetricCard(
                    palette: palette,
                    label: '年間 出金合計（貸方）',
                    value: '-${CurrencyFormatter.format(totalWithdrawals)}',
                    valueColor: palette.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. 実口座残高 照合チェックカード（閲覧専用・DB更新なし）
            _buildReconciliationCard(
              palette: palette,
              diff: diff,
              isMatched: isMatched,
            ),
            const SizedBox(height: 14),

            // 3. 12ヶ月通帳推移 ＆ 月別入出金・給与合算経費内訳リスト
            ...passbookRows.map(
              (row) => _buildMonthPassbookCard(
                palette: palette,
                row: row,
                allEntries: allEntries,
                expensesMap: expensesMap,
                payrollRecords: payrollRecords,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReconciliationCard({
    required AppThemePalette palette,
    required double? diff,
    required bool isMatched,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isMatched
              ? AppColors.successGreen.withValues(alpha: 0.6)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.fact_check_outlined,
                size: 17,
                color: AppColors.flightOrange,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '実口座残高 照合チェック（閲覧専用・データ更新なし）',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (diff == null)
                SohoStatusBadge(
                  label: '未照合',
                  color: palette.textSecondary,
                  isOutlined: true,
                )
              else if (isMatched)
                const SohoStatusBadge(
                  label: '通帳残高 OK',
                  color: AppColors.successGreen,
                )
              else
                const SohoStatusBadge(
                  label: '差額あり',
                  color: AppColors.flightOrange,
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _actualBankController,
            keyboardType: TextInputType.number,
            style: TextStyle(
              color: palette.textPrimary,
              fontFamily: 'monospace',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              labelText: '実際の銀行口座残高を入力して照合（円）',
              labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
              prefixText: '¥ ',
              isDense: true,
              filled: true,
              fillColor: palette.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: palette.border),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (diff != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '推算普通預金残高との差額',
                  style: TextStyle(color: palette.textSecondary, fontSize: 11),
                ),
                Text(
                  '${diff >= 0 ? "+" : ""}${CurrencyFormatter.format(diff)}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isMatched
                        ? AppColors.successGreen
                        : AppColors.flightOrange,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMonthPassbookCard({
    required AppThemePalette palette,
    required MonthlyPassbookRow row,
    required List<LedgerEntry> allEntries,
    required Map<String, ExpenseRecord> expensesMap,
    required List<PayrollRecord> payrollRecords,
  }) {
    final ymKey = '${row.year}-${row.month.toString().padLeft(2, '0')}';
    final isExpanded = _expandedMonthKeys.contains(ymKey);

    // 当月の「普通預金」入出金仕訳を抽出
    final bankEntries = allEntries.where((e) {
      if (e.date.year != row.year || e.date.month != row.month) return false;
      return e.debitAccount == '普通預金' || e.creditAccount == '普通預金';
    }).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isExpanded
              ? AppColors.flightOrange.withValues(alpha: 0.7)
              : palette.border,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedMonthKeys.remove(ymKey);
                } else {
                  _expandedMonthKeys.add(ymKey);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '${row.year}年${row.month.toString().padLeft(2, '0')}月',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (bankEntries.isNotEmpty)
                        SohoTagBadge(
                          label: '取引 ${bankEntries.length}件',
                          color: palette.textSecondary,
                        ),
                      const Spacer(),
                      Text(
                        '月末残高 ',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textSecondary,
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(row.closingBalance),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.flightOrange,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        isExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                        color: palette.textSecondary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '月初: ${CurrencyFormatter.format(row.openingBalance)}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        '入金 +${CurrencyFormatter.format(row.depositTotal)}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: row.depositTotal > 0
                              ? AppColors.successGreen
                              : palette.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '出金 -${CurrencyFormatter.format(row.withdrawalTotal)}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: row.withdrawalTotal > 0
                              ? palette.textPrimary
                              : palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // アコーディオン展開時：当月の普通預金入出金明細 ＋ 給与合算立替経費の内訳
          if (isExpanded) ...[
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: bankEntries.isEmpty
                  ? Text(
                      'この月の普通預金入出金はありません。',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: bankEntries.map((entry) {
                        final isDeposit = entry.debitAccount == '普通預金';
                        final amount = isDeposit
                            ? entry.debitAmount
                            : entry.creditAmount;
                        final counterAcc = isDeposit
                            ? entry.creditAccount
                            : entry.debitAccount;

                        // 給与合算精算仕訳（id が '-reimburse' で終わる）の場合は紐づけ経費を解決
                        final linkedExpenses = _resolveLinkedPayrollExpenses(
                          entry: entry,
                          expensesMap: expensesMap,
                          payrollRecords: payrollRecords,
                        );

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    DateFormat('MM/dd').format(entry.date),
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '[$counterAcc] ${entry.description}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${isDeposit ? "+" : "-"}${CurrencyFormatter.format(amount)}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: isDeposit
                                          ? AppColors.successGreen
                                          : palette.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              // 給与合算された立替経費の明細内訳（インデント表示）
                              if (linkedExpenses.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Container(
                                  margin: const EdgeInsets.only(left: 16),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: palette.background.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.flightOrange.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '└ 給与合算精算された立替経費の内訳（${linkedExpenses.length}件）',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.flightOrange,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...linkedExpenses.map((exp) {
                                        final vendorPrefix =
                                            exp.vendor.trim().isNotEmpty
                                            ? '${exp.vendor} / '
                                            : '';
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            top: 3,
                                          ),
                                          child: Row(
                                            children: [
                                              Text(
                                                DateFormat('MM/dd')
                                                    .format(exp.date),
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10.5,
                                                  color: palette.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  '$vendorPrefix${exp.title}（${exp.category} / ${exp.displayCode}）',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: palette.textPrimary,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                CurrencyFormatter.format(
                                                  exp.amount,
                                                ),
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: palette.textPrimary,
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
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  /// 給与の立替経費精算仕訳（${payrollId}-reimburse）から元の立替経費明細を解決
  List _resolveLinkedPayrollExpenses({
    required LedgerEntry entry,
    required Map<String, ExpenseRecord> expensesMap,
    required List payrollRecords,
  }) {
    if (entry.sourceModule != 'payroll' || !entry.id.endsWith('-reimburse')) {
      return const [];
    }
    final payrollId = entry.id.substring(
      0,
      entry.id.length - '-reimburse'.length,
    );
    final payroll = payrollRecords.where((p) => p.id == payrollId).firstOrNull;
    final settledIdSet = payroll?.settledExpenseIds.toSet() ?? const {};
    final matched = expensesMap.values.where((e) {
      if (e.isDeleted) return false;
      if (settledIdSet.isNotEmpty && settledIdSet.contains(e.id)) return true;
      return e.linkedSalaryId == payrollId;
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    return matched;
  }
}
