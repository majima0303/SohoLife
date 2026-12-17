// ==========================================
// FILE: lib/features/expense/expense_card.dart (1/4)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'expense_detail_page.dart';
import 'expense_edit_sheet.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'receipt_batch_import_sheet.dart';

/// 📸 経費管理 コックピットホームカード (ExpenseHomeCard)
class ExpenseHomeCard extends ConsumerWidget {
  const ExpenseHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenseMap = ref.watch(expenseProvider);
    final settingsState = ref.watch(settingsProvider);
    final effectiveUserId = ref.watch(effectiveTargetUserIdProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.of(
      context,
      settingsState.themeMode,
      colorTheme: settingsState.colorTheme,
    );
    final typo = SohoTypography(
      palette: palette,
      scale: settingsState.fontScale,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(expenseSettingsProvider.notifier)
          .rollInFixedCosts(
            isCorporateMode: isCorporate,
            currentUserId: settingsState.userId,
          );
    });

    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;

    final visibleAll = expenseMap.values.where(
      (e) =>
          !e.isDeleted &&
          (effectiveUserId == null || e.userId == effectiveUserId),
    );

    final monthlyExpenses = visibleAll.where((e) {
      return e.date.year == currentYear && e.date.month == currentMonth;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final totalAmount = monthlyExpenses.fold(0.0, (sum, e) => sum + e.amount);

    final unsettledCount = isCorporate
        ? visibleAll
              .where(
                (e) =>
                    e.isReimbursable &&
                    e.settlementStatus == SettlementStatus.unsettled,
              )
              .length
        : 0;

    final invalidInvoiceCount = visibleAll
        .where((e) => !e.isValidInvoiceNumber)
        .length;

    final hasPendingTask = unsettledCount > 0 || invalidInvoiceCount > 0;
    final today = DateTime(now.year, now.month, now.day);
    final hasCriticalExpense = visibleAll.any((e) {
      if (e.settlementStatus == SettlementStatus.settled) return false;
      final due = e.settlementDate;
      if (due == null) return false;
      final dueDay = DateTime(due.year, due.month, due.day);
      return today.isAfter(dueDay);
    });

    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return CockpitModuleCard(
      title: '経費管理',
      summaryLabel: '今月の経費',
      mainSummary: '¥${NumberFormat('#,###').format(totalAmount)}',
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.receipt_long_rounded,
          color: palette.primary,
          size: 18,
        ),
      ),
      hasPendingTask: hasPendingTask,
      isCriticalAlert: hasCriticalExpense,
      pendingTaskMessage: hasPendingTask
          ? '未精算の個人立替分 ($unsettledCount件) または インボイス番号不備 ($invalidInvoiceCount件) が存在します。'
          : null,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (context) => const ExpenseDetailPage()),
        );
      },
      // ==========================================
      // FILE: lib/features/expense/expense_card.dart (2/4)
      // ==========================================
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isCorporate) ...[
                _buildBadgeTile(
                  palette: palette,
                  typo: typo,
                  label: '未精算立替',
                  countText: '$unsettledCount 件',
                  isWarning: unsettledCount > 0,
                  icon: Icons.account_balance_wallet_rounded,
                ),
                const SizedBox(width: 8),
              ],
              _buildBadgeTile(
                palette: palette,
                typo: typo,
                label: 'T番号不備',
                countText: '$invalidInvoiceCount 件',
                isWarning: invalidInvoiceCount > 0,
                icon: Icons.warning_amber_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '直近の経費登録明細 (今月):',
            style: typo.caption.copyWith(
              color: palette.textSecondary,
              fontFamily: 'Monospace',
            ),
          ),
          const SizedBox(height: 6),
          if (monthlyExpenses.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.background.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                '今月の経費登録データはまだありません。',
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
                textAlign: TextAlign.center,
              ),
            )
          else
            ...monthlyExpenses.take(3).map((rec) {
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => ExpenseQuickSheet(initialRecord: rec),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: !rec.isValidInvoiceNumber
                          ? palette.warning
                          : palette.border,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.primaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                rec.category,
                                style: typo.caption.copyWith(
                                  color: palette.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                rec.title,
                                style: typo.bodySmall.copyWith(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          if (isCorporate &&
                              rec.isReimbursable &&
                              rec.settlementStatus ==
                                  SettlementStatus.unsettled)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.warning.withValues(
                                  alpha: bgAlpha,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '要精算',
                                style: typo.caption.copyWith(
                                  color: palette.warning,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          Text(
                            '¥${NumberFormat('#,###').format(rec.amount)}',
                            style: typo.bodyMedium.copyWith(
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                              color: palette.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
      // ==========================================
      // FILE: lib/features/expense/expense_card.dart (3/4)
      // ==========================================
      alwaysActions: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.primary,
              side: BorderSide(color: palette.primary, width: 1.4),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const ReceiptBatchImportSheet(),
              );
            },
            icon: const Icon(Icons.document_scanner_rounded, size: 18),
            label: Text(
              '証憑一括取込',
              style: typo.bodyMedium.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: palette.primary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              elevation: 2,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const ExpenseQuickSheet(),
              );
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              '手入力登録',
              style: typo.bodyMedium.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: palette.onPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/expense/expense_card.dart (4/4)
  // ==========================================
  Widget _buildBadgeTile({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String label,
    required String countText,
    required bool isWarning,
    required IconData icon,
  }) {
    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isWarning
              ? palette.warning.withValues(alpha: bgAlpha)
              : palette.background.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isWarning ? palette.warning : palette.border,
            width: isWarning ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: isWarning ? palette.warning : palette.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: typo.caption.copyWith(
                    color: isWarning ? palette.warning : palette.textSecondary,
                    fontFamily: 'Monospace',
                  ),
                ),
              ],
            ),
            Text(
              countText,
              style: typo.bodySmall.copyWith(
                color: isWarning ? palette.warning : palette.textPrimary,
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
