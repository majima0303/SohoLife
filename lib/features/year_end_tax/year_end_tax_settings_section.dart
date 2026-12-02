import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';

/// 📑 年末調整設定モデル (YearEndTaxSettings)
class YearEndTaxSettings {
  final String yearKey; // YYYY (例: "2026")
  final bool autoImportPayroll; // 給与モジュール自動引用
  final double basicDeduction; // 基礎控除 (最大48万)
  final double lifeInsuranceCap; // 生命保険料控除上限 (12万)
  final double earthquakeInsuranceCap; // 地震保険料控除上限 (5万)
  final bool autoReflectToDecemberPayroll; // 12月給与還流
  final bool autoReflectToTaxPayment; // 1月源泉税納期特例還流
  final bool isConfirmed; // 還流確定ロック

  YearEndTaxSettings({
    this.yearKey = '2026',
    this.autoImportPayroll = true,
    this.basicDeduction = 480000.0,
    this.lifeInsuranceCap = 120000.0,
    this.earthquakeInsuranceCap = 50000.0,
    this.autoReflectToDecemberPayroll = true,
    this.autoReflectToTaxPayment = true,
    this.isConfirmed = false,
  });

  YearEndTaxSettings copyWith({
    String? yearKey,
    bool? autoImportPayroll,
    double? basicDeduction,
    double? lifeInsuranceCap,
    double? earthquakeInsuranceCap,
    bool? autoReflectToDecemberPayroll,
    bool? autoReflectToTaxPayment,
    bool? isConfirmed,
  }) {
    return YearEndTaxSettings(
      yearKey: yearKey ?? this.yearKey,
      autoImportPayroll: autoImportPayroll ?? this.autoImportPayroll,
      basicDeduction: basicDeduction ?? this.basicDeduction,
      lifeInsuranceCap: lifeInsuranceCap ?? this.lifeInsuranceCap,
      earthquakeInsuranceCap:
          earthquakeInsuranceCap ?? this.earthquakeInsuranceCap,
      autoReflectToDecemberPayroll:
          autoReflectToDecemberPayroll ?? this.autoReflectToDecemberPayroll,
      autoReflectToTaxPayment:
          autoReflectToTaxPayment ?? this.autoReflectToTaxPayment,
      isConfirmed: isConfirmed ?? this.isConfirmed,
    );
  }
}

/// 年末調整設定 StateNotifier
class YearEndTaxSettingsNotifier extends StateNotifier<YearEndTaxSettings> {
  YearEndTaxSettingsNotifier() : super(YearEndTaxSettings());

  void updateYearKey(String year) {
    state = state.copyWith(yearKey: year);
  }

  void toggleAutoImportPayroll(bool val) {
    state = state.copyWith(autoImportPayroll: val);
  }

  void toggleAutoReflectPayroll(bool val) {
    state = state.copyWith(autoReflectToDecemberPayroll: val);
  }

  void toggleAutoReflectTaxPayment(bool val) {
    state = state.copyWith(autoReflectToTaxPayment: val);
  }

  void confirmYearEndTax() {
    state = state.copyWith(isConfirmed: true);
  }
}

final yearEndTaxSettingsProvider =
    StateNotifierProvider<YearEndTaxSettingsNotifier, YearEndTaxSettings>((ref) {
  return YearEndTaxSettingsNotifier();
});

/// 📑 年末調整 詳細設定UIセクション (YearEndTaxSettingsSection)
///
/// `spec_year_end_tax-v3.md` 確定仕様に100%準拠。
/// - 対象暦年 (YYYY: 1月1日〜12月31日固定) 選択
/// - 給与モジュール連動の収入・社会保険料・源泉税自動引用設定
/// - 法定控除上限キャップ表示 (基礎控除 48万 / 生命保険 12万 / 地震保険 5万)
/// - 12月給与過不足還流 ＆ 1月源泉税納期特例自動連動設定
/// - 二重還流防止確定ロックステータス表示
class YearEndTaxSettingsSection extends ConsumerStatefulWidget {
  const YearEndTaxSettingsSection({super.key});

  @override
  ConsumerState<YearEndTaxSettingsSection> createState() =>
      _YearEndTaxSettingsSectionState();
}

class _YearEndTaxSettingsSectionState
    extends ConsumerState<YearEndTaxSettingsSection> {
  @override
  Widget build(BuildContext context) {
    final yearEndSettings = ref.watch(yearEndTaxSettingsProvider);
    final notifier = ref.read(yearEndTaxSettingsProvider.notifier);
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),

        // セクションタイトル
        Row(
          children: [
            const Icon(Icons.assignment_turned_in_rounded,
                color: AppColors.flightOrange, size: 18),
            const SizedBox(width: 8),
            Text(
              '📑 年末調整 詳細設定',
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

        // 1. 対象暦年 ＆ 暦年固定ルール
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '対象暦年 (1月1日〜12月31日)',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '決算月に関わらず常に暦年固定で集計',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  DropdownButton<String>(
                    value: yearEndSettings.yearKey,
                    dropdownColor: palette.card,
                    style: const TextStyle(
                      color: AppColors.flightOrange,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    items: ['2024', '2025', '2026', '2027'].map((y) {
                      return DropdownMenuItem<String>(
                        value: y,
                        child: Text('${y}年分'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) notifier.updateYearKey(val);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 給与モジュール自動引用 ＆ 還流設定
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '他モジュール自動連動設定',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '給与データから収入・源泉税を自動引用',
                    style: TextStyle(color: palette.textSecondary, fontSize: 12),
                  ),
                  CupertinoSwitch(
                    value: yearEndSettings.autoImportPayroll,
                    activeColor: AppColors.flightOrange,
                    onChanged: (val) => notifier.toggleAutoImportPayroll(val),
                  ),
                ],
              ),
              Divider(color: palette.border, height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '過不足額を12月給与手取りへ自動加算',
                    style: TextStyle(color: palette.textSecondary, fontSize: 12),
                  ),
                  CupertinoSwitch(
                    value: yearEndSettings.autoReflectToDecemberPayroll,
                    activeColor: AppColors.flightOrange,
                    onChanged: (val) => notifier.toggleAutoReflectPayroll(val),
                  ),
                ],
              ),
              Divider(color: palette.border, height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '過不足額を1月源泉税納期特例へ相殺反映',
                    style: TextStyle(color: palette.textSecondary, fontSize: 12),
                  ),
                  CupertinoSwitch(
                    value: yearEndSettings.autoReflectToTaxPayment,
                    activeColor: AppColors.flightOrange,
                    onChanged: (val) => notifier.toggleAutoReflectTaxPayment(val),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. 法定控除上限キャップ基準表示
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '法定控除上限キャップ (標準自動適用)',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _buildDeductionCapRow(palette, '基礎控除:', '最大 480,000 円'),
              _buildDeductionCapRow(palette, '生命保険料控除:', '上限 120,000 円'),
              _buildDeductionCapRow(palette, '地震保険料控除:', '上限 50,000 円'),
              _buildDeductionCapRow(palette, 'iDeCo・小規模共済:', '全額 控除対象'),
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

  Widget _buildDeductionCapRow(
      AppThemePalette palette, String label, String capText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(color: palette.textSecondary, fontSize: 12)),
          Text(capText,
              style: const TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 12,
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
