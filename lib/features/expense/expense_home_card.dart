import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'expense_detail_page.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'expense_edit_sheet.dart';
import '../../core/models/base_record.dart';
import 'receipt_batch_import_sheet.dart';

/// 📸 経費管理 コックピットホームカード (ExpenseHomeCard - spec_expense-v6.md 準拠)
class ExpenseHomeCard extends ConsumerWidget {
  const ExpenseHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenseMap = ref.watch(expenseProvider);
    final settingsState = ref.watch(settingsProvider);
    final effectiveUserId = ref.watch(effectiveTargetUserIdProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    // 描画完了後に定額固定費の自動起票 ＆ 支払日到来分の自動消込を実行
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

    // RBAC適用済みの対象レコード抽出（member時は自分のデータのみ）
    final visibleAll = expenseMap.values.where(
      (e) =>
          !e.isDeleted &&
          (effectiveUserId == null || e.userId == effectiveUserId),
    );

    // 今月の有効な経費明細リスト抽出
    final monthlyExpenses = visibleAll.where((e) {
      return e.date.year == currentYear && e.date.month == currentMonth;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    // 今月の確定経費合計額
    final totalAmount = monthlyExpenses.fold(0.0, (sum, e) => sum + e.amount);

    // 未精算立替経費件数 (1人法人モード時)
    final unsettledCount = isCorporate
        ? visibleAll
              .where(
                (e) =>
                    e.isReimbursable &&
                    e.settlementStatus == SettlementStatus.unsettled,
              )
              .length
        : 0;

    // T番号不備件数 (空欄以外の形式エラー)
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

    return CockpitModuleCard(
      title: '経費管理',
      summaryLabel: '今月の経費',
      mainSummary: '¥${NumberFormat('#,###').format(totalAmount)}',
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.flightOrange.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.receipt_long_rounded,
          color: AppColors.flightOrange,
          size: 18,
        ),
      ),
      hasPendingTask: hasPendingTask,
      isCriticalAlert: hasCriticalExpense, // 支払期日超過は赤、承認待ち・精算待ちはオレンジ
      pendingTaskMessage: hasPendingTask
          ? '未精算の個人立替分 ($unsettledCount件) または インボイス番号不備 ($invalidInvoiceCount件) が存在します。'
          : null,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (context) => const ExpenseDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. バッジサマリー表示行
          Row(
            children: [
              if (isCorporate) ...[
                _buildBadgeTile(
                  palette: palette,
                  label: '未精算立替',
                  countText: '$unsettledCount 件',
                  isWarning: unsettledCount > 0,
                  icon: Icons.account_balance_wallet_rounded,
                ),
                const SizedBox(width: 8),
              ],
              _buildBadgeTile(
                palette: palette,
                label: 'T番号不備',
                countText: '$invalidInvoiceCount 件',
                isWarning: invalidInvoiceCount > 0,
                icon: Icons.warning_amber_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. 直近経費明細プレビューリスト (最大3件)
          Text(
            '直近の経費登録明細 (今月):',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11,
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
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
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
                          ? AppColors.flightOrange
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
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                rec.title,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 12,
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
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.warningOrange.withValues(
                                  alpha: 0.2,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                '要精算',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: AppColors.warningOrange,
                                ),
                              ),
                            ),
                          Text(
                            '¥${NumberFormat('#,###').format(rec.amount)}',
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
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
      alwaysActions: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.flightOrange,
              side: const BorderSide(color: AppColors.flightOrange, width: 1.4),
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
            label: const Text(
              '証憑一括取込',
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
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
            label: const Text(
              '手入力登録',
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBadgeTile({
    required AppThemePalette palette,
    required String label,
    required String countText,
    required bool isWarning,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isWarning
              ? AppColors.flightOrange.withValues(alpha: 0.12)
              : palette.background.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isWarning ? AppColors.flightOrange : palette.border,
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
                  color: isWarning
                      ? AppColors.flightOrange
                      : palette.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: isWarning
                        ? AppColors.flightOrange
                        : palette.textSecondary,
                    fontSize: 11,
                    fontFamily: 'Monospace',
                  ),
                ),
              ],
            ),
            Text(
              countText,
              style: TextStyle(
                color: isWarning ? AppColors.flightOrange : palette.textPrimary,
                fontSize: 12,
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
