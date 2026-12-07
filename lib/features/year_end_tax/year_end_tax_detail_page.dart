import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../accounting/accounting_provider.dart';
import '../payroll/payroll_provider.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_edit_sheet.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_pdf_generator.dart';
import 'year_end_tax_provider.dart';

class YearEndTaxDetailPage extends ConsumerStatefulWidget {
  const YearEndTaxDetailPage({super.key});

  @override
  ConsumerState<YearEndTaxDetailPage> createState() =>
      _YearEndTaxDetailPageState();
}

class _YearEndTaxDetailPageState extends ConsumerState<YearEndTaxDetailPage> {
  @override
  void initState() {
    super.initState();
    // 画面遷移した瞬間に再起動なしで最新の給与実績と自動同期
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(yearEndTaxProvider.notifier).syncCurrentYearWithPayroll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final state = ref.watch(yearEndTaxProvider);
    final notifier = ref.read(yearEndTaxProvider.notifier);
    final payrollState = ref.watch(payrollProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final record = state.activeRecord;

    if (record == null) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: SohoGlassAppBar(
          moduleType: ModuleType.yearEndTax,
          title: '年末調整 (${state.selectedYear}年分)',
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final isRefund = record.adjustmentAmount >= 0;
    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: DateTime(state.selectedYear, 12, 31),
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );

    final maxYear = DateTime.now().year + 1;
    final availableYears = <int>{
      for (int y = 2024; y <= maxYear; y++) y,
      state.selectedYear,
    }.toList()..sort();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.yearEndTax,
        title: '年末調整・源泉徴収簿 (${state.selectedYear}年分)',
        actions: [
          IconButton(
            tooltip: '給与実績と再同期',
            icon: const Icon(Icons.sync_rounded, color: AppColors.flightOrange),
            onPressed: () => notifier.syncCurrentYearWithPayroll(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 対象年セレクタ ＆ ステータス
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              DropdownButton<int>(
                value: state.selectedYear,
                dropdownColor: palette.card,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                items: availableYears
                    .map((y) => DropdownMenuItem(value: y, child: Text('$y年分')))
                    .toList(),
                onChanged: (y) {
                  if (y != null) notifier.selectYear(y);
                },
              ),
              _statusBadge(record.workflowStatus, palette),
            ],
          ),
          if (record.workflowStatus == YearEndTaxStatus.rejected &&
              record.rejectionReason != null) ...[
            const SizedBox(height: 8),
            SohoLockBanner(message: '【差し戻し理由】${record.rejectionReason}'),
          ],
          const SizedBox(height: 12),

          // 過不足精算ヒーローカード
          SohoGroupedCard(
            palette: palette,
            borderColor: AppColors.flightOrange,
            borderWidth: 1.4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRefund ? '年末調整 超過還付額' : '年末調整 不足追加徴収額',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  '${isRefund ? "+" : ""}${CurrencyFormatter.format(record.adjustmentAmount)}',
                  style: TextStyle(
                    color: isRefund
                        ? AppColors.successGreen
                        : AppColors.errorRed,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '還流先: ${record.targetMonth.label}（既反映済: ${CurrencyFormatter.format(record.alreadyReflectedAmount)}）',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 源泉徴収簿 算出明細
          SohoSectionHeader(
            palette: palette,
            title: '源泉徴収簿 算出明細（適用税制: ${record.appliedTaxRuleVersion}）',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '支払金額合計（本社＋前職）',
                  amount: record.combinedGrossIncome,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '給与所得控除後の給与等の金額',
                  amount: record.afterEmploymentIncomeDeduction,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '基礎控除額',
                  amount: record.basicDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '社会保険料等控除（iDeCo含）',
                  amount: record.socialInsuranceTotalDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '生命保険料控除額',
                  amount: record.lifeInsuranceDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '地震保険料控除額',
                  amount: record.earthquakeInsuranceDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '配偶者（特別）控除額',
                  amount: record.spouseDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '扶養・特定親族控除額',
                  amount: record.dependentDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '障害者・ひとり親等人的控除',
                  amount: record.personalAttributeDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '所得控除の額の合計額',
                  amount: record.totalIncomeDeductions,
                  isEmphasized: true,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '課税給与所得金額（千円未満切捨）',
                  amount: record.taxableIncome,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '住宅借入金等特別控除額',
                  amount: record.housingLoanTaxCredit,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '年調年税額（復興特別所得税102.1%含）',
                  amount: record.calculatedAnnualTax,
                  isEmphasized: true,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '既源泉徴収税額合計（本社＋前職）',
                  amount: record.combinedWithheldTax,
                ),
                Divider(color: palette.border, height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '添付控除証明書・前職源泉徴収票',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      '${record.certificateImageIds.length} 件添付済',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ワークフロー操作ボタン
          if (isClosedYear) ...[
            const SohoLockBanner(
              message: '会計モジュールで年度末繰越が確定済みの過年度のため、年末調整の編集・承認・ロック解除はできません。',
            ),
          ] else if (!record.isCompleted) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.flightOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 19),
                label: const Text(
                  '控除申告・証明書を入力 / 編集する',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => YearEndTaxEditSheet(record: record),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.errorRed,
                      side: const BorderSide(color: AppColors.errorRed),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.undo_rounded, size: 17),
                    label: const Text('差し戻し'),
                    onPressed: () =>
                        _showRejectDialog(context, notifier, record),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.successGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text(
                      '承認して完了・給与へ反映',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () async {
                      await notifier.approveAndReflectToPayroll(
                        record,
                        approverUserId: appSettings.userId,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('年末調整を承認し、対象月の給与計算へ反映しました'),
                            backgroundColor: AppColors.successGreen,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.lock_open_rounded, size: 17),
                label: const Text('確定内容を修正する（ロック解除・再年調）'),
                onPressed: () async {
                  final err = await notifier.unlockForReAdjustment(record);
                  if (!context.mounted) return;
                  if (err != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: AppColors.errorRed,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('再年調モードでロックを解除しました（差額は翌年1月給与へ還流されます）'),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          // 帳票PDF出力ボタン（源泉徴収票 / 源泉徴収簿）
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.flightOrange,
                    side: const BorderSide(color: AppColors.flightOrange),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text(
                    '源泉徴収票 PDF',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => SohoDocumentPreviewPage(
                          title: '給与所得の源泉徴収票_${state.selectedYear}年分',
                          pdfFileName: '源泉徴収票_${state.selectedYear}年分.pdf',
                          buildPdf: (_) async {
                            Uint8List? sealBytes;
                            final sealId = appSettings.companySealId;
                            if (sealId != null && sealId.isNotEmpty) {
                              sealBytes = await ref
                                  .read(receiptStorageRepositoryProvider)
                                  .loadBinary(
                                    tenantId: appSettings.tenantId,
                                    blobId: sealId,
                                  );
                            }
                            return YearEndTaxPdfGenerator.generateWithholdingSlipPdf(
                              record: record,
                              settings: appSettings,
                              sealImageBytes: sealBytes,
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.flightOrange,
                    side: const BorderSide(color: AppColors.flightOrange),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text(
                    '源泉徴収簿 PDF',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    final yearlyPayrolls = payrollState.records
                        .where(
                          (p) =>
                              !p.isDeleted &&
                              p.userId == record.userId &&
                              p.scheduledPayDate.year == state.selectedYear,
                        )
                        .toList();
                    Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => SohoDocumentPreviewPage(
                          title: '源泉徴収簿_${state.selectedYear}年分',
                          pdfFileName: '源泉徴収簿_${state.selectedYear}年分.pdf',
                          buildPdf: (_) async {
                            Uint8List? sealBytes;
                            final sealId = appSettings.companySealId;
                            if (sealId != null && sealId.isNotEmpty) {
                              sealBytes = await ref
                                  .read(receiptStorageRepositoryProvider)
                                  .loadBinary(
                                    tenantId: appSettings.tenantId,
                                    blobId: sealId,
                                  );
                            }
                            return YearEndTaxPdfGenerator.generateWithholdingLedgerPdf(
                              record: record,
                              yearlyPayrolls: yearlyPayrolls,
                              settings: appSettings,
                              sealImageBytes: sealBytes,
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _statusBadge(YearEndTaxStatus status, AppThemePalette palette) {
    switch (status) {
      case YearEndTaxStatus.completed:
        return SohoStatusBadge.success(status.label);
      case YearEndTaxStatus.pendingApproval:
      case YearEndTaxStatus.rejected:
        return SohoStatusBadge.warning(status.label);
      case YearEndTaxStatus.draft:
        return SohoStatusBadge.neutral(status.label, palette);
    }
  }

  void _showRejectDialog(
    BuildContext context,
    YearEndTaxNotifier notifier,
    YearEndTaxRecord record,
  ) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AlertDialog(
          title: const Text('年末調整の差し戻し'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: '差し戻し理由（控除証明書の不備など）',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              onPressed: () async {
                await notifier.rejectRecord(record, ctrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('差し戻す'),
            ),
          ],
        ),
      ),
    );
  }
}
