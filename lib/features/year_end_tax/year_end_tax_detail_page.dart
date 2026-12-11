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
import '../../core/widgets/soho_responsive_widgets.dart' hide SohoStatusBadge;
import '../../core/widgets/soho_target_user_selector_pill.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final appSettings = ref.read(settingsProvider);
      final notifier = ref.read(yearEndTaxProvider.notifier);
      if (!appSettings.canApproveAndManagePayroll) {
        notifier.selectUser(appSettings.userId);
      } else {
        notifier.syncCurrentYearWithPayroll();
      }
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

    final canManagePayroll = appSettings.canApproveAndManagePayroll;
    final activeMembers = appSettings.members.where((m) => m.isActive).toList();
    final canSwitchUser = canManagePayroll && activeMembers.length >= 2;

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

    String? approverDisplayName;
    if (record.approvedByUserId != null &&
        record.approvedByUserId!.isNotEmpty) {
      final approver = appSettings.members
          .where((m) => m.userId == record.approvedByUserId)
          .firstOrNull;
      approverDisplayName = approver?.displayName ?? '管理者';
    }

    final maxYear = DateTime.now().year + 1;
    final availableYears = <int>{
      for (int y = 2024; y <= maxYear; y++) y,
      state.selectedYear,
    }.toList()..sort();
    // 左ペイン構成要素（サマリー・ワークフロー・PDF出力・証明書ギャラリー）
    final summaryAndActionsPane = <Widget>[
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
      if (canSwitchUser) ...[
        const SizedBox(height: 10),
        SohoTargetUserSelectorPill(
          palette: palette,
          includeAllOption: false,
          selectedUserId: state.selectedUserId,
          onSelected: (newUserId) {
            if (newUserId != null) notifier.selectUser(newUserId);
          },
        ),
      ],

      if (record.workflowStatus == YearEndTaxStatus.rejected &&
          record.rejectionReason != null) ...[
        const SizedBox(height: 8),
        SohoLockBanner(message: '【差し戻し理由】${record.rejectionReason}'),
      ],
      if (record.combinedGrossIncome <= 0) ...[
        const SizedBox(height: 8),
        SohoLockBanner(
          message:
              '対象年の給与支給実績が0円のため、基礎控除枠（${CurrencyFormatter.format(record.basicDeduction)}）のみ試算表示されています。',
        ),
      ],
      const SizedBox(height: 12),

      // 過不足精算ヒーローカード
      // 過不足精算ヒーローカード ＋ 年調年税額サマリー（SohoSummaryMetricCard 統一版）
      SohoSummaryMetricCard(
        palette: palette,
        label: isRefund
            ? '年末調整 超過還付額（還流先: ${record.targetMonth.label}）'
            : '年末調整 不足追加徴収額（還流先: ${record.targetMonth.label}）',
        value:
            '${isRefund ? "+" : ""}${CurrencyFormatter.format(record.adjustmentAmount)}',
        valueColor: isRefund ? AppColors.successGreen : AppColors.errorRed,
        isHighlighted: true,
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: SohoSummaryMetricCard(
              palette: palette,
              label: '年調年税額（確定税額）',
              value: CurrencyFormatter.format(record.calculatedAnnualTax),
              valueColor: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SohoSummaryMetricCard(
              palette: palette,
              label: '既源泉徴収税額合計',
              value: CurrencyFormatter.format(record.combinedWithheldTax),
              valueColor: AppColors.infoBlue,
            ),
          ),
        ],
      ),
      if (record.isCompleted && approverDisplayName != null) ...[
        const SizedBox(height: 6),
        Text(
          '承認済（承認者: $approverDisplayName ／ 既反映済: ${CurrencyFormatter.format(record.alreadyReflectedAmount)}）',
          textAlign: TextAlign.right,
          style: TextStyle(color: palette.textSecondary, fontSize: 11),
        ),
      ],
      const SizedBox(height: 14),
      const SizedBox(height: 14),

      // No.4: 添付控除証明書・源泉徴収票プレビューギャラリー
      _buildCertificateGalleryCard(
        context: context,
        palette: palette,
        tenantId: appSettings.tenantId,
        imageIds: record.certificateImageIds,
      ),
      const SizedBox(height: 16),
      // ワークフロー操作ボタン
      ..._buildWorkflowActionWidgets(
        context: context,
        palette: palette,
        appSettings: appSettings,
        notifier: notifier,
        record: record,
        isClosedYear: isClosedYear,
        canManagePayroll: canManagePayroll,
      ),
      const SizedBox(height: 12),

      // 帳票PDF出力ボタン（源泉徴収票 / 源泉徴収簿）
      _buildPdfButtonsRow(
        context: context,
        appSettings: appSettings,
        state: state,
        payrollState: payrollState,
        record: record,
      ),
    ];

    // 右ペイン構成要素（源泉徴収簿 算出明細）
    final breakdownDetailPane = <Widget>[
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
          ],
        ),
      ),
    ];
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          // No.5: PC横長画面 (width >= 760pt) 2ペイン＋上寄せ中央コンテナ最適化
          if (constraints.maxWidth >= 760) {
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(right: 12, bottom: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: summaryAndActionsPane,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 6,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(left: 12, bottom: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: breakdownDetailPane,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          // モバイル縦1カラムレイアウト
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ...summaryAndActionsPane,
              const SizedBox(height: 16),
              ...breakdownDetailPane,
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  /// No.4: 添付控除証明書・源泉徴収票サムネイル＆拡大プレビューカード
  Widget _buildCertificateGalleryCard({
    required BuildContext context,
    required AppThemePalette palette,
    required String tenantId,
    required List<String> imageIds,
  }) {
    return SohoGroupedCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '添付控除証明書・前職源泉徴収票',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${imageIds.length} 件添付済',
                style: TextStyle(
                  color: imageIds.isNotEmpty
                      ? AppColors.flightOrange
                      : palette.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (imageIds.isEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '控除証明書や前職源泉徴収票の画像はまだ添付されていません。',
              style: TextStyle(color: palette.textSecondary, fontSize: 11.5),
            ),
          ] else ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: imageIds.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final blobId = imageIds[idx];
                  return _CertificateThumbnailTile(
                    palette: palette,
                    tenantId: tenantId,
                    blobId: blobId,
                    index: idx,
                    onTap: () => showCertificatePreviewDialog(
                      context: context,
                      palette: palette,
                      tenantId: tenantId,
                      imageIds: imageIds,
                      initialIndex: idx,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildWorkflowActionWidgets({
    required BuildContext context,
    required AppThemePalette palette,
    required AppSettings appSettings,
    required YearEndTaxNotifier notifier,
    required YearEndTaxRecord record,
    required bool isClosedYear,
    required bool canManagePayroll,
  }) {
    if (isClosedYear) {
      return [
        const SohoLockBanner(
          message: '会計モジュールで年度末繰越が確定済みの過年度のため、年末調整の編集・承認・ロック解除はできません。',
        ),
      ];
    }

    if (!record.isCompleted) {
      return [
        if (!canManagePayroll &&
            record.workflowStatus == YearEndTaxStatus.pendingApproval)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.flightOrange.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.hourglass_top_rounded,
                  color: AppColors.flightOrange,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '入力完了・提出済みです。管理者または経理担当者の確認・承認をお待ちください。',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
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
        if (canManagePayroll) ...[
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
                  onPressed: () => _showRejectDialog(context, notifier, record),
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
        ],
      ];
    }

    if (canManagePayroll) {
      return [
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
      ];
    }

    return const [];
  }

  Widget _buildPdfButtonsRow({
    required BuildContext context,
    required AppSettings appSettings,
    required YearEndTaxState state,
    required PayrollState payrollState,
    required YearEndTaxRecord record,
  }) {
    return Row(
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
                    title: '源泉徴収簿${state.selectedYear}年分',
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
    );
  }

  Widget _buildTargetUserSelectorPill({
    required AppThemePalette palette,
    required List members,
    required String selectedUserId,
    required ValueChanged onChanged,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: members.map((m) {
          final isSelected = m.userId == selectedUserId;
          final label = (m.displayName as String).isNotEmpty
              ? m.displayName as String
              : 'メンバー';
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: isSelected,
              showCheckmark: false,
              avatar: Icon(
                Icons.person_rounded,
                size: 16,
                color: isSelected ? Colors.white : AppColors.flightOrange,
              ),
              label: Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : palette.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
              selectedColor: AppColors.flightOrange,
              backgroundColor: palette.card,
              side: BorderSide(
                color: isSelected ? AppColors.flightOrange : palette.border,
              ),
              onSelected: (_) => onChanged(m.userId as String),
            ),
          );
        }).toList(),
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

/// 控除証明書フルスクリーン拡大プレビューダイアログ呼び出しヘルパー（EditSheetからも共有利用）
void showCertificatePreviewDialog({
  required BuildContext context,
  required AppThemePalette palette,
  required String tenantId,
  required List imageIds,
  required int initialIndex,
}) {
  showDialog(
    context: context,
    builder: (ctx) => _CertificateViewerDialog(
      palette: palette,
      tenantId: tenantId,
      imageIds: imageIds,
      initialIndex: initialIndex,
    ),
  );
}

class _CertificateThumbnailTile extends ConsumerWidget {
  final AppThemePalette palette;
  final String tenantId;
  final String blobId;
  final int index;
  final VoidCallback onTap;
  const _CertificateThumbnailTile({
    required this.palette,
    required this.tenantId,
    required this.blobId,
    required this.index,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(receiptStorageRepositoryProvider);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 82,
        height: 82,
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: FutureBuilder<Uint8List?>(
          future: storage.loadBinary(tenantId: tenantId, blobId: blobId),
          builder: (context, snap) {
            final bytes = snap.data;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (bytes != null && bytes.isNotEmpty)
                  Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.description_outlined,
                      color: AppColors.flightOrange,
                    ),
                  )
                else
                  const Center(
                    child: Icon(
                      Icons.image_outlined,
                      color: AppColors.flightOrange,
                      size: 24,
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    color: Colors.black.withValues(alpha: 0.65),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '#${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Icon(
                          Icons.zoom_in_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CertificateViewerDialog extends ConsumerStatefulWidget {
  final AppThemePalette palette;
  final String tenantId;
  final List imageIds;
  final int initialIndex;
  const _CertificateViewerDialog({
    required this.palette,
    required this.tenantId,
    required this.imageIds,
    required this.initialIndex,
  });
  @override
  ConsumerState<_CertificateViewerDialog> createState() =>
      _CertificateViewerDialogState();
}

class _CertificateViewerDialogState
    extends ConsumerState<_CertificateViewerDialog> {
  late int _currentIndex;
  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(receiptStorageRepositoryProvider);
    final blobId = widget.imageIds[_currentIndex];
    return Dialog(
      backgroundColor: widget.palette.card,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 720),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '添付控除証明書 #${_currentIndex + 1} / ${widget.imageIds.length}',
                    style: TextStyle(
                      color: widget.palette.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Row(
                    children: [
                      if (widget.imageIds.length > 1) ...[
                        IconButton(
                          tooltip: '前の証明書',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: _currentIndex > 0
                              ? () => setState(() => _currentIndex--)
                              : null,
                        ),
                        IconButton(
                          tooltip: '次の証明書',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: _currentIndex < widget.imageIds.length - 1
                              ? () => setState(() => _currentIndex++)
                              : null,
                        ),
                      ],
                      IconButton(
                        tooltip: '閉じる',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(color: widget.palette.border, height: 1),
            Expanded(
              child: FutureBuilder<Uint8List?>(
                future: storage.loadBinary(
                  tenantId: widget.tenantId,
                  blobId: blobId,
                ),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final bytes = snap.data;
                  if (bytes == null || bytes.isEmpty) {
                    return Center(
                      child: Text(
                        '証明書画像データが見つかりませんでした。',
                        style: TextStyle(color: widget.palette.textSecondary),
                      ),
                    );
                  }
                  return InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.5,
                    child: Center(
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Text(
                          '画像をプレビューできませんでした。',
                          style: TextStyle(color: widget.palette.textSecondary),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
