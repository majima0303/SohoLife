// ==========================================
// FILE: lib/features/sales/sales_quick_sheet.dart (1/2)
// ==========================================
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';
import 'widgets/sales_audit_history_section.dart';

/// 💰 見積・売上登録クイックシート (SalesQuickSheet)
class SalesQuickSheet extends ConsumerStatefulWidget {
  final SalesRecord? editRecord;
  final bool initialIsEstimate;
  final bool isNewFromEstimate;

  const SalesQuickSheet({
    super.key,
    this.editRecord,
    this.initialIsEstimate = true,
    this.isNewFromEstimate = false,
  });

  @override
  ConsumerState<SalesQuickSheet> createState() => _SalesQuickSheetState();
}

class _SalesQuickSheetState extends ConsumerState<SalesQuickSheet> {
  final _formKey = GlobalKey<FormState>();

  /// シートを閉じずに連続複製・切替を行うための現在アクティブレコード状態
  SalesRecord? _currentEditRecord;
  bool _isNewFromEstimate = false;

  late SalesStatus _selectedStatus;
  late TaxCalculationMode _taxMode;

  late TextEditingController _titleController;
  late TextEditingController _clientNameController;
  late TextEditingController _departmentController;
  late TextEditingController _contactPersonController;
  late TextEditingController _honorificController;
  late TextEditingController _postalCodeController;
  late TextEditingController _addressController;
  late TextEditingController _emailController;
  late TextEditingController _memoController;

  String _selectedClientId = 'spot';
  DateTime? _contractStartDate;
  DateTime? _contractEndDate;
  DateTime? _estimateDate;
  DateTime? _invoiceDate;

  List<SalesItem> _items = [];

  @override
  void initState() {
    super.initState();
    _currentEditRecord = widget.editRecord;
    _isNewFromEstimate = widget.isNewFromEstimate;

    _titleController = TextEditingController();
    _clientNameController = TextEditingController();
    _departmentController = TextEditingController();
    _contactPersonController = TextEditingController();
    _honorificController = TextEditingController();
    _postalCodeController = TextEditingController();
    _addressController = TextEditingController();
    _emailController = TextEditingController();
    _memoController = TextEditingController();

    _applyRecordToForm(_currentEditRecord);
  }

