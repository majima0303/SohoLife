import 'dart:ui';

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
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_model.dart';
import 'services/payroll_pdf_service.dart';
import 'payroll_provider.dart';

/// 🛠️ 給与・賞与入力・確定専用ボトムシート (`PayrollEditSheet` - spec_payroll-v7.md 準拠)
class PayrollEditSheet extends ConsumerStatefulWidget {
  final String recordId;
  final List<int> closedFiscalYears;
  final int fiscalEndMonth;

  const PayrollEditSheet({
    super.key,
    required this.recordId,
    this.closedFiscalYears = const <int>[],
    this.fiscalEndMonth = 3,
  });

  @override
  ConsumerState<PayrollEditSheet> createState() => _PayrollEditSheetState();
}

class _PayrollEditSheetState extends ConsumerState<PayrollEditSheet> {
  static const List<String> _bonusPresets = <String>[
    '夏季賞与',
    '冬季賞与',
    '決算賞与',
    '特別賞与',
  ];

  bool _initialized = false;
  bool _applyToFuturePlanned = false;

  late final TextEditingController _bonusTitleCtrl;
  late final TextEditingController _baseSalaryCtrl;
  late final TextEditingController _overtimeCtrl;
  late final TextEditingController _allowancesCtrl;
  late final TextEditingController _healthCtrl;
  late final TextEditingController _nursingCtrl;
  late final TextEditingController _pensionCtrl;
  late final TextEditingController _employmentCtrl;
  late final TextEditingController _incomeTaxCtrl;
  late final TextEditingController _residentTaxCtrl;
  late final TextEditingController _otherDeductionCtrl;
  late final TextEditingController _yearEndAdjCtrl;
  late final TextEditingController _memoCtrl;

  @override
  void initState() {
    super.initState();
    _bonusTitleCtrl = TextEditingController();
    _baseSalaryCtrl = TextEditingController();
    _overtimeCtrl = TextEditingController();
    _allowancesCtrl = TextEditingController();
    _healthCtrl = TextEditingController();
    _nursingCtrl = TextEditingController();
    _pensionCtrl = TextEditingController();
    _employmentCtrl = TextEditingController();
    _incomeTaxCtrl = TextEditingController();
    _residentTaxCtrl = TextEditingController();
    _otherDeductionCtrl = TextEditingController();
    _yearEndAdjCtrl = TextEditingController();
    _memoCtrl = TextEditingController();
  }

  void _initFromRecord(PayrollRecord rec) {
    if (_initialized) return;
    _bonusTitleCtrl.text = rec.bonusTitle ?? '';
    _baseSalaryCtrl.text = CurrencyFormatter.format(rec.baseSalary);
    _overtimeCtrl.text = CurrencyFormatter.format(rec.overtimePay);
    _allowancesCtrl.text = CurrencyFormatter.format(rec.allowances);
    _healthCtrl.text = CurrencyFormatter.format(rec.healthInsurance);
    _nursingCtrl.text = CurrencyFormatter.format(rec.nursingCareInsurance);
    _pensionCtrl.text = CurrencyFormatter.format(rec.welfarePension);
    _employmentCtrl.text = CurrencyFormatter.format(rec.employmentInsurance);
    _incomeTaxCtrl.text = CurrencyFormatter.format(rec.incomeTax);
    _residentTaxCtrl.text = CurrencyFormatter.format(rec.residentTax);
    _otherDeductionCtrl.text = CurrencyFormatter.format(rec.otherDeductions);
    _yearEndAdjCtrl.text = CurrencyFormatter.format(rec.yearEndTaxAdjustment);
    _memoCtrl.text = rec.memo ?? '';
    _initialized = true;
  }

