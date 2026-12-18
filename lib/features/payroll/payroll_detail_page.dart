// ==========================================
// FILE: lib/features/payroll/payroll_detail_page.dart (1/4)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/soho_common_widgets.dart' hide SohoStatusBadge;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../../core/widgets/soho_target_user_selector_pill.dart';
import '../../core/widgets/soho_view_mode_toggle.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';
import 'services/payroll_pdf_service.dart';

/// 👔 給与・役員報酬 閲覧・詳細画面 (PayrollDetailPage - 個人/チームモード・月指定・給与/賞与グルーピング対応)
class PayrollDetailPage extends ConsumerStatefulWidget {
  final int? fiscalEndMonth;
  final bool? initialTeamMode;

  const PayrollDetailPage({
    super.key,
    this.fiscalEndMonth,
    this.initialTeamMode,
  });

  @override
  ConsumerState<PayrollDetailPage> createState() => PayrollDetailPageState();
}

class PayrollDetailPageState extends ConsumerState<PayrollDetailPage> {
  bool _isTeamMode = false;
  String? _teamFilterUserId; // null = 「全員」、指定時は該当受給者のみ
  String? _teamFilterMonthKey; // null = 「年度全体」、指定時は該当月（初期値: 当月）
  int selectedFiscalYear = DateTime.now().year;
  String? selectedMonthKey;
  String? _selectedRecordId;
  bool initializedFiscalYear = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appSettings = ref.read(settingsProvider);
      final effectiveEnd =
          widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
      final now = DateTime.now();
      final currentMk = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      setState(() {
        _isTeamMode =
            appSettings.canSwitchTargetUser && (widget.initialTeamMode ?? true);
        selectedFiscalYear = resolveFiscalYearForDate(now, effectiveEnd);
        _teamFilterMonthKey = currentMk;
        selectedMonthKey = currentMk;
        initializedFiscalYear = true;
      });
    });
  }

  int resolveFiscalYearForDate(DateTime date, int fiscalEndMonth) {
    if (fiscalEndMonth == 12) return date.year;
    return date.month > fiscalEndMonth ? date.year : date.year - 1;
  }

  List<String> buildFiscalMonthKeys(int fiscalYear, int fiscalEndMonth) {
    final List<String> keys = <String>[];
    if (fiscalEndMonth == 12) {
      for (int m = 1; m <= 12; m++) {
        keys.add('$fiscalYear-${m.toString().padLeft(2, '0')}');
      }
      return keys;
    }
    final int startMonth = fiscalEndMonth + 1;
    for (int i = 0; i < 12; i++) {
      final int rawMonth = startMonth + i;
      final int year = rawMonth <= 12 ? fiscalYear : fiscalYear + 1;
      final int month = rawMonth <= 12 ? rawMonth : rawMonth - 12;
      keys.add('$year-${month.toString().padLeft(2, '0')}');
    }
    return keys;
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (2/4)
  // ==========================================
  String resolveUserDisplayName(AppSettings appSettings, String uid) {
    for (final m in appSettings.members) {
      if (m.userId == uid) {
        if (m.employeeName.trim().isNotEmpty) return m.employeeName.trim();
        if (m.displayName.trim().isNotEmpty) return m.displayName.trim();
      }
    }
    if (uid == appSettings.userId &&
        appSettings.employeeName.trim().isNotEmpty) {
      return appSettings.employeeName.trim();
    }
    return '管理者';
  }

  int resolveUserDependentsCount(AppSettings appSettings, String uid) {
    for (final m in appSettings.members) {
      if (m.userId == uid) return m.dependentsCount;
    }
    if (uid == appSettings.userId) return appSettings.dependentsCount;
    return 0;
  }

  List<String> resolveActiveMemberIds(AppSettings appSettings) {
    final ids = <String>[];
    final seen = <String>{};
    for (final m in appSettings.activeMembers) {
      if (seen.add(m.userId)) {
        ids.add(m.userId);
      }
    }
    if (seen.add(appSettings.userId)) {
      ids.insert(0, appSettings.userId);
    }
    return ids;
  }

  Widget buildPayrollStatusBadge(
    PayrollStatus? status,
    AppThemePalette palette,
  ) {
    if (status == null) {
      return SohoStatusBadge(label: '未作成', color: palette.textSecondary);
    }
    switch (status) {
      case PayrollStatus.paid:
        return SohoStatusBadge(label: status.label, color: palette.success);
      case PayrollStatus.reserved:
        return SohoStatusBadge(label: status.label, color: palette.primary);
      case PayrollStatus.planned:
        return SohoStatusBadge(
          label: status.label,
          color: palette.textSecondary,
        );
    }
  }

  Future<void> openPayslipPdfPreview(
    BuildContext context,
    PayrollRecord record,
    AppSettings appSettings,
  ) async {
    final pdfBytes = await PayrollPdfService.generatePayslipPdf(
      record: record,
      appSettings: appSettings,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (BuildContext _) => SohoDocumentPreviewPage(
          title: record.isBonus
              ? '${record.effectiveTitle} 支払明細書'
              : '${record.monthKey.replaceAll('-', '年')}月分 給与支払明細書',
          fileName: record.isBonus
              ? 'bonus_${record.displayCode}.pdf'
              : 'payslip_${record.monthKey}.pdf',
          buildPdf: () async => pdfBytes,
        ),
      ),
    );
  }

  Future<void> openExpenseLinkPicker(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
    PayrollRecord record,
    List<ExpenseRecord> unsettledExpenses,
  ) async {
    final Set<String> selectedIds = <String>{};
    String keyword = '';

    await showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (BuildContext sheetCtx) => StatefulBuilder(
        builder: (BuildContext sheetCtx, StateSetter setSheetState) {
          final filtered = unsettledExpenses.where((e) {
            if (keyword.trim().isEmpty) return true;
            final q = keyword.toLowerCase();
            return e.title.toLowerCase().contains(q) ||
                e.vendor.toLowerCase().contains(q) ||
                e.category.toLowerCase().contains(q) ||
                e.displayCode.toLowerCase().contains(q);
          }).toList();
          // ==========================================
          // FILE: lib/features/payroll/payroll_detail_page.dart (3/4)
          // ==========================================
          double selectedSum = 0.0;
          for (final e in unsettledExpenses) {
            if (selectedIds.contains(e.id)) selectedSum += e.amount;
          }

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '未精算の個人立替経費を紐づけ',
                        style: typo.titleMedium.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                      ),
                    ],
                  ),
                  TextField(
                    decoration: InputDecoration(
                      hintText: '件名・支払先・科目・管理番号で検索',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                      filled: true,
                      fillColor: palette.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                    onChanged: (v) => setSheetState(() => keyword = v),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                '紐づけ可能な未精算経費がありません',
                                style: typo.bodySmall.copyWith(
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (context, idx) {
                              final item = filtered[idx];
                              final checked = selectedIds.contains(item.id);
                              return CheckboxListTile(
                                dense: true,
                                value: checked,
                                activeColor: palette.primary,
                                title: Text(
                                  item.title,
                                  style: typo.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${DateFormat('yyyy/MM/dd').format(item.date)} ・ ${item.category} ・ ${item.vendor}',
                                  style: typo.caption,
                                ),
                                secondary: Text(
                                  CurrencyFormatter.format(item.amount),
                                  style: typo.bodySmall.copyWith(
                                    fontFamily: 'Monospace',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onChanged: (val) {
                                  setSheetState(() {
                                    if (val == true) {
                                      selectedIds.add(item.id);
                                    } else {
                                      selectedIds.remove(item.id);
                                    }
                                  });
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '選択中: ${selectedIds.length}件',
                        style: typo.bodySmall,
                      ),
                      Text(
                        '合算精算額: ${CurrencyFormatter.format(selectedSum)}',
                        style: typo.bodyMedium.copyWith(
                          fontWeight: FontWeight.bold,
                          color: palette.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: selectedIds.isEmpty
                        ? null
                        : () async {
                            await ref
                                .read(payrollProvider.notifier)
                                .linkExpensesToMonth(
                                  targetUserId: record.userId,
                                  monthKey: record.monthKey,
                                  expenseIds: selectedIds.toList(),
                                );
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          },
                    child: const Text('選択した経費を給与合算して精算する'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payrollState = ref.watch(payrollProvider);
    final notifier = ref.read(payrollProvider.notifier);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final accSettings = ref.watch(accountingSettingsProvider);
    final expensesMap = ref.watch(expenseProvider);

    final effectiveEndMonth =
        widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
    final fiscalYear = initializedFiscalYear
        ? selectedFiscalYear
        : resolveFiscalYearForDate(DateTime.now(), effectiveEndMonth);
    final monthKeys = buildFiscalMonthKeys(fiscalYear, effectiveEndMonth);
    final isClosedFiscalYear = accSettings.closedFiscalYears.contains(
      fiscalYear,
    );

    final bool canManageTeam = appSettings.canSwitchTargetUser;
    final bool isTeamMode = canManageTeam && _isTeamMode;
    final List<String> activeMemberIds = resolveActiveMemberIds(appSettings);

    // チームモード時の対象月キー解決（年度切替時に該当年度内の月かチェック）
    final String? effectiveTeamMonthKey =
        (isTeamMode &&
            _teamFilterMonthKey != null &&
            monthKeys.contains(_teamFilterMonthKey))
        ? _teamFilterMonthKey
        : null;

    final String activeUid = isTeamMode
        ? (_teamFilterUserId ?? appSettings.userId)
        : appSettings.userId;

    final allActiveRecords = payrollState.records
        .where((r) => !r.isDeleted)
        .toList();

    // モード・月・対象者別のレコード抽出
    final List<PayrollRecord> scopedRecords = allActiveRecords.where((r) {
      if (!monthKeys.contains(r.monthKey)) return false;
      if (!isTeamMode) {
        return r.userId == appSettings.userId;
      }
      if (_teamFilterUserId != null && r.userId != _teamFilterUserId) {
        return false;
      }
      if (_teamFilterUserId == null && effectiveTeamMonthKey != null) {
        return r.monthKey == effectiveTeamMonthKey;
      }
      return true;
    }).toList();

    // 個人モード用KPI（自分の年度累計）
    double personalGrossTotal = 0.0;
    double personalDeductionsTotal = 0.0;
    double personalNetPayTotal = 0.0;

    // チーム集計モード用KPI（選択月または年度全体の会社全体合計）
    double teamGrossTotal = 0.0;
    double teamSocialInsTotal = 0.0;
    double teamIncomeTaxTotal = 0.0;

    for (final r in scopedRecords) {
      personalGrossTotal += r.grossPay;
      personalDeductionsTotal += r.totalDeductions;
      personalNetPayTotal += r.netPay;

      teamGrossTotal += r.grossPay;
      teamSocialInsTotal += r.totalSocialInsurance;
      teamIncomeTaxTotal += r.incomeTax;
    }

    // 「月指定 × 全員」表示時に未作成メンバーがいる場合、マスタ予定額も参考集計へ加算
    if (isTeamMode &&
        _teamFilterUserId == null &&
        effectiveTeamMonthKey != null) {
      for (final uid in activeMemberIds) {
        final hasMonthly = scopedRecords.any(
          (r) => !r.isBonus && r.userId == uid,
        );
        if (!hasMonthly) {
          final master = payrollState.getMasterOrDefault(
            uid,
            appSettings.tenantId,
          );
          final gross = master.defaultBaseSalary + master.defaultAllowances;
          final autoTax = payrollState.settings.useAutoIncomeTax
              ? PayrollCalculator.calculateWithholdingIncomeTax(
                  monthKey: effectiveTeamMonthKey,
                  grossPay: gross,
                  socialInsuranceTotal: master.totalSocialInsurance,
                  dependentsCount: resolveUserDependentsCount(appSettings, uid),
                )
              : master.defaultIncomeTax;
          teamGrossTotal += gross;
          teamSocialInsTotal += master.totalSocialInsurance;
          teamIncomeTaxTotal += autoTax;
        }
      }
    }
    // ==========================================
    // FILE: lib/features/payroll/payroll_detail_page.dart (4/6)
    // ==========================================
    final activeMonthKey =
        (selectedMonthKey != null && monthKeys.contains(selectedMonthKey))
        ? selectedMonthKey!
        : monthKeys.first;

    // 選択中レコードの解決（2ペイン詳細表示用）
    PayrollRecord? selectedRecord;
    if (_selectedRecordId != null) {
      selectedRecord = scopedRecords
          .where((r) => r.id == _selectedRecordId)
          .firstOrNull;
    }
    selectedRecord ??= scopedRecords
        .where((r) => r.monthKey == activeMonthKey)
        .firstOrNull;
    selectedRecord ??= scopedRecords.firstOrNull;

    final List<ExpenseRecord> unsettledExpenses = expensesMap.values
        .where(
          (e) =>
              !e.isDeleted &&
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled &&
              e.userId == (selectedRecord?.userId ?? activeUid),
        )
        .toList();

    final bool isWide = ResponsiveHelper.isTwoPane(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.payroll,
        title: '給与・役員報酬',
        actions: [
          if (canManageTeam)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: SohoViewModeToggle(
                palette: palette,
                isTeamMode: _isTeamMode,
                onChanged: (bool nextTeamMode) {
                  setState(() {
                    _isTeamMode = nextTeamMode;
                    _selectedRecordId = null;
                    if (!nextTeamMode) {
                      _teamFilterUserId = null;
                    }
                  });
                },
              ),
            ),
          if (isTeamMode && !isClosedFiscalYear)
            IconButton(
              icon: Icon(Icons.bolt_rounded, color: palette.primary),
              tooltip:
                  (_teamFilterUserId == null && effectiveTeamMonthKey != null)
                  ? '${effectiveTeamMonthKey.replaceAll('-', '年')}月分 全員一括作成'
                  : '12ヶ月一括生成',
              onPressed: () async {
                if (_teamFilterUserId == null &&
                    effectiveTeamMonthKey != null) {
                  int createdCount = 0;
                  for (final uid in activeMemberIds) {
                    final existing = payrollState.findRecord(
                      uid,
                      effectiveTeamMonthKey,
                    );
                    if (existing == null) {
                      await notifier.ensureRecordForMonth(
                        targetUserId: uid,
                        monthKey: effectiveTeamMonthKey,
                      );
                      createdCount++;
                    }
                  }
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        createdCount > 0
                            ? '${effectiveTeamMonthKey.replaceAll('-', '年')}月分の給与下書きを$createdCount名分作成しました'
                            : '全員分の当月給与明細はすでに作成済みです',
                      ),
                    ),
                  );
                  return;
                }

                final targetIds = _teamFilterUserId != null
                    ? <String>[_teamFilterUserId!]
                    : activeMemberIds;
                int totalCount = 0;
                for (final uid in targetIds) {
                  totalCount += await notifier.generateFiscalYearRecords(
                    fiscalYear: fiscalYear,
                    fiscalEndMonth: effectiveEndMonth,
                    targetUserId: uid,
                  );
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      totalCount > 0
                          ? '$fiscalYear年度の給与下書きを$totalCount件生成しました'
                          : '新規生成する対象月はありません（作成済み）',
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: isWide
          ? SohoMasterDetailLayout(
              palette: palette,
              masterWidth: 420.0,
              maxDetailWidth: 760.0,
              masterPane: _buildMasterListPane(
                context: context,
                palette: palette,
                typo: typo,
                appSettings: appSettings,
                payrollState: payrollState,
                notifier: notifier,
                fiscalYear: fiscalYear,
                effectiveEndMonth: effectiveEndMonth,
                monthKeys: monthKeys,
                activeMemberIds: activeMemberIds,
                effectiveTeamMonthKey: effectiveTeamMonthKey,
                isClosedFiscalYear: isClosedFiscalYear,
                isTeamMode: isTeamMode,
                scopedRecords: scopedRecords,
                personalGrossTotal: personalGrossTotal,
                personalDeductionsTotal: personalDeductionsTotal,
                personalNetPayTotal: personalNetPayTotal,
                teamGrossTotal: teamGrossTotal,
                teamSocialInsTotal: teamSocialInsTotal,
                teamIncomeTaxTotal: teamIncomeTaxTotal,
                selectedRecord: selectedRecord,
                isWide: true,
              ),
              detailPane: selectedRecord == null
                  ? const SizedBox.shrink()
                  : _buildDetailPane(
                      context: context,
                      palette: palette,
                      typo: typo,
                      appSettings: appSettings,
                      notifier: notifier,
                      record: selectedRecord,
                      unsettledExpenses: unsettledExpenses,
                      isClosedFiscalYear: isClosedFiscalYear,
                      isTeamMode: isTeamMode,
                    ),
            )
          : _buildMasterListPane(
              context: context,
              palette: palette,
              typo: typo,
              appSettings: appSettings,
              payrollState: payrollState,
              notifier: notifier,
              fiscalYear: fiscalYear,
              effectiveEndMonth: effectiveEndMonth,
              monthKeys: monthKeys,
              activeMemberIds: activeMemberIds,
              effectiveTeamMonthKey: effectiveTeamMonthKey,
              isClosedFiscalYear: isClosedFiscalYear,
              isTeamMode: isTeamMode,
              scopedRecords: scopedRecords,
              personalGrossTotal: personalGrossTotal,
              personalDeductionsTotal: personalDeductionsTotal,
              personalNetPayTotal: personalNetPayTotal,
              teamGrossTotal: teamGrossTotal,
              teamSocialInsTotal: teamSocialInsTotal,
              teamIncomeTaxTotal: teamIncomeTaxTotal,
              selectedRecord: selectedRecord,
              isWide: false,
            ),
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (5/6)
  // ==========================================
  Widget _buildMasterListPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required PayrollState payrollState,
    required PayrollNotifier notifier,
    required int fiscalYear,
    required int effectiveEndMonth,
    required List<String> monthKeys,
    required List<String> activeMemberIds,
    required String? effectiveTeamMonthKey,
    required bool isClosedFiscalYear,
    required bool isTeamMode,
    required List<PayrollRecord> scopedRecords,
    required double personalGrossTotal,
    required double personalDeductionsTotal,
    required double personalNetPayTotal,
    required double teamGrossTotal,
    required double teamSocialInsTotal,
    required double teamIncomeTaxTotal,
    required PayrollRecord? selectedRecord,
    required bool isWide,
  }) {
    final String teamPeriodLabel = effectiveTeamMonthKey != null
        ? '${effectiveTeamMonthKey.replaceAll('-', '年')}月分'
        : '$fiscalYear年度全体';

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
                onPressed: () {
                  setState(() {
                    selectedFiscalYear = fiscalYear - 1;
                    _selectedRecordId = null;
                  });
                },
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$fiscalYear年度 給与・役員報酬',
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '対象期間: ${monthKeys.first.replaceAll('-', '/')} 〜 ${monthKeys.last.replaceAll('-', '/')} 分',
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
                onPressed: () {
                  setState(() {
                    selectedFiscalYear = fiscalYear + 1;
                    _selectedRecordId = null;
                  });
                },
              ),
            ],
          ),
        ),
        if (isTeamMode) ...[
          const SizedBox(height: 8),
          SohoTargetUserSelectorPill(
            key: ValueKey(
              'payroll_target_${appSettings.activeMemberId}_${appSettings.activeMembers.length}_$fiscalYear',
            ),
            palette: palette,
            includeAllOption: true,
            selectedUserId: _teamFilterUserId,
            onSelected: (String? newUserId) {
              setState(() {
                _teamFilterUserId = newUserId;
                _selectedRecordId = null;
              });
            },
          ),
          if (_teamFilterUserId == null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        '年度全体',
                        style: typo.caption.copyWith(
                          fontWeight: FontWeight.bold,
                          color: effectiveTeamMonthKey == null
                              ? palette.onPrimary
                              : palette.textPrimary,
                        ),
                      ),
                      selected: effectiveTeamMonthKey == null,
                      selectedColor: palette.primary,
                      backgroundColor: palette.card,
                      side: BorderSide(
                        color: effectiveTeamMonthKey == null
                            ? palette.primary
                            : palette.border,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _teamFilterMonthKey = null;
                          _selectedRecordId = null;
                        });
                      },
                    ),
                  ),
                  ...monthKeys.map((mk) {
                    final isSelected = effectiveTeamMonthKey == mk;
                    final mInt = int.tryParse(mk.split('-').last) ?? 1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          '$mInt月分',
                          style: typo.caption.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? palette.onPrimary
                                : palette.textPrimary,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: palette.primary,
                        backgroundColor: palette.card,
                        side: BorderSide(
                          color: isSelected ? palette.primary : palette.border,
                        ),
                        onSelected: (_) {
                          setState(() {
                            _teamFilterMonthKey = mk;
                            selectedMonthKey = mk;
                            _selectedRecordId = null;
                          });
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
        if (isClosedFiscalYear) ...[
          const SizedBox(height: 8),
          SohoLockBanner(
            palette: palette,
            message: '会計年度繰越済みの確定年度のため、給与データの編集・支払確定はできません。',
          ),
        ],
        const SizedBox(height: 10),
        SohoGroupedCard(
          palette: palette,
          child: Row(
            children: [
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: isTeamMode ? '$teamPeriodLabel 総支給合計' : '自分の総支給額',
                  value: CurrencyFormatter.format(
                    isTeamMode ? teamGrossTotal : personalGrossTotal,
                  ),
                  valueColor: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: isTeamMode ? '法定福利費(社保)合計' : '自分の控除合計',
                  value: CurrencyFormatter.format(
                    isTeamMode ? teamSocialInsTotal : personalDeductionsTotal,
                  ),
                  valueColor: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SohoSummaryMetricCard(
                  palette: palette,
                  label: isTeamMode ? '源泉所得税預り金合計' : '自分の差引支給額',
                  value: CurrencyFormatter.format(
                    isTeamMode ? teamIncomeTaxTotal : personalNetPayTotal,
                  ),
                  valueColor: palette.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (isTeamMode)
          ..._buildTeamGroupedSections(
            context: context,
            palette: palette,
            typo: typo,
            appSettings: appSettings,
            payrollState: payrollState,
            notifier: notifier,
            fiscalYear: fiscalYear,
            monthKeys: monthKeys,
            activeMemberIds: activeMemberIds,
            effectiveTeamMonthKey: effectiveTeamMonthKey,
            scopedRecords: scopedRecords,
            selectedRecord: selectedRecord,
            isClosedFiscalYear: isClosedFiscalYear,
            effectiveEndMonth: effectiveEndMonth,
            isWide: isWide,
          )
        else ...[
          SohoSectionHeader(palette: palette, title: '自分の月別給与・賞与履歴（12ヶ月）'),
          ...monthKeys.expand((monthKey) {
            final monthRecs =
                scopedRecords.where((r) => r.monthKey == monthKey).toList()
                  ..sort(
                    (a, b) => (a.isBonus ? 1 : 0).compareTo(b.isBonus ? 1 : 0),
                  );
            final monthLabel = '${monthKey.replaceAll('-', '年')}月分';
            if (monthRecs.isEmpty) {
              return [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SohoAdaptiveRecordTile(
                    palette: palette,
                    dateLabel: monthLabel,
                    statusBadge: buildPayrollStatusBadge(null, palette),
                    title: '給与明細 未作成',
                    amountText: '未転記',
                    subtitle: '該当月の給与明細はまだ作成されていません',
                    isDimmed: true,
                  ),
                ),
              ];
            }
            return monthRecs.map((rec) {
              final bool isSelected = isWide && (selectedRecord?.id == rec.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SohoAdaptiveRecordTile(
                  palette: palette,
                  dateLabel: rec.isBonus
                      ? '$monthLabel ・ ${rec.effectiveTitle}'
                      : monthLabel,
                  displayCode: rec.displayCode,
                  statusBadge: buildPayrollStatusBadge(
                    rec.payrollStatus,
                    palette,
                  ),
                  tags: [
                    if (rec.isBonus)
                      SohoTagBadge(label: '賞与', color: palette.primary),
                  ],
                  title:
                      '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
                  amountText: CurrencyFormatter.format(rec.netPay),
                  subtitle:
                      '総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}${rec.reimbursedExpenseTotal > 0 ? ' ＋ 立替精算 ${CurrencyFormatter.format(rec.reimbursedExpenseTotal)}' : ''}',
                  isSelected: isSelected,
                  onTap: () async {
                    if (isWide) {
                      setState(() {
                        selectedMonthKey = monthKey;
                        _selectedRecordId = (_selectedRecordId == rec.id)
                            ? null
                            : rec.id;
                      });
                      return;
                    }
                    await openPayslipPdfPreview(context, rec, appSettings);
                  },
                ),
              );
            });
          }),
        ],
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (6/6)
  // ==========================================
  Widget _buildGroupSectionBanner({
    required AppThemePalette palette,
    required SohoTypography typo,
    required IconData icon,
    required String title,
    required String countLabel,
    required double totalNetPay,
    Color? accentColor,
  }) {
    final color = accentColor ?? palette.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: palette.isLight ? 0.10 : 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$title（$countLabel）',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: typo.caption.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '差引支給計 ${CurrencyFormatter.format(totalNetPay)}',
            style: typo.caption.copyWith(
              color: color,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTeamGroupedSections({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required PayrollState payrollState,
    required PayrollNotifier notifier,
    required int fiscalYear,
    required List<String> monthKeys,
    required List<String> activeMemberIds,
    required String? effectiveTeamMonthKey,
    required List<PayrollRecord> scopedRecords,
    required PayrollRecord? selectedRecord,
    required bool isClosedFiscalYear,
    required int effectiveEndMonth,
    required bool isWide,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    String? buildOverdueWarning(PayrollRecord rec) {
      if (rec.payrollStatus == PayrollStatus.paid) return null;
      final payDay = DateTime(
        rec.scheduledPayDate.year,
        rec.scheduledPayDate.month,
        rec.scheduledPayDate.day,
      );
      if (today.isAfter(payDay)) {
        final dateStr = DateFormat('yyyy/MM/dd').format(payDay);
        return '支給予定日（$dateStr）を超過しています（現在: ${rec.payrollStatus.label}）';
      }
      return null;
    }

    Future<void> handleRecordTap(PayrollRecord rec) async {
      if (isWide) {
        setState(() {
          selectedMonthKey = rec.monthKey;
          _selectedRecordId = (_selectedRecordId == rec.id) ? null : rec.id;
        });
        return;
      }
      setState(() => selectedMonthKey = rec.monthKey);
      await showSohoAdaptiveSheet<void>(
        context: context,
        palette: palette,
        isWide: true,
        builder: (BuildContext _) => PayrollEditSheet(
          recordId: rec.id,
          closedFiscalYears: ref
              .read(accountingSettingsProvider)
              .closedFiscalYears,
          fiscalEndMonth: effectiveEndMonth,
        ),
      );
    }

    // ------------------------------------------------------------------
    // パターン 1: 「月指定 × 全員」表示（1行×人数で自動展開 ＋ 給与/賞与グループ分離）
    // ------------------------------------------------------------------
    if (_teamFilterUserId == null && effectiveTeamMonthKey != null) {
      final monthLabel = '${effectiveTeamMonthKey.replaceAll('-', '年')}月分';
      final monthlyRecs = scopedRecords
          .where((r) => !r.isBonus && r.monthKey == effectiveTeamMonthKey)
          .toList();
      final bonusRecs =
          scopedRecords
              .where((r) => r.isBonus && r.monthKey == effectiveTeamMonthKey)
              .toList()
            ..sort((a, b) {
              final nameA = resolveUserDisplayName(appSettings, a.userId);
              final nameB = resolveUserDisplayName(appSettings, b.userId);
              return nameA.compareTo(nameB);
            });

      double monthlyNetSum = 0.0;
      final List<Widget> monthlyTiles = <Widget>[];

      for (final uid in activeMemberIds) {
        final memberName = resolveUserDisplayName(appSettings, uid);
        final rec = monthlyRecs.where((r) => r.userId == uid).firstOrNull;

        if (rec != null) {
          monthlyNetSum += rec.netPay;
          final bool isSelected = isWide && (selectedRecord?.id == rec.id);
          monthlyTiles.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SohoAdaptiveRecordTile(
                palette: palette,
                dateLabel: '$monthLabel ・ $memberName',
                displayCode: rec.displayCode,
                statusBadge: buildPayrollStatusBadge(
                  rec.payrollStatus,
                  palette,
                ),
                title:
                    '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
                amountText: CurrencyFormatter.format(rec.netPay),
                subtitle:
                    '総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}${rec.reimbursedExpenseTotal > 0 ? ' ＋ 立替精算 ${CurrencyFormatter.format(rec.reimbursedExpenseTotal)}' : ''}',
                isSelected: isSelected,
                warningMessage: buildOverdueWarning(rec),
                onTap: () => handleRecordTap(rec),
              ),
            ),
          );
        } else {
          // 未作成メンバーもマスタ予定見込額を表示し、タップ即作成・編集可能
          final master = payrollState.getMasterOrDefault(
            uid,
            appSettings.tenantId,
          );
          final gross = master.defaultBaseSalary + master.defaultAllowances;
          final autoTax = payrollState.settings.useAutoIncomeTax
              ? PayrollCalculator.calculateWithholdingIncomeTax(
                  monthKey: effectiveTeamMonthKey,
                  grossPay: gross,
                  socialInsuranceTotal: master.totalSocialInsurance,
                  dependentsCount: resolveUserDependentsCount(appSettings, uid),
                )
              : master.defaultIncomeTax;
          final residentTax = master.getResidentTaxForYearMonth(
            effectiveTeamMonthKey,
          );
          final estNetPay =
              gross - master.totalSocialInsurance - autoTax - residentTax;
          final estPayDate = PayrollCalculator.calculateScheduledPayDate(
            monthKey: effectiveTeamMonthKey,
            settings: payrollState.settings,
          );
          monthlyNetSum += estNetPay;

          monthlyTiles.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SohoAdaptiveRecordTile(
                palette: palette,
                dateLabel: '$monthLabel ・ $memberName',
                statusBadge: buildPayrollStatusBadge(null, palette),
                title:
                    '予定支給日 ${DateFormat('yyyy/MM/dd').format(estPayDate)}（マスタ見込）',
                amountText: CurrencyFormatter.format(estNetPay),
                subtitle: isClosedFiscalYear
                    ? '確定年度のため新規作成できません'
                    : 'タップして明細を作成・確定（予定総支給 ${CurrencyFormatter.format(gross)}）',
                isDimmed: true,
                onTap: isClosedFiscalYear
                    ? null
                    : () async {
                        final created = await notifier.ensureRecordForMonth(
                          targetUserId: uid,
                          monthKey: effectiveTeamMonthKey,
                        );
                        if (!context.mounted) return;
                        await handleRecordTap(created);
                      },
              ),
            ),
          );
        }
      }

      final double bonusNetSum = bonusRecs.fold<double>(
        0.0,
        (s, b) => s + b.netPay,
      );

      return [
        _buildGroupSectionBanner(
          palette: palette,
          typo: typo,
          icon: Icons.payments_outlined,
          title: '月次給与・役員報酬',
          countLabel: '${activeMemberIds.length}名',
          totalNetPay: monthlyNetSum,
          accentColor: palette.primary,
        ),
        ...monthlyTiles,
        if (bonusRecs.isNotEmpty) ...[
          const SizedBox(height: 6),
          _buildGroupSectionBanner(
            palette: palette,
            typo: typo,
            icon: Icons.card_giftcard_rounded,
            title: '賞与（ボーナス）',
            countLabel: '${bonusRecs.length}件',
            totalNetPay: bonusNetSum,
            accentColor: palette.info,
          ),
          ...bonusRecs.map((rec) {
            final bool isSelected = isWide && (selectedRecord?.id == rec.id);
            final memberName = resolveUserDisplayName(appSettings, rec.userId);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SohoAdaptiveRecordTile(
                palette: palette,
                dateLabel: '$monthLabel ・ $memberName ・ ${rec.effectiveTitle}',
                displayCode: rec.displayCode,
                statusBadge: buildPayrollStatusBadge(
                  rec.payrollStatus,
                  palette,
                ),
                tags: [SohoTagBadge(label: '賞与', color: palette.info)],
                title:
                    '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
                amountText: CurrencyFormatter.format(rec.netPay),
                subtitle:
                    '賞与総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}',
                isSelected: isSelected,
                warningMessage: buildOverdueWarning(rec),
                onTap: () => handleRecordTap(rec),
              ),
            );
          }),
        ],
      ];
    }
    // ------------------------------------------------------------------
    // パターン 2: 特定メンバー選択時（12ヶ月給与タイムライン ＋ 賞与グループ分離）
    // ------------------------------------------------------------------
    if (_teamFilterUserId != null) {
      final targetUid = _teamFilterUserId!;
      final memberName = resolveUserDisplayName(appSettings, targetUid);
      final monthlyRecs = scopedRecords.where((r) => !r.isBonus).toList();
      final bonusRecs = scopedRecords.where((r) => r.isBonus).toList()
        ..sort((a, b) => b.monthKey.compareTo(a.monthKey));
      final double monthlyNetSum = monthlyRecs.fold(
        0.0,
        (s, r) => s + r.netPay,
      );
      final double bonusNetSum = bonusRecs.fold(0.0, (s, b) => s + b.netPay);
      return [
        _buildGroupSectionBanner(
          palette: palette,
          typo: typo,
          icon: Icons.payments_outlined,
          title: '月次給与・役員報酬（$memberName）',
          countLabel: '${monthlyRecs.length}/12ヶ月作成済',
          totalNetPay: monthlyNetSum,
          accentColor: palette.primary,
        ),
        ...monthKeys.map((monthKey) {
          final rec = monthlyRecs
              .where((r) => r.monthKey == monthKey)
              .firstOrNull;
          final monthLabel = '${monthKey.replaceAll('-', '年')}月分';
          final bool isSelected =
              isWide && rec != null && (selectedRecord?.id == rec.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SohoAdaptiveRecordTile(
              palette: palette,
              dateLabel: '$monthLabel ・ $memberName',
              displayCode: rec?.displayCode,
              statusBadge: buildPayrollStatusBadge(rec?.payrollStatus, palette),
              title: rec == null
                  ? '給与明細 未作成'
                  : '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
              amountText: rec == null
                  ? '未転記'
                  : CurrencyFormatter.format(rec.netPay),
              subtitle: rec == null
                  ? 'タップしてマスタから給与計画を作成'
                  : '総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}${rec.reimbursedExpenseTotal > 0 ? ' ＋ 立替精算 ${CurrencyFormatter.format(rec.reimbursedExpenseTotal)}' : ''}',
              isSelected: isSelected,
              isDimmed: rec == null,
              warningMessage: rec != null ? buildOverdueWarning(rec) : null,
              onTap: () async {
                if (rec != null) {
                  await handleRecordTap(rec);
                  return;
                }
                if (isClosedFiscalYear) return;
                final created = await notifier.ensureRecordForMonth(
                  targetUserId: targetUid,
                  monthKey: monthKey,
                );
                if (!context.mounted) return;
                await handleRecordTap(created);
              },
            ),
          );
        }),
        if (bonusRecs.isNotEmpty) ...[
          const SizedBox(height: 6),
          _buildGroupSectionBanner(
            palette: palette,
            typo: typo,
            icon: Icons.card_giftcard_rounded,
            title: '賞与明細（$memberName）',
            countLabel: '${bonusRecs.length}件',
            totalNetPay: bonusNetSum,
            accentColor: palette.info,
          ),
          ...bonusRecs.map((rec) {
            final bool isSelected = isWide && (selectedRecord?.id == rec.id);
            final monthLabel = '${rec.monthKey.replaceAll('-', '年')}月分';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SohoAdaptiveRecordTile(
                palette: palette,
                dateLabel: '$monthLabel ・ ${rec.effectiveTitle}',
                displayCode: rec.displayCode,
                statusBadge: buildPayrollStatusBadge(
                  rec.payrollStatus,
                  palette,
                ),
                tags: [SohoTagBadge(label: '賞与', color: palette.info)],
                title:
                    '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
                amountText: CurrencyFormatter.format(rec.netPay),
                subtitle:
                    '賞与総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}',
                isSelected: isSelected,
                warningMessage: buildOverdueWarning(rec),
                onTap: () => handleRecordTap(rec),
              ),
            );
          }),
        ],
      ];
    }
    // ------------------------------------------------------------------
    // パターン 3: 「年度全体 × 全員」表示（月次給与グループ ＋ 賞与グループ分離）
    // ------------------------------------------------------------------
    if (scopedRecords.isEmpty) {
      return [
        SohoGroupedCard(
          palette: palette,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Text(
                  '$fiscalYear年度の給与明細はまだ作成されていません',
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  '上の月チップから対象月を選ぶと、事前生成なしで全員分を入力・確定できます',
                  textAlign: TextAlign.center,
                  style: typo.caption.copyWith(color: palette.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    int compareRecords(PayrollRecord a, PayrollRecord b) {
      final cmpMonth = b.monthKey.compareTo(a.monthKey);
      if (cmpMonth != 0) return cmpMonth;
      final nameA = resolveUserDisplayName(appSettings, a.userId);
      final nameB = resolveUserDisplayName(appSettings, b.userId);
      return nameA.compareTo(nameB);
    }

    final monthlyAll = scopedRecords.where((r) => !r.isBonus).toList()
      ..sort(compareRecords);
    final bonusAll = scopedRecords.where((r) => r.isBonus).toList()
      ..sort(compareRecords);
    final double monthlyAllNetSum = monthlyAll.fold(
      0.0,
      (s, r) => s + r.netPay,
    );
    final double bonusAllNetSum = bonusAll.fold(0.0, (s, b) => s + b.netPay);
    return [
      if (monthlyAll.isNotEmpty) ...[
        _buildGroupSectionBanner(
          palette: palette,
          typo: typo,
          icon: Icons.payments_outlined,
          title: '月次給与・役員報酬（年度累計）',
          countLabel: '${monthlyAll.length}件',
          totalNetPay: monthlyAllNetSum,
          accentColor: palette.primary,
        ),
        ...monthlyAll.map((rec) {
          final bool isSelected = isWide && (selectedRecord?.id == rec.id);
          final memberName = resolveUserDisplayName(appSettings, rec.userId);
          final monthLabel = '${rec.monthKey.replaceAll('-', '年')}月分';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SohoAdaptiveRecordTile(
              palette: palette,
              dateLabel: '$monthLabel ・ $memberName',
              displayCode: rec.displayCode,
              statusBadge: buildPayrollStatusBadge(rec.payrollStatus, palette),
              title:
                  '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
              amountText: CurrencyFormatter.format(rec.netPay),
              subtitle:
                  '総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}${rec.reimbursedExpenseTotal > 0 ? ' ＋ 立替精算 ${CurrencyFormatter.format(rec.reimbursedExpenseTotal)}' : ''}',
              isSelected: isSelected,
              warningMessage: buildOverdueWarning(rec),
              onTap: () => handleRecordTap(rec),
            ),
          );
        }),
      ],
      if (bonusAll.isNotEmpty) ...[
        const SizedBox(height: 6),
        _buildGroupSectionBanner(
          palette: palette,
          typo: typo,
          icon: Icons.card_giftcard_rounded,
          title: '賞与（年度累計）',
          countLabel: '${bonusAll.length}件',
          totalNetPay: bonusAllNetSum,
          accentColor: palette.info,
        ),
        ...bonusAll.map((rec) {
          final bool isSelected = isWide && (selectedRecord?.id == rec.id);
          final memberName = resolveUserDisplayName(appSettings, rec.userId);
          final monthLabel = '${rec.monthKey.replaceAll('-', '年')}月分';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SohoAdaptiveRecordTile(
              palette: palette,
              dateLabel: '$monthLabel ・ $memberName ・ ${rec.effectiveTitle}',
              displayCode: rec.displayCode,
              statusBadge: buildPayrollStatusBadge(rec.payrollStatus, palette),
              tags: [SohoTagBadge(label: '賞与', color: palette.info)],
              title:
                  '支給日 ${DateFormat('yyyy/MM/dd').format(rec.scheduledPayDate)}',
              amountText: CurrencyFormatter.format(rec.netPay),
              subtitle:
                  '賞与総支給 ${CurrencyFormatter.format(rec.grossPay)} ｜ 控除計 ${CurrencyFormatter.format(rec.totalDeductions)}',
              isSelected: isSelected,
              warningMessage: buildOverdueWarning(rec),
              onTap: () => handleRecordTap(rec),
            ),
          );
        }),
      ],
    ];
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required PayrollNotifier notifier,
    required PayrollRecord record,
    required List<ExpenseRecord> unsettledExpenses,
    required bool isClosedFiscalYear,
    required bool isTeamMode,
  }) {
    final memberName = resolveUserDisplayName(appSettings, record.userId);
    final monthLabel = '${record.monthKey.replaceAll('-', '年')}月分';
    final bool canEdit =
        isTeamMode &&
        !isClosedFiscalYear &&
        record.payrollStatus != PayrollStatus.paid;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            badges: [
              buildPayrollStatusBadge(record.payrollStatus, palette),
              SohoTagBadge(label: memberName, color: palette.primary),
              if (record.isBonus)
                SohoTagBadge(label: record.effectiveTitle, color: palette.info),
            ],
            title: record.isBonus
                ? '$monthLabel ${record.effectiveTitle}明細書（$memberName）'
                : '$monthLabel 給与支払明細書（$memberName）',
            subtitle:
                '支給予定日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(record.scheduledPayDate)}',
            displayCode: record.displayCode,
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
                    '支給・控除編集 / 支払確定',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () async {
                    await showSohoAdaptiveSheet(
                      context: context,
                      palette: palette,
                      isWide: true,
                      builder: (BuildContext _) => PayrollEditSheet(
                        recordId: record.id,
                        closedFiscalYears: ref
                            .read(accountingSettingsProvider)
                            .closedFiscalYears,
                        fiscalEndMonth:
                            widget.fiscalEndMonth ??
                            appSettings.effectiveFiscalEndMonth,
                      ),
                    );
                  },
                ),
              if (canEdit && !record.isBonus && unsettledExpenses.isNotEmpty)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.primary,
                    side: BorderSide(color: palette.primary),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: Text(
                    '立替経費紐づけ (${unsettledExpenses.length}件)',
                    style: typo.bodySmall.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: () => openExpenseLinkPicker(
                    context,
                    palette,
                    typo,
                    record,
                    unsettledExpenses,
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: Text(
                  record.isBonus ? '賞与明細 PDF' : '給与明細 PDF',
                  style: typo.bodySmall,
                ),
                onPressed: () =>
                    openPayslipPdfPreview(context, record, appSettings),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SohoGroupedCard(
            palette: palette,
            borderColor: palette.primary,
            borderWidth: 1.4,
            child: SohoKeyValueRow(
              palette: palette,
              label: record.isBonus ? '賞与 差引支給額（手取り振込額）' : '差引支給額（手取り振込額）',
              amount: record.netPay,
              isEmphasized: true,
              valueColor: palette.primary,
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
                      title: record.isBonus ? '① 賞与支給の部' : '① 支給の部',
                    ),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: record.isBonus ? '賞与総支給額' : '基本給・役員報酬',
                            amount: record.baseSalary,
                          ),
                          if (!record.isBonus) ...[
                            SohoKeyValueRow(
                              palette: palette,
                              label: '残業手当',
                              amount: record.overtimePay,
                            ),
                            SohoKeyValueRow(
                              palette: palette,
                              label: '各種手当',
                              amount: record.allowances,
                            ),
                          ],
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: record.isBonus ? '賞与総支給額 小計' : '課税総支給額 小計',
                            amount: record.grossPay,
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
                    SohoSectionHeader(palette: palette, title: '② 控除の部'),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: '社会保険料合計',
                            amount: record.totalSocialInsurance,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '源泉所得税',
                            amount: record.incomeTax,
                          ),
                          if (!record.isBonus)
                            SohoKeyValueRow(
                              palette: palette,
                              label: '住民税',
                              amount: record.residentTax,
                            ),
                          if (record.otherDeductions > 0)
                            SohoKeyValueRow(
                              palette: palette,
                              label: 'その他控除',
                              amount: record.otherDeductions,
                            ),
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '控除合計',
                            amount: record.totalDeductions,
                            isEmphasized: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(
            palette: palette,
            title: record.isBonus ? '③ 年末調整還付/徴収' : '③ 精算・年末調整還付/徴収',
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                if (!record.isBonus)
                  SohoKeyValueRow(
                    palette: palette,
                    label: '立替経費精算（非課税合算）',
                    amount: record.reimbursedExpenseTotal,
                    showPlusSign: true,
                  ),
                SohoKeyValueRow(
                  palette: palette,
                  label: '年末調整過不足（+還付 / -徴収）',
                  amount: record.yearEndTaxAdjustment,
                  showPlusSign: true,
                ),
              ],
            ),
          ),
          if ((record.memo ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            SohoSectionHeader(palette: palette, title: '備考'),
            SohoGroupedCard(
              palette: palette,
              child: Text(record.memo!, style: typo.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }
}
