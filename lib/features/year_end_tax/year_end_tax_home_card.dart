import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_responsive_widgets.dart' hide SohoStatusBadge;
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
    final appSettings = ref.watch(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final state = ref.watch(yearEndTaxProvider);
    final payrollState = ref.watch(payrollProvider);

    final year = state.selectedYear;
    // ホームカードは常に「現在ログイン中のユーザー自身」のレコードを表示する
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
    final pendingApprovalCount = canApprove
        ? state.records
              .where(
                (r) =>
                    !r.isDeleted &&
                    r.yearKey == year.toString() &&
                    r.userId != myUserId &&
                    r.workflowStatus == YearEndTaxStatus.pendingApproval,
              )
              .length
        : 0;

    final hasPendingTask =
        (!isCompleted && daysRemaining <= 14) || pendingApprovalCount > 0;

    return CockpitModuleCard(
      title: '年末調整',
      summaryLabel: '$year年分 年末調整',

      mainSummary: formattedAdj,
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: (isCompleted ? AppColors.successGreen : AppColors.flightOrange)
              .withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.fact_check_outlined,
          color: isCompleted ? AppColors.successGreen : AppColors.flightOrange,
          size: 18,
        ),
      ),
      hasPendingTask: hasPendingTask,
      pendingTaskMessage: hasPendingTask
          ? (pendingApprovalCount > 0
                ? '従業員の年末調整（$pendingApprovalCount件）が承認待ちです。'
                : (daysRemaining >= 0
                      ? '12月給与還流の最終締切（${cutoffDate.month}/${cutoffDate.day}）まであと $daysRemaining日です。'
                      : '12月給与の締切を超過しました（承認時は翌年1月給与の源泉徴収還付へ反映されます）。'))
          : null,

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
              Text(
                isCompleted
                    ? '反映先: ${record?.targetMonth.label ?? ""}'
                    : '12月給与還流締切: ${cutoffDate.month}/${cutoffDate.day}（5営業日前）',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
              _buildStatusBadge(status, palette),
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
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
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
              style: const TextStyle(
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

  Widget _buildStatusBadge(YearEndTaxStatus status, AppThemePalette palette) {
    switch (status) {
      case YearEndTaxStatus.completed:
        return SohoStatusBadge.success(status.label);
      case YearEndTaxStatus.pendingApproval:
        return SohoStatusBadge.warning(status.label);
      case YearEndTaxStatus.rejected:
        return SohoStatusBadge.warning(status.label);
      case YearEndTaxStatus.draft:
        return SohoStatusBadge.neutral(status.label, palette);
    }
  }
}
