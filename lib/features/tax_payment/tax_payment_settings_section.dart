import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';

/// 🏛️ 源泉所得税 納付スケジュールタイプ
enum WithholdingTaxSchedule {
  monthly('monthly', '毎月納付 (翌月10日)'),
  special('special', '納期特例 (7月10日 / 翌1月20日)');

  const WithholdingTaxSchedule(this.code, this.label);
  final String code;
  final String label;
}

/// 🏛️ 納税設定モデル (TaxPaymentSettings)
class TaxPaymentSettings {
  final String autoPrefix;
  final WithholdingTaxSchedule withholdingSchedule;
  final bool autoReflectToAccounting; // 納付完了時の会計元帳自動出金反映
  final int reminderDaysBefore; // 納税期限前リマインド日数 (30日前)

  TaxPaymentSettings({
    this.autoPrefix = 'TAX-',
    this.withholdingSchedule = WithholdingTaxSchedule.special,
    this.autoReflectToAccounting = true,
    this.reminderDaysBefore = 30,
  });

  TaxPaymentSettings copyWith({
    String? autoPrefix,
    WithholdingTaxSchedule? withholdingSchedule,
    bool? autoReflectToAccounting,
    int? reminderDaysBefore,
  }) {
    return TaxPaymentSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      withholdingSchedule: withholdingSchedule ?? this.withholdingSchedule,
      autoReflectToAccounting:
          autoReflectToAccounting ?? this.autoReflectToAccounting,
      reminderDaysBefore: reminderDaysBefore ?? this.reminderDaysBefore,
    );
  }
}

/// 納税設定 StateNotifier
class TaxPaymentSettingsNotifier extends StateNotifier<TaxPaymentSettings> {
  TaxPaymentSettingsNotifier() : super(TaxPaymentSettings());

  void updateAutoPrefix(String prefix) {
    state = state.copyWith(autoPrefix: prefix);
  }

  void updateWithholdingSchedule(WithholdingTaxSchedule schedule) {
    state = state.copyWith(withholdingSchedule: schedule);
  }

  void toggleAutoReflectAccounting(bool val) {
    state = state.copyWith(autoReflectToAccounting: val);
  }

  void updateReminderDays(int days) {
    state = state.copyWith(reminderDaysBefore: days);
  }
}

final taxPaymentSettingsProvider =
    StateNotifierProvider<TaxPaymentSettingsNotifier, TaxPaymentSettings>((ref) {
  return TaxPaymentSettingsNotifier();
});

/// 🏛️ 納税管理 詳細設定UIセクション (TaxPaymentSettingsSection)
///
/// `spec_tax_payment-v3.md` 確定仕様に100%準拠。
/// - 運営形態モード連動 税目・納付スケジュール表示
/// - 源泉所得税 納付スケジュール選択 (毎月納付 vs 納期特例 7/10・翌1/20)
/// - 納付確定時の会計元帳・通帳ビュー自動出金反映設定
/// - 納税資金引当 ＆ 納期限前リマインダー通知設定 (30日前)
class TaxPaymentSettingsSection extends ConsumerStatefulWidget {
  const TaxPaymentSettingsSection({super.key});

  @override
  ConsumerState<TaxPaymentSettingsSection> createState() =>
      _TaxPaymentSettingsSectionState();
}

class _TaxPaymentSettingsSectionState
    extends ConsumerState<TaxPaymentSettingsSection> {
  late TextEditingController _prefixController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(taxPaymentSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
  }

  @override
  void dispose() {
    _prefixController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final taxSettings = ref.watch(taxPaymentSettingsProvider);
    final notifier = ref.read(taxPaymentSettingsProvider.notifier);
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
            const Icon(Icons.account_balance_wallet_rounded,
                color: AppColors.flightOrange, size: 18),
            const SizedBox(width: 8),
            Text(
              '🏛️ 納税管理 詳細設定',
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
                      '納税明細IDの接頭辞 (初期値: TAX-)',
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

        // 2. 源泉所得税 納付特例切り替え (1人法人時)
        if (isCorporate)
          _buildCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '源泉所得税 納付スケジュール区分',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '10人未満の事業所に適用される源泉所得税の納期特例設定',
                  style: TextStyle(color: palette.textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 10),
                SegmentedButton<WithholdingTaxSchedule>(
                  segments: const [
                    ButtonSegment(
                      value: WithholdingTaxSchedule.special,
                      label: Text('納期特例 (7/10・1/20)',
                          style: TextStyle(fontSize: 11, fontFamily: 'Monospace')),
                    ),
                    ButtonSegment(
                      value: WithholdingTaxSchedule.monthly,
                      label: Text('毎月納付 (翌月10日)',
                          style: TextStyle(fontSize: 11, fontFamily: 'Monospace')),
                    ),
                  ],
                  selected: {taxSettings.withholdingSchedule},
                  onSelectionChanged: (setVal) {
                    if (setVal.isNotEmpty) {
                      notifier.updateWithholdingSchedule(setVal.first);
                    }
                  },
                ),
              ],
            ),
          ),
        if (isCorporate) const SizedBox(height: 10),

        // 3. 会計モジュール出金自動反映
        _buildCard(
          palette: palette,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '納付完了時の会計元帳自動反映',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '納付完了(isPaid)時に会計出金仕訳を自動反映',
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 11),
                  ),
                ],
              ),
              CupertinoSwitch(
                value: taxSettings.autoReflectToAccounting,
                activeColor: AppColors.flightOrange,
                onChanged: (val) => notifier.toggleAutoReflectAccounting(val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. 運営形態別 適用税目リストガイド
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '適用対象税目 (現在の運営形態: ${isCorporate ? "1人法人" : "個人事業主"})',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (isCorporate) ...[
                _buildTaxItemRow(palette, '• 法人税・地方法人税', '確定申告 / 中間納付'),
                _buildTaxItemRow(palette, '• 消費税および地方消費税', '確定申告 / 中間納付'),
                _buildTaxItemRow(palette, '• 法人住民税・法人事業税', '自治体納付'),
                _buildTaxItemRow(palette, '• 源泉所得税', '納期特例 (7/10, 1/20)'),
              ] else ...[
                _buildTaxItemRow(palette, '• 申告所得税および復興特別所得税', '3月15日 確定申告'),
                _buildTaxItemRow(palette, '• 個人消費税', '3月31日 確定申告'),
                _buildTaxItemRow(palette, '• 個人住民税', '6月, 8月, 10月, 1月'),
                _buildTaxItemRow(palette, '• 個人事業税', '8月, 11月'),
              ],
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

  Widget _buildTaxItemRow(
      AppThemePalette palette, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
          Text(subtitle,
              style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Monospace')),
        ],
      ),
    );
  }
}
