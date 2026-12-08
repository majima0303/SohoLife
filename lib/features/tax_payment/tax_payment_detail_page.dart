import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_edit_sheet.dart';
import 'tax_payment_model.dart';
import 'tax_payment_provider.dart';

/// 🏛️ 納税・申告スケジュール詳細画面（1カラム / 2ペイン自動切替対応）
class TaxPaymentDetailPage extends ConsumerStatefulWidget {
  const TaxPaymentDetailPage({super.key});

  @override
  ConsumerState<TaxPaymentDetailPage> createState() =>
      _TaxPaymentDetailPageState();
}

class _TaxPaymentDetailPageState extends ConsumerState<TaxPaymentDetailPage> {
  String? _selectedRecordId;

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
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final records = ref.watch(currentYearTaxRecordsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final isYearClosed = accSettings.isFiscalYearClosed(fiscalYear);
    final nf = NumberFormat('#,###');
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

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

    TaxPaymentRecord? selectedRecord;
    if (records.isNotEmpty) {
      if (_selectedRecordId != null) {
        selectedRecord = records
            .where((r) => r.id == _selectedRecordId)
            .firstOrNull;
      }
      selectedRecord ??= records.first;
    }

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      fiscalYear: fiscalYear,
      endMonth: endMonth,
      isYearClosed: isYearClosed,
      records: records,
      totalEstimated: totalEstimated,
      totalPaid: totalPaid,
      totalUnpaid: totalUnpaid,
      nf: nf,
      isTwoPane: isTwoPane,
      selectedRecordId: selectedRecord?.id,
    );
    final detailPane = _buildDetailPane(
      context: context,
      palette: palette,
      record: selectedRecord,
      isYearClosed: isYearClosed,
      nf: nf,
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
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 380.0,
        maxDetailWidth: 720.0,
        masterPane: masterPane,
        detailPane: detailPane,
      ),
    );
  }

  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required int fiscalYear,
    required int endMonth,
    required bool isYearClosed,
    required List<TaxPaymentRecord> records,
    required double totalEstimated,
    required double totalPaid,
    required double totalUnpaid,
    required NumberFormat nf,
    required bool isTwoPane,
    required String? selectedRecordId,
  }) {
    return Column(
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
              setState(() => _selectedRecordId = null);
              ref.read(selectedTaxFiscalYearProvider.notifier).state = nextYear;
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
        Divider(height: 1, color: palette.border),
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
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final r = records[index];
                    return _buildTaxRecordTile(
                      context: context,
                      palette: palette,
                      record: r,
                      nf: nf,
                      isYearClosed: isYearClosed,
                      isTwoPane: isTwoPane,
                      isSelected: isTwoPane && selectedRecordId == r.id,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTaxRecordTile({
    required BuildContext context,
    required AppThemePalette palette,
    required TaxPaymentRecord record,
    required NumberFormat nf,
    required bool isYearClosed,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final r = record;
    final statusColor = r.isPaid
        ? AppColors.successGreen
        : (r.isTaxConfirmed ? AppColors.flightOrange : AppColors.infoBlue);
    final statusLabel = r.isPaid
        ? '納付完了'
        : (r.isTaxConfirmed ? '税額確定済' : '仮試算中');

    final amountStr = r.isTaxConfirmed
        ? '¥${nf.format(r.actualTaxAmount.round())}'
        : '試算 ¥${nf.format(r.estimatedTaxAmount.round())}';

    final dueStr = '期限 ${DateFormat('yyyy/MM/dd').format(r.dueDate)}';
    final paidSubtitle = (r.isPaid && r.paidDate != null)
        ? '納付日 ${DateFormat('yyyy/MM/dd').format(r.paidDate!)}'
        : r.targetPeriod;
    return SohoAdaptiveRecordTile(
      palette: palette,
      dateLabel: dueStr,
      displayCode: r.displayCode,
      subtitle: paidSubtitle,
      title: r.taxCategory.label,
      amountText: amountStr,
      isSelected: isSelected,
      isDimmed: !r.isApplicable,
      statusBadge: SohoStatusBadge(
        label: statusLabel,
        color: statusColor,
        isOutlined: !r.isPaid && !r.isTaxConfirmed,
      ),
      tags: [
        if (!r.isApplicable)
          SohoTagBadge(label: '対象外', color: palette.textSecondary),
      ],
      bottomWidget: Row(
        children: [
          Icon(
            r.isApplicable
                ? Icons.check_circle_outline_rounded
                : Icons.block_rounded,
            size: 14,
            color: r.isApplicable
                ? AppColors.flightOrange
                : palette.textSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              r.isApplicable ? '申告・納付対象（有効）' : '申告対象外（スキップ）',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ),
          CupertinoSwitch(
            value: r.isApplicable,
            activeTrackColor: AppColors.flightOrange,
            onChanged: isYearClosed
                ? null
                : (val) async {
                    await ref
                        .read(taxPaymentProvider.notifier)
                        .toggleApplicable(r.id, val);
                  },
          ),
        ],
      ),
      onTap: () {
        if (isTwoPane) {
          setState(() => _selectedRecordId = r.id);
        } else if (r.isApplicable && !isYearClosed) {
          showTaxPaymentEditSheet(context, r);
        }
      },
    );
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required TaxPaymentRecord? record,
    required bool isYearClosed,
    required NumberFormat nf,
  }) {
    if (record == null) {
      return Center(
        child: Text(
          '左の一覧から税目スケジュールを選択してください',
          style: TextStyle(color: palette.textSecondary, fontSize: 13),
        ),
      );
    }

    final r = record;
    final statusColor = r.isPaid
        ? AppColors.successGreen
        : (r.isTaxConfirmed ? AppColors.flightOrange : AppColors.infoBlue);
    final statusLabel = r.isPaid
        ? '納付完了'
        : (r.isTaxConfirmed ? '税額確定済' : '仮試算中');
    final displayAmount = r.isTaxConfirmed
        ? r.actualTaxAmount
        : r.estimatedTaxAmount;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SohoTagBadge(label: r.displayCode, color: AppColors.flightOrange),
              const SizedBox(width: 8),
              SohoStatusBadge(
                label: statusLabel,
                color: statusColor,
                isOutlined: !r.isPaid && !r.isTaxConfirmed,
              ),
              const Spacer(),
              if (r.isApplicable && !isYearClosed)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => showTaxPaymentEditSheet(context, r),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text(
                    '税額確定・納付登録',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            r.taxCategory.label,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '対象課税期間: ${r.targetPeriod}',
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 18),

          // 金額・期限ハイライトカード
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.isTaxConfirmed ? '確定納付税額' : '自動試算見込額（未確定）',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  '¥${nf.format(displayAmount.round())}',
                  style: TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: r.isPaid
                        ? AppColors.successGreen
                        : AppColors.flightOrange,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                _buildDetailRow(
                  palette,
                  '法定納期限',
                  DateFormat('yyyy年MM月dd日 (E)', 'ja_JP').format(r.dueDate),
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  '仮試算ベース額',
                  '¥${nf.format(r.estimatedTaxAmount.round())}',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  '確定申告税額',
                  r.isTaxConfirmed
                      ? '¥${nf.format(r.actualTaxAmount.round())}'
                      : '未確定',
                ),
                if (r.isPaid && r.paidDate != null) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    '実際の納付完了日',
                    DateFormat('yyyy年MM月dd日').format(r.paidDate!),
                    valueColor: AppColors.successGreen,
                  ),
                ],
              ],
            ),
          ),
          if (r.memo != null && r.memo!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'メモ・納付方法控え',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    r.memo!,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (!r.isApplicable) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                '※この税目は現在「対象外（スキップ）」に設定されています。年間合計・未納付残高の集計からは除外されます。',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    AppThemePalette palette,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? palette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
      ],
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
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
