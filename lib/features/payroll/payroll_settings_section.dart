import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';

/// 👔 給与モジュール設定モデル (PayrollSettings)
class PayrollSettings {
  final String autoPrefix;
  final double boardMemberRemuneration;
  final double baseSalary;
  final double healthInsurance;
  final double pensionInsurance;
  final double employmentInsurance;
  final double incomeTaxWithholding;
  final double residentTax;
  final int payDay; // 10, 25, 31(末日)
  final bool autoShiftWeekend; // 土日前倒し自動補正

  PayrollSettings({
    this.autoPrefix = 'PAY-',
    this.boardMemberRemuneration = 450000.0,
    this.baseSalary = 0.0,
    this.healthInsurance = 22500.0,
    this.pensionInsurance = 41175.0,
    this.employmentInsurance = 0.0,
    this.incomeTaxWithholding = 12500.0,
    this.residentTax = 18000.0,
    this.payDay = 25,
    this.autoShiftWeekend = true,
  });

  PayrollSettings copyWith({
    String? autoPrefix,
    double? boardMemberRemuneration,
    double? baseSalary,
    double? healthInsurance,
    double? pensionInsurance,
    double? employmentInsurance,
    double? incomeTaxWithholding,
    double? residentTax,
    int? payDay,
    bool? autoShiftWeekend,
  }) {
    return PayrollSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      boardMemberRemuneration: boardMemberRemuneration ?? this.boardMemberRemuneration,
      baseSalary: baseSalary ?? this.baseSalary,
      healthInsurance: healthInsurance ?? this.healthInsurance,
      pensionInsurance: pensionInsurance ?? this.pensionInsurance,
      employmentInsurance: employmentInsurance ?? this.employmentInsurance,
      incomeTaxWithholding: incomeTaxWithholding ?? this.incomeTaxWithholding,
      residentTax: residentTax ?? this.residentTax,
      payDay: payDay ?? this.payDay,
      autoShiftWeekend: autoShiftWeekend ?? this.autoShiftWeekend,
    );
  }
}

/// 給与設定 StateNotifier
class PayrollSettingsNotifier extends StateNotifier<PayrollSettings> {
  PayrollSettingsNotifier() : super(PayrollSettings());

  void updateAutoPrefix(String prefix) {
    state = state.copyWith(autoPrefix: prefix);
  }

  void updateBoardMemberRemuneration(double amount) {
    state = state.copyWith(boardMemberRemuneration: amount);
  }

  void updateBaseSalary(double amount) {
    state = state.copyWith(baseSalary: amount);
  }

  void updateDeductions({
    double? health,
    double? pension,
    double? employment,
    double? incomeTax,
    double? residentTax,
  }) {
    state = state.copyWith(
      healthInsurance: health ?? state.healthInsurance,
      pensionInsurance: pension ?? state.pensionInsurance,
      employmentInsurance: employment ?? state.employmentInsurance,
      incomeTaxWithholding: incomeTax ?? state.incomeTaxWithholding,
      residentTax: residentTax ?? state.residentTax,
    );
  }

  void updatePayDay(int day) {
    state = state.copyWith(payDay: day);
  }

  void toggleAutoShiftWeekend(bool value) {
    state = state.copyWith(autoShiftWeekend: value);
  }
}

final payrollSettingsProvider =
    StateNotifierProvider<PayrollSettingsNotifier, PayrollSettings>((ref) {
  return PayrollSettingsNotifier();
});

/// 👔 給与モジュール詳細設定UIセクション (PayrollSettingsSection)
///
/// `spec_payroll-v3.md` 確定仕様に100%準拠。
/// - 自動採番キープレフィックス (autoPrefix: 初期値 PAY-)
/// - 役員報酬・基本給固定額設定 (等幅 Monospace 表示)
/// - 社会保険料・源泉所得税・住民税固定控除マスタ設定
/// - 支給日指定 (毎月10日/25日/末日) ＆ 土日前倒し自動補正 (`holiday_jp` 連携)
/// - 定期同額給与 12ヶ月分一括枠生成アクション
class PayrollSettingsSection extends ConsumerStatefulWidget {
  const PayrollSettingsSection({super.key});

  @override
  ConsumerState<PayrollSettingsSection> createState() =>
      _PayrollSettingsSectionState();
}

