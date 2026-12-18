// ==========================================
// FILE: lib/features/expense/expense_home_card.dart (1/4)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'expense_batch_import_sheet.dart';
import 'expense_detail_page.dart';
import 'expense_edit_sheet.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// 📸 経費管理 コックピットホームカード (ExpenseHomeCard - 個人/チーム分離対応)
class ExpenseHomeCard extends ConsumerWidget {
  const ExpenseHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenseMap = ref.watch(expenseProvider);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final myUserId = appSettings.userId;
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(expenseSettingsProvider.notifier)
          .rollInFixedCosts(
            isCorporateMode: isCorporate,
            currentUserId: myUserId,
          );
    });

    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;
    final today = DateTime(now.year, now.month, now.day);

    // 個人モード基準（ログイン本人の経費明細のみ）
    final myExpensesAll = expenseMap.values
        .where((e) => !e.isDeleted && e.userId == myUserId)
        .toList();

    final myMonthlyExpenses = myExpensesAll.where((e) {
      return e.date.year == currentYear && e.date.month == currentMonth;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final myTotalAmount = myMonthlyExpenses.fold(
      0.0,
      (sum, e) => sum + e.amount,
    );

    final myUnsettledCount = isCorporate
        ? myExpensesAll
              .where(
                (e) =>
                    e.isReimbursable &&
                    e.settlementStatus == SettlementStatus.unsettled,
              )
              .length
        : 0;

    final myRejectedCount = isCorporate
        ? myExpensesAll.where((e) => e.status == ApprovalStatus.rejected).length
        : 0;

    final myInvalidInvoiceCount = myExpensesAll
        .where((e) => !e.isValidInvoiceNumber)
        .length;

    final hasPersonalAlert =
        myUnsettledCount > 0 ||
        myRejectedCount > 0 ||
        myInvalidInvoiceCount > 0;

    final hasPersonalCritical =
        myRejectedCount > 0 ||
        myExpensesAll.any((e) {
          if (e.settlementStatus == SettlementStatus.settled) return false;
          final due = e.settlementDate;
          if (due == null) return false;
          final dueDay = DateTime(due.year, due.month, due.day);
          return today.isAfter(dueDay);
        });

    String? personalAlertMsg;
    if (hasPersonalAlert) {
      final parts = <String>[];
      if (myRejectedCount > 0) parts.add('差戻し $myRejectedCount件');
      if (myUnsettledCount > 0) parts.add('未精算立替 $myUnsettledCount件');
      if (myInvalidInvoiceCount > 0) parts.add('T番号不備 $myInvalidInvoiceCount件');
      personalAlertMsg = '自分の経費に ${parts.join(' / ')} があります。';
    }

    // ==========================================
    // FILE: lib/features/expense/expense_home_card.dart (2/4)
    // ==========================================
    // ①・② 管理者・担当者向けチーム集計（法人かつ2名以上運用時）
    final isMultiTeam =
        isCorporate &&
        appSettings.canSwitchTargetUser &&
        appSettings.activeMembers.length >= 2;
    final activeIds = appSettings.activeMembers.map((m) => m.userId).toSet();

    int teamPendingApprovalCount = 0;
    int teamUnsettledCount = 0;
    double teamUnsettledAmount = 0.0;
    bool teamHasOverdue = false;

    if (isMultiTeam) {
      for (final e in expenseMap.values) {
        if (e.isDeleted || !activeIds.contains(e.userId)) continue;
        if (e.status == ApprovalStatus.pending) {
          teamPendingApprovalCount++;
        }
        if (e.isReimbursable &&
            e.settlementStatus == SettlementStatus.unsettled) {
          teamUnsettledCount++;
          teamUnsettledAmount += e.amount;
          final due = e.settlementDate;
          if (due != null) {
            final dueDay = DateTime(due.year, due.month, due.day);
            if (today.isAfter(dueDay)) {
              teamHasOverdue = true;
            }
          }
        }
      }
    }

    String? managerAlertMsg;
    if (isMultiTeam && (teamPendingApprovalCount > 0 || teamHasOverdue)) {
      if (teamPendingApprovalCount > 0 && teamHasOverdue) {
        managerAlertMsg =
            '承認待ちの立替経費 $teamPendingApprovalCount件 と支払期限超過の未精算明細があります。';
      } else if (teamPendingApprovalCount > 0) {
        managerAlertMsg = '承認待ちの立替経費申請が $teamPendingApprovalCount件 あります。';
      } else {
        managerAlertMsg = 'チーム内に支払期限を超過した未精算立替経費があります。';
      }
    }

    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return CockpitModuleCard(
      title: '経費管理',
      summaryLabel: isMultiTeam ? '今月の経費（自分）' : '今月の経費',
      mainSummary: '¥${NumberFormat('#,###').format(myTotalAmount)}',
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(ModuleType.expense.icon, color: palette.primary, size: 18),
      ),
      // ① 管理者・担当者向けアラート
      managerAlertMessage: managerAlertMsg,
      isManagerCriticalAlert: teamHasOverdue,
      // ② チーム進捗画面へ
      teamProgressSummary: isMultiTeam
          ? 'チーム未精算立替: $teamUnsettledCount件（¥${NumberFormat('#,###').format(teamUnsettledAmount)}）'
          : null,
      onTeamProgressTap: isMultiTeam
          ? () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (context) =>
                      const ExpenseDetailPage(initialTeamMode: true),
                ),
              );
            }
          : null,
      // ③ 個人向けアラート
      hasPendingTask: hasPersonalAlert,
      isCriticalAlert: hasPersonalCritical,
      pendingTaskMessage: personalAlertMsg,
      // ④ 詳細画面へ（個人モード）
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (context) => const ExpenseDetailPage()),
        );
      },
      // ==========================================
      // FILE: lib/features/expense/expense_home_card.dart (3/4)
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
                  countText: '$myUnsettledCount 件',
                  isWarning: myUnsettledCount > 0,
                  icon: Icons.account_balance_wallet_rounded,
                ),
                const SizedBox(width: 8),
              ],
              _buildBadgeTile(
                palette: palette,
                typo: typo,
                label: 'T番号不備',
                countText: '$myInvalidInvoiceCount 件',
                isWarning: myInvalidInvoiceCount > 0,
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
          if (myMonthlyExpenses.isEmpty)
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
            ...myMonthlyExpenses.take(3).map((rec) {
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => ExpenseEditSheet(initialRecord: rec),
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
      // FILE: lib/features/expense/expense_home_card.dart (4/4)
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
                builder: (context) => const ExpenseBatchImportSheet(),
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
                builder: (context) => const ExpenseEditSheet(),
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
