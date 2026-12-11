import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../expense/expense_provider.dart';
import '../payroll/payroll_provider.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_provider.dart';
import 'accounting_provider.dart';

/// 📊 閲覧専用 12ヶ月通帳ビュー ＆ 実残高一致検証画面 (AnnualLedgerSheet)
class AnnualLedgerSheet extends ConsumerStatefulWidget {
  const AnnualLedgerSheet({super.key});

  @override
  ConsumerState<AnnualLedgerSheet> createState() => _AnnualLedgerSheetState();
}

class _AnnualLedgerSheetState extends ConsumerState<AnnualLedgerSheet> {
  final TextEditingController _actualBankController = TextEditingController();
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
    final palette = AppThemePalette.fromMode(
      ref.watch(settingsProvider.select((s) => s.themeMode)),
    );
    final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
    final fiscalEndMonth = ref.watch(
      settingsProvider.select((s) => s.effectiveFiscalEndMonth),
    );
    final accSettings = ref.watch(accountingSettingsProvider);
    final opening = accSettings.getOpeningBalanceForYear(fiscalYear);
    final passbookRows = ref.watch(fiscalYearPassbookRowsProvider);
    final statements = ref.watch(fiscalYearFinancialStatementsProvider);
    final discrepancy = ref.watch(bankBalanceDiscrepancyProvider);

    if (!_initialized) {
      _initialized = true;
      if (accSettings.lastRecordedActualBankBalance != null) {
        _actualBankController.text = accSettings.lastRecordedActualBankBalance!
            .round()
            .toString();
      }
    }

    final bookEndingBank = statements.bsAssets['普通預金'] ?? 0.0;
    final isBalanceOk = discrepancy != null && discrepancy.abs() < 1.0;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: const SohoGlassAppBar(
        moduleType: ModuleType.accounting,
        title: '通帳ビュー（12ヶ月資金繰り）',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. 閲覧専用バナー
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.visibility_outlined,
                  size: 16,
                  color: AppColors.flightOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '閲覧専用通帳ビュー：各業務モジュール・特例仕訳から普通預金の月次推移を自動集計しています。',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. 対象年度セレクター（期間範囲バーは非表示：常に12ヶ月表示）
          FiscalPeriodSelector(
            palette: palette,
            fiscalYear: fiscalYear,
            fiscalEndMonth: fiscalEndMonth,
            startMonthIndex: 0,
            endMonthIndex: 11,
            showMonthRangeBar: false,
            onFiscalYearChanged: (newYear) {
              ref.read(selectedAccountingFiscalYearProvider.notifier).state =
                  newYear;
            },
            onRangeChanged: (_, _) {},
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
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

              return Column(
                children: [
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
                          value:
                              '-${CurrencyFormatter.format(totalWithdrawals)}',
                          valueColor: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // 3. 実口座残高照合 ＆ 差額検証カード
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: discrepancy == null
                    ? palette.border
                    : (isBalanceOk
                          ? AppColors.successGreen
                          : AppColors.flightOrange),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '🏦 実銀行口座残高の照合',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (discrepancy != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (isBalanceOk
                                      ? AppColors.successGreen
                                      : AppColors.flightOrange)
                                  .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isBalanceOk
                              ? '残高一致 OK'
                              : '差額: ${CurrencyFormatter.format(discrepancy)}',
                          style: TextStyle(
                            color: isBalanceOk
                                ? AppColors.successGreen
                                : AppColors.flightOrange,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '帳簿上の普通預金期末残高',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      CurrencyFormatter.format(bookEndingBank),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _actualBankController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '現在の実口座残高 (円)',
                          hintText: '通帳・ネットバンキング残高を入力',
                          isDense: true,
                          filled: true,
                          fillColor: palette.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        final txt = _actualBankController.text.trim();
                        final val = txt.isEmpty ? null : double.tryParse(txt);
                        await ref
                            .read(accountingSettingsProvider.notifier)
                            .updateActualBankBalance(val);
                      },
                      child: const Text('照合', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 4. 12ヶ月通帳推移テーブルヘッダー
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '📅 $fiscalYear年度 12ヶ月普通預金推移表',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '期首: ${CurrencyFormatter.format(opening.bankOpeningBalance)}',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 5. 月次通帳カードリスト（12ヶ月分）
          ...passbookRows.map((row) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${row.year}年 ${row.month.toString().padLeft(2, '0')}月',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      Text(
                        '月末残高: ${CurrencyFormatter.format(row.closingBalance)}',
                        style: TextStyle(
                          color: row.closingBalance >= 0
                              ? AppColors.flightOrange
                              : Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMiniCell(
                          palette,
                          '月初繰越',
                          CurrencyFormatter.format(row.openingBalance),
                          palette.textSecondary,
                        ),
                      ),
                      Expanded(
                        child: _buildMiniCell(
                          palette,
                          '入金(+)',
                          CurrencyFormatter.format(row.depositTotal),
                          AppColors.successGreen,
                        ),
                      ),
                      Expanded(
                        child: _buildMiniCell(
                          palette,
                          '出金(-)',
                          CurrencyFormatter.format(row.withdrawalTotal),
                          palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMiniCell(
    AppThemePalette palette,
    String label,
    String value,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