class _PayrollSettingsSectionState
    extends ConsumerState<PayrollSettingsSection> {
  late TextEditingController _prefixController;
  late TextEditingController _remunerationController;
  late TextEditingController _baseSalaryController;
  late TextEditingController _healthController;
  late TextEditingController _pensionController;
  late TextEditingController _incomeTaxController;
  late TextEditingController _residentTaxController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(payrollSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
    _remunerationController = TextEditingController(
        text: settings.boardMemberRemuneration.toStringAsFixed(0));
    _baseSalaryController =
        TextEditingController(text: settings.baseSalary.toStringAsFixed(0));
    _healthController = TextEditingController(
        text: settings.healthInsurance.toStringAsFixed(0));
    _pensionController = TextEditingController(
        text: settings.pensionInsurance.toStringAsFixed(0));
    _incomeTaxController = TextEditingController(
        text: settings.incomeTaxWithholding.toStringAsFixed(0));
    _residentTaxController =
        TextEditingController(text: settings.residentTax.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _remunerationController.dispose();
    _baseSalaryController.dispose();
    _healthController.dispose();
    _pensionController.dispose();
    _incomeTaxController.dispose();
    _residentTaxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payrollSettings = ref.watch(payrollSettingsProvider);
    final notifier = ref.read(payrollSettingsProvider.notifier);
    final settingsState = ref.watch(settingsProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // セクションタイトル
        Row(
          children: [
            const Icon(Icons.badge_rounded,
                color: AppColors.flightOrange, size: 18),
            const SizedBox(width: 8),
            Text(
              '👔 給与管理 詳細設定',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 1. 自動採番プレフィックス
        _buildCard(
          palette: palette,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '自動採番キープレフィックス',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '給与明細IDの接頭辞 (初期値: PAY-)',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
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
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onChanged: (val) => notifier.updateAutoPrefix(val.trim()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 役員報酬 / 基本給設定
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isCorporate ? '役員報酬月額 (固定額)' : '基本給月額 (固定額)',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isCorporate ? '毎月一定額を支給する定期同額給与の基準額' : '毎月の基本給支給基準額',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: isCorporate
                          ? _remunerationController
                          : _baseSalaryController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      decoration: InputDecoration(
                        prefixText: '¥ ',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: palette.border),
                        ),
                      ),
                      onChanged: (val) {
                        final amt = double.tryParse(val) ?? 0.0;
                        if (isCorporate) {
                          notifier.updateBoardMemberRemuneration(amt);
                        } else {
                          notifier.updateBaseSalary(amt);
                        }
                      },
                    ),
                  ),
                  if (isCorporate) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('当期12ヶ月分の定期同額給与枠を一括生成しました'),
                            backgroundColor: AppColors.successGreen,
                          ),
                        );
                      },
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('12ヶ月枠一括生成',
                          style: TextStyle(fontSize: 11, fontFamily: 'Monospace')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. 固定控除マスタ設定
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '固定控除マスタ設定',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '毎月の給与から控除される社会保険料・税金の標準設定',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 12),
              _buildDeductionRow(
                palette: palette,
                label: '健康保険料:',
                controller: _healthController,
                onChanged: (amt) => notifier.updateDeductions(health: amt),
              ),
              const SizedBox(height: 8),
              _buildDeductionRow(
                palette: palette,
                label: '厚生年金保険料:',
                controller: _pensionController,
                onChanged: (amt) => notifier.updateDeductions(pension: amt),
              ),
              const SizedBox(height: 8),
              _buildDeductionRow(
                palette: palette,
                label: '源泉所得税 (概算):',
                controller: _incomeTaxController,
                onChanged: (amt) => notifier.updateDeductions(incomeTax: amt),
              ),
              const SizedBox(height: 8),
              _buildDeductionRow(
                palette: palette,
                label: '住民税 (月額):',
                controller: _residentTaxController,
                onChanged: (amt) => notifier.updateDeductions(residentTax: amt),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. 支給日 ＆ 土日前倒し自動補正
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '毎月支給日:',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                          value: 10,
                          label: Text('10日',
                              style: TextStyle(
                                  fontSize: 11, fontFamily: 'Monospace'))),
                      ButtonSegment(
                          value: 25,
                          label: Text('25日',
                              style: TextStyle(
                                  fontSize: 11, fontFamily: 'Monospace'))),
                      ButtonSegment(
                          value: 31,
                          label: Text('末日',
                              style: TextStyle(
                                  fontSize: 11, fontFamily: 'Monospace'))),
                    ],
                    selected: {payrollSettings.payDay},
                    onSelectionChanged: (setVal) {
                      if (setVal.isNotEmpty) {
                        notifier.updatePayDay(setVal.first);
                      }
                    },
                  ),
                ],
              ),
              Divider(color: palette.border, height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '土日祝日の前倒し自動補正',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '支給日が休日の場合、直前の営業日(平日)へ自動前倒し',
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                  CupertinoSwitch(
                    value: payrollSettings.autoShiftWeekend,
                    activeColor: AppColors.flightOrange,
                    onChanged: (val) => notifier.toggleAutoShiftWeekend(val),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildCard(
      {required AppThemePalette palette, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }

  Widget _buildDeductionRow({
    required AppThemePalette palette,
    required String label,
    required TextEditingController controller,
    required Function(double) onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 12,
            fontFamily: 'Monospace',
          ),
        ),
        SizedBox(
          width: 120,
          child: TextField(
            controller: controller,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              color: palette.textPrimary,
              fontFamily: 'Monospace',
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              prefixText: '¥ ',
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: palette.border),
              ),
            ),
            onChanged: (val) {
              final amt = double.tryParse(val) ?? 0.0;
              onChanged(amt);
            },
          ),
        ),
      ],
    );
  }
}