  @override
  void dispose() {
    _bonusTitleCtrl.dispose();
    _baseSalaryCtrl.dispose();
    _overtimeCtrl.dispose();
    _allowancesCtrl.dispose();
    _healthCtrl.dispose();
    _nursingCtrl.dispose();
    _pensionCtrl.dispose();
    _employmentCtrl.dispose();
    _incomeTaxCtrl.dispose();
    _residentTaxCtrl.dispose();
    _otherDeductionCtrl.dispose();
    _yearEndAdjCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _recalculateIncomeTax(
    PayrollRecord rec,
    int dependentsCount,
    bool useAutoIncomeTax, {
    double? prevMonthAfterSocialIns,
  }) {
    if (!useAutoIncomeTax) {
      setState(() {});
      return;
    }
    final socialIns =
        CurrencyFormatter.parse(_healthCtrl.text) +
        CurrencyFormatter.parse(_nursingCtrl.text) +
        CurrencyFormatter.parse(_pensionCtrl.text) +
        CurrencyFormatter.parse(_employmentCtrl.text);

    if (rec.isBonus) {
      final bonusGross = CurrencyFormatter.parse(_baseSalaryCtrl.text);
      final result = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: bonusGross,
        bonusSocialInsuranceTotal: socialIns,
        prevMonthAfterSocialIns: prevMonthAfterSocialIns ?? 0.0,
        dependentsCount: dependentsCount,
      );
      setState(() {
        _incomeTaxCtrl.text = CurrencyFormatter.format(result.taxAmount);
      });
      return;
    }

    final gross =
        CurrencyFormatter.parse(_baseSalaryCtrl.text) +
        CurrencyFormatter.parse(_overtimeCtrl.text) +
        CurrencyFormatter.parse(_allowancesCtrl.text);
    final autoTax = PayrollCalculator.calculateWithholdingIncomeTax(
      monthKey: rec.monthKey,
      grossPay: gross,
      socialInsuranceTotal: socialIns,
      dependentsCount: dependentsCount,
    );
    setState(() {
      _incomeTaxCtrl.text = CurrencyFormatter.format(autoTax);
    });
  }

  PayrollRecord _buildDraftRecord(PayrollRecord original) {
    final isBonus = original.isBonus;
    return original.copyWith(
      bonusTitle: isBonus
          ? (_bonusTitleCtrl.text.trim().isEmpty
                ? '賞与'
                : _bonusTitleCtrl.text.trim())
          : original.bonusTitle,
      baseSalary: CurrencyFormatter.parse(_baseSalaryCtrl.text),
      overtimePay: isBonus ? 0.0 : CurrencyFormatter.parse(_overtimeCtrl.text),
      allowances: isBonus ? 0.0 : CurrencyFormatter.parse(_allowancesCtrl.text),
      healthInsurance: CurrencyFormatter.parse(_healthCtrl.text),
      nursingCareInsurance: CurrencyFormatter.parse(_nursingCtrl.text),
      welfarePension: CurrencyFormatter.parse(_pensionCtrl.text),
      employmentInsurance: CurrencyFormatter.parse(_employmentCtrl.text),
      incomeTax: CurrencyFormatter.parse(_incomeTaxCtrl.text),
      residentTax: isBonus
          ? 0.0
          : CurrencyFormatter.parse(_residentTaxCtrl.text),
      otherDeductions: CurrencyFormatter.parse(_otherDeductionCtrl.text),
      yearEndTaxAdjustment: CurrencyFormatter.parse(_yearEndAdjCtrl.text),
      memo: _memoCtrl.text.trim(),
    );
  }