  /// レコード内容をフォームの各コントローラー・日付状態へ反映（初期表示 ＆ 連続複製切替用）
  void _applyRecordToForm(SalesRecord? rec) {
    if (rec != null) {
      _selectedStatus = rec.salesStatus;
      _taxMode = rec.taxMode;
      _titleController.text = rec.title;
      _selectedClientId = rec.clientId;
      _clientNameController.text = rec.clientSnapshot.clientName;
      _departmentController.text = rec.clientSnapshot.departmentName;
      _contactPersonController.text = rec.clientSnapshot.contactPerson;
      _honorificController.text = rec.clientSnapshot.honorific;
      _postalCodeController.text = rec.clientSnapshot.postalCode;
      _addressController.text = rec.clientSnapshot.address;
      _emailController.text = rec.clientSnapshot.email;
      _memoController.text = rec.memo ?? '';

      _contractStartDate = rec.contractStartDate;
      _contractEndDate = rec.contractEndDate;
      _estimateDate = rec.estimateDate;
      _invoiceDate = rec.invoiceDate;
      _items = rec.items.map((i) => i.copyWith()).toList();
    } else {
      _selectedStatus = widget.initialIsEstimate
          ? SalesStatus.estimated
          : SalesStatus.billed;
      _taxMode = TaxCalculationMode.taxExcluded;
      _titleController.clear();
      _selectedClientId = 'spot';
      _clientNameController.clear();
      _departmentController.clear();
      _contactPersonController.clear();
      _honorificController.text = '御中';
      _postalCodeController.clear();
      _addressController.clear();
      _emailController.clear();
      _memoController.clear();

      _contractStartDate = null;
      _contractEndDate = null;
      _estimateDate = DateTime.now();
      _invoiceDate = widget.initialIsEstimate ? null : DateTime.now();

      _items = [
        SalesItem(
          id: RecordHelper.generateRecordId('itm'),
          itemName: '業務委託費用',
          quantity: 1.0,
          unit: '式',
          unitPrice: 100000.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _clientNameController.dispose();
    _departmentController.dispose();
    _contactPersonController.dispose();
    _honorificController.dispose();
    _postalCodeController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  bool _isDateClosed(DateTime? targetDate) {
    if (targetDate == null) return false;
    final appSettings = ref.read(settingsProvider);
    final accSettings = ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  void _applyClientPreset(ClientPreset preset) {
    setState(() {
      _selectedClientId = preset.id;
      _clientNameController.text = preset.name;
      _departmentController.text = preset.departmentName;
      _contactPersonController.text = preset.contactPerson;
      _honorificController.text = preset.honorific;
      _postalCodeController.text = preset.postalCode;
      _addressController.text = preset.address;
      _emailController.text = preset.email;
    });
  }

  void _addItem() {
    setState(() {
      _items.add(
        SalesItem(
          id: RecordHelper.generateRecordId('itm'),
          itemName: '',
          quantity: 1.0,
          unit: '式',
          unitPrice: 0.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      );
    });
  }

  void _removeItem(int index) {
    if (_items.length <= 1) return;
    setState(() {
      _items.removeAt(index);
    });
  }

  /// ⚠️ 請求済（billed）明細を訂正保存する際の確認ダイアログ（第2版作成）
  Future<({bool confirmed, String reason})?>
  _showRevisionConfirmDialog() async {
    final appSettings = ref.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    final nextVersion = (_currentEditRecord?.auditLogs.length ?? 0) + 2;
    final reasonController = TextEditingController();

    return showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: palette.primary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '請求済の明細を訂正しますか？',
                style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'この請求書はすでに発行（請求済）されています。\n'
              '変更を保存すると、現在の内容は「第${nextVersion - 1}版」として監査履歴（電帳法ログ）に凍結保存され、新しい内容が「第$nextVersion版（訂正版）」として記録されます。',
              style: typo.bodySmall.copyWith(
                color: palette.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                labelText: '訂正理由（任意）',
                labelStyle: typo.bodySmall.copyWith(
                  color: palette.textSecondary,
                ),
                hintText: '例: 先方依頼により請求日・対象期間を修正',
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              style: typo.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (confirmed: false, reason: '')),
            child: Text(
              'キャンセル',
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
            ),
            onPressed: () => Navigator.pop(context, (
              confirmed: true,
              reason: reasonController.text.trim(),
            )),
            child: Text(
              '第$nextVersion版として保存',
              style: typo.bodySmall.copyWith(
                color: palette.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 現在のフォーム入力値から SalesRecord を組み立てて保存する共通処理
  Future<SalesRecord?> _persistCurrentForm() async {
    final appSettings = ref.read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    if (!(_formKey.currentState?.validate() ?? false)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('必須項目（件名・宛名など）を入力してください'),
            backgroundColor: palette.critical,
          ),
        );
      }
      return null;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('明細行を1件以上入力してください')));
      return null;
    }
    final targetCheckDate = _invoiceDate ?? _estimateDate ?? DateTime.now();
    if (_isDateClosed(targetCheckDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('確定済みの過年度日付では登録・更新できません'),
          backgroundColor: palette.critical,
        ),
      );
      return null;
    }
    String? auditReason;
    final isExistingEdit = _currentEditRecord != null && !_isNewFromEstimate;
    if (isExistingEdit && _currentEditRecord!.salesStatus.hasAccountingEntry) {
      final res = await _showRevisionConfirmDialog();
      if (res == null || !res.confirmed) return null;
      auditReason = res.reason;
    }
    try {
      final settings = ref.read(salesSettingsProvider);
      final subtotal = SalesCalculator.calculateSubtotalAmount(
        _items,
        _taxMode,
      );
      final tax = SalesCalculator.calculateTaxAmount(_items, _taxMode);
      ClientPreset? matchedPreset;
      for (final c in settings.clientPresets) {
        if (c.id == _selectedClientId) {
          matchedPreset = c;
          break;
        }
      }
      final withholding = SalesCalculator.calculateWithholdingTax(
        _items,
        _taxMode,
        isTaxIncludedBase: matchedPreset?.isWithholdingTaxIncludedBase ?? false,
      );
      final totalClaim = subtotal + tax - withholding;
      final now = DateTime.now();
      DateTime? finalInvoiceDate = _invoiceDate;
      if (_selectedStatus == SalesStatus.billed && finalInvoiceDate == null) {
        finalInvoiceDate = now;
      }
      final targetDate = finalInvoiceDate ?? _estimateDate ?? now;
      final monthKey = DateFormat('yyyy-MM').format(targetDate);
      String displayCode;
      if (_currentEditRecord != null && !_isNewFromEstimate) {
        displayCode = _currentEditRecord!.displayCode;
      } else {
        final isEst =
            _selectedStatus == SalesStatus.estimated ||
            _selectedStatus == SalesStatus.ordered;
        final prefix = isEst
            ? settings.autoPrefixEstimate
            : settings.autoPrefixInvoice;
        final dateStr = DateFormat('yyyyMMdd').format(targetDate);
        final existingCodes = ref
            .read(salesRecordListProvider)
            .map((r) => r.displayCode);
        final nextSeq = RecordHelper.getNextSequenceNumber(
          existingDisplayCodes: existingCodes,
          codeHead: '$prefix$dateStr-',
        );
        displayCode = RecordHelper.generateDailyDisplayCode(
          prefix: prefix,
          date: targetDate,
          sequenceNumber: nextSeq,
        );
      }
      final clientSnapshot = ClientSnapshot(
        clientId: _selectedClientId,
        clientName: _clientNameController.text.trim(),
        departmentName: _departmentController.text.trim(),
        contactPerson: _contactPersonController.text.trim(),
        honorific: _honorificController.text.trim().isEmpty
            ? '御中'
            : _honorificController.text.trim(),
        postalCode: _postalCodeController.text.trim(),
        address: _addressController.text.trim(),
        email: _emailController.text.trim(),
      );
      final latestIssuerSnapshot = IssuerSnapshot(
        companyName: appSettings.companyName,
        postalCode: appSettings.postalCode,
        address: appSettings.address,
        phoneNumber: appSettings.phoneNumber,
        invoiceNumber: appSettings.invoiceNumber,
        bankAccountInfo: appSettings.bankAccountInfo,
        companySealId: appSettings.companySealId,
      );
      final existing = _currentEditRecord;
      final record = SalesRecord(
        id: existing?.id ?? RecordHelper.generateRecordId('sal'),
        displayCode: displayCode,
        tenantId: appSettings.tenantId,
        userId: existing?.userId ?? appSettings.userId,
        clientId: _selectedClientId,
        clientSnapshot: clientSnapshot,
        title: _titleController.text.trim().isEmpty
            ? '件名なし'
            : _titleController.text.trim(),
        items: _items,
        taxMode: _taxMode,
        sourceEstimateId: existing?.sourceEstimateId,
        sourceEstimateDisplayCode: existing?.sourceEstimateDisplayCode,
        subtotalAmount: subtotal,
        taxAmount: tax,
        withholdingTaxAmount: withholding,
        totalClaimAmount: totalClaim,
        billingMonth: monthKey,
        contractStartDate: _contractStartDate,
        contractEndDate: _contractEndDate,
        estimateDate: _estimateDate,
        invoiceDate: finalInvoiceDate,
        expectedPayDate: finalInvoiceDate != null
            ? BusinessDayHelper.adjustForward(
                DateTime(finalInvoiceDate.year, finalInvoiceDate.month + 2, 0),
              )
            : null,
        paymentHistory: existing?.paymentHistory,
        actualPayDate: existing?.actualPayDate,
        actualReceivedAmount: existing?.actualReceivedAmount ?? 0.0,
        transferFee: existing?.transferFee ?? 0.0,
        salesStatus: _selectedStatus,
        cancelledAt: existing?.cancelledAt,
        issuerSnapshot:
            (existing != null &&
                existing.salesStatus.hasAccountingEntry &&
                existing.issuerSnapshot != null)
            ? existing.issuerSnapshot
            : latestIssuerSnapshot,
        auditLogs: existing?.auditLogs,
        memo: _memoController.text.trim().isEmpty
            ? null
            : _memoController.text.trim(),
      );
      await ref
          .read(salesRecordListProvider.notifier)
          .saveRecord(record, auditReason: auditReason);
      final updatedList = ref.read(salesRecordListProvider);
      final savedRecord = updatedList.firstWhere(
        (r) => r.id == record.id,
        orElse: () => record,
      );
      _currentEditRecord = savedRecord;
      _isNewFromEstimate = false;
      return savedRecord;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('保存中にエラーが発生しました: $e'),
            backgroundColor: palette.critical,
          ),
        );
      }
      return null;
    }
  }

