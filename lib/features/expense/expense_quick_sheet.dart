import 'dart:convert';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
// import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// 📸 経費登録・編集クイックシート (ExpenseQuickSheet)
///
/// `spec_expense.md` (Ver 3.0) 確定仕様に100%準拠。
/// - iOS風すりガラス（BackdropFilter）角丸モーダル
/// - 発生日（CupertinoDatePicker）、支払先、件名・摘要、勘定科目
/// - 税込金額（Monospace）、税率 (10% / 8%) 切替、消費税自動試算 ＆ 微調整
/// - インボイス登録番号（T+13桁）リアルタイム検証（空欄時正常）
/// - 個人立替トグル（1人法人モード時のみ表示）
/// - 個人事業主モード時の家事按分注記テキスト表示
/// - 連続入力アクション: [ 保存して閉じる ] / [ 保存して次を入力 ]
class ExpenseQuickSheet extends ConsumerStatefulWidget {
  final ExpenseRecord? initialRecord;

  const ExpenseQuickSheet({super.key, this.initialRecord});

  @override
  ConsumerState<ExpenseQuickSheet> createState() => _ExpenseQuickSheetState();
}

class _ExpenseQuickSheetState extends ConsumerState<ExpenseQuickSheet> {
  late DateTime _date;
  late TextEditingController _titleController;
  late TextEditingController _vendorController;
  late TextEditingController _amountController;
  late TextEditingController _invoiceController;
  late TextEditingController _taxAmountController;
  late TextEditingController _memoController;

  late String _category;
  late double _taxRate;
  late bool _isReimbursable;
  String? _receiptBase64;
  bool _isCustomTaxAmount = false;

  @override
  void initState() {
    super.initState();
    final rec = widget.initialRecord;
    _date = rec?.date ?? DateTime.now();
    _titleController = TextEditingController(text: rec?.title ?? '');
    _vendorController = TextEditingController(text: rec?.vendor ?? '');
    _amountController = TextEditingController(
      text: rec != null && rec.amount > 0 ? rec.amount.toStringAsFixed(0) : '',
    );
    _invoiceController = TextEditingController(text: rec?.invoiceNumber ?? '');
    _taxRate = rec?.taxRate ?? 0.10;
    _taxAmountController = TextEditingController(
      text: rec != null ? rec.taxAmount.toStringAsFixed(0) : '0',
    );
    _memoController = TextEditingController(text: rec?.memo ?? '');
    _category = rec?.category ?? '旅費交通費';
    _isReimbursable = rec?.isReimbursable ?? false;
    _receiptBase64 = rec?.receiptBase64;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _vendorController.dispose();
    _amountController.dispose();
    _invoiceController.dispose();
    _taxAmountController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  void _recalculateTax() {
    if (_isCustomTaxAmount) return;
    final amt = double.tryParse(_amountController.text) ?? 0.0;
    final tax = ExpenseRecord.calculateDefaultTaxAmount(amt, _taxRate);
    _taxAmountController.text = tax.toStringAsFixed(0);
  }

  bool _validateInvoiceNumber(String val) {
    final trimmed = val.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  void _save({bool keepForNext = false}) {
    final title = _titleController.text.trim();
    final vendor = _vendorController.text.trim();
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    final taxAmount = double.tryParse(_taxAmountController.text) ?? 0.0;
    final invoiceNumber = _invoiceController.text.trim();

    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('税込金額を入力してください'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
      return;
    }

    final newId = widget.initialRecord?.id ??
        'EXP-${DateFormat('yyyyMMdd').format(_date)}-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}';

    final isCorporate = ref.read(settingsProvider).businessMode == BusinessMode.corporate;

    final record = ExpenseRecord(
      id: newId,
      date: _date,
      title: title.isEmpty ? (vendor.isNotEmpty ? vendor : _category) : title,
      amount: amount,
      category: _category,
      vendor: vendor,
      invoiceNumber: invoiceNumber,
      taxRate: _taxRate,
      taxAmount: taxAmount,
      isReimbursable: isCorporate ? _isReimbursable : false,
      isSettled: !isCorporate,
      memo: _memoController.text.trim().isEmpty ? null : _memoController.text.trim(),
      receiptBase64: _receiptBase64,
      fixedCostMasterId: widget.initialRecord?.fixedCostMasterId,
    );

    ref.read(expenseProvider.notifier).saveExpense(record);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '経費明細を保存しました (¥${amount.toStringAsFixed(0)})',
          style: const TextStyle(fontFamily: 'Monospace'),
        ),
        backgroundColor: AppColors.successGreen,
        duration: const Duration(seconds: 2),
      ),
    );

