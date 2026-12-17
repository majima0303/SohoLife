// ==========================================
// FILE: lib/features/payroll/payroll_detail_page.dart (1/6)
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
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/soho_common_widgets.dart' hide SohoStatusBadge;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../../core/widgets/soho_target_user_selector_pill.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_edit_sheet.dart';
import 'payroll_model.dart';
import 'payroll_pdf_generator.dart';
import 'payroll_provider.dart';

/// 👔 給与・役員報酬 閲覧・詳細画面 (`PayrollDetailPage` - spec_payroll-v7.md 準拠)
class PayrollDetailPage extends ConsumerStatefulWidget {
  final int? fiscalEndMonth;

  const PayrollDetailPage({super.key, this.fiscalEndMonth});

  @override
  ConsumerState<PayrollDetailPage> createState() => PayrollDetailPageState();
}

class PayrollDetailPageState extends ConsumerState<PayrollDetailPage> {
  String? selectedUserId;
  int selectedFiscalYear = DateTime.now().year;
  String? selectedMonthKey;
  bool initializedFiscalYear = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appSettings = ref.read(settingsProvider);
      final effectiveEnd =
          widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
      setState(() {
        selectedUserId = appSettings.userId;
        selectedFiscalYear = resolveFiscalYearForDate(
          DateTime.now(),
          effectiveEnd,
        );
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

  String resolveUserDisplayName(AppSettings settings, String userId) {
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
    final pdfBytes = await PayrollPdfGenerator.generatePayslipPdf(
      record: record,
      appSettings: appSettings,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (BuildContext _) => SohoDocumentPreviewPage(
          title: '${record.monthKey.replaceAll('-', '年')}月分 給与支払明細書',
          fileName: 'payslip_${record.monthKey}.pdf',
          buildPdf: () async => pdfBytes,
        ),
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (2/6)
  // ==========================================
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
      builder: (BuildContext sheetCtx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setSheetState) {
            final filtered = unsettledExpenses.where((e) {
              if (keyword.trim().isEmpty) return true;
              final q = keyword.trim().toLowerCase();
              return e.title.toLowerCase().contains(q) ||
                  e.vendor.toLowerCase().contains(q) ||
                  e.displayCode.toLowerCase().contains(q);
            }).toList()..sort((a, b) => b.date.compareTo(a.date));

            return SohoGlassBottomSheet(
              palette: palette,
              title: '未精算の立替経費を取り込む',
              bottomBar: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: Text(
                    '選択した ${selectedIds.length}件 を給与へ紐づける',
                    style: typo.bodyMedium.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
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
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    style: typo.bodyMedium,
                    decoration: InputDecoration(
                      hintText: '支払先・件名・管理コードで検索...',
                      hintStyle: typo.bodySmall.copyWith(
                        color: palette.textSecondary.withValues(alpha: 0.7),
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onChanged: (v) => setSheetState(() => keyword = v),
                  ),
                  const SizedBox(height: 10),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          '紐づけ可能な未精算の立替経費はありません',
                          style: typo.bodySmall.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    )
                  else
                    ...filtered.map((exp) {
                      final checked = selectedIds.contains(exp.id);
                      return CheckboxListTile(
                        value: checked,
                        activeColor: palette.primary,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${DateFormat('MM/dd').format(exp.date)}  ${exp.title}',
                          style: typo.bodyMedium.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${exp.vendor.isEmpty ? "支払先未記載" : exp.vendor}  (${exp.displayCode})',
                          style: typo.caption.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                        secondary: Text(
                          CurrencyFormatter.format(exp.amount),
                          style: typo.bodyMedium.copyWith(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onChanged: (val) {
                          setSheetState(() {
                            if (val == true) {
                              selectedIds.add(exp.id);
                            } else {
                              selectedIds.remove(exp.id);
                            }
                          });
                        },
                      );
                    }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (3/6)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final payrollState = ref.watch(payrollProvider);
    final notifier = ref.read(payrollProvider.notifier);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);

    final int effectiveFiscalEnd =
        widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;
    final int currentFiscalYear = initializedFiscalYear
        ? selectedFiscalYear
        : resolveFiscalYearForDate(DateTime.now(), effectiveFiscalEnd);
    final String activeUserId = selectedUserId ?? appSettings.userId;

    final bool canEditRole =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;

    final List<String> fiscalMonthKeys = buildFiscalMonthKeys(
      currentFiscalYear,
      effectiveFiscalEnd,
    );
    final String? activeMonthKey =
        (selectedMonthKey != null && fiscalMonthKeys.contains(selectedMonthKey))
        ? selectedMonthKey
        : null;

    final List<PayrollRecord> userYearRecords =
        payrollState.records
            .where(
              (r) =>
                  !r.isDeleted &&
                  r.userId == activeUserId &&
                  fiscalMonthKeys.contains(r.monthKey),
            )
            .toList()
          ..sort((a, b) => a.monthKey.compareTo(b.monthKey));

    PayrollRecord? selectedRecord;
    if (activeMonthKey != null) {
      for (final r in userYearRecords) {
        if (r.monthKey == activeMonthKey) {
          selectedRecord = r;
          break;
        }
      }
    }

    final isExpenseEnabled = appSettings.isModuleEnabled(ModuleType.expense);
    final expensesMap = isExpenseEnabled
        ? ref.watch(expenseProvider)
        : const <String, ExpenseRecord>{};
    final List<ExpenseRecord> unsettledExpenses = expensesMap.values
        .where(
          (e) =>
              !e.isDeleted &&
              e.status == ApprovalStatus.approved &&
              e.isReimbursable &&
              e.settlementStatus == SettlementStatus.unsettled &&
              e.userId == activeUserId,
        )
        .toList();

    final double yearGrossSum = userYearRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.grossPay,
    );
    final double yearDeductionSum = userYearRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.totalDeductions,
    );
    final double yearExpenseSum = userYearRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.reimbursedExpenseTotal,
    );
    final double yearNetSum = userYearRecords.fold<double>(
      0.0,
      (sum, r) => sum + r.netPay,
    );
    final List<int> closedFiscalYears = List<int>.from(
      accSettings.closedFiscalYears,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.payroll,
        title: '給与・役員報酬管理',
        actions: [
          if (canEditRole)
            TextButton.icon(
              onPressed: () async {
                final createdCount = await notifier.generateFiscalYearRecords(
                  fiscalYear: currentFiscalYear,
                  fiscalEndMonth: effectiveFiscalEnd,
                  targetUserId: activeUserId,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      createdCount > 0
                          ? '$currentFiscalYear年度の未作成月（$createdCountヶ月分）を生成しました'
                          : '生成対象の未作成月はありません（確定年度は保護されます）',
                    ),
                  ),
                );
              },
              icon: Icon(Icons.bolt_rounded, size: 16, color: palette.primary),
              label: Text(
                '12ヶ月生成',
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
        maxDetailWidth: 760,
        masterPane: buildMasterPane(
          context: context,
          palette: palette,
          typo: typo,
          currentFiscalYear: currentFiscalYear,
          effectiveFiscalEnd: effectiveFiscalEnd,
          fiscalMonthKeys: fiscalMonthKeys,
          activeMonthKey: activeMonthKey,
          userYearRecords: userYearRecords,
          yearGrossSum: yearGrossSum,
          yearDeductionSum: yearDeductionSum,
          yearExpenseSum: yearExpenseSum,
          yearNetSum: yearNetSum,
          unsettledExpenses: unsettledExpenses,
          canEditRole: canEditRole,
          activeUserId: activeUserId,
          closedFiscalYears: closedFiscalYears,
        ),
        detailPane: buildDetailPane(
          context: context,
          palette: palette,
          typo: typo,
          appSettings: appSettings,
          closedFiscalYears: closedFiscalYears,
          activeMonthKey: activeMonthKey,
          selectedRecord: selectedRecord,
          activeUserId: activeUserId,
          canEditRole: canEditRole,
          expensesMap: expensesMap,
          unsettledExpenses: unsettledExpenses,
        ),
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (4/6)
  // ==========================================
  Widget buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required int currentFiscalYear,
    required int effectiveFiscalEnd,
    required List<String> fiscalMonthKeys,
    required String? activeMonthKey,
    required List<PayrollRecord> userYearRecords,
    required double yearGrossSum,
    required double yearDeductionSum,
    required double yearExpenseSum,
    required double yearNetSum,
    required List<ExpenseRecord> unsettledExpenses,
    required bool canEditRole,
    required String activeUserId,
    required List<int> closedFiscalYears,
  }) {
    final bool isWide = ResponsiveHelper.isTwoPane(context);
    final appSettings = ref.watch(settingsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
      children: [
        SohoGroupedCard(
          palette: palette,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                color: palette.textPrimary,
                onPressed: () {
                  setState(() {
                    selectedFiscalYear = currentFiscalYear - 1;
                    final nextKeys = buildFiscalMonthKeys(
                      selectedFiscalYear,
                      effectiveFiscalEnd,
                    );
                    selectedMonthKey = nextKeys.first;
                  });
                },
              ),
              Column(
                children: [
                  Text(
                    '$currentFiscalYear年度 給与タイムライン',
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${fiscalMonthKeys.first.replaceAll('-', '/')} 〜 ${fiscalMonthKeys.last.replaceAll('-', '/')}',
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                color: palette.textPrimary,
                onPressed: () {
                  setState(() {
                    selectedFiscalYear = currentFiscalYear + 1;
                    final nextKeys = buildFiscalMonthKeys(
                      selectedFiscalYear,
                      effectiveFiscalEnd,
                    );
                    selectedMonthKey = nextKeys.first;
                  });
                },
              ),
            ],
          ),
        ),
        if (appSettings.canSwitchTargetUser) ...[
          const SizedBox(height: 8),
          SohoTargetUserSelectorPill(
            key: ValueKey(
              'payroll_target_${appSettings.activeMemberId}_${appSettings.activeMembers.length}',
            ),
            palette: palette,
            includeAllOption: false,
            selectedUserId: activeUserId,
            memberStatusBuilder: (member) {
              final targetKey = activeMonthKey ?? fiscalMonthKeys.first;
              final rec = ref
                  .read(payrollProvider)
                  .findRecord(member.userId, targetKey);
              if (rec == null) {
                return MemberSelectorStatusInfo(
                  dotColor: palette.textSecondary,
                  statusLabel: '未作成',
                );
              }
              switch (rec.payrollStatus) {
                case PayrollStatus.paid:
                  return MemberSelectorStatusInfo(
                    dotColor: palette.success,
                    statusLabel: '支払済',
                  );
                case PayrollStatus.reserved:
                  return MemberSelectorStatusInfo(
                    dotColor: palette.primary,
                    statusLabel: '予約済',
                  );
                case PayrollStatus.planned:
                  return MemberSelectorStatusInfo(
                    dotColor: palette.textSecondary,
                    statusLabel: '計画',
                  );
              }
            },
            onSelected: (String? newUserId) {
              if (newUserId != null) {
                setState(() => selectedUserId = newUserId);
              }
            },
          ),
        ],
        const SizedBox(height: 10),
        SohoGroupedCard(
          palette: palette,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: buildKpiTile(
                      palette: palette,
                      label: '課税総支給累計',
                      amount: yearGrossSum,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: buildKpiTile(
                      palette: palette,
                      label: '社保・税控除計',
                      amount: yearDeductionSum,
                      color: palette.critical,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: buildKpiTile(
                      palette: palette,
                      label: '立替経費精算累計',
                      amount: yearExpenseSum,
                      color: palette.success,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: buildKpiTile(
                      palette: palette,
                      label: '差引手取支給計',
                      amount: yearNetSum,
                      color: palette.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (canEditRole)
          Builder(
            builder: (context) {
              final payrollState = ref.watch(payrollProvider);
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final activeUserIds =
                  appSettings.members
                      .where((m) => m.isActive)
                      .map((m) => m.userId)
                      .toSet()
                    ..add(appSettings.userId);

              final overdueList = payrollState.records.where((r) {
                if (r.isDeleted) return false;
                if (!activeUserIds.contains(r.userId)) return false;
                if (r.payrollStatus == PayrollStatus.paid) return false;
                final payDay = DateTime(
                  r.scheduledPayDate.year,
                  r.scheduledPayDate.month,
                  r.scheduledPayDate.day,
                );
                return today.isAfter(payDay);
              }).toList();

              if (overdueList.isEmpty) return const SizedBox.shrink();

              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SohoGroupedCard(
                  palette: palette,
                  borderColor: palette.critical,
                  borderWidth: 1.2,
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: palette.critical,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '支給予定日を超過している未支給給与（全メンバー計 ${overdueList.length}件）があります',
                          style: typo.bodySmall.copyWith(
                            color: palette.critical,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (unsettledExpenses.isNotEmpty) ...[
          const SizedBox(height: 10),
          SohoGroupedCard(
            palette: palette,
            borderColor: palette.primary,
            borderWidth: 1.2,
            child: Row(
              children: [
                Icon(
                  Icons.receipt_long_rounded,
                  color: palette.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '未精算の立替経費が ${unsettledExpenses.length}件 あります',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '合計: ${CurrencyFormatter.format(unsettledExpenses.fold<double>(0.0, (s, e) => s + e.amount))}',
                        style: typo.caption.copyWith(
                          color: palette.textSecondary,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        SohoSectionHeader(palette: palette, title: '月別給与タイムライン（12ヶ月）'),
        ...fiscalMonthKeys.map((monthKey) {
          PayrollRecord? rec;
          for (final r in userYearRecords) {
            if (r.monthKey == monthKey) {
              rec = r;
              break;
            }
          }
          final bool isSelected = isWide && (monthKey == activeMonthKey);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: buildMonthCard(
              context: context,
              palette: palette,
              monthKey: monthKey,
              record: rec,
              isSelected: isSelected,
              isWide: isWide,
              canEditRole: canEditRole,
              activeUserId: activeUserId,
              closedFiscalYears: closedFiscalYears,
              effectiveFiscalEnd: effectiveFiscalEnd,
            ),
          );
        }),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_detail_page.dart (5/6)
  // ==========================================
  Widget buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required double amount,
    required Color color,
  }) {
    return SohoSummaryMetricCard(
      palette: palette,
      label: label,
      value: CurrencyFormatter.format(amount),
      valueColor: color,
    );
  }

  Widget buildMonthCard({
    required BuildContext context,
    required AppThemePalette palette,
    required String monthKey,
    required PayrollRecord? record,
    required bool isSelected,
    required bool isWide,
    required bool canEditRole,
    required String activeUserId,
    required List<int> closedFiscalYears,
    required int effectiveFiscalEnd,
  }) {
    final notifier = ref.read(payrollProvider.notifier);
    final badge = buildPayrollStatusBadge(record?.payrollStatus, palette);
    final monthLabel = '${monthKey.replaceAll('-', '年')}月分';
    String? inlineWarning;
    if (canEditRole &&
        record != null &&
        record.payrollStatus != PayrollStatus.paid) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final payDay = DateTime(
        record.scheduledPayDate.year,
        record.scheduledPayDate.month,
        record.scheduledPayDate.day,
      );
      if (today.isAfter(payDay)) {
        final dateStr = DateFormat('yyyy/MM/dd').format(payDay);
        inlineWarning =
            '支給予定日（$dateStr）を超過しています（現在: ${record.payrollStatus.label}）';
      }
    }

    return SohoAdaptiveRecordTile(
      palette: palette,
      dateLabel: monthLabel,
      displayCode: record?.displayCode,
      statusBadge: badge,
      title: record == null
          ? '給与明細 未作成'
          : '支給日 ${DateFormat('yyyy/MM/dd').format(record.scheduledPayDate)}',
      amountText: record == null
          ? '未転記'
          : CurrencyFormatter.format(record.netPay),
      subtitle: record == null
          ? 'タップしてマスタから給与計画を作成'
          : '課税総支給 ${CurrencyFormatter.format(record.grossPay)}${record.reimbursedExpenseTotal > 0 ? ' ＋ 立替精算 ${CurrencyFormatter.format(record.reimbursedExpenseTotal)}' : ''}',
      isSelected: isSelected,
      isDimmed: record == null,
      warningMessage: inlineWarning,
      onTap: () async {
        if (isWide) {
          setState(() {
            selectedMonthKey = (selectedMonthKey == monthKey) ? null : monthKey;
          });
          return;
        }
        setState(() => selectedMonthKey = monthKey);
        if (record != null) {
          await showSohoAdaptiveSheet<void>(
            context: context,
            palette: palette,
            isWide: true,
            builder: (BuildContext _) => PayrollEditSheet(
              recordId: record.id,
              closedFiscalYears: closedFiscalYears,
              fiscalEndMonth: effectiveFiscalEnd,
            ),
          );
        } else if (canEditRole) {
          final created = await notifier.ensureRecordForMonth(
            targetUserId: activeUserId,
            monthKey: monthKey,
          );
          if (!context.mounted) return;
          await showSohoAdaptiveSheet<void>(
            context: context,
            palette: palette,
            isWide: true,
            builder: (BuildContext _) => PayrollEditSheet(
              recordId: created.id,
              closedFiscalYears: closedFiscalYears,
              fiscalEndMonth: effectiveFiscalEnd,
            ),
          );
        }
      },
    );
  }

  Widget buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required List<int> closedFiscalYears,
    required String? activeMonthKey,
    required PayrollRecord? selectedRecord,
    required String activeUserId,
    required bool canEditRole,
    required Map<String, ExpenseRecord> expensesMap,
    required List<ExpenseRecord> unsettledExpenses,
  }) {
    final notifier = ref.read(payrollProvider.notifier);
    final int effectiveFiscalEnd =
        widget.fiscalEndMonth ?? appSettings.effectiveFiscalEndMonth;

    if (activeMonthKey == null) {
      return Center(
        child: Text(
          '左のタイムラインから対象月を選択してください',
          style: typo.bodyMedium.copyWith(color: palette.textSecondary),
        ),
      );
    }

    if (selectedRecord == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: SohoGroupedCard(
          palette: palette,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.payments_outlined, size: 40, color: palette.primary),
              const SizedBox(height: 12),
              Text(
                '${activeMonthKey.replaceAll('-', '年')}月分の給与明細はまだ作成されていません',
                style: typo.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '給与マスタ設定（基本給・社会保険料・住民税12ヶ月マスタ）から初期明細を作成できます。',
                textAlign: TextAlign.center,
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
              ),
              if (canEditRole) ...[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                  onPressed: () async {
                    await notifier.ensureRecordForMonth(
                      targetUserId: activeUserId,
                      monthKey: activeMonthKey,
                    );
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    'マスタからこの月の明細を作成',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    // ==========================================
    // FILE: lib/features/payroll/payroll_detail_page.dart (6/6)
    // ==========================================
    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: selectedRecord.scheduledPayDate,
      fiscalEndMonth: effectiveFiscalEnd,
      closedFiscalYears: closedFiscalYears,
    );
    final bool canEditThisRecord =
        canEditRole &&
        !isClosedYear &&
        selectedRecord.payrollStatus == PayrollStatus.planned;

    final List<ExpenseRecord> linkedExpenses = expensesMap.values
        .where((e) => !e.isDeleted && e.linkedSalaryId == selectedRecord.id)
        .toList();

    final Widget statusBadge = buildPayrollStatusBadge(
      selectedRecord.payrollStatus,
      palette,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isClosedYear)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SohoLockBanner(
                palette: palette,
                message: '年度末繰越済みの確定年度のため編集・確定解除はできません。',
              ),
            ),
          SohoDetailPaneHeader(
            palette: palette,
            badges: [
              statusBadge,
              if (selectedRecord.reimbursedExpenseTotal > 0)
                SohoTagBadge(label: '立替精算合算あり', color: palette.success),
            ],
            title:
                '${selectedRecord.monthKey.replaceAll('-', '年')}月分 給与・役員報酬明細',
            subtitle:
                '支給予定日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(selectedRecord.scheduledPayDate)}  ｜  受給者: ${resolveUserDisplayName(appSettings, selectedRecord.userId)}',
            displayCode: selectedRecord.displayCode,
            actions: [
              if (canEditRole && !isClosedYear)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(
                    '金額・ステータス編集',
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
                      builder: (BuildContext _) => PayrollEditSheet(
                        recordId: selectedRecord.id,
                        closedFiscalYears: closedFiscalYears,
                        fiscalEndMonth: effectiveFiscalEnd,
                      ),
                    );
                  },
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: Text('給与支払明細書 PDF', style: typo.bodySmall),
                onPressed: () =>
                    openPayslipPdfPreview(context, selectedRecord, appSettings),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SohoGroupedCard(
            palette: palette,
            borderColor: palette.primary,
            borderWidth: 1.2,
            child: SohoKeyValueRow(
              palette: palette,
              label: '差引手取支給額（振込額）',
              amount: selectedRecord.netPay,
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
                    SohoSectionHeader(palette: palette, title: '支給・精算の部'),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: '基本給・役員報酬',
                            amount: selectedRecord.baseSalary,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '残業手当',
                            amount: selectedRecord.overtimePay,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '各種手当',
                            amount: selectedRecord.allowances,
                          ),
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '課税総支給額小計',
                            amount: selectedRecord.grossPay,
                            isEmphasized: true,
                          ),
                          const SizedBox(height: 6),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '承認済立替経費精算',
                            amount: selectedRecord.reimbursedExpenseTotal,
                            showPlusSign: true,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '年末調整過不足',
                            amount: selectedRecord.yearEndTaxAdjustment,
                            showPlusSign: true,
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
                    SohoSectionHeader(palette: palette, title: '控除の部'),
                    SohoGroupedCard(
                      palette: palette,
                      child: Column(
                        children: [
                          SohoKeyValueRow(
                            palette: palette,
                            label: '健康保険料',
                            amount: selectedRecord.healthInsurance,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '介護保険料',
                            amount: selectedRecord.nursingCareInsurance,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '厚生年金保険料',
                            amount: selectedRecord.welfarePension,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '雇用保険料',
                            amount: selectedRecord.employmentInsurance,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '源泉所得税',
                            amount: selectedRecord.incomeTax,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '住民税',
                            amount: selectedRecord.residentTax,
                          ),
                          SohoKeyValueRow(
                            palette: palette,
                            label: 'その他控除',
                            amount: selectedRecord.otherDeductions,
                          ),
                          Divider(color: palette.border, height: 14),
                          SohoKeyValueRow(
                            palette: palette,
                            label: '控除合計',
                            amount: selectedRecord.totalDeductions,
                            isEmphasized: true,
                            valueColor: palette.critical,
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
            title: '立替経費精算の紐づけ (${linkedExpenses.length}件)',
            trailing: (canEditThisRecord && unsettledExpenses.isNotEmpty)
                ? GestureDetector(
                    onTap: () => openExpenseLinkPicker(
                      context,
                      palette,
                      typo,
                      selectedRecord,
                      unsettledExpenses,
                    ),
                    child: Text(
                      '[ ＋ 未精算経費を取り込む ]',
                      style: typo.caption.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : null,
          ),
          SohoGroupedCard(
            palette: palette,
            child: linkedExpenses.isEmpty
                ? Text(
                    'この月の給与に合算されている立替経費はありません。',
                    style: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                  )
                : Column(
                    children: linkedExpenses.map((exp) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${DateFormat('MM/dd').format(exp.date)}  ${exp.title} (${exp.displayCode})',
                                style: typo.bodySmall,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.format(exp.amount),
                              style: typo.bodySmall.copyWith(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (canEditThisRecord) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                tooltip: '紐づけ解除',
                                icon: Icon(
                                  Icons.remove_circle_outline_rounded,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                onPressed: () async {
                                  await notifier.unlinkExpenseFromMonth(
                                    payrollRecordId: selectedRecord.id,
                                    expenseId: exp.id,
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          if ((selectedRecord.memo ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            SohoSectionHeader(palette: palette, title: '備考・メモ'),
            SohoGroupedCard(
              palette: palette,
              child: Text(selectedRecord.memo!, style: typo.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }
}
