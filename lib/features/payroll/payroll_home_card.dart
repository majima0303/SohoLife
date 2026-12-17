import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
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
    final appSettings = ref.watch(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final payrollState = ref.watch(payrollProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    final now = DateTime.now();
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // 当月の月次給与明細（未生成時は null）＆ 当月の賞与明細一覧
    final currentRecord = payrollState.findRecord(
      appSettings.userId,
      currentMonthKey,
    );
    final currentBonusRecords = payrollState.findBonusRecords(
      appSettings.userId,
      currentMonthKey,
    );

    // 表示用の月次差引手取額・支払予定日・ステータス
    final double monthlyNetPay;
    final DateTime displayPayDate;
    final PayrollStatus displayStatus;

    if (currentRecord != null) {
      monthlyNetPay = currentRecord.netPay;
      displayPayDate = currentRecord.scheduledPayDate;
      displayStatus = currentRecord.payrollStatus;
    } else {
      final master = payrollState.getMasterOrDefault(
        appSettings.userId,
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

    // 未完了タスク判定（7営業日前リマインド到来 / 支払日到来未確定 / 承認待ち立替経費あり）
    final canEdit =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;

    // 管理者・経理担当者のみ：全有効メンバーの支給予定日超過（未支給）レコードを抽出（月次・賞与共通）
    final today = DateTime(now.year, now.month, now.day);
    final activeUserIds =
        appSettings.members
            .where((m) => m.isActive)
            .map((m) => m.userId)
            .toSet()
          ..add(appSettings.userId);

    final overdueRecords = canEdit
        ? payrollState.records.where((r) {
            if (r.isDeleted) return false;
            if (!activeUserIds.contains(r.userId)) return false;
            if (r.payrollStatus == PayrollStatus.paid) return false;
            final payDay = DateTime(
              r.scheduledPayDate.year,
              r.scheduledPayDate.month,
              r.scheduledPayDate.day,
            );
            return today.isAfter(payDay);
          }).toList()
        : <PayrollRecord>[];

    // 7営業日前リマインド判定（管理者・経理担当者のみ）
    final remindTime = PayrollCalculator.calculateExpenseRemindDateTime(
      displayPayDate,
    );
    final isPastRemind =
        canEdit &&
        displayStatus == PayrollStatus.planned &&
        !now.isBefore(remindTime);

    int pendingExpenseCount = 0;
    if (appSettings.isModuleEnabled(ModuleType.expense) && canEdit) {
      final expenses = ref.watch(expenseProvider);
      pendingExpenseCount = expenses.values
          .where(
            (e) =>
                !e.isDeleted &&
                e.linkedSalaryId != null &&
                e.linkedSalaryId!.isNotEmpty &&
                e.status == ApprovalStatus.pending,
          )
          .length;
    }

    final hasPendingTask =
        overdueRecords.isNotEmpty || isPastRemind || pendingExpenseCount > 0;

    String? pendingMessage;
    if (overdueRecords.isNotEmpty) {
      pendingMessage =
          '支給予定日を超過している未支給の給与・賞与が ${overdueRecords.length}件 あります。支払完了登録を行ってください。';
    } else if (pendingExpenseCount > 0) {
      pendingMessage = '承認待ちの立替経費精算（$pendingExpenseCount件）があります。';
    } else if (isPastRemind) {
      pendingMessage = '今月の給与確定・振込手続の期限が近づいています。';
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
        child: Icon(
          Icons.account_balance_wallet_rounded,
          color: palette.primary,
          size: 18,
        ),
      ),
      hasPendingTask: hasPendingTask,
      isCriticalAlert: overdueRecords.isNotEmpty,
      pendingTaskMessage: pendingMessage,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(
            builder: (context) => PayrollDetailPage(
              fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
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
                                appSettings.userId,
                                appSettings.tenantId,
                              )
                              .defaultBaseSalary +
                          payrollState
                              .getMasterOrDefault(
                                appSettings.userId,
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
              if (canEdit) {
                final rec = await ref
                    .read(payrollProvider.notifier)
                    .ensureRecordForMonth(
                      targetUserId: appSettings.userId,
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
                    ),
                  ),
                );
              }
            },
            icon: Icon(
              canEdit ? Icons.edit_note_rounded : Icons.receipt_rounded,
              size: 19,
            ),
            label: Text(
              canEdit ? '今月の給与入力・確定' : '今月の給与明細を見る',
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
