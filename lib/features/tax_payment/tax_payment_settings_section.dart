import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_provider.dart';

/// 🏛️ 設定画面アコーディオン挿入用・納税管理専用設定セクション
class TaxPaymentSettingsSection extends ConsumerStatefulWidget {
  const TaxPaymentSettingsSection({super.key});

  @override
  ConsumerState<TaxPaymentSettingsSection> createState() =>
      _TaxPaymentSettingsSectionState();
}

class _TaxPaymentSettingsSectionState
    extends ConsumerState<TaxPaymentSettingsSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final taxState = ref.watch(taxPaymentProvider);
    final settings = taxState.settings;
    final notifier = ref.read(taxPaymentProvider.notifier);
    final isCorporate = ref.watch(isCorporateBusinessModeProvider);

    return SohoResponsiveContainer(
      maxWidth: 840.0,
      padding: EdgeInsets.zero,
      child: Card(
        margin: EdgeInsets.zero,
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: _isExpanded ? AppColors.flightOrange : palette.border,
            width: _isExpanded ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_outlined,
                      size: 18,
                      color: AppColors.flightOrange,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '納税管理・仮試算税率設定',
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      _isExpanded ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: palette.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            if (_isExpanded) ...[
              Divider(height: 1, color: palette.border),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isCorporate) ...[
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '源泉所得税 納期の特例（年2回納付）',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'ON: 7/10・翌1/20 ／ OFF: 毎月翌月10日納付',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                        value: settings.isSpecialWithholdingProvision,
                        activeTrackColor: AppColors.flightOrange,
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(isSpecialWithholdingProvision: v),
                        ),
                      ),
                      Divider(color: palette.border),
                      _DoubleDropdownTile(
                        palette: palette,
                        label: '法人税 年800万円以下（軽減税率）',
                        value: settings.corporateTaxRateUnder8M,
                        options: const [15.0, 19.0],
                        suffix: '%',
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(corporateTaxRateUnder8M: v),
                        ),
                      ),
                      _DoubleDropdownTile(
                        palette: palette,
                        label: '法人税 年800万円超（本則税率）',
                        value: settings.corporateTaxRateOver8M,
                        options: const [23.2, 23.4],
                        suffix: '%',
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(corporateTaxRateOver8M: v),
                        ),
                      ),
                      _DoubleDropdownTile(
                        palette: palette,
                        label: '法人住民税 法人税割標準率',
                        value: settings.corporateInhabitantTaxRate,
                        options: const [7.0, 10.4],
                        suffix: '%',
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(corporateInhabitantTaxRate: v),
                        ),
                      ),
                      _NumberTile(
                        palette: palette,
                        label: '法人住民税 均等割年額（円）',
                        value: settings.corporateEqualizationTax.round(),
                        items: <int>[70000, 71000, 72000, 75000, 80000],
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(
                            corporateEqualizationTax: v.toDouble(),
                          ),
                        ),
                      ),

                      _NumberTile(
                        palette: palette,
                        label: '法人税 中間申告判定基準額（円）',
                        value: settings.corporateInterimThreshold.round(),
                        items: <int>[200000, 300000, 500000],
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(
                            corporateInterimThreshold: v.toDouble(),
                          ),
                        ),
                      ),
                    ] else ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '青色申告特別控除額',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                        ),
                        trailing: DropdownButton(
                          value: settings.personalBlueReturnDeduction.round(),
                          dropdownColor: palette.card,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 650000,
                              child: Text('65万円'),
                            ),
                            DropdownMenuItem(
                              value: 550000,
                              child: Text('55万円'),
                            ),
                            DropdownMenuItem(
                              value: 100000,
                              child: Text('10万円'),
                            ),
                            DropdownMenuItem(value: 0, child: Text('0円（白色）')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              notifier.updateSettings(
                                settings.copyWith(
                                  personalBlueReturnDeduction: v.toDouble(),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      _DoubleDropdownTile(
                        palette: palette,
                        label: '個人事業税 業種別標準税率',
                        value: settings.personalBusinessTaxRate,
                        options: const [5.0, 4.0, 3.0],
                        suffix: '%',
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(personalBusinessTaxRate: v),
                        ),
                      ),
                      _NumberTile(
                        palette: palette,
                        label: '申告所得税 予定納税基準額（円）',
                        value: settings.personalEstimatedTaxThreshold.round(),
                        items: <int>[150000, 200000, 300000],
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(
                            personalEstimatedTaxThreshold: v.toDouble(),
                          ),
                        ),
                      ),
                    ],
                    Divider(color: palette.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '消費税 簡易課税みなし仕入率',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        '第5種サービス業・IT開発: 50% ／ 第4種: 60%',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.textSecondary,
                        ),
                      ),
                      trailing: DropdownButton(
                        value: settings.simplifiedConsumptionRatio.round(),
                        dropdownColor: palette.card,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                        items: const [
                          DropdownMenuItem(value: 90, child: Text('第1種 90%')),
                          DropdownMenuItem(value: 80, child: Text('第2種 80%')),
                          DropdownMenuItem(value: 70, child: Text('第3種 70%')),
                          DropdownMenuItem(value: 60, child: Text('第4種 60%')),
                          DropdownMenuItem(value: 50, child: Text('第5種 50%')),
                          DropdownMenuItem(value: 40, child: Text('第6種 40%')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSettings(
                              settings.copyWith(
                                simplifiedConsumptionRatio: v.toDouble(),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NumberTile extends StatelessWidget {
  final AppThemePalette palette;
  final String label;
  final int value;
  final List<int> items;
  final ValueChanged<int> onChanged;

  const _NumberTile({
    required this.palette,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeVal = items.contains(value) ? value : items.first;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: palette.textPrimary,
        ),
      ),
      trailing: DropdownButton<int>(
        value: safeVal,
        dropdownColor: palette.card,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: palette.textPrimary,
        ),
        items: items
            .map(
              (v) => DropdownMenuItem<int>(
                value: v,
                child: Text(
                  '¥${v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}',
                ),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}

class _DoubleDropdownTile extends StatelessWidget {
  final AppThemePalette palette;
  final String label;
  final double value;
  final List<double> options;
  final String suffix;
  final ValueChanged<double> onChanged;

  const _DoubleDropdownTile({
    required this.palette,
    required this.label,
    required this.value,
    required this.options,
    required this.suffix,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeVal = options.contains(value) ? value : options.first;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: palette.textPrimary,
        ),
      ),
      trailing: DropdownButton<double>(
        value: safeVal,
        dropdownColor: palette.card,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: palette.textPrimary,
        ),
        items: options
            .map(
              (v) => DropdownMenuItem<double>(
                value: v,
                child: Text('${v.toStringAsFixed(1)}$suffix'),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
