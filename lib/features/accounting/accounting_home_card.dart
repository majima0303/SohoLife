// ==========================================
// FILE: lib/features/accounting/accounting_card.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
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
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);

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
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.account_balance_rounded,
          color: palette.primary,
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

      // ==========================================
      // FILE: lib/features/accounting/accounting_card.dart (2/2)
      // ==========================================
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _buildBadge(palette, typo, taxModeLabel, palette.primary),
              if (discrepancy == null)
                _buildBadge(palette, typo, '実残高未照合', palette.textSecondary)
              else if (isBalanceOk)
                _buildBadge(palette, typo, '通帳残高 OK', palette.success)
              else
                _buildBadge(
                  palette,
                  typo,
                  '残高差額: ${CurrencyFormatter.format(discrepancy)}',
                  palette.warning,
                ),
            ],
          ),
          const SizedBox(height: 10),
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
                  typo,
                  '当期売上高',
                  CurrencyFormatter.format(statements.totalSales),
                ),
                const SizedBox(height: 4),
                _buildPlRow(
                  palette,
                  typo,
                  '当期経費高',
                  CurrencyFormatter.format(-statements.totalExpenses),
                ),
                const SizedBox(height: 4),
                _buildPlRow(
                  palette,
                  typo,
                  isCorporate ? '役員報酬・給与高' : '給料手当高',
                  CurrencyFormatter.format(-statements.totalPayroll),
                ),
                const Divider(height: 12),
                _buildPlRow(
                  palette,
                  typo,
                  '当期純利益',
                  formattedNetIncome,
                  isBold: true,
                  valueColor: statements.netIncome >= 0
                      ? palette.success
                      : palette.critical,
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
            icon: Icon(
              Icons.menu_book_rounded,
              size: 18,
              color: palette.primary,
            ),
            label: Text(
              '通帳ビュー・元帳確認',
              style: typo.bodySmall.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    Color color,
  ) {
    final bgAlpha = palette.isLight ? 0.14 : 0.22;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Text(
        label,
        style: typo.caption.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPlRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    final style = isBold ? typo.bodyMedium : typo.bodySmall;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: style.copyWith(
            color: isBold ? palette.textPrimary : palette.textSecondary,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: style.copyWith(
            color: valueColor ?? palette.textPrimary,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }
}
