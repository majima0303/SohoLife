import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 🛠️ 給与入力・確定専用ボトムシート (`PayrollEditSheet` - spec_payroll-v6.md 準拠)
class PayrollEditSheet extends ConsumerStatefulWidget {
  final String recordId;
  final List<int> closedFiscalYears;
  final int fiscalEndMonth;

  const PayrollEditSheet({
    super.key,
    required this.recordId,
    this.closedFiscalYears = const [],
    this.fiscalEndMonth = 3,
  });

  @override
  ConsumerState<PayrollEditSheet> createState() => _PayrollEditSheetState();
}

class _PayrollEditSheetState extends ConsumerState<PayrollEditSheet> {
  bool _initialized = false;
  bool _applyToFuturePlanned = false;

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

  void _recalculateIncomeTax(PayrollRecord rec, int dependentsCount) {
    final gross =
        CurrencyFormatter.parse(_baseSalaryCtrl.text) +
        CurrencyFormatter.parse(_overtimeCtrl.text) +
        CurrencyFormatter.parse(_allowancesCtrl.text);
    final socialIns =
        CurrencyFormatter.parse(_healthCtrl.text) +
        CurrencyFormatter.parse(_nursingCtrl.text) +
        CurrencyFormatter.parse(_pensionCtrl.text) +
        CurrencyFormatter.parse(_employmentCtrl.text);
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
    return original.copyWith(
      baseSalary: CurrencyFormatter.parse(_baseSalaryCtrl.text),
      overtimePay: CurrencyFormatter.parse(_overtimeCtrl.text),
      allowances: CurrencyFormatter.parse(_allowancesCtrl.text),
      healthInsurance: CurrencyFormatter.parse(_healthCtrl.text),
      nursingCareInsurance: CurrencyFormatter.parse(_nursingCtrl.text),
      welfarePension: CurrencyFormatter.parse(_pensionCtrl.text),
      employmentInsurance: CurrencyFormatter.parse(_employmentCtrl.text),
      incomeTax: CurrencyFormatter.parse(_incomeTaxCtrl.text),
      residentTax: CurrencyFormatter.parse(_residentTaxCtrl.text),
      otherDeductions: CurrencyFormatter.parse(_otherDeductionCtrl.text),
      yearEndTaxAdjustment: CurrencyFormatter.parse(_yearEndAdjCtrl.text),
      memo: _memoCtrl.text.trim(),
    );
  }

