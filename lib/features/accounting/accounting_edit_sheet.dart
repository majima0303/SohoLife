import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';
import 'accounting_provider.dart';

/// 📒 特例ダイレクト仕訳・振替伝票入力シート (ManualJournalSheet)
class AccountingEditSheet extends ConsumerStatefulWidget {
  final ManualJournalEntry? editEntry;

  const AccountingEditSheet({super.key, this.editEntry});

  @override
  ConsumerState<AccountingEditSheet> createState() =>
      _ManualJournalSheetState();
}

class _ManualJournalSheetState extends ConsumerState<AccountingEditSheet> {
  final _formKey = GlobalKey<FormState>();

  static const List<String> _accountOptions = [
    '普通預金',
    '支払手数料',
    '受取利息',
    '減価償却費',
    '工具器具備品',
    '役員賞与',
    '役員借入金',
    '事業主借',
    '事業主貸',
    '仮受消費税',
    '仮払消費税',
    '未払消費税等',
    '未払法人税等',
    '法人税、住民税及び事業税',
    '雑収入',
    '雑損失',
    '資本金',
  ];

  static const List<String> _taxOptions = ['対象外', '非課税', '10%', '8%'];

  late DateTime _selectedDate;
  late String _debitAccount;
  late String _creditAccount;
  late String _taxCategory;
  late bool _isClosingAdjustment;
  late TextEditingController _amountController;
  late TextEditingController _descController;

  @override
  void initState() {
    super.initState();
    final e = widget.editEntry;
    _selectedDate = e?.date ?? DateTime.now();
    _debitAccount = e?.debitAccount ?? '支払手数料';
    _creditAccount = e?.creditAccount ?? '普通預金';
    _taxCategory = e?.taxCategory ?? '10%';
    _isClosingAdjustment = e?.isClosingAdjustment ?? false;
    _amountController = TextEditingController(
      text: e != null ? e.debitAmount.round().toString() : '',
    );
    _descController = TextEditingController(text: e?.description ?? '');
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _applyPreset({
    required String debit,
    required String credit,
    required String tax,
    required String desc,
    bool isClosing = false,
  }) {
    setState(() {
      _debitAccount = debit;
      _creditAccount = credit;
      _taxCategory = tax;
      _descController.text = desc;
      _isClosingAdjustment = isClosing;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (amount <= 0) return;

    final accSettings = ref.read(accountingSettingsProvider);
    final endMonth = ref.read(
      settingsProvider.select((s) => s.effectiveFiscalEndMonth),
    );
    final isLocked = BusinessDayHelper.isClosedFiscalYear(
      targetDate: _selectedDate,
      fiscalEndMonth: endMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
    if (isLocked) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('確定ロック済みの年度の日付には登録できません')));
      }
      return;
    }

    final now = DateTime.now();
    final appSettings = ref.read(settingsProvider);
    final existing = widget.editEntry;
    final all = ref.read(manualJournalListProvider);
    final dateStr = DateFormat('yyyyMMdd').format(_selectedDate);
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: all.map((e) => e.displayCode),
      codeHead: 'JRN-$dateStr-',
    );

    final entry = ManualJournalEntry(
      id: existing?.id ?? RecordHelper.generateRecordId('jrn'),
      displayCode:
          existing?.displayCode ??
          RecordHelper.generateDailyDisplayCode(
            prefix: 'JRN-',
            date: _selectedDate,
            sequenceNumber: nextSeq,
          ),
      tenantId: existing?.tenantId ?? appSettings.tenantId,
      userId: existing?.userId ?? appSettings.userId,
      createdBy: existing?.createdBy ?? appSettings.userId,
      updatedBy: appSettings.userId,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      version: existing != null ? existing.version + 1 : 1,
      date: _selectedDate,
      debitAccount: _debitAccount,
      debitAmount: amount,
      creditAccount: _creditAccount,
      creditAmount: amount,
      taxCategory: _taxCategory,
      description: _descController.text.trim(),
      isClosingAdjustment: _isClosingAdjustment,
    );

