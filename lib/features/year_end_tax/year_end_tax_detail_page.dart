// ==========================================
// FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (1/8)
// ==========================================
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/soho_domain_guard.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/soho_common_widgets.dart' hide SohoStatusBadge;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../../core/widgets/soho_target_user_selector_pill.dart';
import '../../core/widgets/soho_view_mode_toggle.dart';
import '../payroll/payroll_model.dart';
import '../payroll/payroll_provider.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_calculator.dart';
import 'year_end_tax_edit_sheet.dart';
import 'year_end_tax_model.dart';
import 'services/year_end_tax_pdf_service.dart';
import 'year_end_tax_provider.dart';

/// 🧾 年末調整・源泉徴収票 詳細・計算根拠・法定帳票プレビュー画面 (`YearEndTaxDetailPage`)
class YearEndTaxDetailPage extends ConsumerStatefulWidget {
  final bool initialTeamMode;

  const YearEndTaxDetailPage({super.key, this.initialTeamMode = false});

  @override
  ConsumerState<YearEndTaxDetailPage> createState() =>
      _YearEndTaxDetailPageState();
}

class _YearEndTaxDetailPageState extends ConsumerState<YearEndTaxDetailPage> {
  late bool _isTeamViewMode;

  /// チーム集計モード時の対象フィルタ（null = 全員表示、String = 指定ユーザー絞り込み）
  String? _teamFilterUserId;

