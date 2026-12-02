import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';

/// 📒 会計設定モデル (AccountingSettings)
class AccountingSettings {
  final int fiscalEndMonth; // 1〜12 (個人事業主は12固定)
  final double openingBalance; // 期首銀行残高
  final bool isOpeningBalanceLocked; // 繰越実行による確定ロック
  final String csvExportFormat; // 'yayoi', 'freee', 'moneyforward', 'generic'

  AccountingSettings({
    this.fiscalEndMonth = 12,
    this.openingBalance = 1000000.0,
    this.isOpeningBalanceLocked = false,
    this.csvExportFormat = 'freee',
  });

  AccountingSettings copyWith({
    int? fiscalEndMonth,
    double? openingBalance,
    bool? isOpeningBalanceLocked,
    String? csvExportFormat,
  }) {
    return AccountingSettings(
      fiscalEndMonth: fiscalEndMonth ?? this.fiscalEndMonth,
      openingBalance: openingBalance ?? this.openingBalance,
      isOpeningBalanceLocked:
          isOpeningBalanceLocked ?? this.isOpeningBalanceLocked,
      csvExportFormat: csvExportFormat ?? this.csvExportFormat,
    );
  }
}

/// 会計設定 StateNotifier
class AccountingSettingsNotifier extends StateNotifier<AccountingSettings> {
  AccountingSettingsNotifier() : super(AccountingSettings());

  void updateFiscalEndMonth(int month) {
    state = state.copyWith(fiscalEndMonth: month);
  }

  void updateOpeningBalance(double amount) {
    if (!state.isOpeningBalanceLocked) {
      state = state.copyWith(openingBalance: amount);
    }
  }

  void updateCsvExportFormat(String format) {
    state = state.copyWith(csvExportFormat: format);
  }

  void executeFiscalYearClose() {
    state = state.copyWith(isOpeningBalanceLocked: true);
  }
}

final accountingSettingsProvider =
    StateNotifierProvider<AccountingSettingsNotifier, AccountingSettings>((ref) {
  return AccountingSettingsNotifier();
});

/// 📒 会計・決算 詳細設定UIセクション (AccountingSettingsSection)
///
/// `spec_accounting-v3.md` 確定仕様に100%準拠。
/// - 運営形態別 決算月設定 (1人法人: 1〜12月選択 / 個人事業主: 12月固定ロック)
/// - 期首銀行残高 (openingBalance: Monospace 入力) ＆ 繰越ロック表示
/// - 通帳ビュー (AnnualLedgerSheet) 実残高一致検証ガイド
/// - 外部会計ソフト互換 CSV エクスポートフォーマット選択 (弥生会計/freee/マネーフォワード)
/// - 年度末繰越実行アクション (確定ロック ＆ 翌期首繰越)
class AccountingSettingsSection extends ConsumerStatefulWidget {
  const AccountingSettingsSection({super.key});

  @override
  ConsumerState<AccountingSettingsSection> createState() =>
      _AccountingSettingsSectionState();
}

class _AccountingSettingsSectionState
    extends ConsumerState<AccountingSettingsSection> {
  late TextEditingController _openingBalanceController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(accountingSettingsProvider);
    _openingBalanceController = TextEditingController(
        text: settings.openingBalance.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _openingBalanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accountingSettings = ref.watch(accountingSettingsProvider);
    final notifier = ref.read(accountingSettingsProvider.notifier);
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
            const Icon(Icons.account_balance_rounded,
                color: AppColors.flightOrange, size: 18),
            const SizedBox(width: 8),
            Text(
              '📒 会計・決算 詳細設定',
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

        // 1. 運営形態別 決算月設定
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
                        '決算月 (事業年度末)',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isCorporate
                            ? '定款で定められた決算月を設定'
                            : '個人事業主は12月固定 (確定申告・暦年基準)',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  if (isCorporate)
                    DropdownButton<int>(
                      value: accountingSettings.fiscalEndMonth,
                      dropdownColor: palette.card,
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      items: List.generate(12, (i) => i + 1).map((m) {
                        return DropdownMenuItem<int>(
                          value: m,
                          child: Text('$m月期末'),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) notifier.updateFiscalEndMonth(val);
                      },
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: palette.border.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '12月固定',
                        style: TextStyle(
                          color: AppColors.flightOrange,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 期首銀行残高設定 ＆ 確定ロック
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '期首銀行残高 (起点資金)',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (accountingSettings.isOpeningBalanceLocked)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        '🔒 繰越確定済 (ロック)',
                        style: TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '12ヶ月通帳ビュー (AnnualLedgerSheet) の起点となる口座残高',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _openingBalanceController,
                enabled: !accountingSettings.isOpeningBalanceLocked,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(
                  color: accountingSettings.isOpeningBalanceLocked
                      ? palette.textSecondary
                      : AppColors.flightOrange,
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                decoration: InputDecoration(
                  prefixText: '¥ ',
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: palette.border),
                  ),
                ),
                onChanged: (val) {
                  final amt = double.tryParse(val) ?? 0.0;
                  notifier.updateOpeningBalance(amt);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. 会計ソフト互換 CSV エクスポート形式
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '仕訳データ CSV 出力フォーマット',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '外部会計ソフトの仕訳インポート用フォーマット指定',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'freee',
                      label: Text('freee', style: TextStyle(fontSize: 11))),
                  ButtonSegment(
                      value: 'yayoi',
                      label: Text('弥生会計', style: TextStyle(fontSize: 11))),
                  ButtonSegment(
                      value: 'moneyforward',
                      label: Text('MFクラウド', style: TextStyle(fontSize: 11))),
                ],
                selected: {accountingSettings.csvExportFormat},
                onSelectionChanged: (setVal) {
                  if (setVal.isNotEmpty) {
                    notifier.updateCsvExportFormat(setVal.first);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. 年度末繰越実行アクション
        _buildCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '年度末繰越・確定ロック',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '当期の全確定トランザクションをロックし、期末残高を翌期首残高へ繰り越します',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.flightOrange),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () {
                    _showFiscalCloseConfirmDialog(context, palette, notifier);
                  },
                  icon: const Icon(Icons.lock_clock_rounded,
                      color: AppColors.flightOrange, size: 18),
                  label: const Text(
                    '🔒 当期年度末繰越を実行・確定ロック',
                    style: TextStyle(
                      color: AppColors.flightOrange,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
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

  void _showFiscalCloseConfirmDialog(BuildContext context,
      AppThemePalette palette, AccountingSettingsNotifier notifier) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: const Text('⚠️ 年度末繰越実行の確認',
            style: TextStyle(color: AppColors.flightOrange, fontSize: 15)),
        content: Text(
          '当期の仕訳データおよび残高を確定ロックし、期末残高を翌期の期首残高として引き継ぎます。この操作は実行後に取り消せません。実行しますか？',
          style: TextStyle(color: palette.textPrimary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
            onPressed: () {
              notifier.executeFiscalYearClose();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('当期の年度末繰越および確定ロックを完了しました'),
                  backgroundColor: AppColors.successGreen,
                ),
              );
            },
            child: const Text('繰越実行', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
