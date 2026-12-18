// ==========================================
// FILE: lib/features/year_end_tax/year_end_tax_home_card.dart (1/3)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../payroll/payroll_provider.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_detail_page.dart';
import 'year_end_tax_edit_sheet.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_provider.dart';

/// 📑 年末調整 コックピットホームカード (`YearEndTaxHomeCard`)
class YearEndTaxHomeCard extends ConsumerWidget {
  const YearEndTaxHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }
    final state = ref.watch(yearEndTaxProvider);
    final payrollState = ref.watch(payrollProvider);

    final year = state.selectedYear;
    final myUserId = appSettings.userId;
    final record = state.records
        .where(
          (r) =>
              !r.isDeleted &&
              r.yearKey == year.toString() &&
              r.userId == myUserId,
        )
        .firstOrNull;

    final decPayroll = payrollState.findRecord(myUserId, '$year-12');

    final decPayDate =
        decPayroll?.scheduledPayDate ??
        BusinessDayHelper.adjustBackward(DateTime(year, 12, 25));
    final cutoffDate = BusinessDayHelper.subtractBusinessDays(decPayDate, 5);
    final daysRemaining = cutoffDate.difference(DateTime.now()).inDays;

    final status = record?.workflowStatus ?? YearEndTaxStatus.draft;
    final isCompleted = status == YearEndTaxStatus.completed;
    final adj = record?.adjustmentAmount ?? 0.0;
    final isRefund = adj >= 0;
    final formattedAdj =
        '${isRefund ? "+" : ""}${CurrencyFormatter.format(adj)}';

    final canApprove = appSettings.canApproveAndManagePayroll;
    final isMultiTeam =
        appSettings.canSwitchTargetUser &&
        appSettings.activeMembers.length >= 2;
    final activeIds = appSettings.activeMembers.map((m) => m.userId).toSet();

    final teamRecords = isMultiTeam
        ? state.records
              .where(
                (r) =>
                    !r.isDeleted &&
                    r.yearKey == year.toString() &&
                    activeIds.contains(r.userId),
              )
              .toList()
        : const <YearEndTaxRecord>[];

    final pendingApprovalCount = canApprove
        ? teamRecords
              .where(
                (r) => r.workflowStatus == YearEndTaxStatus.pendingApproval,
              )
              .length
        : 0;
    final teamCompletedCount = teamRecords
        .where((r) => r.workflowStatus == YearEndTaxStatus.completed)
        .length;

    // ③ 個人向けアラート（自分の年調が未完了で締切14日以内、または差戻し中）
    final isRejected = status == YearEndTaxStatus.rejected;
    final hasPersonalTask = (!isCompleted && daysRemaining <= 14) || isRejected;
    final String? personalAlertMsg = hasPersonalTask
        ? (isRejected
              ? 'あなたの年末調整が差し戻されました。内容を確認して再提出してください。'
              : (daysRemaining >= 0
                    ? '12月給与還流の最終締切（${cutoffDate.month}/${cutoffDate.day}）まであと $daysRemaining日です。'
                    : '12月給与の締切を超過しました（承認時は翌年1月給与の源泉徴収還付へ反映されます）。'))
        : null;

    // ① 管理者・担当者向けアラート
    final String? managerAlertMsg = pendingApprovalCount > 0
        ? '承認待ちの年末調整が $pendingApprovalCount件あります。'
        : null;

    final bgAlpha = palette.isLight ? 0.14 : 0.22;
    // ==========================================
    // FILE: lib/features/year_end_tax/year_end_tax_home_card.dart (2/3)
    // ==========================================
    return CockpitModuleCard(
      title: '年末調整',
      summaryLabel: isMultiTeam ? '$year年分 年末調整（自分）' : '$year年分 年末調整',
      mainSummary: formattedAdj,
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isCompleted
              ? palette.success.withValues(alpha: bgAlpha)
              : palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.fact_check_outlined,
          color: isCompleted ? palette.success : palette.primary,
          size: 18,
        ),
      ),
      // ① 管理者・担当者向けアラート
      managerAlertMessage: managerAlertMsg,
      isManagerCriticalAlert: false,
      // ② チーム進捗画面へ
      teamProgressSummary: isMultiTeam
          ? 'チーム進捗: 完了 $teamCompletedCount/${appSettings.activeMembers.length}名'
          : null,
      onTeamProgressTap: isMultiTeam
          ? () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (_) =>
                      const YearEndTaxDetailPage(initialTeamMode: true),
                ),
              );
            }
          : null,
      // ③ 個人向けアラート
      hasPendingTask: hasPersonalTask,
      isCriticalAlert: !isCompleted && (daysRemaining < 0 || isRejected),
      pendingTaskMessage: personalAlertMsg,
      // ④ 詳細画面へ
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (_) => const YearEndTaxDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isCompleted
                      ? '反映先: ${record?.targetMonth.label ?? ""}'
                      : '12月給与還流締切: ${cutoffDate.month}/${cutoffDate.day}（5営業日前）',
                  style: typo.bodySmall.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Monospace',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildStatusBadge(status, palette, typo),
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
                  label: '年間支払総額（本社＋前職）',
                  amount: record?.combinedGrossIncome ?? 0,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '所得控除額の合計',
                  amount: record?.totalIncomeDeductions ?? 0,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '年調年税額（復興税込）',
                  amount: record?.calculatedAnnualTax ?? 0,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '既源泉徴収税額合計',
                  amount: record?.combinedWithheldTax ?? 0,
                ),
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
            onPressed: () {
              if (!isCompleted && record != null) {
                showSohoAdaptiveSheet<void>(
                  context: context,
                  palette: palette,
                  isWide: true,
                  builder: (_) => YearEndTaxEditSheet(record: record),
                );
              } else {
                Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (_) => const YearEndTaxDetailPage(),
                  ),
                );
              }
            },
            icon: Icon(
              isCompleted
                  ? Icons.picture_as_pdf_rounded
                  : Icons.edit_note_rounded,
              size: 19,
            ),
            label: Text(
              isCompleted ? '源泉徴収票・源泉徴収簿を確認' : '控除申告・証明書を入力',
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

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_home_card.dart (3/3)
  // ==========================================
  Widget _buildStatusBadge(
    YearEndTaxStatus status,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    final Color color;
    switch (status) {
      case YearEndTaxStatus.completed:
        color = palette.success;
      case YearEndTaxStatus.pendingApproval:
        color = palette.warning;
      case YearEndTaxStatus.rejected:
        color = palette.critical;
      case YearEndTaxStatus.draft:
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
        style: typo.caption.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
