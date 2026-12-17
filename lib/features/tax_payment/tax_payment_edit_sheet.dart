import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_model.dart';
import 'tax_payment_provider.dart';

/// 🏛️ 申告確定税額・納付完了登録 適応型モーダル表示ヘルパー (`showSohoAdaptiveSheet`)
Future<void> showTaxPaymentEditSheet(
  BuildContext context,
  TaxPaymentRecord record,
) {
  final container = ProviderScope.containerOf(context);
  final settings = container.read(settingsProvider);
  final palette = AppThemePalette.of(
    context,
    settings.themeMode,
    colorTheme: settings.colorTheme,
  );

  return showSohoAdaptiveSheet<void>(
    context: context,
    palette: palette,
    isWide: false,
    builder: (_) => TaxPaymentEditSheet(record: record),
  );
}

class TaxPaymentEditSheet extends ConsumerStatefulWidget {
  final TaxPaymentRecord record;

  const TaxPaymentEditSheet({super.key, required this.record});

  @override
  ConsumerState<TaxPaymentEditSheet> createState() =>
      _TaxPaymentEditSheetState();
}

class _TaxPaymentEditSheetState extends ConsumerState<TaxPaymentEditSheet> {
  late bool _isTaxConfirmed;
  late bool _isPaid;
  late DateTime _paidDate;
  late TextEditingController _amountCtrl;
  late TextEditingController _memoCtrl;

  @override
  void initState() {
    super.initState();
    final r = widget.record;
    _isTaxConfirmed = r.isTaxConfirmed;
    _isPaid = r.isPaid;
    _paidDate = r.paidDate ?? DateTime.now();

    final initialAmt = r.paymentType == TaxPaymentType.finalReturn
        ? (r.annualConfirmedTax > 0
              ? r.annualConfirmedTax
              : r.estimatedTaxAmount)
        : (r.actualTaxAmount > 0 ? r.actualTaxAmount : r.estimatedTaxAmount);
    _amountCtrl = TextEditingController(
      text: initialAmt > 0 ? initialAmt.round().toString() : '',
    );
    _memoCtrl = TextEditingController(text: r.memo);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  double get _parsedInputAmount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '').trim()) ?? 0.0;

  double get _effectivePayableAmount {
    if (widget.record.paymentType == TaxPaymentType.finalReturn) {
      return math.max(
        0.0,
        _parsedInputAmount - widget.record.interimDeductedTax,
      );
    }
    return math.max(0.0, _parsedInputAmount);
  }

  void _syncWithEstimated() {
    final est = widget.record.estimatedTaxAmount.round();
    setState(() {
      _amountCtrl.text = est.toString();
      _isTaxConfirmed = true;
    });
  }

  Future<void> _pickPaidDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked != null) {
      setState(() => _paidDate = picked);
    }
  }

  Future<void> _save() async {
    final appSettings = ref.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final r = widget.record;
    final inputVal = _parsedInputAmount;
    final isFinal = r.paymentType == TaxPaymentType.finalReturn;

    final updated = r.copyWith(
      isTaxConfirmed: _isTaxConfirmed || _isPaid,
      annualConfirmedTax: isFinal ? inputVal : 0.0,
      actualTaxAmount: _effectivePayableAmount,
      isPaid: _isPaid,
      paidDate: _isPaid ? _paidDate : null,
      clearPaidDate: !_isPaid,
      memo: _memoCtrl.text.trim(),
    );

    final ok = await ref
        .read(taxPaymentProvider.notifier)
        .saveTaxRecord(updated);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('過年度ロック中のため変更できません。'),
          backgroundColor: palette.critical,
        ),
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final nf = NumberFormat('#,###');
    final isFinal = r.paymentType == TaxPaymentType.finalReturn;
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance, color: palette.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${r.taxCategory.label}（${r.displayCode}）',
                  style: typo.titleMedium.copyWith(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close, color: palette.textSecondary),
              ),
            ],
          ),
          Text(
            '${r.targetPeriod} / 法定期限: ${DateFormat('yyyy/MM/dd').format(r.dueDate)}',
            style: typo.bodySmall.copyWith(color: palette.textSecondary),
          ),
          const Divider(height: 20),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'システム仮試算額（参考）',
                      style: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '¥${nf.format(r.estimatedTaxAmount.round())}',
                      style: typo.bodyMedium.copyWith(
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.primary,
                    side: BorderSide(color: palette.primary),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: _syncWithEstimated,
                  icon: const Icon(Icons.sync_alt_rounded, size: 16),
                  label: Text(
                    '申告書確定額と一致させる（試算値を反映）',
                    style: typo.bodySmall.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            style: typo.bodyMedium.copyWith(
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
            ),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: isFinal ? '申告書 確定年税額（円）' : '納付書 確定税額（円）',
              labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
              prefixText: '¥ ',
              filled: true,
              fillColor: palette.background.withValues(alpha: 0.6),
              border: const OutlineInputBorder(),
            ),
          ),
          if (isFinal && r.interimDeductedTax > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text('中間納付済 控除額', style: typo.caption),
                      const Spacer(),
                      Text(
                        '- ¥${nf.format(r.interimDeductedTax.round())}',
                        style: typo.caption.copyWith(fontFamily: 'Monospace'),
                      ),
                    ],
                  ),
                  const Divider(height: 12),
                  Row(
                    children: [
                      Text(
                        '期末 差引納付税額',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '¥${nf.format(_effectivePayableAmount.round())}',
                        style: typo.bodyMedium.copyWith(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          color: palette.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '申告書・納付書で税額確定済',
              style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'ONにすると確定税額として決算未払計上・スケジュールに反映します',
              style: typo.caption.copyWith(color: palette.textSecondary),
            ),
            value: _isTaxConfirmed,
            activeTrackColor: palette.primary,
            onChanged: (v) => setState(() => _isTaxConfirmed = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '納付完了済（普通預金出金）',
              style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'ONにすると会計元帳・通帳ビューへ自動記帳されます',
              style: typo.caption.copyWith(color: palette.textSecondary),
            ),
            value: _isPaid,
            activeTrackColor: palette.primary,
            onChanged: (v) => setState(() {
              _isPaid = v;
              if (v) _isTaxConfirmed = true;
            }),
          ),
          if (_isPaid) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('実納付日', style: typo.bodyMedium),
              trailing: OutlinedButton.icon(
                onPressed: _pickPaidDate,
                icon: const Icon(Icons.event, size: 16),
                label: Text(
                  DateFormat('yyyy/MM/dd').format(_paidDate),
                  style: typo.bodySmall.copyWith(fontFamily: 'Monospace'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _memoCtrl,
            style: typo.bodyMedium,
            decoration: InputDecoration(
              labelText: 'メモ（e-Tax受付番号・納付方法など）',
              labelStyle: typo.bodySmall.copyWith(color: palette.textSecondary),
              filled: true,
              fillColor: palette.background.withValues(alpha: 0.6),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _save,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(
                'この内容で保存・会計連携',
                style: typo.bodyMedium.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