  Widget _amountRow({
    required AppThemePalette palette,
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
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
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
              style: TextStyle(
                color: enabled ? palette.textPrimary : palette.textSecondary,
                fontFamily: 'Monospace',
                fontSize: 13,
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

  Widget _statusBadge(PayrollStatus status, AppThemePalette palette) {
    switch (status) {
      case PayrollStatus.paid:
        return SohoStatusBadge.success(status.label);
      case PayrollStatus.reserved:
        return SohoStatusBadge.warning(status.label);
      case PayrollStatus.planned:
        return SohoStatusBadge.neutral(status.label, palette);
    }
  }

  @override
  Widget build(BuildContext context) {
    final payrollState = ref.watch(payrollProvider);
    final notifier = ref.read(payrollProvider.notifier);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);

    final recordIndex = payrollState.records.indexWhere(
      (r) => r.id == widget.recordId,
    );
    if (recordIndex == -1) {
      return const SizedBox.shrink();
    }
    final record = payrollState.records[recordIndex];
    _initFromRecord(record);

    final effectiveClosedYears = widget.closedFiscalYears.isNotEmpty
        ? widget.closedFiscalYears
        : accSettings.closedFiscalYears;
    final effectiveFiscalEnd = appSettings.effectiveFiscalEndMonth;

    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: record.scheduledPayDate,
      fiscalEndMonth: effectiveFiscalEnd,
      closedFiscalYears: effectiveClosedYears,
    );
    final isEditable =
        !isClosedYear && record.payrollStatus == PayrollStatus.planned;
    final draft = _buildDraftRecord(record);

    return SohoGlassBottomSheet(
      palette: palette,
      title: '${record.monthKey.replaceAll('-', '年')}月分 給与入力・確定',
      trailingAction: isEditable
          ? TextButton.icon(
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
                    master.getResidentTaxForYearMonth(record.monthKey),
                  );
                });
                if (payrollState.settings.useAutoIncomeTax) {
                  _recalculateIncomeTax(record, appSettings.dependentsCount);
                }
              },
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('マスタ読込', style: TextStyle(fontSize: 12)),
            )
          : null,
      bottomBar: _buildBottomActions(
        context: context,
        palette: palette,
        record: record,
        draft: draft,
        notifier: notifier,
        appSettings: appSettings,
        isClosedYear: isClosedYear,
        effectiveClosedYears: effectiveClosedYears,
        effectiveFiscalEnd: effectiveFiscalEnd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isClosedYear)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SohoLockBanner(message: '年度末繰越済みの確定年度のため編集・確定解除はできません。'),
            )
          else if (!isEditable)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SohoLockBanner(
                message:
                    '「${record.payrollStatus.label}」状態のため金額欄はロックされています。変更する場合は計画へ戻してください。',
              ),
            ),
          SohoGroupedCard(
            palette: palette,
            borderColor: AppColors.flightOrange,
            borderWidth: 1.2,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '支給予定: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(record.scheduledPayDate)}',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    _statusBadge(record.payrollStatus, palette),
                  ],
                ),
                const SizedBox(height: 6),
                SohoKeyValueRow(
                  palette: palette,
                  label: '差引手取支給額（リアルタイム試算）',
                  amount: draft.netPay,
                  isEmphasized: true,
                  valueColor: draft.netPay < 0
                      ? AppColors.errorRed
                      : AppColors.flightOrange,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(palette: palette, title: '支給の部'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                _amountRow(
                  palette: palette,
                  label: '基本給・役員報酬',
                  controller: _baseSalaryCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '残業手当（金額直接入力）',
                  controller: _overtimeCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '各種手当',
                  controller: _allowancesCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                Divider(color: palette.border, height: 14),
                SohoKeyValueRow(
                  palette: palette,
                  label: '課税総支給額小計',
                  amount: draft.grossPay,
                  isEmphasized: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(
            palette: palette,
            title: '控除の部',
            trailing: isEditable
                ? GestureDetector(
                    onTap: () => _recalculateIncomeTax(
                      record,
                      appSettings.dependentsCount,
                    ),
                    child: const Text(
                      '[ 源泉税を再計算 ]',
                      style: TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : null,
          ),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                _amountRow(
                  palette: palette,
                  label: '健康保険料',
                  controller: _healthCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '介護保険料',
                  controller: _nursingCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '厚生年金保険料',
                  controller: _pensionCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '雇用保険料',
                  controller: _employmentCtrl,
                  enabled: isEditable,
                  onChanged: () => _recalculateIncomeTax(
                    record,
                    appSettings.dependentsCount,
                  ),
                ),
                _amountRow(
                  palette: palette,
                  label: '源泉所得税（自動算出/修正可）',
                  controller: _incomeTaxCtrl,
                  enabled: isEditable,
                  onChanged: () => setState(() {}),
                ),
                _amountRow(
                  palette: palette,
                  label: '住民税',
                  controller: _residentTaxCtrl,
                  enabled: isEditable,
                  onChanged: () => setState(() {}),
                ),
                _amountRow(
                  palette: palette,
                  label: 'その他控除',
                  controller: _otherDeductionCtrl,
                  enabled: isEditable,
                  onChanged: () => setState(() {}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SohoSectionHeader(palette: palette, title: '精算・年末調整・備考'),
          SohoGroupedCard(
            palette: palette,
            child: Column(
              children: [
                SohoKeyValueRow(
                  palette: palette,
                  label: '承認済立替経費精算（自動合算）',
                  amount: record.reimbursedExpenseTotal,
                  showPlusSign: true,
                ),
                const SizedBox(height: 4),
                _amountRow(
                  palette: palette,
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
                  style: TextStyle(color: palette.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: '備考・メモ（明細書印字可）',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isEditable) ...[
            const SizedBox(height: 12),
            SohoGroupedCard(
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
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '基本給・手当・社保・税額を翌月以降の計画月へ反映（残業・立替経費は除外）',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CupertinoSwitch(
                    value: _applyToFuturePlanned,
                    activeTrackColor: AppColors.flightOrange,
                    onChanged: (v) => setState(() => _applyToFuturePlanned = v),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildBottomActions({
    required BuildContext context,
    required AppThemePalette palette,
    required PayrollRecord record,
    required PayrollRecord draft,
    required PayrollNotifier notifier,
    required AppSettings appSettings,
    required bool isClosedYear,
    required List<int> effectiveClosedYears,
    required int effectiveFiscalEnd,
  }) {
    if (isClosedYear) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('閉じる（確定済年度）'),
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
                    const SnackBar(
                      content: Text('差引手取支給額がマイナスになっているため保存できません'),
                      backgroundColor: AppColors.errorRed,
                    ),
                  );
                  return;
                }
                await notifier.saveRecord(
                  draft,
                  applyToFuturePlannedMonths: _applyToFuturePlanned,
                );
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text(
                '内容を保存',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text(
                '銀行振込予約へ進む',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () async {
                if (draft.netPay < 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('差引手取支給額がマイナスになっているため振込予約へ進めません'),
                      backgroundColor: AppColors.errorRed,
                    ),
                  );
                  return;
                }
                await notifier.saveRecord(
                  draft,
                  applyToFuturePlannedMonths: _applyToFuturePlanned,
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
                      backgroundColor: AppColors.errorRed,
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
                backgroundColor: AppColors.successGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text(
                '支払完了を確定する（立替経費一斉消込）',
                style: TextStyle(fontWeight: FontWeight.bold),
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
                      backgroundColor: AppColors.errorRed,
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
              child: const Text(
                '計画（planned）へ戻して金額を修正する',
                style: TextStyle(fontSize: 12),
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
                foregroundColor: AppColors.errorRed,
                side: const BorderSide(color: AppColors.errorRed),
              ),
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: const Text(
                '管理者権限：確定を解除して計画へ戻す',
                style: TextStyle(fontSize: 12),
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