  Widget _amountRow({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String label,
    required TextEditingController controller,
    required bool enabled,
    bool allowNegative = false,
    required VoidCallback onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          ),
          SizedBox(
            width: 140,
            child: TextField(
              controller: controller,
              enabled: enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [
                CurrencyFormatter.inputFormatter(allowNegative: allowNegative),
              ],
              textAlign: TextAlign.right,
              onTap: () {
                controller.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: controller.text.length,
                );
              },
              style: typo.bodyMedium.copyWith(
                color: enabled ? palette.textPrimary : palette.textSecondary,
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onChanged: (_) => onChanged(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(
    PayrollStatus status,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    final Color color;
    switch (status) {
      case PayrollStatus.paid:
        color = palette.success;
      case PayrollStatus.reserved:
        color = palette.primary;
      case PayrollStatus.planned:
        color = palette.textSecondary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.label,
        style: typo.caption.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _groupedCard({
    required AppThemePalette palette,
    required Widget child,
    Color? borderColor,
    double borderWidth = 1.0,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor ?? palette.border,
          width: borderWidth,
        ),
      ),
      child: child,
    );
  }

  Widget _keyValueRow({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String label,
    required double amount,
    bool isEmphasized = false,
    bool showPlusSign = false,
    Color? valueColor,
  }) {
    final formatted = CurrencyFormatter.format(amount);
    final displayValue = (showPlusSign && amount > 0)
        ? '+$formatted'
        : formatted;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: (isEmphasized ? typo.bodyMedium : typo.bodySmall).copyWith(
              color: isEmphasized ? palette.textPrimary : palette.textSecondary,
              fontWeight: isEmphasized ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        Text(
          displayValue,
          style: (isEmphasized ? typo.titleMedium : typo.bodyMedium).copyWith(
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
            color: valueColor ?? palette.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String title,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: typo.bodySmall.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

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
    final recordIndex = payrollState.records.indexWhere(
      (r) => r.id == widget.recordId && !r.isDeleted,
    );
    if (recordIndex == -1) {
      return const SizedBox.shrink();
    }
    final record = payrollState.records[recordIndex];
    final isBonus = record.isBonus;
    _initFromRecord(record);

    int targetDependentsCount = record.dependentsCountSnapshot;
    for (final m in appSettings.members) {
      if (m.userId == record.userId) {
        targetDependentsCount = m.dependentsCount;
        break;
      }
    }

    final bonusTaxRef = isBonus
        ? payrollState.resolveBonusTaxReference(
            targetUserId: record.userId,
            scheduledPayDate: record.scheduledPayDate,
            tenantId: appSettings.tenantId,
          )
        : null;

    final List<int> effectiveClosedYears = widget.closedFiscalYears.isNotEmpty
        ? widget.closedFiscalYears
        : accSettings.closedFiscalYears;
    final int effectiveFiscalEnd = appSettings.effectiveFiscalEndMonth;
    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: record.scheduledPayDate,
      fiscalEndMonth: effectiveFiscalEnd,
      closedFiscalYears: effectiveClosedYears,
    );
    final canEditRole =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    final isEditable =
        canEditRole &&
        !isClosedYear &&
        record.payrollStatus == PayrollStatus.planned;
    final draft = _buildDraftRecord(record);

    final bonusTaxEstimate = isBonus
        ? PayrollCalculator.calculateBonusWithholdingIncomeTax(
            bonusGrossPay: draft.grossPay,
            bonusSocialInsuranceTotal: draft.totalSocialInsurance,
            prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary ?? 0.0,
            dependentsCount: targetDependentsCount,
          )
        : null;

    final isExpenseEnabled =
        !isBonus && appSettings.isModuleEnabled(ModuleType.expense);
    final expensesMap = isExpenseEnabled
        ? ref.watch(expenseProvider)
        : const <String, ExpenseRecord>{};
    final linkedExpenses = isBonus
        ? const <ExpenseRecord>[]
        : expensesMap.values
              .where((e) => !e.isDeleted && e.linkedSalaryId == record.id)
              .toList();
    final pendingLinkedExpenses = linkedExpenses
        .where((e) => e.status == ApprovalStatus.pending)
        .toList();

    final summaryAndEarningsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _groupedCard(
          palette: palette,
          borderColor: palette.primary,
          borderWidth: 1.2,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '支給予定: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(record.scheduledPayDate)}',
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontFamily: 'Monospace',
                    ),
                  ),
                  _statusBadge(record.payrollStatus, palette, typo),
                ],
              ),
              const SizedBox(height: 6),
              _keyValueRow(
                typo: typo,
                palette: palette,
                label: isBonus ? '賞与 差引手取支給額（リアルタイム試算）' : '差引手取支給額（リアルタイム試算）',
                amount: draft.netPay,
                isEmphasized: true,
                valueColor: draft.netPay < 0
                    ? palette.critical
                    : palette.primary,
              ),
            ],
          ),
        ),
        if (isBonus) ...[
          const SizedBox(height: 14),
          _sectionHeader(typo: typo, palette: palette, title: '賞与種別・名称'),
          _groupedCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _bonusTitleCtrl,
                  enabled: isEditable,
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    labelText: '賞与名称（明細書印字タイトル）',
                    labelStyle: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (isEditable) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _bonusPresets.map((preset) {
                      return ActionChip(
                        backgroundColor: palette.background,
                        side: BorderSide(color: palette.border),
                        label: Text(
                          preset,
                          style: typo.caption.copyWith(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            _bonusTitleCtrl.text = preset;
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        _sectionHeader(
          typo: typo,
          palette: palette,
          title: isBonus ? '賞与支給の部' : '支給の部',
        ),
        _groupedCard(
          palette: palette,
          child: Column(
            children: [
              _amountRow(
                palette: palette,
                typo: typo,
                label: isBonus ? '賞与総支給額' : '基本給・役員報酬',
                controller: _baseSalaryCtrl,
                enabled: isEditable,
                onChanged: () => _recalculateIncomeTax(
                  record,
                  targetDependentsCount,
                  payrollState.settings.useAutoIncomeTax,
                  prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                ),
              ),
              if (!isBonus) ...[
                _amountRow(
                  palette: palette,
                  typo: typo,
                  label: '残業手当（金額直接入力）',
                  controller: _overtimeCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    targetDependentsCount,
                    payrollState.settings.useAutoIncomeTax,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  typo: typo,
                  label: '各種手当',
                  controller: _allowancesCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    targetDependentsCount,
                    payrollState.settings.useAutoIncomeTax,
                  ),
                ),
              ],
              Divider(color: palette.border, height: 14),
              _keyValueRow(
                typo: typo,
                palette: palette,
                label: isBonus ? '賞与総支給額小計' : '課税総支給額小計',
                amount: draft.grossPay,
                isEmphasized: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _sectionHeader(
          typo: typo,
          palette: palette,
          title: isBonus ? '年末調整・備考' : '精算・年末調整・備考',
        ),
        _groupedCard(
          palette: palette,
          child: Column(
            children: [
              if (!isBonus) ...[
                _keyValueRow(
                  typo: typo,
                  palette: palette,
                  label: '承認済立替経費精算（自動合算）',
                  amount: record.reimbursedExpenseTotal,
                  showPlusSign: true,
                ),
                const SizedBox(height: 4),
              ],
              _amountRow(
                palette: palette,
                typo: typo,
                label: '年末調整過不足（+還付 / -徴収）',
                controller: _yearEndAdjCtrl,
                enabled: isEditable,
                allowNegative: true,
                onChanged: () => setState(() {}),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _memoCtrl,
                enabled: isEditable,
                style: typo.bodyMedium,
                decoration: InputDecoration(
                  labelText: '備考・メモ（明細書印字可）',
                  labelStyle: typo.bodySmall.copyWith(
                    color: palette.textSecondary,
                  ),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final deductionsAndExpensesColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          typo: typo,
          palette: palette,
          title: '控除の部',
          trailing: isEditable
              ? GestureDetector(
                  onTap: () => _recalculateIncomeTax(
                    record,
                    targetDependentsCount,
                    true,
                    prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                  ),
                  child: Text(
                    '[ 源泉税を再計算 ]',
                    style: typo.caption.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              : null,
        ),
        _groupedCard(
          palette: palette,
          child: Column(
            children: [
              _amountRow(
                palette: palette,
                typo: typo,
                label: '健康保険料',
                controller: _healthCtrl,
                enabled: isEditable,
                onChanged: () => _recalculateIncomeTax(
                  record,
                  targetDependentsCount,
                  payrollState.settings.useAutoIncomeTax,
                  prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                ),
              ),
              _amountRow(
                palette: palette,
                typo: typo,
                label: '介護保険料',
                controller: _nursingCtrl,
                enabled: isEditable,
                onChanged: () => _recalculateIncomeTax(
                  record,
                  targetDependentsCount,
                  payrollState.settings.useAutoIncomeTax,
                  prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                ),
              ),
              _amountRow(
                palette: palette,
                typo: typo,
                label: '厚生年金保険料',
                controller: _pensionCtrl,
                enabled: isEditable,
                onChanged: () => _recalculateIncomeTax(
                  record,
                  targetDependentsCount,
                  payrollState.settings.useAutoIncomeTax,
                  prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                ),
              ),
              _amountRow(
                palette: palette,
                typo: typo,
                label: '雇用保険料',
                controller: _employmentCtrl,
                enabled: isEditable,
                onChanged: () => _recalculateIncomeTax(
                  record,
                  targetDependentsCount,
                  payrollState.settings.useAutoIncomeTax,
                  prevMonthAfterSocialIns: bonusTaxRef?.prevNetSalary,
                ),
              ),
              _amountRow(
                palette: palette,
                typo: typo,
                label: isBonus ? '賞与源泉所得税（自動算出/修正可）' : '源泉所得税（自動算出/修正可）',
                controller: _incomeTaxCtrl,
                enabled: isEditable,
                onChanged: () => setState(() {}),
              ),
              if (isBonus && bonusTaxRef != null && bonusTaxEstimate != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.background.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      '算出根拠: ${bonusTaxRef.sourceLabel}\n'
                      '基準給与(社保控除後): ${CurrencyFormatter.format(bonusTaxRef.prevNetSalary)} ／ 扶養: $targetDependentsCount人 ／ 適用税率: ${(bonusTaxEstimate.taxRate * 100).toStringAsFixed(3)}%',
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              if (!isBonus)
                _amountRow(
                  palette: palette,
                  typo: typo,
                  label: '住民税',
                  controller: _residentTaxCtrl,
                  enabled: isEditable,
                  onChanged: () => setState(() {}),
                ),
              _amountRow(
                palette: palette,
                typo: typo,
                label: 'その他控除',
                controller: _otherDeductionCtrl,
                enabled: isEditable,
                onChanged: () => setState(() {}),
              ),
              Divider(color: palette.border, height: 14),
              _keyValueRow(
                typo: typo,
                palette: palette,
                label: '控除合計',
                amount: draft.totalDeductions,
                isEmphasized: true,
                valueColor: palette.critical,
              ),
            ],
          ),
        ),
        if (!isBonus && linkedExpenses.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionHeader(
            typo: typo,
            palette: palette,
            title: '紐づけ済み立替経費 (${linkedExpenses.length}件)',
            trailing: (isEditable && pendingLinkedExpenses.isNotEmpty)
                ? GestureDetector(
                    onTap: () async {
                      await notifier.approveLinkedExpenses(
                        payrollRecordId: record.id,
                        expenseIds: pendingLinkedExpenses
                            .map((e) => e.id)
                            .toList(),
                      );
                    },
                    child: Text(
                      '[ 申請中を一括承認 ]',
                      style: typo.caption.copyWith(
                        color: palette.success,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : null,
          ),
          _groupedCard(
            palette: palette,
            child: Column(
              children: linkedExpenses.map((exp) {
                final isPending = exp.status == ApprovalStatus.pending;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${DateFormat('MM/dd').format(exp.date)}  ${exp.title}',
                              style: typo.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              isPending ? '申請中（未承認）' : '承認済（手取合算済）',
                              style: typo.caption.copyWith(
                                color: isPending
                                    ? palette.primary
                                    : palette.success,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(exp.amount),
                        style: typo.bodySmall.copyWith(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (isEditable) ...[
                        if (isPending) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: '承認',
                            icon: Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                              color: palette.success,
                            ),
                            onPressed: () async {
                              await notifier.approveLinkedExpenses(
                                payrollRecordId: record.id,
                                expenseIds: <String>[exp.id],
                              );
                            },
                          ),
                        ],
                        const SizedBox(width: 6),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: isPending ? '差し戻し' : '紐づけ解除',
                          icon: Icon(
                            Icons.remove_circle_outline_rounded,
                            size: 18,
                            color: isPending
                                ? palette.critical
                                : palette.textSecondary,
                          ),
                          onPressed: () async {
                            await notifier.unlinkExpenseFromMonth(
                              payrollRecordId: record.id,
                              expenseId: exp.id,
                              isRejected: isPending,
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
        ],
        if (isEditable && !isBonus) ...[
          const SizedBox(height: 14),
          _groupedCard(
            palette: palette,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '未来の未支払月（計画）にも一括反映',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '基本給・手当・社保・税額を翌月以降の計画月へ反映（残業・立替経費・賞与は除外）',
                        style: typo.caption.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                CupertinoSwitch(
                  value: _applyToFuturePlanned,
                  activeTrackColor: palette.primary,
                  onChanged: (v) => setState(() => _applyToFuturePlanned = v),
                ),
              ],
            ),
          ),
        ],
      ],
    );
    final sheetTitle = isBonus
        ? (canEditRole
              ? '${record.effectiveTitle} 入力・確定'
              : '${record.effectiveTitle} 明細詳細')
        : (canEditRole
              ? '${record.monthKey.replaceAll('-', '年')}月分 給与入力・確定'
              : '${record.monthKey.replaceAll('-', '年')}月分 給与明細詳細');

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.transparent,
          child: Container(
            color: palette.card.withValues(alpha: 0.96),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sheetTitle,
                        style: typo.titleMedium.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: isBonus ? '賞与支払明細書 PDF 出力' : '給与支払明細書 PDF 出力',
                      icon: Icon(
                        Icons.picture_as_pdf_outlined,
                        color: palette.primary,
                        size: 20,
                      ),
                      onPressed: () async {
                        final targetRecord = isEditable ? draft : record;
                        final pdfBytes =
                            await PayrollPdfService.generatePayslipPdf(
                              record: targetRecord,
                              appSettings: appSettings,
                            );
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          CupertinoPageRoute<void>(
                            builder: (_) => SohoDocumentPreviewPage(
                              title: isBonus
                                  ? '${targetRecord.effectiveTitle} 支払明細書'
                                  : '${targetRecord.monthKey.replaceAll('-', '年')}月分 給与支払明細書',
                              fileName: isBonus
                                  ? 'bonus_${targetRecord.displayCode}.pdf'
                                  : 'payslip_${targetRecord.monthKey}.pdf',
                              buildPdf: () async => pdfBytes,
                            ),
                          ),
                        );
                      },
                    ),
                    if (isEditable) ...[
                      if (!isBonus)
                        TextButton.icon(
                          onPressed: () {
                            final master = payrollState.getMasterOrDefault(
                              record.userId,
                              appSettings.tenantId,
                            );
                            setState(() {
                              _baseSalaryCtrl.text = CurrencyFormatter.format(
                                master.defaultBaseSalary,
                              );
                              _allowancesCtrl.text = CurrencyFormatter.format(
                                master.defaultAllowances,
                              );
                              _healthCtrl.text = CurrencyFormatter.format(
                                master.healthInsurance,
                              );
                              _nursingCtrl.text = CurrencyFormatter.format(
                                master.nursingCareInsurance,
                              );
                              _pensionCtrl.text = CurrencyFormatter.format(
                                master.welfarePension,
                              );
                              _employmentCtrl.text = CurrencyFormatter.format(
                                master.employmentInsurance,
                              );
                              _residentTaxCtrl.text = CurrencyFormatter.format(
                                master.getResidentTaxForYearMonth(
                                  record.monthKey,
                                ),
                              );
                            });
                            if (payrollState.settings.useAutoIncomeTax) {
                              _recalculateIncomeTax(
                                record,
                                targetDependentsCount,
                                true,
                              );
                            }
                          },
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 16,
                            color: palette.primary,
                          ),
                          label: Text(
                            'マスタ読込',
                            style: typo.bodySmall.copyWith(
                              color: palette.primary,
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: isBonus ? 'この賞与明細を削除' : 'この月の明細を削除',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: palette.critical,
                          size: 20,
                        ),
                        onPressed: () async {
                          final confirmed = await SohoConfirmDeleteDialog.show(
                            context,
                            title: isBonus ? '賞与明細の削除' : '給与明細の削除',
                            itemName:
                                '${record.effectiveTitle} (${record.displayCode})',
                            message: isBonus
                                ? 'この賞与明細を削除しますか？'
                                : 'この月の給与明細を削除しますか？\n（紐づけ済みの立替経費は未精算に戻ります）',
                          );
                          if (confirmed && context.mounted) {
                            await notifier.deleteRecord(record.id);
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                      ),
                    ],
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: palette.textSecondary,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 16),
                Flexible(
                  child: SingleChildScrollView(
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
                          )
                        else if (!isEditable)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SohoLockBanner(
                              palette: palette,
                              message:
                                  '「${record.payrollStatus.label}」状態または閲覧権限のため金額欄はロックされています。',
                            ),
                          ),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth >=
                                ResponsiveHelper.wideSheetMinWidth) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: summaryAndEarningsColumn),
                                  const SizedBox(width: 16),
                                  Expanded(child: deductionsAndExpensesColumn),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                summaryAndEarningsColumn,
                                const SizedBox(height: 14),
                                deductionsAndExpensesColumn,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildBottomActions(
                  context: context,
                  palette: palette,
                  typo: typo,
                  record: record,
                  draft: draft,
                  notifier: notifier,
                  appSettings: appSettings,
                  isClosedYear: isClosedYear,
                  effectiveClosedYears: effectiveClosedYears,
                  effectiveFiscalEnd: effectiveFiscalEnd,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActions({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required PayrollRecord record,
    required PayrollRecord draft,
    required PayrollNotifier notifier,
    required AppSettings appSettings,
    required bool isClosedYear,
    required List<int> effectiveClosedYears,
    required int effectiveFiscalEnd,
  }) {
    final canEditRole =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    if (isClosedYear || !canEditRole) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: Text('閉じる', style: typo.bodySmall),
        ),
      );
    }
    if (record.payrollStatus == PayrollStatus.planned) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                if (draft.netPay < 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('差引手取支給額がマイナスになっているため保存できません'),
                      backgroundColor: palette.critical,
                    ),
                  );
                  return;
                }
                await notifier.saveRecord(
                  draft,
                  applyToFuturePlannedMonths:
                      !record.isBonus && _applyToFuturePlanned,
                );
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(
                '内容を保存',
                style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: Text(
                '銀行振込予約へ進む',
                style: typo.bodyMedium.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () async {
                if (draft.netPay < 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('差引手取支給額がマイナスになっているため振込予約へ進めません'),
                      backgroundColor: palette.critical,
                    ),
                  );
                  return;
                }
                await notifier.saveRecord(
                  draft,
                  applyToFuturePlannedMonths:
                      !record.isBonus && _applyToFuturePlanned,
                );
                final err = await notifier.transitionStatus(
                  recordId: record.id,
                  nextStatus: PayrollStatus.reserved,
                  closedFiscalYears: effectiveClosedYears,
                  fiscalEndMonth: effectiveFiscalEnd,
                );
                if (!context.mounted) return;
                if (err != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(err),
                      backgroundColor: palette.critical,
                    ),
                  );
                } else {
                  Navigator.pop(context);
                }
              },
            ),
          ),
        ],
      );
    }
    if (record.payrollStatus == PayrollStatus.reserved) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: Text(
                record.isBonus
                    ? '支払完了を確定する（会計仕訳・源泉徴収へ自動反映）'
                    : '支払完了を確定する（立替経費一斉消込）',
                style: typo.bodyMedium.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () async {
                final err = await notifier.transitionStatus(
                  recordId: record.id,
                  nextStatus: PayrollStatus.paid,
                  closedFiscalYears: effectiveClosedYears,
                  fiscalEndMonth: effectiveFiscalEnd,
                );
                if (!context.mounted) return;
                if (err != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(err),
                      backgroundColor: palette.critical,
                    ),
                  );
                } else {
                  Navigator.pop(context);
                }
              },
            ),
          ),
          if (appSettings.userRole == UserRole.admin)
            TextButton(
              onPressed: () async {
                await notifier.transitionStatus(
                  recordId: record.id,
                  nextStatus: PayrollStatus.planned,
                  closedFiscalYears: effectiveClosedYears,
                  fiscalEndMonth: effectiveFiscalEnd,
                );
              },
              child: Text(
                '計画（planned）へ戻して金額を修正する',
                style: typo.bodySmall.copyWith(color: palette.primary),
              ),
            ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (appSettings.userRole == UserRole.admin)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.critical,
                side: BorderSide(color: palette.critical),
              ),
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: Text(
                '管理者権限：確定を解除して計画へ戻す',
                style: typo.bodySmall.copyWith(color: palette.critical),
              ),
              onPressed: () async {
                await notifier.transitionStatus(
                  recordId: record.id,
                  nextStatus: PayrollStatus.planned,
                  closedFiscalYears: effectiveClosedYears,
                  fiscalEndMonth: effectiveFiscalEnd,
                );
              },
            ),
          ),
      ],
    );
  }
}
