import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';
import 'accounting_provider.dart';

/// ⚙️ 会計・決算 設定セクション (AccountingSettingsSection)
class AccountingSettingsSection extends ConsumerStatefulWidget {
  const AccountingSettingsSection({super.key});

  @override
  ConsumerState<AccountingSettingsSection> createState() =>
      _AccountingSettingsSectionState();
}

class _AccountingSettingsSectionState
    extends ConsumerState<AccountingSettingsSection> {
  int? _editingYear;

  final _bankCtrl = TextEditingController();
  final _arCtrl = TextEditingController();
  final _prepaidTaxCtrl = TextEditingController();
  final _apCtrl = TextEditingController();
  final _officerLoanCtrl = TextEditingController();
  final _unearnedCtrl = TextEditingController();
  final _depositsCtrl = TextEditingController();
  final _capitalCtrl = TextEditingController();

  @override
  void dispose() {
    _bankCtrl.dispose();
    _arCtrl.dispose();
    _prepaidTaxCtrl.dispose();
    _apCtrl.dispose();
    _officerLoanCtrl.dispose();
    _unearnedCtrl.dispose();
    _depositsCtrl.dispose();
    _capitalCtrl.dispose();
    super.dispose();
  }

  void _syncControllers(FiscalYearOpeningBalance bal) {
    _editingYear = bal.fiscalYear;
    _bankCtrl.text = bal.bankOpeningBalance.round().toString();
    _arCtrl.text = bal.accountsReceivable.round().toString();
    _prepaidTaxCtrl.text = bal.prepaidTax.round().toString();
    _apCtrl.text = bal.accountsPayable.round().toString();
    _officerLoanCtrl.text = bal.officerLoan.round().toString();
    _unearnedCtrl.text = bal.unearnedRevenue.round().toString();
    _depositsCtrl.text = bal.depositsReceived.round().toString();
    _capitalCtrl.text = bal.capitalStock.round().toString();
  }

  double _parse(TextEditingController c) =>
      double.tryParse(c.text.trim()) ?? 0.0;

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? labelText,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
      hintText: hintText,
      hintStyle: TextStyle(color: palette.textSecondary.withValues(alpha: 0.7)),
      isDense: true,
      filled: true,
      fillColor: palette.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.flightOrange, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);
    final invoiceNumber = ref.watch(
      settingsProvider.select((s) => s.invoiceNumber),
    );
    final fiscalEndMonth = ref.watch(
      settingsProvider.select((s) => s.effectiveFiscalEndMonth),
    );
    final isAdmin =
        ref.watch(settingsProvider.select((s) => s.userRole)) == UserRole.admin;
    final isCorporate = ref.watch(isCorporateBusinessModeProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final selectedYear = ref.watch(selectedAccountingFiscalYearProvider);

    final currentOpening = accSettings.getOpeningBalanceForYear(selectedYear);
    if (_editingYear != selectedYear) {
      _syncControllers(currentOpening);
    }

    final isLockedByRollover = currentOpening.isAutoCarriedOver;
    final isEffectiveTaxable = accSettings.isEffectiveTaxable(invoiceNumber);
    final isEffectiveTaxExcluded = accSettings.isEffectiveTaxExcluded(
      invoiceNumber,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_rounded,
                color: AppColors.flightOrange,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                '会計・決算設定',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isCorporate
                ? '決算月: 毎年 $fiscalEndMonth月（法人・1人法人モード）'
                : '決算月: 毎年 12月固定（個人事業主・暦年基準）',
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
          Divider(height: 20, color: palette.border),

          // 1. 消費税課税区分 ＆ 税込・税抜経理方式
          Text(
            '1. 消費税課税区分 ＆ 経理方式（インボイス登録連動）',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '現在の実効判定: ${isEffectiveTaxable ? "課税事業者" : "免税事業者"} / ${isEffectiveTaxExcluded ? "税抜経理" : "税込経理"}'
            '（登録番号: ${invoiceNumber.isEmpty ? "未登録" : invoiceNumber}）',
            style: const TextStyle(
              color: AppColors.flightOrange,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<TaxableBusinessType>(
            key: ValueKey('taxable_${accSettings.taxableType.code}'),
            initialValue: accSettings.taxableType,
            dropdownColor: palette.card,
            style: TextStyle(color: palette.textPrimary, fontSize: 12),
            decoration: _buildInputDecoration(palette, labelText: '消費税の課税区分'),
            items: TaxableBusinessType.values
                .map(
                  (t) => DropdownMenuItem(
                    value: t,
                    child: Text(
                      t.label,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) {
                ref
                    .read(accountingSettingsProvider.notifier)
                    .updateTaxMode(taxableType: val);
              }
            },
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<TaxAccountingMethod>(
            key: ValueKey('method_${accSettings.taxAccountingMethod.code}'),
            initialValue: accSettings.taxAccountingMethod,
            dropdownColor: palette.card,
            style: TextStyle(color: palette.textPrimary, fontSize: 12),
            decoration: _buildInputDecoration(palette, labelText: '消費税の経理方式'),
            items: TaxAccountingMethod.values
                .map(
                  (m) => DropdownMenuItem(
                    value: m,
                    child: Text(
                      m.label,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) {
                ref
                    .read(accountingSettingsProvider.notifier)
                    .updateTaxMode(taxAccountingMethod: val);
              }
            },
          ),
          Divider(height: 24, color: palette.border),
          // 2. 主要BS科目の期首残高設定（2列表示）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '2. $selectedYear年度 主要BS科目の期首残高',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isLockedByRollover)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.successGreen.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        size: 12,
                        color: AppColors.successGreen,
                      ),
                      SizedBox(width: 4),
                      Text(
                        '前期繰越ロック中',
                        style: TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isLockedByRollover
                ? '前年度の決算繰越により自動引き継ぎされたため編集ロックされています。修正する場合は前年度のロックを解除して再繰越してください。'
                : '初年度または未確定年度の期首残高を手動入力できます（純資産の差額は自動バランス計算されます）。',
            style: TextStyle(color: palette.textSecondary, fontSize: 10),
          ),
          const SizedBox(height: 10),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '【資産の部】',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildBalanceField(
                      palette,
                      '普通預金・現金',
                      _bankCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    _buildBalanceField(
                      palette,
                      '売掛金',
                      _arCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    _buildBalanceField(
                      palette,
                      isCorporate ? '仮払税金' : '事業主貸',
                      _prepaidTaxCtrl,
                      enabled: !isLockedByRollover,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '【負債・純資産の部】',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildBalanceField(
                      palette,
                      '未払金',
                      _apCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    _buildBalanceField(
                      palette,
                      isCorporate ? '役員借入金' : '事業主借',
                      _officerLoanCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    _buildBalanceField(
                      palette,
                      '前受金',
                      _unearnedCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    _buildBalanceField(
                      palette,
                      '預り金（社保/税）',
                      _depositsCtrl,
                      enabled: !isLockedByRollover,
                    ),
                    if (isCorporate)
                      _buildBalanceField(
                        palette,
                        '資本金',
                        _capitalCtrl,
                        enabled: !isLockedByRollover,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isCorporate ? '自動算出：繰越利益剰余金' : '自動算出：元入金',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              Text(
                CurrencyFormatter.format(
                  currentOpening.retainedEarningsOrProprietorCapital,
                ),
                style: const TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          if (!isLockedByRollover) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.flightOrange,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final updated = FiscalYearOpeningBalance(
                    fiscalYear: selectedYear,
                    bankOpeningBalance: _parse(_bankCtrl),
                    accountsReceivable: _parse(_arCtrl),
                    prepaidTax: _parse(_prepaidTaxCtrl),
                    accountsPayable: _parse(_apCtrl),
                    officerLoan: _parse(_officerLoanCtrl),
                    unearnedRevenue: _parse(_unearnedCtrl),
                    depositsReceived: _parse(_depositsCtrl),
                    capitalStock: isCorporate ? _parse(_capitalCtrl) : 0.0,
                    isAutoCarriedOver: false,
                  );
                  await ref
                      .read(accountingSettingsProvider.notifier)
                      .saveOpeningBalance(updated);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$selectedYear年度の期首残高を保存しました')),
                    );
                  }
                },
                child: Text(
                  '$selectedYear年度の期首残高を保存',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          Divider(height: 24, color: palette.border),
          // 3. 確定済み年度ロック管理 ＆ 監査ログ
          Text(
            '3. 確定済み年度ロック管理 ＆ 監査ログ',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          if (accSettings.closedFiscalYears.isEmpty)
            Text(
              '確定ロック済みの年度はありません。',
              style: TextStyle(color: palette.textSecondary, fontSize: 11),
            )
          else
            ...accSettings.closedFiscalYears.map((y) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '🔒 $y年度（確定ロック済）',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    if (isAdmin)
                      TextButton(
                        onPressed: () => _showReopenSheet(palette, y),
                        child: const Text(
                          'ロック解除（再オープン）',
                          style: TextStyle(
                            color: AppColors.flightOrange,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          if (accSettings.lockAuditLogs.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '監査履歴（直近5件）',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            ...accSettings.lockAuditLogs.reversed.take(5).map((log) {
              final ts = DateFormat('yyyy/MM/dd HH:mm').format(log.timestamp);
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '[$ts] ${log.fiscalYear}年度 ${log.action == "close" ? "繰越確定" : "ロック解除"}: ${log.reason}',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10,
                    fontFamily: 'Monospace',
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildBalanceField(
    AppThemePalette palette,
    String label,
    TextEditingController controller, {
    required bool enabled,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: _buildInputDecoration(palette, labelText: label),
        style: TextStyle(
          color: enabled ? palette.textPrimary : palette.textSecondary,
          fontSize: 12,
          fontFamily: 'Monospace',
        ),
      ),
    );
  }

  Future<void> _showReopenSheet(AppThemePalette palette, int fiscalYear) async {
    final reasonCtrl = TextEditingController();
    final ok = await showSohoAdaptiveSheet<bool>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$fiscalYear年度 ロック解除（再オープン）',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '税理士指摘や決算修正のため確定ロックを解除します。解除理由は監査ログへ不可逆記録されます。',
              style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: _buildInputDecoration(
                palette,
                labelText: '解除理由（必須）*',
                hintText: '例: 税理士確認による減価償却費の修正',
              ),
              style: TextStyle(fontSize: 12, color: palette.textPrimary),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetCtx, false),
                  child: Text(
                    'キャンセル',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (reasonCtrl.text.trim().isEmpty) return;
                    Navigator.pop(sheetCtx, true);
                  },
                  child: const Text('解除を実行'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (ok == true && reasonCtrl.text.trim().isNotEmpty) {
      final operatorId = ref.read(settingsProvider).userId;
      await ref
          .read(accountingSettingsProvider.notifier)
          .reopenFiscalYear(
            fiscalYear: fiscalYear,
            reason: reasonCtrl.text.trim(),
            operatorUserId: operatorId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$fiscalYear年度のロックを解除しました')));
      }
    }
    reasonCtrl.dispose();
  }
}
