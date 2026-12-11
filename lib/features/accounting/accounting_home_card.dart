import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'accounting_detail_page.dart';
import 'accounting_provider.dart';
import 'annual_ledger_sheet.dart';

/// 📒 会計・決算 コックピットホームカード UI (AccountingHomeCard)
class AccountingHomeCard extends ConsumerWidget {
  const AccountingHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appThemeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, appThemeMode);

    final statements = ref.watch(fiscalYearFinancialStatementsProvider);
    final isTaxExcluded = ref.watch(effectiveIsTaxExcludedProvider);
    final isTaxable = ref.watch(effectiveIsTaxableBusinessProvider);
    final isCorporate = ref.watch(isCorporateBusinessModeProvider);
    final discrepancy = ref.watch(bankBalanceDiscrepancyProvider);
    final pendingTask = ref.watch(accountingPendingTaskProvider);

    final formattedNetIncome = CurrencyFormatter.format(statements.netIncome);
    final taxModeLabel = isTaxExcluded
        ? '税抜経理'
        : (isTaxable ? '税込経理(課税)' : '税込経理(免税)');

    final isBalanceOk = discrepancy != null && discrepancy.abs() < 1.0;

    return CockpitModuleCard(
      title: '会計・決算',
      summaryLabel: '今期累計損益',
      mainSummary: formattedNetIncome,
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.flightOrange.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.account_balance_rounded,
          color: AppColors.flightOrange,
          size: 18,
        ),
      ),
      hasPendingTask: pendingTask.hasTask,
      pendingTaskMessage: pendingTask.message,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(
            builder: (context) => const AccountingDetailPage(),
          ),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 適用経理方式 ＆ 通帳残高一致バッジ行
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _buildBadge(palette, taxModeLabel, AppColors.flightOrange),
              if (discrepancy == null)
                _buildBadge(palette, '実残高未照合', palette.textSecondary)
              else if (isBalanceOk)
                _buildBadge(palette, '通帳残高 OK', AppColors.successGreen)
              else
                _buildBadge(
                  palette,
                  '残高差額: ${CurrencyFormatter.format(discrepancy)}',
                  AppColors.flightOrange,
                ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. 簡易 PL サマリーボックス
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border, width: 0.8),
            ),
            child: Column(
              children: [
                _buildPlRow(
                  palette,
                  '当期売上高',
                  CurrencyFormatter.format(statements.totalSales),
                ),
                const SizedBox(height: 4),
                _buildPlRow(
                  palette,
                  '当期経費高',
                  CurrencyFormatter.format(-statements.totalExpenses),
                ),
                const SizedBox(height: 4),
                _buildPlRow(
                  palette,
                  isCorporate ? '役員報酬・給与高' : '給料手当高',
                  CurrencyFormatter.format(-statements.totalPayroll),
                ),
                const Divider(height: 12),
                _buildPlRow(
                  palette,
                  '当期純利益',
                  formattedNetIncome,
                  isBold: true,
                  valueColor: statements.netIncome >= 0
                      ? AppColors.successGreen
                      : Colors.redAccent,
                ),
              ],
            ),
          ),
        ],
      ),
      alwaysActions: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textPrimary,
              side: BorderSide(color: palette.border),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (context) => const AnnualLedgerSheet(),
                ),
              );
            },
            icon: const Icon(
              Icons.menu_book_rounded,
              size: 18,
              color: AppColors.flightOrange,
            ),
            label: const Text(
              '通帳ビュー・元帳確認',
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(AppThemePalette palette, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildPlRow(
    AppThemePalette palette,
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isBold ? palette.textPrimary : palette.textSecondary,
            fontSize: 11,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? palette.textPrimary,
            fontSize: isBold ? 12 : 11,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }
}
