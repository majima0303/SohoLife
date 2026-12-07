import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_model.dart';
import 'tax_payment_provider.dart';

/// 🏛️ 申告確定税額・納付完了登録ボトムシート表示ヘルパー
Future<void> showTaxPaymentEditSheet(
  BuildContext context,
  TaxPaymentRecord record,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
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
        const SnackBar(
          content: Text('過年度ロック中のため変更できません。'),
          backgroundColor: AppColors.errorRed,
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
    final palette = AppThemePalette.fromMode(appSettings.themeMode);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: palette.card.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(top: BorderSide(color: palette.border, width: 1.0)),
          ),
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: palette.textSecondary.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.account_balance,
                      color: AppColors.flightOrange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${r.taxCategory.label}（${r.displayCode}）',
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: palette.textPrimary,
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
                  style: TextStyle(fontSize: 12, color: palette.textSecondary),
                ),
                const Divider(height: 20),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'システム仮試算額（参考）',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '¥${nf.format(r.estimatedTaxAmount.round())}',
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    fontFamily: 'Monospace',
                    color: palette.textPrimary,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: isFinal ? '申告書 確定年税額（円）' : '納付書 確定税額（円）',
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
                      color: AppColors.flightOrange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              '中間納付済 控除額',
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '- ¥${nf.format(r.interimDeductedTax.round())}',
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 11,
                                color: palette.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 12),
                        Row(
                          children: [
                            Text(
                              '期末 差引納付税額',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '¥${nf.format(_effectivePayableAmount.round())}',
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.flightOrange,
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
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'ONにすると確定税額として決算未払計上・スケジュールに反映します',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  value: _isTaxConfirmed,
                  activeTrackColor: AppColors.flightOrange,
                  onChanged: (v) => setState(() => _isTaxConfirmed = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '納付完了済（普通預金出金）',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'ONにすると会計元帳・通帳ビューへ自動記帳されます',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  value: _isPaid,
                  activeTrackColor: AppColors.flightOrange,
                  onChanged: (v) => setState(() {
                    _isPaid = v;
                    if (v) _isTaxConfirmed = true;
                  }),
                ),
                if (_isPaid) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '実納付日',
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.textPrimary,
                      ),
                    ),
                    trailing: OutlinedButton.icon(
                      onPressed: _pickPaidDate,
                      icon: const Icon(Icons.event, size: 16),
                      label: Text(
                        DateFormat('yyyy/MM/dd').format(_paidDate),
                        style: const TextStyle(fontFamily: 'Monospace'),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _memoCtrl,
                  style: TextStyle(color: palette.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'メモ（e-Tax受付番号・納付方法など）',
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
                      backgroundColor: AppColors.flightOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _save,
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'この内容で保存・会計連携',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