  @override
  void initState() {
    super.initState();
    _isTeamViewMode = widget.initialTeamMode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(yearEndTaxProvider.notifier).syncCurrentYearWithPayroll();
    });
  }

  String _resolveUserDisplayName(AppSettings settings, String userId) {
    for (final m in settings.members) {
      if (m.userId == userId) {
        if (m.employeeName.trim().isNotEmpty) return m.employeeName;
        if (m.displayName.trim().isNotEmpty) return m.displayName;
      }
    }
    if (userId == settings.userId && settings.employeeName.trim().isNotEmpty) {
      return settings.employeeName;
    }
    return '管理者';
  }

  String _resolveUserRoleLabel(AppSettings settings, String userId) {
    for (final m in settings.members) {
      if (m.userId == userId) {
        return m.role.label;
      }
    }
    if (userId == settings.userId) {
      return settings.userRole.label;
    }
    return '管理者';
  }

  Widget _buildStatusBadge(YearEndTaxStatus status, AppThemePalette palette) {
    switch (status) {
      case YearEndTaxStatus.draft:
        return SohoStatusBadge(
          label: status.label,
          color: palette.textSecondary,
        );
      case YearEndTaxStatus.pendingApproval:
        return SohoStatusBadge(label: status.label, color: palette.primary);
      case YearEndTaxStatus.rejected:
        return SohoStatusBadge(label: status.label, color: palette.critical);
      case YearEndTaxStatus.completed:
        return SohoStatusBadge(label: status.label, color: palette.success);
    }
  }

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (2/8)
  // ==========================================
  Future<void> _openWithholdingSlipPdf(
    BuildContext context,
    YearEndTaxRecord record,
    AppSettings appSettings,
  ) async {
    final pdfBytes = await YearEndTaxPdfService.generateWithholdingSlipPdf(
      record: record,
      settings: appSettings,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => SohoDocumentPreviewPage(
          title: '${record.yearKey}年分 給与所得の源泉徴収票',
          fileName: 'withholding_slip_${record.yearKey}.pdf',
          buildPdf: () async => pdfBytes,
        ),
      ),
    );
  }

  Future<void> _openWithholdingLedgerPdf(
    BuildContext context,
    YearEndTaxRecord record,
    List<PayrollRecord> yearlyPayrolls,
    AppSettings appSettings,
  ) async {
    final pdfBytes = await YearEndTaxPdfService.generateWithholdingLedgerPdf(
      record: record,
      yearlyPayrolls: yearlyPayrolls,
      settings: appSettings,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => SohoDocumentPreviewPage(
          title: '${record.yearKey}年分 給与所得・退職所得に対する源泉徴収簿',
          fileName: 'withholding_ledger_${record.yearKey}.pdf',
          buildPdf: () async => pdfBytes,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final yetState = ref.watch(yearEndTaxProvider);
    final notifier = ref.read(yearEndTaxProvider.notifier);
    final payrollState = ref.watch(payrollProvider);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );

    final bool canEditRole = ref.watchCanManageRecords;
    final bool canSwitchTeam =
        appSettings.canSwitchTargetUser &&
        appSettings.activeMembers.length >= 2;
    final bool effectiveTeamMode = canSwitchTeam && _isTeamViewMode;

    final int selectedYear = yetState.selectedYear;
    final String selectedYearKey = selectedYear.toString();
    final String activeUserId = effectiveTeamMode
        ? (_teamFilterUserId ?? yetState.selectedUserId)
        : appSettings.userId;

    final List<String> allUserIds = <String>[appSettings.userId];
    if (canEditRole) {
      for (final m in appSettings.members) {
        if (m.isActive && !allUserIds.contains(m.userId)) {
          allUserIds.add(m.userId);
        }
      }
      for (final r in yetState.records) {
        if (!r.isDeleted &&
            r.yearKey == selectedYearKey &&
            !allUserIds.contains(r.userId)) {
          allUserIds.add(r.userId);
        }
      }
    }

    YearEndTaxRecord buildFallbackRecord(String uid) {
      final userPayrolls = payrollState.records
          .where(
            (p) =>
                !p.isDeleted &&
                p.userId == uid &&
                (p.monthKey.startsWith('$selectedYear-') ||
                    p.scheduledPayDate.year == selectedYear),
          )
          .toList();
      final grossSum = userPayrolls.fold<double>(0.0, (s, p) => s + p.grossPay);
      final socialSum = userPayrolls.fold<double>(
        0.0,
        (s, p) => s + p.totalSocialInsurance,
      );
      final taxSum = userPayrolls.fold<double>(0.0, (s, p) => s + p.incomeTax);
      return YearEndTaxCalculator.calculate(
        YearEndTaxRecord(
          tenantId: appSettings.tenantId,
          yearKey: selectedYearKey,
          userId: uid,
          employeeName: _resolveUserDisplayName(appSettings, uid),
          totalGrossIncome: grossSum,
          totalSocialInsurance: socialSum,
          totalWithheldTax: taxSum,
        ),
      );
    }

    // ==========================================
    // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (3/8)
    // ==========================================
    final List<YearEndTaxRecord> allYearRecords = allUserIds.map((uid) {
      for (final r in yetState.records) {
        if (!r.isDeleted && r.yearKey == selectedYearKey && r.userId == uid) {
          return r;
        }
      }
      return buildFallbackRecord(uid);
    }).toList();

    final List<YearEndTaxRecord> visibleRecords;
    if (!effectiveTeamMode) {
      visibleRecords = allYearRecords
          .where((r) => r.userId == appSettings.userId)
          .toList();
    } else if (_teamFilterUserId != null) {
      visibleRecords = allYearRecords
          .where((r) => r.userId == _teamFilterUserId)
          .toList();
    } else {
      visibleRecords = allYearRecords;
    }

    YearEndTaxRecord selectedRecord = visibleRecords.first;
    for (final r in visibleRecords) {
      if (r.userId == activeUserId) {
        selectedRecord = r;
        break;
      }
    }

    final bool isClosedYear = ref.watchIsFiscalYearClosed(selectedYear);

    final List<PayrollRecord> targetYearPayrolls =
        payrollState.records
            .where(
              (p) =>
                  !p.isDeleted &&
                  p.userId == selectedRecord.userId &&
                  (p.monthKey.startsWith('$selectedYear-') ||
                      p.scheduledPayDate.year == selectedYear),
            )
            .toList()
          ..sort((a, b) => a.scheduledPayDate.compareTo(b.scheduledPayDate));

    final double totalAnnualPayment = visibleRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.combinedGrossIncome,
    );
    final double totalAnnualWithholding = visibleRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.combinedWithheldTax,
    );
    final double totalAdjustmentDiff = visibleRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.adjustmentAmount,
    );
    final int completedCount = visibleRecords
        .where((r) => r.workflowStatus == YearEndTaxStatus.completed)
        .length;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.yearEndTax,
        title: '年末調整・源泉徴収票',
        actions: [
          TextButton.icon(
            onPressed: () => _openWithholdingLedgerPdf(
              context,
              selectedRecord,
              targetYearPayrolls,
              appSettings,
            ),
            icon: Icon(
              Icons.description_outlined,
              size: 16,
              color: palette.primary,
            ),
            label: Text(
              '源泉徴収簿PDF',
              style: typo.bodySmall.copyWith(
                color: palette.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 420,
        maxDetailWidth: 780,
        masterPane: _buildMasterPane(
          context: context,
          palette: palette,
          typo: typo,
          appSettings: appSettings,
          notifier: notifier,
          selectedYear: selectedYear,
          allYearRecords: allYearRecords,
          visibleRecords: visibleRecords,
          selectedRecord: selectedRecord,
          isTeamMode: effectiveTeamMode,
          totalAnnualPayment: totalAnnualPayment,
          totalAnnualWithholding: totalAnnualWithholding,
          totalAdjustmentDiff: totalAdjustmentDiff,
          completedCount: completedCount,
          isClosedYear: isClosedYear,
        ),
        detailPane: _buildDetailPane(
          context: context,
          palette: palette,
          typo: typo,
          appSettings: appSettings,
          notifier: notifier,
          selectedRecord: selectedRecord,
          targetYearPayrolls: targetYearPayrolls,
          isClosedYear: isClosedYear,
          canEditRole: canEditRole,
        ),
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (4/8)
  // ==========================================
  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required YearEndTaxNotifier notifier,
    required int selectedYear,
    required List<YearEndTaxRecord> allYearRecords,
    required List<YearEndTaxRecord> visibleRecords,
    required YearEndTaxRecord selectedRecord,
    required bool isTeamMode,
    required double totalAnnualPayment,
    required double totalAnnualWithholding,
    required double totalAdjustmentDiff,
    required int completedCount,
    required bool isClosedYear,
  }) {
    final bool isWide = ResponsiveHelper.isTwoPane(context);
    final bool isShowingAll = isTeamMode && _teamFilterUserId == null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
      children: [
        SohoGroupedCard(
          palette: palette,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                color: palette.textPrimary,
                onPressed: () => notifier.selectYear(selectedYear - 1),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$selectedYear年分（令和${selectedYear - 2018}年分）年末調整',
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '対象期間: $selectedYear/01/01 〜 $selectedYear/12/31 支給分',
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                color: palette.textPrimary,
                onPressed: () => notifier.selectYear(selectedYear + 1),
              ),
            ],
          ),
        ),
        if (appSettings.canSwitchTargetUser &&
            appSettings.activeMembers.length >= 2) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SohoViewModeToggle(
              palette: palette,
              isTeamMode: isTeamMode,
              personalLabel: '個人',
              teamLabel: 'チーム集計',
              onChanged: (nextTeam) {
                setState(() {
                  _isTeamViewMode = nextTeam;
                  _teamFilterUserId = null;
                });
                if (!nextTeam) {
                  notifier.selectUser(appSettings.userId);
                }
              },
            ),
          ),
        ],
        if (isTeamMode) ...[
          const SizedBox(height: 8),
          SohoTargetUserSelectorPill(
            key: ValueKey(
              'yet_target_${appSettings.activeMemberId}_${appSettings.activeMembers.length}_$selectedYear',
            ),
            palette: palette,
            includeAllOption: true,
            allOptionLabel: '全員',
            selectedUserId: _teamFilterUserId,
            memberStatusBuilder: (member) {
              YearEndTaxRecord? rec;
              for (final r in allYearRecords) {
                if (r.userId == member.userId) {
                  rec = r;
                  break;
                }
              }
              if (rec == null || rec.workflowStatus == YearEndTaxStatus.draft) {
                return MemberSelectorStatusInfo(
                  dotColor: palette.textSecondary,
                  statusLabel: '入力中',
                );
              }
              if (rec.workflowStatus == YearEndTaxStatus.pendingApproval) {
                return MemberSelectorStatusInfo(
                  dotColor: palette.primary,
                  statusLabel: '承認待ち',
                );
              }
              if (rec.workflowStatus == YearEndTaxStatus.rejected) {
                return MemberSelectorStatusInfo(
                  dotColor: palette.critical,
                  statusLabel: '差戻し',
                );
              }
              return MemberSelectorStatusInfo(
                dotColor: palette.success,
                statusLabel: '完了',
              );
            },
            onSelected: (String? newUserId) {
              setState(() => _teamFilterUserId = newUserId);
              if (newUserId != null) {
                notifier.selectUser(newUserId);
              }
            },
          ),
        ],
        if (isClosedYear) ...[
          const SizedBox(height: 8),
          SohoLockBanner(
            palette: palette,
            message: '会計年度繰越済みの確定年度のため、年調データ・還付/徴収確定の編集はできません。',
          ),
        ],
        // ==========================================
        // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (5/8)
        // ==========================================
        const SizedBox(height: 10),
        SohoGroupedCard(
          palette: palette,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: isShowingAll ? '受給者 支払金額計' : '対象者 支払金額',
                      valueText: CurrencyFormatter.format(totalAnnualPayment),
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: isShowingAll ? '年調完了人数' : '年調ステータス',
                      valueText: isShowingAll
                          ? '$completedCount / ${visibleRecords.length}名'
                          : selectedRecord.workflowStatus.label,
                      color: completedCount == visibleRecords.length
                          ? palette.success
                          : palette.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: isShowingAll ? '年調前 源泉徴収累計' : '源泉徴収累計',
                      valueText: CurrencyFormatter.format(
                        totalAnnualWithholding,
                      ),
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: isShowingAll ? '還付・追加徴収純額' : '還付・徴収額',
                      valueText:
                          '${totalAdjustmentDiff > 0 ? '+' : ''}${CurrencyFormatter.format(totalAdjustmentDiff)}',
                      color: totalAdjustmentDiff >= 0
                          ? palette.success
                          : palette.critical,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SohoSectionHeader(
          palette: palette,
          title: isShowingAll
              ? '受給者別 年末調整ステータス (${visibleRecords.length}名)'
              : '${_resolveUserDisplayName(appSettings, selectedRecord.userId)} の年末調整ステータス',
        ),
        ...visibleRecords.map((rec) {
          final isSelected = isWide && (rec.userId == selectedRecord.userId);
          final userName = _resolveUserDisplayName(appSettings, rec.userId);
          final roleLabel = _resolveUserRoleLabel(appSettings, rec.userId);
          final diff = rec.adjustmentAmount;

          String diffLabel = '過不足なし (±¥0)';
          if (diff > 0) {
            diffLabel = '還付額 +${CurrencyFormatter.format(diff)}';
          } else if (diff < 0) {
            diffLabel = '追加徴収 ${CurrencyFormatter.format(diff)}';
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SohoAdaptiveRecordTile(
              palette: palette,
              dateLabel: '$userName ($roleLabel)',
              displayCode: rec.displayCode,
              statusBadge: _buildStatusBadge(rec.workflowStatus, palette),
              title:
                  '支払金額 ${CurrencyFormatter.format(rec.combinedGrossIncome)}',
              amountText: CurrencyFormatter.format(rec.calculatedAnnualTax),
              subtitle:
                  '控除計 ${CurrencyFormatter.format(rec.totalIncomeDeductions)} ｜ $diffLabel',
              isSelected: isSelected,
              warningMessage:
                  rec.workflowStatus == YearEndTaxStatus.rejected &&
                      (rec.rejectionReason ?? '').isNotEmpty
                  ? '差戻し理由: ${rec.rejectionReason}'
                  : null,
              onTap: () async {
                notifier.selectUser(rec.userId);
                if (!isWide) {
                  await showSohoAdaptiveSheet<void>(
                    context: context,
                    palette: palette,
                    isWide: true,
                    builder: (_) => YearEndTaxEditSheet(
                      record: rec,
                      forceReadOnly: isTeamMode,
                    ),
                  );
                }
              },
            ),
          );
        }),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (6/8)
  // ==========================================
  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required String valueText,
    required Color color,
  }) {
    return SohoSummaryMetricCard(
      palette: palette,
      label: label,
      value: valueText,
      valueColor: color,
    );
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required YearEndTaxNotifier notifier,
    required YearEndTaxRecord selectedRecord,
    required List<PayrollRecord> targetYearPayrolls,
    required bool isClosedYear,
    required bool canEditRole,
  }) {
    final userName = _resolveUserDisplayName(
      appSettings,
      selectedRecord.userId,
    );
    final roleLabel = _resolveUserRoleLabel(appSettings, selectedRecord.userId);

    final bool isCompleted = selectedRecord.isCompleted;
    final canEdit =
        !isClosedYear &&
        !isCompleted &&
        ref.watchCanEditUserRecord(selectedRecord.userId);

    final double diff = selectedRecord.adjustmentAmount;

    final Color diffColor = diff > 0
        ? palette.success
        : (diff < 0 ? palette.critical : palette.textPrimary);
    final String diffTitle = diff > 0
        ? '年末調整 還付金額（従業員・役員へ返還）'
        : (diff < 0 ? '年末調整 追加徴収税額（給与から控除）' : '年末調整 過不足税額（差引ゼロ）');

    final double salaryDeductionAmount =
        selectedRecord.combinedGrossIncome -
        selectedRecord.afterEmploymentIncomeDeduction;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isClosedYear)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SohoLockBanner(
                palette: palette,
                message: '確定済みの会計年度のため、年末調整の編集・確定解除はできません。',
              ),
            ),
          if (selectedRecord.workflowStatus == YearEndTaxStatus.rejected &&
              (selectedRecord.rejectionReason ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SohoGroupedCard(
                palette: palette,
                borderColor: palette.critical,
                borderWidth: 1.2,
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: palette.critical,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '差し戻し理由: ${selectedRecord.rejectionReason}',
                        style: typo.bodySmall.copyWith(
                          color: palette.critical,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SohoDetailPaneHeader(
            palette: palette,
            badges: [
              _buildStatusBadge(selectedRecord.workflowStatus, palette),
              if (selectedRecord.alreadyReflectedAmount != 0)
                SohoTagBadge(
                  label: selectedRecord.targetMonth.label,
                  color: palette.success,
                ),
            ],
            title: '${selectedRecord.yearKey}年分 年末調整計算書（$userName）',
            subtitle:
                '受給者区分: $roleLabel  ｜  対象期間: ${selectedRecord.yearKey}/01/01 〜 ${selectedRecord.yearKey}/12/31 支給分',
            displayCode: selectedRecord.displayCode,
            actions: [
              if (canEdit)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(
                    '控除入力・年調計算',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () async {
                    await showSohoAdaptiveSheet<void>(
                      context: context,
                      palette: palette,
                      isWide: true,
                      builder: (_) =>
                          YearEndTaxEditSheet(record: selectedRecord),
                    );
                  },
                ),
              // ==========================================
              // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (7/8)
              // ==========================================
              if (canEditRole &&
                  !isClosedYear &&
                  !isCompleted &&
                  selectedRecord.workflowStatus ==
                      YearEndTaxStatus.pendingApproval) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.success,
                    foregroundColor: palette.onPrimary,
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: Text(
                    '承認・給与反映',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () async {
                    await notifier.approveAndReflectToPayroll(selectedRecord);
                  },
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.critical,
                    side: BorderSide(color: palette.critical),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.undo_rounded, size: 16),
                  label: Text(
                    '差し戻し',
                    style: typo.bodySmall.copyWith(
                      color: palette.critical,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () => _showRejectDialog(
                    context,
                    palette,
                    typo,
                    notifier,
                    selectedRecord,
                  ),
                ),
              ],
              if (canEditRole && !isClosedYear && isCompleted)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.critical,
                    side: BorderSide(color: palette.critical),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.lock_open_rounded, size: 16),
                  label: Text(
                    'ロック解除・再年調',
                    style: typo.bodySmall.copyWith(
                      color: palette.critical,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () async {
                    final err = await notifier.unlockForReAdjustment(
                      selectedRecord,
                    );
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(err)));
                    }
                  },
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: Text('源泉徴収票 PDF', style: typo.bodySmall),
                onPressed: () => _openWithholdingSlipPdf(
                  context,
                  selectedRecord,
                  appSettings,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SohoGroupedCard(
            palette: palette,
            borderColor: diffColor,
            borderWidth: 1.4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: diffTitle,
                  amount: diff.abs(),
                  isEmphasized: true,
                  showPlusSign: diff != 0,
                  valueColor: diffColor,
                ),
                const SizedBox(height: 4),
                Text(
                  '計算式: 年間源泉徴収済税額 (${CurrencyFormatter.format(selectedRecord.combinedWithheldTax)}) − 年調年税額 (${CurrencyFormatter.format(selectedRecord.calculatedAnnualTax)})',
                  style: typo.caption.copyWith(
                    color: palette.textSecondary,
                    fontFamily: 'Monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SohoSectionHeader(
                      palette: palette,
                      title: '① 収入・給与所得金額の計算',
                    ),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: '自社 課税支給総額',
                            amount: selectedRecord.totalGrossIncome,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '前職分 支払金額合算',
                            amount: selectedRecord.previousJobGrossIncome,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '給与所得控除額等（国税庁速算表）',
                            amount: -salaryDeductionAmount,
                            showPlusSign: true,
                          ),
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '給与所得控除後の金額',
                            amount:
                                selectedRecord.afterEmploymentIncomeDeduction,
                            isEmphasized: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SohoSectionHeader(
                      palette: palette,
                      title: '③ 課税所得・年調年税額の算定',
                    ),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: '課税給与所得金額（千円未満切捨）',
                            amount: selectedRecord.taxableIncome,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '住宅借入金等特別控除（税額控除）',
                            amount: -selectedRecord.housingLoanTaxCredit,
                            showPlusSign: true,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '適用税制ルール',
                                  style: typo.bodySmall.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                                Text(
                                  selectedRecord.appliedTaxRuleVersion,
                                  style: typo.bodySmall.copyWith(
                                    fontFamily: 'Monospace',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '年調年税額（復興税込・百円未満切捨）',
                            amount: selectedRecord.calculatedAnnualTax,
                            isEmphasized: true,
                            valueColor: palette.primary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // ==========================================
          // FILE: lib/features/year_end_tax/year_end_tax_detail_page.dart (8/8)
          // ==========================================
          const SizedBox(height: 14),
          SohoSectionHeader(
            palette: palette,
            title: '② 所得控除の内訳明細（基礎控除・配偶者・扶養・保険料）',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '社会保険料等の金額（給与天引き＋国民年金/国保＋iDeCo）',
                  amount: selectedRecord.socialInsuranceTotalDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '生命保険料控除額（新旧合算上限12万円）',
                  amount: selectedRecord.lifeInsuranceDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '地震保険料控除額（上限5万円）',
                  amount: selectedRecord.earthquakeInsuranceDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '基礎控除額（合計所得金額判定）',
                  amount: selectedRecord.basicDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '配偶者（特別）控除額',
                  amount: selectedRecord.spouseDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '扶養控除・特定親族特別控除額',
                  amount: selectedRecord.dependentDeduction,
                ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '本人・障害者・ひとり親・寡婦・勤労学生控除',
                  amount: selectedRecord.personalAttributeDeduction,
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '所得控除の額の合計額',
                  amount: selectedRecord.totalIncomeDeductions,
                  isEmphasized: true,
                ),
              ],
            ),
          ),
          if (selectedRecord.certificateImageIds.isNotEmpty) ...[
            const SizedBox(height: 14),
            SohoSectionHeader(
              palette: palette,
              icon: Icons.attach_file_rounded,
              title:
                  '添付された控除証明書・源泉徴収票 (${selectedRecord.certificateImageIds.length}件)',
            ),
            SohoGroupedCard(
              palette: palette,
              child: Column(
                children: selectedRecord.certificateImageIds
                    .asMap()
                    .entries
                    .map((entry) {
                      final idx = entry.key;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.description_outlined,
                          color: palette.primary,
                        ),
                        title: Text(
                          '添付証明書 #${idx + 1}（タップで拡大確認）',
                          style: typo.bodySmall,
                        ),
                        trailing: Icon(
                          Icons.visibility_outlined,
                          color: palette.primary,
                          size: 18,
                        ),
                        onTap: () => showCertificatePreviewDialog(
                          context: context,
                          palette: palette,
                          tenantId: appSettings.tenantId,
                          imageIds: selectedRecord.certificateImageIds,
                          initialIndex: idx,
                        ),
                      );
                    })
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 14),
          SohoSectionHeader(
            palette: palette,
            icon: Icons.calendar_month_rounded,
            title:
                '${selectedRecord.yearKey}年中 支給給与明細の集計根拠 (${targetYearPayrolls.length}ヶ月分)',
            trailing: canEdit
                ? GestureDetector(
                    onTap: () async {
                      await notifier.syncCurrentYearWithPayroll(
                        isUserTriggered: true,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('最新の給与台帳（1〜12月支給分）から集計値を再同期しました'),
                        ),
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 13,
                          color: palette.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '給与台帳から再集計',
                          style: typo.caption.copyWith(
                            color: palette.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  )
                : null,
          ),
          SohoGroupedCard(
            palette: palette,
            child: targetYearPayrolls.isEmpty
                ? Text(
                    '対象年（${selectedRecord.yearKey}年1月〜12月支給日）の給与明細がまだ登録されていません。',
                    style: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                  )
                : Column(
                    children: [
                      ...targetYearPayrolls.map((p) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '${p.monthKey.replaceAll('-', '年')}月分 (支給 ${DateFormat('MM/dd').format(p.scheduledPayDate)})',
                                  style: typo.bodySmall,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '支給 ${CurrencyFormatter.format(p.grossPay)}',
                                  textAlign: TextAlign.right,
                                  style: typo.caption.copyWith(
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '社保 ${CurrencyFormatter.format(p.totalSocialInsurance)}',
                                  textAlign: TextAlign.right,
                                  style: typo.caption.copyWith(
                                    fontFamily: 'Monospace',
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '源泉 ${CurrencyFormatter.format(p.incomeTax)}',
                                  textAlign: TextAlign.right,
                                  style: typo.caption.copyWith(
                                    fontFamily: 'Monospace',
                                    color: palette.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      Divider(color: palette.border, height: 14),
                      SohoKeyValueRow(
                        palette: palette,
                        label: '給与台帳 源泉所得税 合計',
                        amount: targetYearPayrolls.fold(
                          0.0,
                          (sum, p) => sum + p.incomeTax,
                        ),
                        isEmphasized: true,
                      ),
                    ],
                  ),
          ),
          if ((selectedRecord.memo ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            SohoSectionHeader(palette: palette, title: '備考・特記事項（源泉徴収票摘要欄）'),
            SohoGroupedCard(
              palette: palette,
              child: Text(selectedRecord.memo!, style: typo.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showRejectDialog(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
    YearEndTaxNotifier notifier,
    YearEndTaxRecord record,
  ) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text('年末調整の差し戻し', style: typo.titleMedium),
        content: TextField(
          controller: reasonCtrl,
          style: typo.bodyMedium,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: '差し戻し理由',
            labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
            hintText: '例: 生命保険料控除証明書の添付が不足しています',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(
              'キャンセル',
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.critical,
              foregroundColor: palette.onPrimary,
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(
              '差し戻す',
              style: typo.bodySmall.copyWith(
                color: palette.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && reasonCtrl.text.trim().isNotEmpty) {
      await notifier.rejectRecord(record, reasonCtrl.text.trim());
    }
    reasonCtrl.dispose();
  }
}

/// 📎 控除証明書・源泉徴収票 拡大プレビューダイアログ（YearEndTaxEditSheet からも共通利用）
Future showCertificatePreviewDialog({
  required BuildContext context,
  required AppThemePalette palette,
  required String tenantId,
  required List imageIds,
  int initialIndex = 0,
}) async {
  if (imageIds.isEmpty) return;
  int currentIndex = initialIndex.clamp(0, imageIds.length - 1);
  await showDialog(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentBlobId = imageIds[currentIndex];
          return Consumer(
            builder: (consumerCtx, ref, _) {
              final appSettings = ref.watch(settingsProvider);
              final typo = SohoTypography(
                palette: palette,
                scale: appSettings.fontScale,
              );
              final storage = ref.read(receiptStorageRepositoryProvider);
              return Dialog(
                backgroundColor: palette.card,
                insetPadding: const EdgeInsets.all(20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 680,
                    maxHeight: 760,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '添付証明書プレビュー (${currentIndex + 1} / ${imageIds.length})',
                                style: typo.titleMedium,
                              ),
                            ),
                            if (imageIds.length > 1) ...[
                              IconButton(
                                icon: const Icon(Icons.chevron_left_rounded),
                                onPressed: currentIndex > 0
                                    ? () => setDialogState(() => currentIndex--)
                                    : null,
                              ),
                              IconButton(
                                icon: const Icon(Icons.chevron_right_rounded),
                                onPressed: currentIndex < imageIds.length - 1
                                    ? () => setDialogState(() => currentIndex++)
                                    : null,
                              ),
                            ],
                            IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.pop(dialogCtx),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: palette.border),
                      Expanded(
                        child: FutureBuilder<Uint8List?>(
                          future: storage.loadBinary(
                            tenantId: tenantId,
                            blobId: currentBlobId,
                          ),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            final bytes = snapshot.data;
                            if (bytes == null || bytes.isEmpty) {
                              return Center(
                                child: Text(
                                  '画像データを読み込めませんでした',
                                  style: typo.bodyMedium.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              );
                            }
                            return InteractiveViewer(
                              minScale: 0.5,
                              maxScale: 4.0,
                              child: Center(
                                child: Image.memory(bytes, fit: BoxFit.contain),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    },
  );
}
