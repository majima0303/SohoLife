import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../../core/widgets/soho_responsive_widgets.dart' hide SohoStatusBadge;
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_detail_page.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与・賞与管理 コックピットホームカード (`PayrollHomeCard` - spec_payroll-v7.md 準拠)
class PayrollHomeCard extends ConsumerWidget {
  const PayrollHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final payrollState = ref.watch(payrollProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // ④ 個人基準の当月給与・賞与明細（常にログイン本人）
    final myUserId = appSettings.userId;
    final currentRecord = payrollState.findRecord(myUserId, currentMonthKey);
    final currentBonusRecords = payrollState.findBonusRecords(
      myUserId,
      currentMonthKey,
    );

    final double monthlyNetPay;
    final DateTime displayPayDate;
    final PayrollStatus displayStatus;

    if (currentRecord != null) {
      monthlyNetPay = currentRecord.netPay;
      displayPayDate = currentRecord.scheduledPayDate;
      displayStatus = currentRecord.payrollStatus;
    } else {
      final master = payrollState.getMasterOrDefault(
        myUserId,
        appSettings.tenantId,
      );
      final gross = master.defaultBaseSalary + master.defaultAllowances;
      final tax = payrollState.settings.useAutoIncomeTax
          ? PayrollCalculator.calculateWithholdingIncomeTax(
              monthKey: currentMonthKey,
              grossPay: gross,
              socialInsuranceTotal: master.totalSocialInsurance,
              dependentsCount: appSettings.dependentsCount,
            )
          : master.defaultIncomeTax;
      monthlyNetPay =
          gross -
          master.totalSocialInsurance -
          tax -
          master.getResidentTaxForYearMonth(currentMonthKey);

      displayPayDate = PayrollCalculator.calculateScheduledPayDate(
        monthKey: currentMonthKey,
        settings: payrollState.settings,
      );
      displayStatus = PayrollStatus.planned;
    }

    final double currentBonusNetSum = currentBonusRecords.fold<double>(
      0.0,
      (sum, b) => sum + b.netPay,
    );
    final double displayNetPay = monthlyNetPay + currentBonusNetSum;

    // 権限・マルチユーザー判定
    final canManagePayroll =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    final activeMembers = appSettings.activeMembers;
    final activeUserIds = activeMembers.map((m) => m.userId).toSet()
      ..add(myUserId);
    final isTeamOps = canManagePayroll && activeUserIds.length >= 2;

    // ③ 個人向けアラート（自分の支給超過のみ）
    final myOverdueRecords = payrollState.records.where((r) {
      if (r.isDeleted || r.userId != myUserId) return false;
      if (r.payrollStatus == PayrollStatus.paid) return false;
      final payDay = DateTime(
        r.scheduledPayDate.year,
        r.scheduledPayDate.month,
        r.scheduledPayDate.day,
      );
      return today.isAfter(payDay);
    }).toList();

    final remindTime = PayrollCalculator.calculateExpenseRemindDateTime(
      displayPayDate,
    );
    final isPastRemind =
        canManagePayroll &&
        displayStatus == PayrollStatus.planned &&
        !now.isBefore(remindTime);

    int pendingExpenseCount = 0;
    if (appSettings.isModuleEnabled(ModuleType.expense) && canManagePayroll) {
      final expenses = ref.watch(expenseProvider);
      pendingExpenseCount = expenses.values
          .where(
            (e) =>
                !e.isDeleted &&
                activeUserIds.contains(e.userId) &&
                e.linkedSalaryId != null &&
                e.linkedSalaryId!.isNotEmpty &&
                e.status == ApprovalStatus.pending,
          )
          .length;
    }

    // ① 管理者アラート ＆ ② チーム進捗バー（2名以上の管理者・経理時）
    String? managerAlertMessage;
    bool isManagerCriticalAlert = false;
    String? teamProgressSummary;
    VoidCallback? onTeamProgressTap;

    // ③ 個人アラート
    bool hasPendingTask = false;
    bool isCriticalAlert = false;
    String? pendingMessage;

    if (isTeamOps) {
      final teamOverdueRecords = payrollState.records.where((r) {
        if (r.isDeleted) return false;
        if (!activeUserIds.contains(r.userId)) return false;
        if (r.payrollStatus == PayrollStatus.paid) return false;
        final payDay = DateTime(
          r.scheduledPayDate.year,
          r.scheduledPayDate.month,
          r.scheduledPayDate.day,
        );
        return today.isAfter(payDay);
      }).toList();

      if (teamOverdueRecords.isNotEmpty) {
        managerAlertMessage =
            '支給予定日を超過している未支給の給与・賞与が ${teamOverdueRecords.length}件 あります。';
        isManagerCriticalAlert = true;
      } else if (pendingExpenseCount > 0) {
        managerAlertMessage = '給与精算に紐づいた承認待ち立替経費（$pendingExpenseCount件）があります。';
      } else if (isPastRemind) {
        managerAlertMessage = '今月のチーム給与確定・振込手続の期限が近づいています。';
      }

      // ② チーム進捗サマリー
      int paidMemberCount = 0;
      double teamMonthlyNetSum = 0.0;
      for (final uid in activeUserIds) {
        final mRec = payrollState.findRecord(uid, currentMonthKey);
        final mBonuses = payrollState.findBonusRecords(uid, currentMonthKey);
        if (mRec != null && mRec.payrollStatus == PayrollStatus.paid) {
          paidMemberCount++;
        }
        teamMonthlyNetSum +=
            (mRec?.netPay ?? 0.0) +
            mBonuses.fold<double>(0.0, (s, b) => s + b.netPay);
      }
      teamProgressSummary =
          '今月支給完了 $paidMemberCount/${activeUserIds.length}名・確定支給計 ${CurrencyFormatter.format(teamMonthlyNetSum)}';
      onTeamProgressTap = () {
        Navigator.push(
          context,
          CupertinoPageRoute(
            builder: (context) => PayrollDetailPage(
              fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
              initialTeamMode: true,
            ),
          ),
        );
      };

      // ③ 個人アラート（本人の未支給超過のみ）
      if (myOverdueRecords.isNotEmpty) {
        hasPendingTask = true;
        isCriticalAlert = true;
        pendingMessage =
            'ご自身の支給予定日を超過した未支給明細（${myOverdueRecords.length}件）があります。';
      }
    } else {
      // 1名法人 or 一般メンバー
      hasPendingTask =
          myOverdueRecords.isNotEmpty ||
          isPastRemind ||
          pendingExpenseCount > 0;
      isCriticalAlert = myOverdueRecords.isNotEmpty;
      if (myOverdueRecords.isNotEmpty) {
        pendingMessage =
            '支給予定日を超過している未支給の給与・賞与が ${myOverdueRecords.length}件 あります。支払完了登録を行ってください。';
      } else if (pendingExpenseCount > 0) {
        pendingMessage = '承認待ちの立替経費精算（$pendingExpenseCount件）があります。';
      } else if (isPastRemind) {
        pendingMessage = '今月の給与確定・振込手続の期限が近づいています。';
      }
    }
    return CockpitModuleCard(
      title: '給与・報酬',
      summaryLabel: currentBonusRecords.isNotEmpty ? '今月支給計(賞与含)' : '今月支給額',
      mainSummary: CurrencyFormatter.format(displayNetPay),
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(ModuleType.payroll.icon, color: palette.primary, size: 18),
      ),
      managerAlertMessage: managerAlertMessage,
      isManagerCriticalAlert: isManagerCriticalAlert,
      teamProgressSummary: teamProgressSummary,
      onTeamProgressTap: onTeamProgressTap,
      hasPendingTask: hasPendingTask,
      isCriticalAlert: isCriticalAlert,
      pendingTaskMessage: pendingMessage,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(
            builder: (context) => PayrollDetailPage(
              fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
              initialTeamMode: false,
            ),
          ),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.event_available_rounded,
                    size: 14,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '支給予定日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(displayPayDate)}',
                    style: typo.bodySmall.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
              _buildStatusBadge(displayStatus, palette),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '課税総支給額（月次）',
                  amount:
                      currentRecord?.grossPay ??
                      (payrollState
                              .getMasterOrDefault(
                                myUserId,
                                appSettings.tenantId,
                              )
                              .defaultBaseSalary +
                          payrollState
                              .getMasterOrDefault(
                                myUserId,
                                appSettings.tenantId,
                              )
                              .defaultAllowances),
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '社保・税金控除計',
                  amount: -(currentRecord?.totalDeductions ?? 0),
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '立替経費精算（非課税）',
                  amount: currentRecord?.reimbursedExpenseTotal ?? 0,
                  showPlusSign: true,
                ),
                if (currentRecord != null &&
                    currentRecord.yearEndTaxAdjustment != 0)
                  SohoKeyValueRow(
                    palette: palette,
                    label: '年末調整還付/徴収',
                    amount: currentRecord.yearEndTaxAdjustment,
                    showPlusSign: true,
                  ),
                if (currentBonusRecords.isNotEmpty) ...[
                  Divider(color: palette.border, height: 12),
                  ...currentBonusRecords.map(
                    (b) => SohoKeyValueRow(
                      palette: palette,
                      label: '【賞与】${b.effectiveTitle}（手取）',
                      amount: b.netPay,
                      showPlusSign: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      alwaysActions: [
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
            onPressed: () async {
              if (canManagePayroll) {
                final rec = await ref
                    .read(payrollProvider.notifier)
                    .ensureRecordForMonth(
                      targetUserId: myUserId,
                      monthKey: currentMonthKey,
                    );
                if (context.mounted) {
                  showSohoAdaptiveSheet(
                    context: context,
                    palette: palette,
                    isWide: true,
                    builder: (_) => PayrollEditSheet(
                      recordId: rec.id,
                      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
                    ),
                  );
                }
              } else {
                Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (_) => PayrollDetailPage(
                      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
                      initialTeamMode: false,
                    ),
                  ),
                );
              }
            },
            icon: Icon(
              canManagePayroll
                  ? Icons.edit_note_rounded
                  : Icons.receipt_rounded,
              size: 19,
            ),
            label: Text(
              canManagePayroll ? '今月の給与入力・確定' : '今月の給与明細を見る',
              style: typo.bodyMedium.copyWith(
                color: palette.onPrimary,
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(PayrollStatus status, AppThemePalette palette) {
    final Color color;
    switch (status) {
      case PayrollStatus.paid:
        color = palette.success;
      case PayrollStatus.reserved:
        color = palette.warning;
      case PayrollStatus.planned:
        color = palette.textSecondary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: palette.isLight ? 0.14 : 0.22),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