    await ref.read(manualJournalListProvider.notifier).saveEntry(entry);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final e = widget.editEntry;
    if (e == null) return;
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '特例仕訳の削除',
      itemName: '${e.displayCode} / ${e.description}',
      message: 'この特例ダイレクト仕訳をゴミ箱へ移動します。よろしいですか？',
    );
    if (ok) {
      await ref.read(manualJournalListProvider.notifier).deleteEntry(e.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    final isEdit = widget.editEntry != null;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: palette.card.withValues(alpha: 0.95),
          padding: EdgeInsets.only(
            top: 16,
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEdit
                            ? '📒 特例仕訳編集 (${widget.editEntry!.displayCode})'
                            : '📒 特例ダイレクト仕訳登録',
                        style: typo.titleMedium.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textSecondary,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  Divider(color: palette.border),

                  // 1. ワンタップ定型テンプレート
                  Text(
                    '定型プリセット（ワンタップ入力）',
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          label: Text('残高通知・手数料', style: typo.caption),
                          onPressed: () => _applyPreset(
                            debit: '支払手数料',
                            credit: '普通預金',
                            tax: '10%',
                            desc: '銀行残高証明書発行手数料',
                          ),
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          label: Text('普通預金 受取利息', style: typo.caption),
                          onPressed: () => _applyPreset(
                            debit: '普通預金',
                            credit: '受取利息',
                            tax: '非課税',
                            desc: '普通預金 受取利息',
                          ),
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          label: Text('減価償却費(決算)', style: typo.caption),
                          onPressed: () => _applyPreset(
                            debit: '減価償却費',
                            credit: '工具器具備品',
                            tax: '対象外',
                            desc: '当期減価償却費計上',
                            isClosing: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. 取引日付
                  OutlinedButton.icon(
                    onPressed: () async {
                      final accSettings = ref.read(accountingSettingsProvider);
                      final endMonth = ref.read(
                        settingsProvider.select(
                          (s) => s.effectiveFiscalEndMonth,
                        ),
                      );
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                        selectableDayPredicate: (day) {
                          return !BusinessDayHelper.isClosedFiscalYear(
                            targetDate: day,
                            fiscalEndMonth: endMonth,
                            closedFiscalYears: accSettings.closedFiscalYears,
                          );
                        },
                      );
                      if (picked != null) {
                        setState(() => _selectedDate = picked);
                      }
                    },
                    icon: Icon(
                      Icons.calendar_today_rounded,
                      size: 15,
                      color: palette.primary,
                    ),
                    label: Text(
                      '取引日付: ${DateFormat('yyyy/MM/dd').format(_selectedDate)}',
                      style: typo.bodySmall.copyWith(fontFamily: 'Monospace'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 3. 借方科目 / 貸方科目
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField(
                          key: ValueKey('debit_$_debitAccount'),
                          initialValue: _accountOptions.contains(_debitAccount)
                              ? _debitAccount
                              : _accountOptions.first,
                          dropdownColor: palette.card,
                          decoration: InputDecoration(
                            labelText: '借方科目 (左)',
                            labelStyle: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                            isDense: true,
                          ),
                          items: _accountOptions
                              .map(
                                (a) => DropdownMenuItem(
                                  value: a,
                                  child: Text(a, style: typo.bodySmall),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _debitAccount = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField(
                          key: ValueKey('credit$_creditAccount'),
                          initialValue: _accountOptions.contains(_creditAccount)
                              ? _creditAccount
                              : _accountOptions.first,
                          dropdownColor: palette.card,
                          decoration: InputDecoration(
                            labelText: '貸方科目 (右)',
                            labelStyle: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                            isDense: true,
                          ),
                          items: _accountOptions
                              .map(
                                (a) => DropdownMenuItem(
                                  value: a,
                                  child: Text(a, style: typo.bodySmall),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _creditAccount = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // 4. 金額 ＆ 税区分
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _amountController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: '仕訳金額 (円) *',
                            labelStyle: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                            isDense: true,
                          ),
                          style: typo.bodyMedium.copyWith(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                          validator: (v) {
                            final n = double.tryParse(v ?? '');
                            if (n == null || n <= 0) return '1円以上で入力';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField(
                          key: ValueKey('tax$_taxCategory'),
                          initialValue: _taxCategory,
                          dropdownColor: palette.card,
                          decoration: InputDecoration(
                            labelText: '税区分',
                            labelStyle: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                            isDense: true,
                          ),
                          items: _taxOptions
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t, style: typo.bodySmall),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _taxCategory = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // 5. 摘要 ＆ 決算整理フラグ
                  TextFormField(
                    controller: _descController,
                    decoration: InputDecoration(
                      labelText: '摘要・取引内容 *',
                      labelStyle: typo.caption.copyWith(
                        color: palette.textSecondary,
                      ),
                      hintText: '例: 期末残高証明書発行手数料',
                      hintStyle: typo.caption.copyWith(
                        color: palette.textSecondary.withValues(alpha: 0.6),
                      ),
                      isDense: true,
                    ),
                    style: typo.bodySmall,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? '摘要を入力してください' : null,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: palette.primary,
                    value: _isClosingAdjustment,
                    title: Text('決算整理仕訳としてマークする', style: typo.bodySmall),
                    onChanged: (val) {
                      setState(() => _isClosingAdjustment = val ?? false);
                    },
                  ),
                  const SizedBox(height: 12),
                  // 6. 保存・削除ボタン
                  Row(
                    children: [
                      if (isEdit)
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: palette.critical,
                          ),
                          onPressed: _delete,
                        ),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.primary,
                            foregroundColor: palette.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: _save,
                          child: Text(
                            isEdit ? '仕訳を更新する' : '特例仕訳を登録する',
                            style: typo.bodyMedium.copyWith(
                              color: palette.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
