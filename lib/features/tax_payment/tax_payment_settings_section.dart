import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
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

    return Card(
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    _NumberTile(
                      palette: palette,
                      label: '法人住民税 均等割年額（円）',
                      value: settings.corporateEqualizationTax.round(),
                      onChanged: (v) => notifier.updateSettings(
                        settings.copyWith(
                          corporateEqualizationTax: v.toDouble(),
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
                      trailing: DropdownButton<int>(
                        value: settings.personalBlueReturnDeduction.round(),
                        dropdownColor: palette.card,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                        items: const [
                          DropdownMenuItem(value: 650000, child: Text('65万円')),
                          DropdownMenuItem(value: 550000, child: Text('55万円')),
                          DropdownMenuItem(value: 100000, child: Text('10万円')),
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
                    trailing: DropdownButton<int>(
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
    );
  }
}

class _NumberTile extends StatelessWidget {
  final AppThemePalette palette;
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _NumberTile({
    required this.palette,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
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
        value: const [70000, 71000, 72000, 75000, 80000].contains(value)
            ? value
            : 70000,
        dropdownColor: palette.card,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: palette.textPrimary,
        ),
        items: const [
          DropdownMenuItem(value: 70000, child: Text('¥70,000（標準）')),
          DropdownMenuItem(value: 71000, child: Text('¥71,000')),
          DropdownMenuItem(value: 72000, child: Text('¥72,000')),
          DropdownMenuItem(value: 75000, child: Text('¥75,000')),
          DropdownMenuItem(value: 80000, child: Text('¥80,000')),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
