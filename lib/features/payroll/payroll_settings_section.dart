import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../settings/settings_provider.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与モジュール詳細設定UIセクション (`PayrollSettingsSection` - spec_payroll-v5.md 準拠)
class PayrollSettingsSection extends ConsumerStatefulWidget {
  const PayrollSettingsSection({super.key});

  @override
  ConsumerState<PayrollSettingsSection> createState() =>
      _PayrollSettingsSectionState();
}

class _PayrollSettingsSectionState
    extends ConsumerState<PayrollSettingsSection> {
  bool _initialized = false;

  late TextEditingController _prefixController;
  late TextEditingController _employeeNameController;
  late TextEditingController _baseSalaryController;
  late TextEditingController _allowancesController;
  late TextEditingController _healthController;
  late TextEditingController _nursingController;
  late TextEditingController _pensionController;
  late TextEditingController _employmentController;
  late TextEditingController _manualTaxController;
  late Map<int, TextEditingController> _residentTaxControllers;

  @override
  void initState() {
    super.initState();
    _prefixController = TextEditingController();
    _employeeNameController = TextEditingController();
    _baseSalaryController = TextEditingController();
    _allowancesController = TextEditingController();
    _healthController = TextEditingController();
    _nursingController = TextEditingController();
    _pensionController = TextEditingController();
    _employmentController = TextEditingController();
    _manualTaxController = TextEditingController();
    _residentTaxControllers = {
      for (int m = 1; m <= 12; m++) m: TextEditingController(),
    };
  }

  void _syncControllers(
    AppSettings appSettings,
    PayrollSettings payrollSettings,
    UserPayrollMaster master,
  ) {
    if (_initialized) return;
    _prefixController.text = payrollSettings.autoPrefix;
    _employeeNameController.text = appSettings.employeeName;
    _baseSalaryController.text = CurrencyFormatter.format(
      master.defaultBaseSalary,
    );
    _allowancesController.text = CurrencyFormatter.format(
      master.defaultAllowances,
    );
    _healthController.text = CurrencyFormatter.format(master.healthInsurance);
    _nursingController.text = CurrencyFormatter.format(
      master.nursingCareInsurance,
    );
    _pensionController.text = CurrencyFormatter.format(master.welfarePension);
    _employmentController.text = CurrencyFormatter.format(
      master.employmentInsurance,
    );
    _manualTaxController.text = CurrencyFormatter.format(
      master.defaultIncomeTax,
    );
    for (int m = 1; m <= 12; m++) {
      _residentTaxControllers[m]!.text = CurrencyFormatter.format(
        master.getResidentTaxForMonth(m),
      );
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _employeeNameController.dispose();
    _baseSalaryController.dispose();
    _allowancesController.dispose();
    _healthController.dispose();
    _nursingController.dispose();
    _pensionController.dispose();
    _employmentController.dispose();
    _manualTaxController.dispose();
    for (final c in _residentTaxControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final payrollState = ref.watch(payrollProvider);
    final payrollNotifier = ref.read(payrollProvider.notifier);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(context, appSettings.themeMode);

    if (payrollState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final targetUserId = appSettings.userId;
    final master = payrollState.getMasterOrDefault(
      targetUserId,
      appSettings.tenantId,
    );
    _syncControllers(appSettings, payrollState.settings, master);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        SohoSectionHeader(palette: palette, title: '👔 給与・役員報酬マスタ設定'),

        // 1. 共通採番 ＆ 支払日ルール設定
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '自動採番プレフィックス',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: TextField(
                      controller: _prefixController,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onChanged: (val) => payrollNotifier.updateSettings(
                        payrollState.settings.copyWith(autoPrefix: val.trim()),
                      ),
                    ),
                  ),
                ],
              ),
              Divider(color: palette.border, height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '支給月区分',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SegmentedButton<PayrollPayMonthType>(
                    segments: const [
                      ButtonSegment(
                        value: PayrollPayMonthType.currentMonth,
                        label: Text('当月払い', style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: PayrollPayMonthType.nextMonth,
                        label: Text('翌月払い', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: {payrollState.settings.payMonthType},
                    onSelectionChanged: (setVal) {
                      if (setVal.isNotEmpty) {
                        payrollNotifier.updateSettings(
                          payrollState.settings.copyWith(
                            payMonthType: setVal.first,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '毎月支給日',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 10, label: Text('10日')),
                      ButtonSegment(value: 25, label: Text('25日')),
                      ButtonSegment(value: 31, label: Text('末日')),
                    ],
                    selected: {payrollState.settings.payDay},
                    onSelectionChanged: (setVal) {
                      if (setVal.isNotEmpty) {
                        payrollNotifier.updateSettings(
                          payrollState.settings.copyWith(payDay: setVal.first),
                        );
                      }
                    },
                  ),
                ],
              ),
              Divider(color: palette.border, height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '土日祝の前倒し自動補正',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '休日該当時、直前の営業日へ自動前倒し',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CupertinoSwitch(
                    value: payrollState.settings.autoShiftWeekend,
                    activeTrackColor: AppColors.flightOrange,
                    onChanged: (val) => payrollNotifier.updateSettings(
                      payrollState.settings.copyWith(autoShiftWeekend: val),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. 受給者氏名 ＆ 税法上の扶養親族等の数（AppSettings 共通連動）
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '受給者プロフィール・扶養情報（年調・帳票共通）',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _employeeNameController,
                style: TextStyle(color: palette.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  labelText: '受給者氏名（明細書・源泉徴収票印字）',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onChanged: (val) => settingsNotifier.updateEmployeeTaxProfile(
                  employeeName: val.trim(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '税法上の扶養親族等の数（甲欄）',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: appSettings.dependentsCount > 0
                            ? () => settingsNotifier.updateEmployeeTaxProfile(
                                dependentsCount:
                                    appSettings.dependentsCount - 1,
                              )
                            : null,
                      ),
                      Text(
                        '${appSettings.dependentsCount} 人',
                        style: const TextStyle(
                          color: AppColors.flightOrange,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        onPressed: () =>
                            settingsNotifier.updateEmployeeTaxProfile(
                              dependentsCount: appSettings.dependentsCount + 1,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 3. 標準支給額（役員報酬・基本給・手当）＋ 12ヶ月枠一括生成
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '標準支給月額（定期同額給与・基本給マスタ）',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              _buildAmountField(
                palette: palette,
                label: '役員報酬 / 基本給',
                controller: _baseSalaryController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(defaultBaseSalary: v),
                ),
              ),
              const SizedBox(height: 8),
              _buildAmountField(
                palette: palette,
                label: '標準各種手当',
                controller: _allowancesController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(defaultAllowances: v),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text(
                    '当期12ヶ月分の給与枠（計画）を一括生成',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    final fy = FiscalYearHelper.getCurrentFiscalYear(
                      now: DateTime.now(),
                      fiscalEndMonth: 3,
                    );
                    final count = await payrollNotifier
                        .generateFiscalYearRecords(
                          fiscalYear: fy,
                          fiscalEndMonth: 3,
                          targetUserId: targetUserId,
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            count > 0
                                ? '$fy年度の給与枠を $count ヶ月分一括生成しました'
                                : '$fy年度の給与枠はすでに全月作成済みです',
                          ),
                          backgroundColor: AppColors.successGreen,
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. 固定控除マスタ（社会保険料 ＆ 源泉所得税自動計算設定）
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '社会保険料 ＆ 源泉所得税マスタ',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              _buildAmountField(
                palette: palette,
                label: '健康保険料',
                controller: _healthController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(healthInsurance: v),
                ),
              ),
              const SizedBox(height: 8),
              _buildAmountField(
                palette: palette,
                label: '介護保険料（40歳以上）',
                controller: _nursingController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(nursingCareInsurance: v),
                ),
              ),
              const SizedBox(height: 8),
              _buildAmountField(
                palette: palette,
                label: '厚生年金保険料',
                controller: _pensionController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(welfarePension: v),
                ),
              ),
              const SizedBox(height: 8),
              _buildAmountField(
                palette: palette,
                label: '雇用保険料',
                controller: _employmentController,
                onChanged: (v) => payrollNotifier.saveMaster(
                  master.copyWith(employmentInsurance: v),
                ),
              ),
              Divider(color: palette.border, height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '源泉所得税の自動計算（電算機計算の特例）',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '総支給額・社保・扶養人数から月額甲欄を自動算出',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CupertinoSwitch(
                    value: master.useAutoIncomeTax,
                    activeTrackColor: AppColors.flightOrange,
                    onChanged: (val) => payrollNotifier.saveMaster(
                      master.copyWith(useAutoIncomeTax: val),
                    ),
                  ),
                ],
              ),
              if (!master.useAutoIncomeTax) ...[
                const SizedBox(height: 8),
                _buildAmountField(
                  palette: palette,
                  label: '手動固定 源泉所得税',
                  controller: _manualTaxController,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(defaultIncomeTax: v),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5. 住民税 12ヶ月分事前登録テーブル（6月改定・端数月対応）
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '住民税 12ヶ月分事前登録（特別徴収税額通知書）',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '6月改定や端数月を含め、1月〜12月分の月額を事前設定できます',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 3.1,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: 12,
                itemBuilder: (context, index) {
                  final month = index + 1;
                  return TextField(
                    controller: _residentTaxControllers[month],
                    keyboardType: TextInputType.number,
                    inputFormatters: [CurrencyFormatter.inputFormatter()],
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontFamily: 'Monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      labelText: '$month月分',
                      labelStyle: const TextStyle(fontSize: 11),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onChanged: (val) {
                      final parsed = CurrencyFormatter.parse(val);
                      final updatedMap = Map<int, double>.from(
                        master.residentTaxByMonth,
                      )..[month] = parsed;
                      payrollNotifier.saveMaster(
                        master.copyWith(residentTaxByMonth: updatedMap),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildAmountField({
    required AppThemePalette palette,
    required String label,
    required TextEditingController controller,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: palette.textSecondary, fontSize: 12),
          ),
        ),
        SizedBox(
          width: 145,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [CurrencyFormatter.inputFormatter()],
            textAlign: TextAlign.right,
            style: TextStyle(
              color: palette.textPrimary,
              fontFamily: 'Monospace',
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: (val) => onChanged(CurrencyFormatter.parse(val)),
          ),
        ),
      ],
    );
  }
}
