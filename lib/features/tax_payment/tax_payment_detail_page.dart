import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_edit_sheet.dart';
import 'tax_payment_model.dart';
import 'tax_payment_provider.dart';

/// 🏛️ 納税・申告スケジュール詳細画面
class TaxPaymentDetailPage extends ConsumerStatefulWidget {
  const TaxPaymentDetailPage({super.key});

  @override
  ConsumerState<TaxPaymentDetailPage> createState() =>
      _TaxPaymentDetailPageState();
}

class _TaxPaymentDetailPageState extends ConsumerState<TaxPaymentDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fiscalYear = ref.read(selectedTaxFiscalYearProvider);
      ref.read(taxPaymentProvider.notifier).syncYearSchedules(fiscalYear);
    });
  }

  @override
  Widget build(BuildContext context) {
    final fiscalYear = ref.watch(selectedTaxFiscalYearProvider);
    final appSettings = ref.watch(settingsProvider);
    final endMonth = appSettings.effectiveFiscalEndMonth;
    final palette = AppThemePalette.fromMode(appSettings.themeMode);
    final records = ref.watch(currentYearTaxRecordsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final isYearClosed = accSettings.isFiscalYearClosed(fiscalYear);
    final nf = NumberFormat('#,###');

    final applicableRecords = records.where((r) => r.isApplicable).toList();
    final totalEstimated = applicableRecords.fold(
      0.0,
      (s, r) =>
          s + (r.isTaxConfirmed ? r.actualTaxAmount : r.estimatedTaxAmount),
    );
    final totalPaid = applicableRecords
        .where((r) => r.isPaid)
        .fold(0.0, (s, r) => s + r.actualTaxAmount);
    final totalUnpaid = applicableRecords
        .where((r) => !r.isPaid)
        .fold(
          0.0,
          (s, r) =>
              s + (r.isTaxConfirmed ? r.actualTaxAmount : r.estimatedTaxAmount),
        );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.taxPayment,
        title: '納税・申告スケジュール',
        actions: [
          IconButton(
            tooltip: '最新試算額と再同期',
            icon: const Icon(Icons.sync_rounded, color: AppColors.flightOrange),
            onPressed: () async {
              await ref
                  .read(taxPaymentProvider.notifier)
                  .syncYearSchedules(fiscalYear);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('最新の会計・給与データから試算額を再同期しました')),
                );
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: FiscalPeriodSelector(
              palette: palette,
              fiscalYear: fiscalYear,
              fiscalEndMonth: endMonth,
              startMonthIndex: 0,
              endMonthIndex: 11,
              showMonthRangeBar: false,
              onFiscalYearChanged: (nextYear) async {
                ref.read(selectedTaxFiscalYearProvider.notifier).state =
                    nextYear;
                await ref
                    .read(taxPaymentProvider.notifier)
                    .syncYearSchedules(nextYear);
              },
              onRangeChanged: (_, _) {},
            ),
          ),
          if (isYearClosed)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: SohoLockBanner(message: 'この事業年度は決算確定・ロック済のため編集できません。'),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                _SummaryChip(
                  palette: palette,
                  label: '年間見込/確定合計',
                  value: '¥${nf.format(totalEstimated.round())}',
                  color: palette.textPrimary,
                ),
                const SizedBox(width: 8),
                _SummaryChip(
                  palette: palette,
                  label: '納付完了済',
                  value: '¥${nf.format(totalPaid.round())}',
                  color: AppColors.successGreen,
                ),
                const SizedBox(width: 8),
                _SummaryChip(
                  palette: palette,
                  label: '未納付残高',
                  value: '¥${nf.format(totalUnpaid.round())}',
                  color: AppColors.flightOrange,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$fiscalYear年度の納税スケジュールが未生成です',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.flightOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                          ),
                          onPressed: () async {
                            await ref
                                .read(taxPaymentProvider.notifier)
                                .syncYearSchedules(fiscalYear);
                          },
                          icon: const Icon(Icons.auto_fix_high_rounded),
                          label: Text(
                            '$fiscalYear年度のスケジュールを自動生成',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: records.length,
                    itemBuilder: (context, index) {
                      final r = records[index];
                      return _TaxRecordCard(
                        palette: palette,
                        record: r,
                        isYearClosed: isYearClosed,
                        onToggleApplicable: (val) async {
                          await ref
                              .read(taxPaymentProvider.notifier)
                              .toggleApplicable(r.id, val);
                        },
                        onTapEdit: () => showTaxPaymentEditSheet(context, r),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final AppThemePalette palette;
  final String label;
  final String value;
  final Color color;

  const _SummaryChip({
    required this.palette,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 10, color: palette.textSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaxRecordCard extends StatelessWidget {
  final AppThemePalette palette;
  final TaxPaymentRecord record;
  final bool isYearClosed;
  final ValueChanged<bool> onToggleApplicable;
  final VoidCallback onTapEdit;

  const _TaxRecordCard({
    required this.palette,
    required this.record,
    required this.isYearClosed,
    required this.onToggleApplicable,
    required this.onTapEdit,
  });

  @override
  Widget build(BuildContext context) {
    final r = record;
    final nf = NumberFormat('#,###');
    final isDisabled = !r.isApplicable;

    return Opacity(
      opacity: isDisabled ? 0.52 : 1.0,
      child: Card(
        color: palette.card,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: r.isPaid
                ? AppColors.successGreen.withValues(alpha: 0.6)
                : palette.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: (isDisabled || isYearClosed) ? null : onTapEdit,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (r.isPaid
                                    ? AppColors.successGreen
                                    : AppColors.flightOrange)
                                .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        r.isPaid
                            ? '納付完了'
                            : (r.isTaxConfirmed ? '税額確定済' : '仮試算中'),
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: r.isPaid
                              ? AppColors.successGreen
                              : AppColors.flightOrange,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      r.displayCode,
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '対象',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    CupertinoSwitch(
                      value: r.isApplicable,
                      activeTrackColor: AppColors.flightOrange,
                      onChanged: isYearClosed ? null : onToggleApplicable,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${r.taxCategory.label} — ${r.targetPeriod}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      '期限: ${DateFormat('yyyy/MM/dd').format(r.dueDate)}',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                    if (r.isPaid && r.paidDate != null) ...[
                      const SizedBox(width: 10),
                      Text(
                        '納付日: ${DateFormat('yyyy/MM/dd').format(r.paidDate!)}',
                        style: const TextStyle(
                          fontFamily: 'Monospace',
                          fontSize: 11,
                          color: AppColors.successGreen,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      r.isTaxConfirmed
                          ? '¥${nf.format(r.actualTaxAmount.round())}'
                          : '試算 ¥${nf.format(r.estimatedTaxAmount.round())}',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: r.isPaid
                            ? AppColors.successGreen
                            : (r.isTaxConfirmed
                                  ? AppColors.flightOrange
                                  : palette.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