  /// 保存処理（copyNext=true の場合は保存後に翌月シフト複製し、シートを閉じずに新データへ切替）
  Future _saveRecord({bool copyNext = false}) async {
    final savedRecord = await _persistCurrentForm();
    if (savedRecord == null || !mounted) return;
    if (copyNext) {
      final isEst = savedRecord.isEstimateRecord;
      final duplicated = await ref
          .read(salesRecordListProvider.notifier)
          .duplicateRecord(savedRecord, isEstimateCopy: isEst);
      if (!mounted) return;
      setState(() {
        _currentEditRecord = duplicated;
        _isNewFromEstimate = false;
        _applyRecordToForm(duplicated);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('編集内容を保存し、翌月分（${duplicated.displayCode}）へ切り替えました'),
        ),
      );
    } else {
      if (widget.isNewFromEstimate) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('親見積に紐づく請求書を作成しました')));
      }
      Navigator.pop(context);
    }
  }

  /// ヘッダー「複製して新規作成」ボタン押下時：編集内容を保存した上で翌月シフトデータへ切り替え
  Future _saveAndSwitchToNextMonthDuplicate() async {
    final rec = _currentEditRecord;
    if (rec == null) return;
    final isLocked =
        _isDateClosed(_invoiceDate ?? _estimateDate ?? DateTime.now()) ||
        _selectedStatus == SalesStatus.cancelled ||
        _selectedStatus == SalesStatus.badDebt;
    SalesRecord baseRecord = rec;
    if (!isLocked) {
      final saved = await _persistCurrentForm();
      if (saved == null || !mounted) return;
      baseRecord = saved;
    }
    final isEst = baseRecord.isEstimateRecord;
    final duplicated = await ref
        .read(salesRecordListProvider.notifier)
        .duplicateRecord(baseRecord, isEstimateCopy: isEst);
    if (!mounted) return;
    setState(() {
      _currentEditRecord = duplicated;
      _isNewFromEstimate = false;
      _applyRecordToForm(duplicated);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isLocked
              ? '翌月分（${duplicated.displayCode}）を複製して切り替えました'
              : '編集内容を保存し、翌月分（${duplicated.displayCode}）へ切り替えました',
        ),
      ),
    );
  }

  Future _showDeleteConfirmDialog() async {
    final rec = _currentEditRecord;
    if (rec == null) return;
    final confirmed = await SohoConfirmDeleteDialog.show(
      context,
      title: '販売・売上明細の削除',
      itemName: '${rec.displayCode} / ${rec.title}',
      message: 'この案件明細をゴミ箱へ移動します（設定画面から復元可能です）。削除してよろしいですか？',
    );
    if (confirmed) {
      await ref.read(salesRecordListProvider.notifier).deleteRecord(rec.id);
      if (mounted) Navigator.pop(context);
    }
  }

  // ==========================================
  // FILE: lib/features/sales/sales_quick_sheet.dart (2/2)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);
    final settings = ref.watch(salesSettingsProvider);

    final isExistingEdit = _currentEditRecord != null && !_isNewFromEstimate;
    final hasParentEstimate = _currentEditRecord?.sourceEstimateId != null;

    final currentCheckDate = _invoiceDate ?? _estimateDate ?? DateTime.now();
    final isClosedYear = _isDateClosed(currentCheckDate);

    // 過年度ロック・入金完了・取消済・貸倒済のロック判定
    final isPostPaymentLocked =
        isClosedYear ||
        _selectedStatus == SalesStatus.received ||
        _selectedStatus == SalesStatus.cancelled ||
        _selectedStatus == SalesStatus.badDebt;
    final isCompletelyLocked =
        isClosedYear ||
        _selectedStatus == SalesStatus.cancelled ||
        _selectedStatus == SalesStatus.badDebt;

    final subtotal = SalesCalculator.calculateSubtotalAmount(_items, _taxMode);
    final tax = SalesCalculator.calculateTaxAmount(_items, _taxMode);

    ClientPreset? matchedPreset;
    try {
      matchedPreset = settings.clientPresets.firstWhere(
        (c) => c.id == _selectedClientId,
      );
    } catch (_) {}

    final withholding = SalesCalculator.calculateWithholdingTax(
      _items,
      _taxMode,
      isTaxIncludedBase: matchedPreset?.isWithholdingTaxIncludedBase ?? false,
    );
    final totalClaim = subtotal + tax - withholding;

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
            // レコード切替時に明細行 TextFormField(initialValue) を確実に再構築するための Key
            child: SingleChildScrollView(
              key: ValueKey(_currentEditRecord?.id ?? 'new_sales_record'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isNewFromEstimate
                              ? '💰 見積から単月請求書作成 (${_currentEditRecord!.displayCode})'
                              : isExistingEdit
                              ? '💰 販売・明細編集 (${_currentEditRecord!.displayCode})'
                              : '💰 見積・売上新規登録',
                          style: typo.titleMedium.copyWith(
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        children: [
                          if (isExistingEdit) ...[
                            IconButton(
                              icon: Icon(
                                Icons.picture_as_pdf_rounded,
                                color: palette.primary,
                                size: 20,
                              ),
                              tooltip: '帳票PDFプレビュー',
                              onPressed: () {
                                final rec = _currentEditRecord!;
                                final docTitle = rec.isEstimateRecord
                                    ? '御見積書'
                                    : '適格請求書';
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute<void>(
                                    builder: (_) => SohoDocumentPreviewPage(
                                      title: '$docTitle (${rec.displayCode})',
                                      fileName: '${rec.displayCode}.pdf',
                                      buildPdf: () => ref
                                          .read(salesPdfGeneratorProvider)
                                          .generateDocumentPdf(
                                            record: rec,
                                            currentSettings: ref.read(
                                              settingsProvider,
                                            ),
                                          ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.copy_rounded,
                                color: palette.primary,
                                size: 20,
                              ),
                              tooltip: '編集内容を保存して翌月分を連続作成',
                              onPressed: _saveAndSwitchToNextMonthDuplicate,
                            ),
                          ],
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.textSecondary,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Divider(color: palette.border),
                  const SizedBox(height: 8),
                  if (isClosedYear) ...[
                    SohoLockBanner(
                      palette: palette,
                      message: '年度末繰越済みの過年度日付のため、編集・登録・削除はできません（PDF閲覧・複製のみ可）。',
                    ),
                    const SizedBox(height: 12),
                  ] else if (isPostPaymentLocked)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: palette.success.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: palette.success,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedStatus == SalesStatus.received
                                  ? '入金完了済のため金額・請求日・明細行はロックされています（契約期間のみ修正可）。金額を変更する場合は詳細画面から赤伝取消を行ってください。'
                                  : '${_selectedStatus.label}のため閲覧専用モードです。',
                              style: typo.caption.copyWith(
                                color: palette.textPrimary,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (hasParentEstimate)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: palette.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: palette.primary,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '親見積 (${_currentEditRecord!.sourceEstimateDisplayCode}) に紐づけ中：取引先・件名は固定されています',
                              style: typo.caption.copyWith(
                                color: palette.primary,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  Text(
                    'ステータス選択',
                    style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  if (isPostPaymentLocked)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        '現在のステータス: ${_selectedStatus.label}（変更不可）',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  else
                    CupertinoSlidingSegmentedControl(
                      groupValue: _selectedStatus,
                      children: hasParentEstimate
                          ? {
                              SalesStatus.ordered: Text(
                                '請求待ち',
                                style: typo.caption,
                              ),
                              SalesStatus.billed: Text(
                                '請求済',
                                style: typo.caption,
                              ),
                            }
                          : {
                              SalesStatus.estimated: Text(
                                '見積中',
                                style: typo.caption,
                              ),
                              SalesStatus.ordered: Text(
                                '受注/請求待ち',
                                style: typo.caption,
                              ),
                              SalesStatus.billed: Text(
                                '請求済',
                                style: typo.caption,
                              ),
                            },
                      onValueChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedStatus = val;
                            if (_selectedStatus == SalesStatus.billed &&
                                _invoiceDate == null) {
                              _invoiceDate = DateTime.now();
                            }
                          });
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _titleController,
                    readOnly: hasParentEstimate || isPostPaymentLocked,
                    decoration: InputDecoration(
                      labelText: hasParentEstimate
                          ? '件名・案件名 (親見積より固定)'
                          : '件名・案件名',
                      hintText: '例: Webシステム開発 月次保守費用',
                      labelStyle: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                      ),
                      filled: true,
                      fillColor: (hasParentEstimate || isPostPaymentLocked)
                          ? palette.background.withValues(alpha: 0.4)
                          : palette.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    style: typo.bodyMedium.copyWith(
                      color: (hasParentEstimate || isPostPaymentLocked)
                          ? palette.textSecondary
                          : palette.textPrimary,
                    ),
                    validator: (val) => val == null || val.trim().isEmpty
                        ? '件名を入力してください'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        hasParentEstimate ? '取引先 (親見積より固定)' : '取引先 (Client)',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!hasParentEstimate &&
                          !isPostPaymentLocked &&
                          _selectedClientId != 'spot')
                        TextButton.icon(
                          onPressed: () {
                            if (matchedPreset != null) {
                              _applyClientPreset(matchedPreset);
                            }
                          },
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 14,
                            color: palette.primary,
                          ),
                          label: Text(
                            'マスタの最新を反映',
                            style: typo.caption.copyWith(
                              color: palette.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (!hasParentEstimate && !isPostPaymentLocked) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text('スポット (直接入力)', style: typo.caption),
                            selected: _selectedClientId == 'spot',
                            onSelected: (sel) {
                              if (sel) {
                                setState(() => _selectedClientId = 'spot');
                              }
                            },
                          ),
                          ...settings.clientPresets.map((preset) {
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text(preset.name, style: typo.caption),
                                selected: _selectedClientId == preset.id,
                                onSelected: (sel) {
                                  if (sel) _applyClientPreset(preset);
                                },
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _clientNameController,
                          readOnly: hasParentEstimate || isPostPaymentLocked,
                          decoration: InputDecoration(
                            labelText: '会社名 / 宛名',
                            labelStyle: typo.bodySmall.copyWith(
                              color: palette.textSecondary,
                            ),
                            filled: true,
                            fillColor:
                                (hasParentEstimate || isPostPaymentLocked)
                                ? palette.background.withValues(alpha: 0.4)
                                : palette.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          style: typo.bodySmall.copyWith(
                            color: (hasParentEstimate || isPostPaymentLocked)
                                ? palette.textSecondary
                                : palette.textPrimary,
                          ),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? '宛名を入力してください'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 80,
                        child: TextFormField(
                          controller: _honorificController,
                          readOnly: hasParentEstimate || isPostPaymentLocked,
                          decoration: InputDecoration(
                            labelText: '敬称',
                            labelStyle: typo.bodySmall.copyWith(
                              color: palette.textSecondary,
                            ),
                            filled: true,
                            fillColor:
                                (hasParentEstimate || isPostPaymentLocked)
                                ? palette.background.withValues(alpha: 0.4)
                                : palette.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          style: typo.bodySmall.copyWith(
                            color: (hasParentEstimate || isPostPaymentLocked)
                                ? palette.textSecondary
                                : palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.background.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '📅 日付・期間設定',
                          style: typo.bodySmall.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: isCompletelyLocked
                                    ? null
                                    : () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate:
                                              _contractStartDate ??
                                              DateTime.now(),
                                          firstDate: DateTime(2020),
                                          lastDate: DateTime(2030),
                                        );
                                        if (picked != null) {
                                          setState(
                                            () => _contractStartDate = picked,
                                          );
                                        }
                                      },
                                child: Text(
                                  _contractStartDate != null
                                      ? '自: ${DateFormat('yyyy/MM/dd').format(_contractStartDate!)}'
                                      : '契約開始日',
                                  style: typo.caption,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: isCompletelyLocked
                                    ? null
                                    : () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate:
                                              _contractEndDate ??
                                              DateTime.now(),
                                          firstDate: DateTime(2020),
                                          lastDate: DateTime(2030),
                                        );
                                        if (picked != null) {
                                          setState(
                                            () => _contractEndDate = picked,
                                          );
                                        }
                                      },
                                child: Text(
                                  _contractEndDate != null
                                      ? '至: ${DateFormat('yyyy/MM/dd').format(_contractEndDate!)}'
                                      : '契約終了日',
                                  style: typo.caption,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (!hasParentEstimate &&
                                (_selectedStatus == SalesStatus.estimated ||
                                    _selectedStatus == SalesStatus.ordered))
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isClosedYear
                                      ? null
                                      : () async {
                                          final picked = await showDatePicker(
                                            context: context,
                                            initialDate:
                                                _estimateDate ?? DateTime.now(),
                                            firstDate: DateTime(2020),
                                            lastDate: DateTime(2030),
                                          );
                                          if (picked != null) {
                                            setState(
                                              () => _estimateDate = picked,
                                            );
                                          }
                                        },
                                  child: Text(
                                    _estimateDate != null
                                        ? '見積日: ${DateFormat('yyyy/MM/dd').format(_estimateDate!)}'
                                        : '見積日選択',
                                    style: typo.caption,
                                  ),
                                ),
                              ),
                            if (_selectedStatus == SalesStatus.billed ||
                                isPostPaymentLocked) ...[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isPostPaymentLocked
                                      ? null
                                      : () async {
                                          final picked = await showDatePicker(
                                            context: context,
                                            initialDate:
                                                _invoiceDate ?? DateTime.now(),
                                            firstDate: DateTime(2020),
                                            lastDate: DateTime(2030),
                                          );
                                          if (picked != null) {
                                            setState(
                                              () => _invoiceDate = picked,
                                            );
                                          }
                                        },
                                  child: Text(
                                    _invoiceDate != null
                                        ? '請求日: ${DateFormat('yyyy/MM/dd').format(_invoiceDate!)}'
                                        : '請求日選択',
                                    style: typo.caption.copyWith(
                                      color: palette.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '明細行リスト',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!isPostPaymentLocked)
                        CupertinoSlidingSegmentedControl(
                          groupValue: _taxMode,
                          children: {
                            TaxCalculationMode.taxExcluded: Text(
                              '外税',
                              style: typo.caption,
                            ),
                            TaxCalculationMode.taxIncluded: Text(
                              '内税',
                              style: typo.caption,
                            ),
                          },
                          onValueChanged: (val) {
                            if (val != null) setState(() => _taxMode = val);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._items.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final item = entry.value;
                    return Container(
                      key: ValueKey(
                        '${_currentEditRecord?.id ?? 'new'}_${item.id}_$idx',
                      ),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: item.itemName,
                                  readOnly: isPostPaymentLocked,
                                  decoration: InputDecoration(
                                    labelText: '品目名・作業内容',
                                    labelStyle: typo.caption.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                    isDense: true,
                                  ),
                                  style: typo.bodySmall,
                                  onChanged: (val) {
                                    _items[idx] = item.copyWith(itemName: val);
                                  },
                                ),
                              ),
                              if (!isPostPaymentLocked)
                                IconButton(
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: palette.critical,
                                  ),
                                  onPressed: () => _removeItem(idx),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  initialValue: item.quantity.toString(),
                                  readOnly: isPostPaymentLocked,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: '数量',
                                    labelStyle: typo.caption.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                    isDense: true,
                                  ),
                                  style: typo.bodySmall,
                                  onChanged: (val) {
                                    final q = double.tryParse(val) ?? 1.0;
                                    _items[idx] = item.copyWith(quantity: q);
                                    setState(() {});
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  initialValue: item.unit,
                                  readOnly: isPostPaymentLocked,
                                  decoration: InputDecoration(
                                    labelText: '単位',
                                    labelStyle: typo.caption.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                    isDense: true,
                                  ),
                                  style: typo.bodySmall,
                                  onChanged: (val) {
                                    _items[idx] = item.copyWith(unit: val);
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: item.unitPrice
                                      .toInt()
                                      .toString(),
                                  readOnly: isPostPaymentLocked,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: '単価 (円)',
                                    labelStyle: typo.caption.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                    isDense: true,
                                  ),
                                  style: typo.bodySmall,
                                  onChanged: (val) {
                                    final p = double.tryParse(val) ?? 0.0;
                                    _items[idx] = item.copyWith(unitPrice: p);
                                    setState(() {});
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              DropdownButton<SalesTaxCategory>(
                                value: item.taxCategory,
                                isDense: true,
                                items: SalesTaxCategory.values
                                    .map(
                                      (tc) =>
                                          DropdownMenuItem<SalesTaxCategory>(
                                            value: tc,
                                            child: Text(
                                              tc.label,
                                              style: typo.caption,
                                            ),
                                          ),
                                    )
                                    .toList(),
                                onChanged: isPostPaymentLocked
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          _items[idx] = item.copyWith(
                                            taxCategory: val,
                                          );
                                          setState(() {});
                                        }
                                      },
                              ),
                              Row(
                                children: [
                                  Text('源泉徴収', style: typo.caption),
                                  Checkbox(
                                    value: item.isWithholdingTarget,
                                    onChanged: isPostPaymentLocked
                                        ? null
                                        : (val) {
                                            _items[idx] = item.copyWith(
                                              isWithholdingTarget: val ?? false,
                                            );
                                            setState(() {});
                                          },
                                  ),
                                ],
                              ),
                              Text(
                                CurrencyFormatter.format(item.lineAmount),
                                style: typo.bodySmall.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Monospace',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  if (!isPostPaymentLocked)
                    TextButton.icon(
                      onPressed: _addItem,
                      icon: Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: palette.primary,
                      ),
                      label: Text(
                        '＋ 明細行を追加',
                        style: typo.bodySmall.copyWith(color: palette.primary),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      children: [
                        _buildSummaryRow(
                          palette,
                          typo,
                          '税抜小計',
                          CurrencyFormatter.format(subtotal),
                        ),
                        _buildSummaryRow(
                          palette,
                          typo,
                          '消費税額',
                          CurrencyFormatter.format(tax),
                        ),
                        if (withholding > 0)
                          _buildSummaryRow(
                            palette,
                            typo,
                            '源泉徴収税 (控除)',
                            CurrencyFormatter.format(-withholding),
                            color: palette.primary,
                          ),
                        Divider(color: palette.border),
                        _buildSummaryRow(
                          palette,
                          typo,
                          '差引請求総額',
                          CurrencyFormatter.format(totalClaim),
                          isBold: true,
                          color: palette.primary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isExistingEdit &&
                      _currentEditRecord!.isEstimateRecord) ...[
                    _buildEstimateLinkedInvoicesSection(
                      palette: palette,
                      typo: typo,
                      estimate: _currentEditRecord!,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (isExistingEdit &&
                      _currentEditRecord!.auditLogs.isNotEmpty)
                    SalesAuditHistorySection(
                      currentRecord: _currentEditRecord!,
                      palette: palette,
                      typo: typo,
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (isExistingEdit && !isCompletelyLocked)
                        IconButton(
                          icon: Icon(
                            Icons.delete_rounded,
                            color: palette.critical,
                          ),
                          onPressed: _showDeleteConfirmDialog,
                        ),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isCompletelyLocked
                                ? palette.textSecondary
                                : palette.primary,
                            foregroundColor: palette.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: isCompletelyLocked
                              ? () => Navigator.pop(context)
                              : () => _saveRecord(),
                          child: Text(
                            isCompletelyLocked
                                ? '閉じる'
                                : isExistingEdit
                                ? '変更内容を保存'
                                : 'この内容で登録',
                            style: typo.bodyMedium.copyWith(
                              color: palette.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      if (!isCompletelyLocked) ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => _saveRecord(copyNext: true),
                          child: Text('保存して翌月複製', style: typo.bodySmall),
                        ),
                      ],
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

  Widget _buildSummaryRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    String value, {
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: typo.bodySmall.copyWith(
              color: palette.textSecondary,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: (isBold ? typo.bodyMedium : typo.bodySmall).copyWith(
              color: color ?? palette.textPrimary,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontFamily: 'Monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstimateLinkedInvoicesSection({
    required AppThemePalette palette,
    required SohoTypography typo,
    required SalesRecord estimate,
  }) {
    final allRecords = ref.watch(salesRecordListProvider);
    final notifier = ref.read(salesRecordListProvider.notifier);
    final validInvoices =
        allRecords
            .where(
              (r) =>
                  !r.isDeleted &&
                  r.sourceEstimateId == estimate.id &&
                  r.salesStatus != SalesStatus.cancelled,
            )
            .toList()
          ..sort((a, b) {
            final keyA = notifier.resolveCoveredBillingMonthKey(a) ?? '';
            final keyB = notifier.resolveCoveredBillingMonthKey(b) ?? '';
            return keyA.compareTo(keyB);
          });
    final totalBilledAmount = validInvoices.fold(
      0.0,
      (sum, r) => sum + r.totalClaimAmount,
    );
    int contractMonths = 1;
    if (estimate.contractStartDate != null &&
        estimate.contractEndDate != null) {
      final s = estimate.contractStartDate!;
      final e = estimate.contractEndDate!;
      final diff = (e.year - s.year) * 12 + (e.month - s.month) + 1;
      if (diff >= 1) contractMonths = diff;
    }
    final expectedTotalContract = estimate.totalClaimAmount * contractMonths;
    final remainingContractAmount = (expectedTotalContract - totalBilledAmount)
        .clamp(0.0, double.infinity);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.receipt_long_rounded,
                size: 15,
                color: palette.primary,
              ),
              const SizedBox(width: 6),
              Text(
                '紐づく請求書状況 (${validInvoices.length} / $contractMonths件)',
                style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildSummaryRow(
            palette,
            typo,
            '請求済合計',
            CurrencyFormatter.format(totalBilledAmount),
            color: palette.success,
          ),
          _buildSummaryRow(
            palette,
            typo,
            '未請求 残契約額',
            CurrencyFormatter.format(remainingContractAmount),
            color: remainingContractAmount > 0
                ? palette.primary
                : palette.textSecondary,
          ),
          if (validInvoices.isNotEmpty) ...[
            Divider(height: 14, color: palette.border),
            ...validInvoices.map((inv) {
              final monthKey =
                  notifier.resolveCoveredBillingMonthKey(inv) ?? '-';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$monthKey分 (${inv.displayCode})',
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    Text(
                      '${inv.displayStatusLabel} / ${CurrencyFormatter.format(inv.totalClaimAmount)}',
                      style: typo.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
