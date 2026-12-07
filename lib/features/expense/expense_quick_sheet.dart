import 'dart:convert';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// 📸 経費登録・編集クイックシート (ExpenseQuickSheet - spec_expense-v6.md 準拠)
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
  late ExpenseStorageType _storageType;
  String? _receiptBase64;
  List<String> _receiptIds = [];
  bool _isCustomTaxAmount = false;
  bool _isContinuousEntryMode = false;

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
    _storageType = rec?.storageType ?? ExpenseStorageType.scanner;
    _receiptBase64 = rec?.receiptBase64;
    _receiptIds = rec?.receiptIds != null ? List.from(rec!.receiptIds) : [];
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

  void _resetFieldsForCategorySwitch(String nextCategory) {
    _category = nextCategory;
    _titleController.clear();
    _vendorController.clear();
    _amountController.clear();
    _invoiceController.clear();
    _taxRate = 0.10;
    _taxAmountController.text = '0';
    _memoController.clear();
    _isReimbursable = false;
    _storageType = ExpenseStorageType.scanner;
    _receiptBase64 = null;
    _receiptIds = [];
    _isCustomTaxAmount = false;
    _isContinuousEntryMode = false;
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

  bool _isDateClosed(DateTime targetDate) {
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  void _save({bool keepForNext = false}) {
    if (_isDateClosed(_date)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('確定済みの過年度日付では登録・更新できません'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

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

    if (!_validateInvoiceNumber(invoiceNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('インボイス登録番号は「T + 13桁の半角数字」または空欄で入力してください'),
          backgroundColor: AppColors.warningOrange,
        ),
      );
      return;
    }

    final appSettings = ref.read(settingsProvider);
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final isNew = widget.initialRecord == null;

    final expenseSettings = ref.read(expenseSettingsProvider);
    final existingCodes = ref
        .read(expenseProvider)
        .values
        .map((e) => e.displayCode);
    final dateStr = DateFormat('yyyyMMdd').format(_date);
    final codeHead = '${expenseSettings.autoPrefix}$dateStr-';
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: existingCodes,
      codeHead: codeHead,
    );
    final displayCode =
        widget.initialRecord?.displayCode ??
        RecordHelper.generateDailyDisplayCode(
          prefix: expenseSettings.autoPrefix,
          date: _date,
          sequenceNumber: nextSeq,
        );
    final id = widget.initialRecord?.id ?? RecordHelper.generateRecordId('exp');

    // 電帳法 監査ログ作成 (編集時・多重ネスト防止)
    final List<ExpenseAuditLog> auditLogs = widget.initialRecord != null
        ? List<ExpenseAuditLog>.from(widget.initialRecord!.auditLogs)
        : [];
    if (!isNew && widget.initialRecord != null) {
      final beforeSnap = widget.initialRecord!.toJson()..['auditLogs'] = [];
      auditLogs.add(
        ExpenseAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: appSettings.userId,
          action: AuditActionType.update,
          snapshotBefore: beforeSnap,
          reason: '画面手動更新',
        ),
      );
    }
    final isReimb = isCorporate ? _isReimbursable : false;
    final nextStatus = isReimb
        ? (widget.initialRecord?.settlementStatus ?? SettlementStatus.unsettled)
        : SettlementStatus.settled;

    final record = ExpenseRecord(
      id: id,
      displayCode: widget.initialRecord?.displayCode ?? displayCode,
      tenantId: appSettings.tenantId,
      userId: appSettings.userId,
      date: _date,
      title: title.isEmpty ? (vendor.isNotEmpty ? vendor : _category) : title,
      amount: amount,
      category: _category,
      vendor: vendor,
      invoiceNumber: invoiceNumber,
      taxRate: _taxRate,
      taxAmount: taxAmount,
      isReimbursable: isReimb,
      settlementStatus: nextStatus,
      settlementMethod: widget.initialRecord?.settlementMethod,
      settlementDate: widget.initialRecord?.settlementDate,
      linkedSalaryId: widget.initialRecord?.linkedSalaryId,
      fixedCostMasterId: widget.initialRecord?.fixedCostMasterId,
      storageType: _storageType,
      receiptIds: _receiptIds,
      receiptBase64: _receiptBase64,
      auditLogs: auditLogs,
      memo: _memoController.text.trim().isEmpty
          ? null
          : _memoController.text.trim(),
    );

    // 重複登録のチェック
    final notifier = ref.read(expenseProvider.notifier);
    if (isNew && notifier.isDuplicate(record)) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('⚠️ 重複登録の可能性'),
          content: const Text('同一日付・同一金額・同一支払先の経費がすでに存在します。二重保存しますか？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _performSave(record, keepForNext);
              },
              child: const Text('保存する'),
            ),
          ],
        ),
      );
      return;
    }

    _performSave(record, keepForNext);
  }

  void _performSave(ExpenseRecord record, bool keepForNext) {
    ref.read(expenseProvider.notifier).saveExpense(record);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '経費明細を保存しました (¥${record.amount.toStringAsFixed(0)})',
          style: const TextStyle(fontFamily: 'Monospace'),
        ),
        backgroundColor: AppColors.successGreen,
        duration: const Duration(seconds: 2),
      ),
    );
    if (keepForNext) {
      // spec_expense-v6.md 4.2節 項目保持ルール:
      // 証憑参照・IDのみクリアし、同一勘定科目が維持される間は全入力項目を保持
      setState(() {
        _receiptBase64 = null;
        _receiptIds = [];
        _isContinuousEntryMode = true;
      });
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _confirmDelete(BuildContext context, ExpenseRecord rec) async {
    final appSettings = ref.read(settingsProvider);
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '経費明細の削除',
      itemName: '${rec.displayCode} (${rec.title})',
      message: 'この経費明細を論理削除しますか？（電帳法監査ログに記録され、設定のゴミ箱管理から復元可能です）',
    );
    if (!ok) return;
    await ref
        .read(expenseProvider.notifier)
        .deleteExpense(
          rec.id,
          operatorUserId: appSettings.userId,
          reason: '編集画面より削除実行',
        );
    if (context.mounted) {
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
    final isEditing = widget.initialRecord != null;
    final isClosedYear = _isDateClosed(_date);
    final isSettlementLocked =
        isEditing &&
        widget.initialRecord!.isReimbursable &&
        widget.initialRecord!.settlementStatus != SettlementStatus.unsettled;
    final isReadOnly = isClosedYear || isSettlementLocked;

    // 有効な勘定科目リスト (非表示フィルタ適用)
    final availableCategories = expenseSettings.categories
        .where((c) => !expenseSettings.hiddenCategoryIds.contains(c))
        .toList();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: palette.card.withValues(alpha: 0.96),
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
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: AppColors.flightOrange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isEditing ? '📸 経費明細の編集' : '📸 経費クイック登録',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (isEditing && !isReadOnly)
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.errorRed,
                        ),
                        tooltip: '論理削除',
                        onPressed: () =>
                            _confirmDelete(context, widget.initialRecord!),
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
                Divider(color: palette.border, height: 16),

                if (isClosedYear) ...[
                  const SohoLockBanner(
                    message: '年度末繰越済みの過年度日付のため、編集・登録・削除はできません。',
                  ),
                  const SizedBox(height: 12),
                ] else if (isSettlementLocked) ...[
                  SohoLockBanner(
                    message:
                        '「${widget.initialRecord!.settlementStatus.label}」状態のため編集・削除はロックされています。',
                  ),
                  const SizedBox(height: 12),
                ],
                // 1. easy_date_timeline 風 日付選択ヘッダーバー
                _buildEasyDateTimelineBar(palette, isReadOnly: isReadOnly),
                const SizedBox(height: 14),

                // 2. 勘定科目選択 ＆ 電帳法保存区分
                Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '勘定科目:',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11,
                              fontFamily: 'Monospace',
                            ),
                          ),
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
                                value: availableCategories.contains(_category)
                                    ? _category
                                    : (availableCategories.isNotEmpty
                                          ? availableCategories.first
                                          : '雑費'),
                                isExpanded: true,
                                dropdownColor: palette.card,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                                items: availableCategories.map((cat) {
                                  return DropdownMenuItem<String>(
                                    value: cat,
                                    child: Text(cat),
                                  );
                                }).toList(),
                                onChanged: isReadOnly
                                    ? null
                                    : (val) {
                                        if (val != null && val != _category) {
                                          setState(() {
                                            if (!isEditing &&
                                                _isContinuousEntryMode) {
                                              _resetFieldsForCategorySwitch(
                                                val,
                                              );
                                            } else {
                                              _category = val;
                                            }
                                          });
                                        }
                                      },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '電帳法 保存区分:',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ExpenseStorageType>(
                              segments: const [
                                ButtonSegment(
                                  value: ExpenseStorageType.scanner,
                                  label: Text(
                                    '撮影/紙',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                ),
                                ButtonSegment(
                                  value: ExpenseStorageType.electronic,
                                  label: Text(
                                    '電子データ',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                ),
                              ],
                              selected: {_storageType},
                              onSelectionChanged: isReadOnly
                                  ? null
                                  : (setVal) {
                                      setState(
                                        () => _storageType = setVal.first,
                                      );
                                    },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // 3. 支払先 ＆ 件名
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _vendorController,
                        enabled: !isReadOnly,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          labelText: '支払先 (店舗・取引先)*',
                          labelStyle: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                          ),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _titleController,
                        enabled: !isReadOnly,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          labelText: '件名・摘要 (任意)',
                          labelStyle: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                          ),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // 4. 税込金額 ＆ 税率 ＆ 消費税額自動計算
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.6),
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
                              enabled: !isReadOnly,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColors.flightOrange,
                              ),
                              decoration: InputDecoration(
                                labelText: '税込金額 (円)*',
                                prefixText: '¥ ',
                                labelStyle: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                ),
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onChanged: (_) => setState(_recalculateTax),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 5,
                            child: SegmentedButton<double>(
                              segments: const [
                                ButtonSegment(
                                  value: 0.10,
                                  label: Text(
                                    '10%',
                                    style: TextStyle(
                                      fontFamily: 'Monospace',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                ButtonSegment(
                                  value: 0.08,
                                  label: Text(
                                    '8%',
                                    style: TextStyle(
                                      fontFamily: 'Monospace',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                              selected: {_taxRate},
                              onSelectionChanged: isReadOnly
                                  ? null
                                  : (setVal) {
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
                          Text(
                            'うち消費税額 (自動計算):',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          SizedBox(
                            width: 100,
                            child: TextField(
                              controller: _taxAmountController,
                              enabled: !isReadOnly,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 12,
                                color: palette.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                prefixText: '¥ ',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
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
                // 5. インボイス登録番号 (T+13桁)
                TextField(
                  controller: _invoiceController,
                  enabled: !isReadOnly,
                  style: const TextStyle(fontFamily: 'Monospace', fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'インボイス登録番号 (T+13桁 / 空欄可)',
                    hintText: 'T1234567890123',
                    labelStyle: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                    ),
                    isDense: true,
                    errorText: isValidInvoice ? null : 'T+13桁の半角数字形式で入力してください',
                    errorStyle: const TextStyle(
                      color: AppColors.flightOrange,
                      fontSize: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isValidInvoice
                            ? palette.border
                            : AppColors.flightOrange,
                      ),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),

                // 6. 運営形態別 オプション (個人立替トグル / 家事按分注記)
                if (isCorporate)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.flightOrange.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '個人立替経費 (要精算)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '役員個人のポケットマネーで立替払いした場合にON',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: _isReimbursable,
                          activeTrackColor: AppColors.flightOrange,
                          onChanged: isReadOnly
                              ? null
                              : (val) => setState(() => _isReimbursable = val),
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
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: AppColors.flightOrange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '※家事按分が必要な経費は、事業割合を計算した後の金額を入力してください',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                // 7. メモ入力 ＆ 証憑添付
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _memoController,
                        enabled: !isReadOnly,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                        ),
                        decoration: InputDecoration(
                          labelText: 'メモ・補足 (任意)',
                          labelStyle: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: _receiptBase64 != null
                              ? AppColors.successGreen
                              : palette.border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                      ),
                      onPressed: isReadOnly
                          ? null
                          : () =>
                                _showReceiptAttachmentDialog(context, palette),
                      icon: Icon(
                        _receiptBase64 != null
                            ? Icons.check_circle_rounded
                            : Icons.camera_alt_rounded,
                        size: 18,
                        color: _receiptBase64 != null
                            ? AppColors.successGreen
                            : AppColors.flightOrange,
                      ),
                      label: Text(
                        _receiptBase64 != null ? '領収書添付済' : '領収書添付',
                        style: TextStyle(
                          fontSize: 11,
                          color: _receiptBase64 != null
                              ? AppColors.successGreen
                              : palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // アクションボタン
                if (isReadOnly)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('閉じる（ロック中）'),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: isEditing
                                  ? palette.border
                                  : AppColors.flightOrange,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: isEditing
                              ? null
                              : () => _save(keepForNext: true),
                          child: Text(
                            '保存して次を入力',
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                              color: isEditing
                                  ? palette.textSecondary.withValues(alpha: 0.5)
                                  : AppColors.flightOrange,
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => _save(keepForNext: false),
                          child: Text(
                            isEditing ? '変更内容を更新' : '保存して閉じる',
                            style: const TextStyle(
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

  /// easy_date_timeline 風 日付選択タイムラインヘッダーバー
  Widget _buildEasyDateTimelineBar(
    AppThemePalette palette, {
    bool isReadOnly = false,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final lastMonthEnd = DateTime(now.year, now.month, 0);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '発生日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(_date)}',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              Row(
                children: [
                  _buildQuickJumpChip(
                    '今日',
                    today,
                    palette,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 4),
                  _buildQuickJumpChip(
                    '昨日',
                    yesterday,
                    palette,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 4),
                  _buildQuickJumpChip(
                    '先月末',
                    lastMonthEnd,
                    palette,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: isReadOnly
                        ? null
                        : () => _showDatePicker(context, palette),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: AppColors.flightOrange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.calendar_month_rounded,
                        size: 16,
                        color: AppColors.flightOrange,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 7,
              itemBuilder: (context, index) {
                final day = _date.add(Duration(days: index - 3));
                final isSelected =
                    day.year == _date.year &&
                    day.month == _date.month &&
                    day.day == _date.day;

                return GestureDetector(
                  onTap: isReadOnly ? null : () => setState(() => _date = day),
                  child: Container(
                    width: 44,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.flightOrange : palette.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.flightOrange
                            : palette.border,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          DateFormat('E', 'ja_JP').format(day),
                          style: TextStyle(
                            fontSize: 10,
                            color: isSelected
                                ? Colors.white
                                : palette.textSecondary,
                          ),
                        ),
                        Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 13,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white
                                : palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickJumpChip(
    String label,
    DateTime targetDate,
    AppThemePalette palette, {
    bool isReadOnly = false,
  }) {
    final isSelected =
        _date.year == targetDate.year &&
        _date.month == targetDate.month &&
        _date.day == targetDate.day;
    return InkWell(
      onTap: isReadOnly ? null : () => setState(() => _date = targetDate),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.flightOrange : palette.background,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? AppColors.flightOrange : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : palette.textSecondary,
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
                  Text(
                    '発生日付選択',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: const Text(
                      '完了',
                      style: TextStyle(color: AppColors.flightOrange),
                    ),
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

  void _showReceiptAttachmentDialog(
    BuildContext context,
    AppThemePalette palette,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text(
          '📸 電帳法 証憑添付 (画像/PDF)',
          style: TextStyle(color: palette.textPrimary, fontSize: 16),
        ),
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
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 40,
                            color: AppColors.flightOrange,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            Text(
              'カメラ撮影、写真ライブラリ、またはPDFファイルを選択して証憑として登録します。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (_receiptBase64 != null)
            TextButton(
              onPressed: () {
                setState(() {
                  _receiptBase64 = null;
                  _receiptIds = [];
                });
                Navigator.pop(ctx);
              },
              child: const Text(
                '削除',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('閉じる', style: TextStyle(color: palette.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
            ),
            onPressed: () {
              const dummyBase64 =
                  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
              final newReceiptId =
                  'RCPT-${DateTime.now().millisecondsSinceEpoch}';
              setState(() {
                _receiptBase64 = dummyBase64;
                _receiptIds = [newReceiptId];
              });
              Navigator.pop(ctx);
            },
            child: const Text('サンプル添付', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
