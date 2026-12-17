// ==========================================
// FILE: lib/features/tax_payment/tax_payment_detail_page.dart (1/4)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_model.dart';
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
  TaxPaymentType? _selectedTypeFilter; // null = すべて

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fiscalYear = ref.read(selectedTaxFiscalYearProvider);
      ref.read(taxPaymentProvider.notifier).syncYearSchedules(fiscalYear);
    });
  }

  int _calcRemainingBusinessDays(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    if (!due.isAfter(today)) return 0;

    int count = 0;
    var cursor = today.add(const Duration(days: 1));
    while (!cursor.isAfter(due)) {
      if (BusinessDayHelper.isBusinessDay(cursor)) {
        count++;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final fiscalYear = ref.watch(selectedTaxFiscalYearProvider);
    final appSettings = ref.watch(settingsProvider);
    final endMonth = appSettings.effectiveFiscalEndMonth;
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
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

    final visibleRecords = _selectedTypeFilter == null
        ? records
        : records.where((r) => r.paymentType == _selectedTypeFilter).toList();

    TaxPaymentRecord? selectedRecord;
    if (_selectedRecordId != null) {
      selectedRecord = visibleRecords
          .where((r) => r.id == _selectedRecordId)
          .firstOrNull;
    }

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      typo: typo,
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
      typo: typo,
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
            icon: Icon(Icons.sync_rounded, color: palette.primary),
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

  // ==========================================
  // FILE: lib/features/tax_payment/tax_payment_detail_page.dart (2/4)
  // ==========================================
  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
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
    final taxRule = ref.watch(settingsProvider).getNotificationRule('5001');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final alertRecords = records.where((r) {
      if (!r.isApplicable || r.isPaid) return false;
      final dueDay = DateTime(r.dueDate.year, r.dueDate.month, r.dueDate.day);
      final alertStart = BusinessDayHelper.subtractBusinessDays(
        dueDay,
        taxRule.daysBefore,
      );
      return !today.isBefore(alertStart);
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final groupOrder = <TaxPaymentType>[
      TaxPaymentType.interim,
      TaxPaymentType.finalReturn,
      TaxPaymentType.periodic,
    ];
    final activeGroups = _selectedTypeFilter == null
        ? groupOrder
        : <TaxPaymentType>[_selectedTypeFilter!];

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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SohoLockBanner(
              palette: palette,
              message: 'この事業年度は決算確定・ロック済のため編集できません。',
            ),
          ),
        if (alertRecords.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.primary.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '要対応・納付期限アラート（${alertRecords.length}件）',
                        style: typo.caption.copyWith(
                          fontWeight: FontWeight.bold,
                          color: palette.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...alertRecords.map((ar) {
                    final dueDay = DateTime(
                      ar.dueDate.year,
                      ar.dueDate.month,
                      ar.dueDate.day,
                    );
                    final isOverdue = dueDay.isBefore(today);
                    final remDays = _calcRemainingBusinessDays(ar.dueDate);
                    final limitTag = isOverdue
                        ? '期限超過'
                        : (remDays == 0 ? '本日期限' : 'あと$remDays営業日');
                    return InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (isTwoPane) {
                          setState(() => _selectedRecordId = ar.id);
                        }
                        if (!isYearClosed) {
                          showTaxPaymentEditSheet(context, ar);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${ar.taxCategory.label}（${ar.targetPeriod}）',
                                style: typo.caption.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              limitTag,
                              style: typo.caption.copyWith(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                color: isOverdue
                                    ? palette.critical
                                    : palette.primary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: palette.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: '年間見込/確定合計',
                  value: '¥${nf.format(totalEstimated.round())}',
                  valueColor: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: '納付完了済',
                  value: '¥${nf.format(totalPaid.round())}',
                  valueColor: palette.success,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: '未納付残高',
                  value: '¥${nf.format(totalUnpaid.round())}',
                  valueColor: palette.primary,
                ),
              ),
            ],
          ),
        ),
        if (records.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Row(
              children: [
                _buildFilterChip(palette, typo, label: 'すべて', type: null),
                const SizedBox(width: 6),
                _buildFilterChip(
                  palette,
                  typo,
                  label: '中間・予定',
                  type: TaxPaymentType.interim,
                ),
                const SizedBox(width: 6),
                _buildFilterChip(
                  palette,
                  typo,
                  label: '期末確定',
                  type: TaxPaymentType.finalReturn,
                ),
                const SizedBox(width: 6),
                _buildFilterChip(
                  palette,
                  typo,
                  label: '定期納付',
                  type: TaxPaymentType.periodic,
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
                        style: typo.bodyMedium.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: palette.onPrimary,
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
                          style: typo.bodyMedium.copyWith(
                            color: palette.onPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final groupType in activeGroups) ...[
                      ..._buildGroupSection(
                        context: context,
                        palette: palette,
                        typo: typo,
                        groupType: groupType,
                        allRecords: records,
                        nf: nf,
                        isYearClosed: isYearClosed,
                        isTwoPane: isTwoPane,
                        selectedRecordId: selectedRecordId,
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/tax_payment/tax_payment_detail_page.dart (3/4)
  // ==========================================
  Widget _buildFilterChip(
    AppThemePalette palette,
    SohoTypography typo, {
    required String label,
    required TaxPaymentType? type,
  }) {
    final isSelected = _selectedTypeFilter == type;
    return ChoiceChip(
      label: Text(
        label,
        style: typo.caption.copyWith(
          fontWeight: FontWeight.bold,
          color: isSelected ? palette.onPrimary : palette.textPrimary,
        ),
      ),
      selected: isSelected,
      selectedColor: palette.primary,
      backgroundColor: palette.card,
      side: BorderSide(color: isSelected ? palette.primary : palette.border),
      onSelected: (_) {
        setState(() {
          _selectedTypeFilter = type;
          if (type != null && _selectedRecordId != null) {
            final stillVisible = ref
                .read(currentYearTaxRecordsProvider)
                .any((r) => r.id == _selectedRecordId && r.paymentType == type);
            if (!stillVisible) {
              _selectedRecordId = null;
            }
          }
        });
      },
    );
  }

  List<Widget> _buildGroupSection({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required TaxPaymentType groupType,
    required List<TaxPaymentRecord> allRecords,
    required NumberFormat nf,
    required bool isYearClosed,
    required bool isTwoPane,
    required String? selectedRecordId,
  }) {
    final groupItems = allRecords
        .where((r) => r.paymentType == groupType)
        .toList();
    if (groupItems.isEmpty) return const [];

    final groupTotal = groupItems
        .where((r) => r.isApplicable)
        .fold(0.0, (s, r) => s + r.effectiveAmount);

    return [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 14,
              decoration: BoxDecoration(
                color: palette.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${groupType.label}（${groupItems.length}件）',
                style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              '有効計 ¥${nf.format(groupTotal.round())}',
              style: typo.caption.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
      ...groupItems.map(
        (r) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildTaxRecordTile(
            context: context,
            palette: palette,
            typo: typo,
            record: r,
            nf: nf,
            isYearClosed: isYearClosed,
            isTwoPane: isTwoPane,
            isSelected: isTwoPane && selectedRecordId == r.id,
          ),
        ),
      ),
      const SizedBox(height: 6),
    ];
  }

  Widget _buildTaxRecordTile({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required TaxPaymentRecord record,
    required NumberFormat nf,
    required bool isYearClosed,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final r = record;
    final statusColor = r.isPaid
        ? palette.success
        : (r.isTaxConfirmed ? palette.primary : palette.info);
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

    String? inlineWarning;
    if (r.isApplicable && !r.isPaid) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final due = DateTime(r.dueDate.year, r.dueDate.month, r.dueDate.day);

      if (due.isBefore(today)) {
        inlineWarning = '法定納期限を超過しています（納付完了登録を行ってください）';
      } else {
        int bizDays = 0;
        var cursor = today.add(const Duration(days: 1));
        while (!cursor.isAfter(due)) {
          if (BusinessDayHelper.isBusinessDay(cursor)) {
            bizDays++;
          }
          cursor = cursor.add(const Duration(days: 1));
        }

        if (bizDays == 0) {
          inlineWarning = '本日が法定納付期限です';
        } else if (bizDays <= 10) {
          inlineWarning = r.isTaxConfirmed
              ? '納付期限まであと$bizDays営業日です（納付手続きを行ってください）'
              : '納付期限まであと$bizDays営業日です（申告税額を確定してください）';
        } else if (!r.isTaxConfirmed) {
          inlineWarning = '仮試算額です（申告書確定後に税額を確定してください）';
        }
      }
    }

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
      warningMessage: inlineWarning,
      bottomWidget: Row(
        children: [
          Icon(
            r.isApplicable
                ? Icons.check_circle_outline_rounded
                : Icons.block_rounded,
            size: 14,
            color: r.isApplicable ? palette.primary : palette.textSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              r.isApplicable ? '申告・納付対象（有効）' : '申告対象外（スキップ）',
              style: typo.caption.copyWith(color: palette.textSecondary),
            ),
          ),
          CupertinoSwitch(
            value: r.isApplicable,
            activeTrackColor: palette.primary,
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
          setState(() {
            _selectedRecordId = (_selectedRecordId == r.id) ? null : r.id;
          });
        } else if (r.isApplicable && !isYearClosed) {
          showTaxPaymentEditSheet(context, r);
        }
      },
    );
  }

  // ==========================================
  // FILE: lib/features/tax_payment/tax_payment_detail_page.dart (4/4)
  // ==========================================
  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required TaxPaymentRecord? record,
    required bool isYearClosed,
    required NumberFormat nf,
  }) {
    if (record == null) {
      return Center(
        child: Text(
          '左の一覧から税目スケジュールを選択してください',
          style: typo.bodyMedium.copyWith(color: palette.textSecondary),
        ),
      );
    }

    final r = record;
    final isCorporate = ref.watch(isCorporateBusinessModeProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final taxSettings = ref.watch(taxPaymentProvider).settings;
    final statements = ref.watch(
      preTaxFinancialStatementsByYearProvider(r.targetFiscalYear),
    );

    final statusColor = r.isPaid
        ? palette.success
        : (r.isTaxConfirmed ? palette.primary : palette.info);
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
          SohoDetailPaneHeader(
            palette: palette,
            badges: [
              SohoStatusBadge(
                label: statusLabel,
                color: statusColor,
                isOutlined: !r.isPaid && !r.isTaxConfirmed,
              ),
              SohoTagBadge(label: r.paymentType.label, color: palette.primary),
              if (!r.isApplicable)
                SohoTagBadge(label: '対象外', color: palette.textSecondary),
            ],
            title: r.taxCategory.label,
            subtitle: '対象課税期間: ${r.targetPeriod}',
            displayCode: r.displayCode,
            actions: [
              if (r.isApplicable && !isYearClosed)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                  onPressed: () => showTaxPaymentEditSheet(context, r),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(
                    '税額確定・納付登録',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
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
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '¥${nf.format(displayAmount.round())}',
                    style: typo.displayMedium.copyWith(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      color: r.isPaid ? palette.success : palette.primary,
                    ),
                  ),
                ),
                Divider(height: 24, color: palette.border),
                _buildDetailRow(
                  palette,
                  typo,
                  '法定納期限',
                  DateFormat('yyyy年MM月dd日 (E)', 'ja_JP').format(r.dueDate),
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  typo,
                  '仮試算ベース額',
                  '¥${nf.format(r.estimatedTaxAmount.round())}',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  typo,
                  '確定申告税額',
                  r.isTaxConfirmed
                      ? '¥${nf.format(r.actualTaxAmount.round())}'
                      : '未確定',
                ),
                if (r.isTaxConfirmed) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    typo,
                    '試算額との乖離額',
                    '${r.varianceAmount >= 0 ? '+' : ''}¥${nf.format(r.varianceAmount.round())}',
                    valueColor: r.varianceAmount == 0
                        ? palette.success
                        : palette.primary,
                  ),
                ],
                if (r.isPaid && r.paidDate != null) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(
                    palette,
                    typo,
                    '実際の納付完了日',
                    DateFormat('yyyy年MM月dd日').format(r.paidDate!),
                    valueColor: palette.success,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildCalculationBasisCard(
            palette: palette,
            typo: typo,
            record: r,
            taxSettings: taxSettings,
            accSettings: accSettings,
            statements: statements,
            nf: nf,
          ),
          const SizedBox(height: 14),
          _buildJournalPreviewCard(
            palette: palette,
            typo: typo,
            record: r,
            isCorporate: isCorporate,
            isTaxIncludedMethod:
                accSettings.taxAccountingMethod ==
                TaxAccountingMethod.taxIncluded,
            nf: nf,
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
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(r.memo!, style: typo.bodyMedium.copyWith(height: 1.4)),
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
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: typo.bodySmall.copyWith(color: palette.textSecondary),
        ),
        Text(
          value,
          style: typo.bodyMedium.copyWith(
            color: valueColor ?? palette.textPrimary,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildCalculationBasisCard({
    required AppThemePalette palette,
    required SohoTypography typo,
    required TaxPaymentRecord record,
    required TaxPaymentSettings taxSettings,
    required AccountingSettings accSettings,
    required FinancialStatements statements,
    required NumberFormat nf,
  }) {
    final taxableIncome = statements.netIncome > 0 ? statements.netIncome : 0.0;
    final lines = <(String, String)>[];

    if (record.paymentType == TaxPaymentType.interim) {
      lines.add(('判定基準', '前年度確定申告税額の1/2（予定納税は1/3）で算出'));
      lines.add(('端数処理', '100円未満切り捨て'));
    } else {
      switch (record.taxCategory) {
        case TaxCategory.corporateTax:
          lines.add(('税引前当期純利益', '¥${nf.format(taxableIncome.round())}'));
          lines.add((
            '800万円以下 軽減税率',
            '${taxSettings.corporateTaxRateUnder8M.toStringAsFixed(1)}%',
          ));
          lines.add((
            '800万円超 本則税率',
            '${taxSettings.corporateTaxRateOver8M.toStringAsFixed(1)}% ＋ 地方法人税 10.3%',
          ));
        case TaxCategory.corporateInhabitantTax:
          lines.add(('税引前当期純利益', '¥${nf.format(taxableIncome.round())}'));
          lines.add((
            '法人住民税（均等割）',
            '¥${nf.format(taxSettings.corporateEqualizationTax.round())}',
          ));
          lines.add((
            '法人税割 ＋ 事業税',
            '法人税割 ${taxSettings.corporateInhabitantTaxRate.toStringAsFixed(1)}% ＋ 事業税3段階・特別法人事業税',
          ));
        case TaxCategory.consumptionTax:
          lines.add(('会計課税区分設定', accSettings.taxableType.label));
          lines.add((
            '仮受消費税 / 仮払消費税',
            '¥${nf.format((statements.bsLiabilities['仮受消費税'] ?? 0).round())} / ¥${nf.format((statements.bsAssets['仮払消費税'] ?? 0).round())}',
          ));
        case TaxCategory.withholdingIncomeTax:
          lines.add(('集計ソース', '支払完了給与（vault_payroll）＋ 年末調整還流額'));
          lines.add((
            '納付サイクル',
            taxSettings.isSpecialWithholdingProvision ? '納期特例（年2回）' : '毎月翌月10日',
          ));
        case TaxCategory.personalIncomeTax:
          lines.add(('税引前事業利益', '¥${nf.format(taxableIncome.round())}'));
          lines.add((
            '青色申告特別控除 / 基礎控除',
            '¥${nf.format(taxSettings.personalBlueReturnDeduction.round())} / ¥480,000',
          ));
          lines.add(('適用税率', '超過累進税率（5%〜45%）＋ 復興特別所得税 2.1%'));
        case TaxCategory.personalBusinessTax:
          lines.add(('税引前事業利益', '¥${nf.format(taxableIncome.round())}'));
          lines.add((
            '事業主控除 / 標準税率',
            '¥2,900,000 / ${taxSettings.personalBusinessTaxRate.toStringAsFixed(1)}%',
          ));
        case TaxCategory.personalInhabitantTax:
          lines.add(('算定基準', '自治体発行の納税通知書（普通徴収4期）確定額を入力'));
      }
    }
    return Container(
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
            '税額計算根拠・適用ルール内訳',
            style: typo.caption.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...lines.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _buildDetailRow(palette, typo, e.$1, e.$2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJournalPreviewCard({
    required AppThemePalette palette,
    required SohoTypography typo,
    required TaxPaymentRecord record,
    required bool isCorporate,
    required bool isTaxIncludedMethod,
    required NumberFormat nf,
  }) {
    final amt = '¥${nf.format(record.effectiveAmount.round())}';
    final entries = [];
    if (!record.isApplicable) {
      entries.add('・申告対象外のため会計仕訳は合成されません');
    } else if (record.paymentType == TaxPaymentType.interim) {
      final debit = record.taxCategory == TaxCategory.consumptionTax
          ? '仮払消費税'
          : (isCorporate ? '仮払法人税等' : '事業主貸');
      entries.add('【中間納付完了時】 借方: $debit $amt ／ 貸方: 普通預金 $amt');
    } else if (record.taxCategory == TaxCategory.withholdingIncomeTax) {
      entries.add('【定期納付完了時】 借方: 預り金 $amt ／ 貸方: 普通預金 $amt');
    } else if (!isCorporate &&
        (record.taxCategory == TaxCategory.personalIncomeTax ||
            record.taxCategory == TaxCategory.personalInhabitantTax)) {
      entries.add('【納付完了時】 借方: 事業主貸 $amt ／ 貸方: 普通預金 $amt');
    } else if (!isCorporate &&
        record.taxCategory == TaxCategory.personalBusinessTax) {
      entries.add('【納付完了時】 借方: 租税公課 $amt ／ 貸方: 普通預金 $amt');
    } else {
      final expenseAcc = record.taxCategory == TaxCategory.consumptionTax
          ? (isTaxIncludedMethod ? '租税公課' : '仮受消費税等精算')
          : '法人税、住民税及び事業税';
      final payableAcc = record.taxCategory == TaxCategory.consumptionTax
          ? '未払消費税等'
          : '未払法人税等';
      entries.add('①【決算確定時】 借方: $expenseAcc ／ 貸方: $payableAcc $amt');
      entries.add('②【翌期納付時】 借方: $payableAcc $amt ／ 貸方: 普通預金 $amt');
    }
    return Container(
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
            '会計仕訳連動プレビュー',
            style: typo.caption.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...entries.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: typo.caption.copyWith(fontFamily: 'Monospace'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