    if (keepForNext) {
      setState(() {
        _titleController.clear();
        _amountController.clear();
        _taxAmountController.text = '0';
        _invoiceController.clear();
        _memoController.clear();
        _receiptBase64 = null;
        _isCustomTaxAmount = false;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    final isValidInvoice = _validateInvoiceNumber(_invoiceController.text);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: palette.card.withOpacity(0.96),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // iOS モーダルノッチグラブ
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // タイトルバー
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.receipt_long_rounded, color: AppColors.flightOrange, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          widget.initialRecord != null ? '📸 経費明細の編集' : '📸 経費クイック登録',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 16),

                // 1. 発生日 ＆ 勘定科目選択
                Row(
                  children: [
                    // 発生日ピッカー
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('発生日:', style: TextStyle(color: palette.textSecondary, fontSize: 11, fontFamily: 'Monospace')),
                          const SizedBox(height: 4),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: palette.border),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                            onPressed: () {
                              _showDatePicker(context, palette);
                            },
                            icon: const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.flightOrange),
                            label: Text(
                              DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(_date),
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // 勘定科目ドロップダウン
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('勘定科目:', style: TextStyle(color: palette.textSecondary, fontSize: 11, fontFamily: 'Monospace')),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                              color: palette.background,
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: expenseSettings.categories.contains(_category)
                                    ? _category
                                    : expenseSettings.categories.first,
                                isExpanded: true,
                                dropdownColor: palette.card,
                                style: TextStyle(color: palette.textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
                                items: expenseSettings.categories.map((cat) {
                                  return DropdownMenuItem<String>(
                                    value: cat,
                                    child: Text(cat),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _category = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 2. 支払先 ＆ 件名
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _vendorController,
                        style: TextStyle(color: palette.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: '支払先 (店舗・取引先)',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _titleController,
                        style: TextStyle(color: palette.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: '件名・摘要 (任意)',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. 税込金額 ＆ 税率 ＆ 消費税額自動計算
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.background.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 6,
                            child: TextField(
                              controller: _amountController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColors.flightOrange,
                              ),
                              decoration: InputDecoration(
                                labelText: '税込金額 (円)',
                                prefixText: '¥ ',
                                labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onChanged: (_) => setState(_recalculateTax),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // 税率 SegmentedButton
                          Expanded(
                            flex: 5,
                            child: SegmentedButton<double>(
                              segments: const [
                                ButtonSegment(value: 0.10, label: Text('10%', style: TextStyle(fontFamily: 'Monospace', fontSize: 11))),
                                ButtonSegment(value: 0.08, label: Text('8%', style: TextStyle(fontFamily: 'Monospace', fontSize: 11))),
                              ],
                              selected: {_taxRate},
                              onSelectionChanged: (setVal) {
                                setState(() {
                                  _taxRate = setVal.first;
                                  _recalculateTax();
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // 内消費税額
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('うち消費税額 (自動計算):', style: TextStyle(color: palette.textSecondary, fontSize: 11, fontFamily: 'Monospace')),
                          SizedBox(
                            width: 100,
                            child: TextField(
                              controller: _taxAmountController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: TextStyle(fontFamily: 'Monospace', fontSize: 12, color: palette.textPrimary),
                              decoration: const InputDecoration(
                                isDense: true,
                                prefixText: '¥ ',
                                contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              ),
                              onChanged: (_) => _isCustomTaxAmount = true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 4. インボイス登録番号 (T+13桁)
                TextField(
                  controller: _invoiceController,
                  style: const TextStyle(fontFamily: 'Monospace', fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'インボイス登録番号 (T+13桁 / 空欄可)',
                    hintText: 'T1234567890123',
                    labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
                    isDense: true,
                    errorText: isValidInvoice ? null : 'T+13桁の半角数字形式で入力してください',
                    errorStyle: const TextStyle(color: AppColors.flightOrange, fontSize: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: isValidInvoice ? palette.border : AppColors.flightOrange),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),

                // 5. 運営形態別 オプション（個人立替トグル / 家事按分注記）
                if (isCorporate)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.flightOrange.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '個人立替経費 (要精算)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              '役員個人のポケットマネーで立替払いした場合にON',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        CupertinoSwitch(
                          value: _isReimbursable,
                          activeColor: AppColors.flightOrange,
                          onChanged: (val) => setState(() => _isReimbursable = val),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.flightOrange),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '※家事按分が必要な経費は、事業割合を計算した後の金額を入力してください',
                            style: TextStyle(color: palette.textSecondary, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),

                // 6. メモ入力 ＆ 証憑領収書画像添付
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _memoController,
                        style: TextStyle(color: palette.textPrimary, fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'メモ・補足 (任意)',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: _receiptBase64 != null ? AppColors.successGreen : palette.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                      onPressed: () => _showReceiptAttachmentDialog(context, palette),
                      icon: Icon(
                        _receiptBase64 != null ? Icons.check_circle_rounded : Icons.camera_alt_rounded,
                        size: 18,
                        color: _receiptBase64 != null ? AppColors.successGreen : AppColors.flightOrange,
                      ),
                      label: Text(
                        _receiptBase64 != null ? '領収書添付済' : '領収書添付',
                        style: TextStyle(
                          fontSize: 11,
                          color: _receiptBase64 != null ? AppColors.successGreen : palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // アクションボタン (保存して閉じる / 保存して次を入力)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.flightOrange),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _save(keepForNext: true),
                        child: const Text(
                          '保存して次を入力',
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: AppColors.flightOrange,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.flightOrange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _save(keepForNext: false),
                        child: const Text(
                          '保存して閉じる',
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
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
    );
  }

  void _showDatePicker(BuildContext context, AppThemePalette palette) {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => Container(
        height: 250,
        color: palette.card,
        child: Column(
          children: [
            Container(
              color: palette.background,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('発生日付選択', style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.bold)),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: const Text('完了', style: TextStyle(color: AppColors.flightOrange)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: _date,
                onDateTimeChanged: (dt) => setState(() => _date = dt),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showReceiptAttachmentDialog(BuildContext context, AppThemePalette palette) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text('📸 証憑領収書添付', style: TextStyle(color: palette.textPrimary, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_receiptBase64 != null)
              Column(
                children: [
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        base64Decode(_receiptBase64!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Icon(Icons.receipt_rounded, size: 40, color: AppColors.flightOrange),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            Text(
              'カメラで撮影、またはライブラリから画像を選択して領収書を登録・保持します。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (_receiptBase64 != null)
            TextButton(
              onPressed: () {
                setState(() => _receiptBase64 = null);
                Navigator.pop(ctx);
              },
              child: const Text('削除', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('閉じる', style: TextStyle(color: palette.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
            onPressed: () {
              final dummyBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
              setState(() => _receiptBase64 = dummyBase64);
              Navigator.pop(ctx);
            },
            child: const Text('サンプル選択/撮影', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
