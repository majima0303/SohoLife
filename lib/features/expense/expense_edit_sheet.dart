// ==========================================
// FILE: lib/features/expense/expense_edit_sheet.dart (1/11)
// ==========================================
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/record_helper.dart';
import '../../core/utils/soho_domain_guard.dart';
import '../../core/vault/local_device_settings_storage.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoSheetHeader;
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import '../settings/tenant_member_model.dart';
import 'expense_model.dart';
import 'expense_ocr_engine.dart';
import 'expense_ocr_queue_notifier.dart';
import 'expense_provider.dart';
import 'expense_receipt_preview_box.dart';

/// 📸 経費登録・編集クイックシート (ExpenseQuickSheet - spec_expense-v8.md 準拠)
class ExpenseEditSheet extends ConsumerStatefulWidget {
  final ExpenseRecord? initialRecord;
  final bool forceReadOnly;

  const ExpenseEditSheet({
    super.key,
    this.initialRecord,
    this.forceReadOnly = false,
  });

  @override
  ConsumerState<ExpenseEditSheet> createState() => ExpenseQuickSheetState();
}

class ExpenseQuickSheetState extends ConsumerState<ExpenseEditSheet> {
  late DateTime selectedDate;
  late TextEditingController titleController;
  late TextEditingController vendorController;
  late TextEditingController amountController;
  late TextEditingController invoiceController;
  late TextEditingController taxAmountController;
  late TextEditingController memoController;

  late String selectedCategory;
  late double selectedTaxRate;
  late bool isReimbursableFlag;
  late ExpenseStorageType selectedStorageType;
  String? receiptBase64Data;
  List<String> receiptIdList = [];
  bool isCustomTaxAmount = false;
  bool isContinuousEntryMode = false;
  bool isRunningLocalOcr = false;
  String? localOcrErrorMessage;

  @override
  void initState() {
    super.initState();
    final rec = widget.initialRecord;
    selectedDate = rec?.date ?? DateTime.now();
    titleController = TextEditingController(text: rec?.title ?? '');
    vendorController = TextEditingController(text: rec?.vendor ?? '');
    amountController = TextEditingController(
      text: rec != null && rec.amount > 0 ? rec.amount.toStringAsFixed(0) : '',
    );
    invoiceController = TextEditingController(text: rec?.invoiceNumber ?? '');
    selectedTaxRate = rec?.taxRate ?? 0.10;
    taxAmountController = TextEditingController(
      text: rec != null ? rec.taxAmount.toStringAsFixed(0) : '0',
    );
    memoController = TextEditingController(text: rec?.memo ?? '');
    selectedCategory = rec?.category ?? '旅費交通費';
    isReimbursableFlag = rec?.isReimbursable ?? false;
    selectedStorageType = rec?.storageType ?? ExpenseStorageType.scanner;
    receiptBase64Data = rec?.receiptBase64;
    receiptIdList = rec?.receiptIds != null ? List.from(rec!.receiptIds) : [];
  }

  @override
  void dispose() {
    titleController.dispose();
    vendorController.dispose();
    amountController.dispose();
    invoiceController.dispose();
    taxAmountController.dispose();
    memoController.dispose();
    super.dispose();
  }

  // ==========================================
  // FILE: lib/features/expense/expense_edit_sheet.dart (2/11)
  // ==========================================
  void resetFieldsForCategorySwitch(String nextCategory) {
    selectedCategory = nextCategory;
    titleController.clear();
    vendorController.clear();
    amountController.clear();
    invoiceController.clear();
    selectedTaxRate = 0.10;
    taxAmountController.text = '0';
    memoController.clear();
    isReimbursableFlag = false;
    selectedStorageType = ExpenseStorageType.scanner;
    receiptBase64Data = null;
    receiptIdList = [];
    isCustomTaxAmount = false;
    isContinuousEntryMode = false;
    isRunningLocalOcr = false;
    localOcrErrorMessage = null;
  }

  void recalculateTax() {
    if (isCustomTaxAmount) return;
    final amt = double.tryParse(amountController.text) ?? 0.0;
    final tax = ExpenseRecord.calculateDefaultTaxAmount(amt, selectedTaxRate);
    taxAmountController.text = tax.toStringAsFixed(0);
  }

  Future<void> runLocalOcrOnAttachedFile() async {
    if (receiptIdList.isEmpty &&
        (receiptBase64Data == null || receiptBase64Data!.trim().isEmpty)) {
      return;
    }

    final apiKey = ref.read(geminiApiKeyProvider).trim();
    if (apiKey.isEmpty) {
      setState(() {
        localOcrErrorMessage = 'Gemini APIキーが未設定のため自動読取をスキップしました。手入力で登録できます。';
      });
      return;
    }

    setState(() {
      isRunningLocalOcr = true;
      localOcrErrorMessage = null;
    });

    try {
      final appSettings = ref.read(settingsProvider);
      final accSettings = ref.read(accountingSettingsProvider);
      final expenseSettings = ref.read(expenseSettingsProvider);
      final receiptRepo = ref.read(receiptStorageRepositoryProvider);

      Uint8List? fileBytes;
      String fileName = 'receipt.jpg';

      if (receiptIdList.isNotEmpty) {
        fileName = receiptIdList.first;
        fileBytes = await receiptRepo.loadBinary(
          tenantId: appSettings.tenantId,
          blobId: fileName,
        );
      } else if (receiptBase64Data != null && receiptBase64Data!.isNotEmpty) {
        fileBytes = base64Decode(receiptBase64Data!);
      }

      if (fileBytes == null || fileBytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          isRunningLocalOcr = false;
          localOcrErrorMessage = '証憑データの読み込みに失敗しました。';
        });
        return;
      }

      final engine = ExpenseOcrEngine(apiKey: apiKey);
      final result = await engine.analyzeReceipt(
        bytes: fileBytes,
        fileName: fileName,
        availableCategories: expenseSettings.categories,
        fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
        closedFiscalYears: accSettings.closedFiscalYears,
      );

      if (!mounted) return;
      setState(() {
        isRunningLocalOcr = false;
        if (result.extractedDate != null && !result.isClosedFiscalYearDate) {
          selectedDate = result.extractedDate!;
        }
        if (result.vendor.isNotEmpty) {
          vendorController.text = result.vendor;
        }
        if (result.title.isNotEmpty) {
          titleController.text = result.title;
        }
        if (result.amount > 0) {
          amountController.text = result.amount.toStringAsFixed(0);
        }
        selectedTaxRate = result.taxRate;
        taxAmountController.text = result.taxAmount.toStringAsFixed(0);
        if (result.invoiceNumber.isNotEmpty) {
          invoiceController.text = result.invoiceNumber;
        }
        if (result.suggestedCategory.isNotEmpty) {
          selectedCategory = result.suggestedCategory;
        }
        localOcrErrorMessage = result.errorMessage;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isRunningLocalOcr = false;
        localOcrErrorMessage = 'OCR解析中にエラーが発生しました: $e';
      });
    }
  }

  // ==========================================
  // FILE: lib/features/expense/expense_edit_sheet.dart (3/11)
  // ==========================================
  bool validateInvoiceNumber(String val) {
    final trimmed = val.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  void saveRecord(
    AppThemePalette palette,
    SohoTypography typo, {
    bool keepForNext = false,
  }) {
    if (ref.isDateClosed(selectedDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('確定済みの過年度日付では登録・更新できません'),
          backgroundColor: palette.critical,
        ),
      );
      return;
    }

    final title = titleController.text.trim();
    final vendor = vendorController.text.trim();
    final amount = double.tryParse(amountController.text) ?? 0.0;
    final taxAmount = double.tryParse(taxAmountController.text) ?? 0.0;
    final invoiceNumber = invoiceController.text.trim();

    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('税込金額を入力してください'),
          backgroundColor: palette.warning,
        ),
      );
      return;
    }

    if (!validateInvoiceNumber(invoiceNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('インボイス登録番号は「T + 13桁の半角数字」または空欄で入力してください'),
          backgroundColor: palette.warning,
        ),
      );
      return;
    }

    final appSettings = ref.read(settingsProvider);
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final isNew = widget.initialRecord == null;
    final isFirstApproval =
        isNew || widget.initialRecord?.status == ApprovalStatus.draft;

    final expenseSettings = ref.read(expenseSettingsProvider);
    final existingCodes = ref
        .read(expenseProvider)
        .values
        .map((e) => e.displayCode);
    final dateStr = DateFormat('yyyyMMdd').format(selectedDate);
    final codeHead = '${expenseSettings.autoPrefix}$dateStr-';
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: existingCodes,
      codeHead: codeHead,
    );
    final displayCode =
        widget.initialRecord?.displayCode ??
        RecordHelper.generateDailyDisplayCode(
          prefix: expenseSettings.autoPrefix,
          date: selectedDate,
          sequenceNumber: nextSeq,
        );
    final id = widget.initialRecord?.id ?? RecordHelper.generateRecordId('exp');
    final List<ExpenseAuditLog> auditLogs = widget.initialRecord != null
        ? List<ExpenseAuditLog>.from(widget.initialRecord!.auditLogs)
        : <ExpenseAuditLog>[];
    if (!isNew && widget.initialRecord != null) {
      final beforeSnap = widget.initialRecord!.toJson()
        ..['auditLogs'] = <dynamic>[];
      auditLogs.add(
        ExpenseAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: appSettings.userId,
          action: AuditActionType.update,
          snapshotBefore: beforeSnap,
          reason: widget.initialRecord!.status == ApprovalStatus.draft
              ? 'OCR仮登録の確認・本登録確定'
              : '画面手動更新',
        ),
      );
    }
    final isReimb = isCorporate ? isReimbursableFlag : false;
    final nextStatus = isReimb
        ? (widget.initialRecord?.settlementStatus ?? SettlementStatus.unsettled)
        : SettlementStatus.settled;
    final nextApprovalStatus = (appSettings.isMember && isReimb)
        ? ApprovalStatus.pending
        : ApprovalStatus.approved;

    // ==========================================
    // FILE: lib/features/expense/expense_edit_sheet.dart (4/11)
    // ==========================================
    final record = ExpenseRecord(
      id: id,
      displayCode: widget.initialRecord?.displayCode ?? displayCode,
      tenantId: appSettings.tenantId,
      userId: widget.initialRecord?.userId ?? appSettings.userId,
      createdBy: widget.initialRecord?.createdBy ?? appSettings.userId,
      updatedBy: appSettings.userId,
      status: nextApprovalStatus,
      date: selectedDate,
      title: title.isEmpty
          ? (vendor.isNotEmpty ? vendor : selectedCategory)
          : title,
      amount: amount,
      category: selectedCategory,
      vendor: vendor,
      invoiceNumber: invoiceNumber,
      taxRate: selectedTaxRate,
      taxAmount: taxAmount,
      isReimbursable: isReimb,
      settlementStatus: nextStatus,
      settlementMethod: widget.initialRecord?.settlementMethod,
      settlementDate: widget.initialRecord?.settlementDate,
      linkedSalaryId: widget.initialRecord?.linkedSalaryId,
      fixedCostMasterId: widget.initialRecord?.fixedCostMasterId,
      storageType: selectedStorageType,
      ocrStatus: OcrStatus.none,
      ocrErrorMessage: null,
      receiptIds: receiptIdList,
      receiptBase64: receiptBase64Data,
      auditLogs: auditLogs,
      memo: memoController.text.trim().isEmpty
          ? null
          : memoController.text.trim(),
    );
    final notifier = ref.read(expenseProvider.notifier);
    if (isFirstApproval && notifier.isDuplicate(record)) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: palette.card,
          title: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: palette.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '重複登録の可能性',
                  style: typo.titleMedium.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Text(
            '同一日付・同一金額・同一支払先の経費がすでに存在します。二重保存しますか？',
            style: typo.bodySmall.copyWith(color: palette.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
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
              onPressed: () {
                Navigator.pop(ctx);
                performSave(record, palette, keepForNext: keepForNext);
              },
              child: Text(
                '保存する',
                style: typo.bodySmall.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
      return;
    }
    performSave(record, palette, keepForNext: keepForNext);
  }

  void performSave(
    ExpenseRecord record,
    AppThemePalette palette, {
    required bool keepForNext,
  }) {
    ref.read(expenseProvider.notifier).saveExpense(record);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '経費明細を確定保存しました (¥${record.amount.toStringAsFixed(0)})',
          style: const TextStyle(fontFamily: 'Monospace'),
        ),
        backgroundColor: palette.success,
        duration: const Duration(seconds: 2),
      ),
    );
    if (keepForNext) {
      setState(() {
        receiptBase64Data = null;
        receiptIdList = [];
        localOcrErrorMessage = null;
        isContinuousEntryMode = true;
      });
    } else {
      Navigator.pop(context);
    }
  }

  // ==========================================
  // FILE: lib/features/expense/expense_edit_sheet.dart (5/11)
  // ==========================================
  Future<void> confirmDelete(BuildContext context, ExpenseRecord rec) async {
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

  Future<void> _handleApproveFromSheet(
    ExpenseRecord rec,
    AppThemePalette palette,
  ) async {
    final appSettings = ref.read(settingsProvider);
    await ref
        .read(expenseProvider.notifier)
        .approveExpense(expenseId: rec.id, operatorUserId: appSettings.userId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('立替経費を承認しました'),
        backgroundColor: palette.success,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _handleRejectFromSheet(
    ExpenseRecord rec,
    AppThemePalette palette,
    SohoTypography typo,
  ) async {
    final appSettings = ref.read(settingsProvider);
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text('立替経費の差し戻し', style: typo.titleMedium),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '差し戻し理由',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.critical,
              foregroundColor: palette.onPrimary,
            ),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('差し戻す'),
          ),
        ],
      ),
    );
    if (ok == true && reasonCtrl.text.trim().isNotEmpty) {
      await ref
          .read(expenseProvider.notifier)
          .rejectExpense(
            expenseId: rec.id,
            operatorUserId: appSettings.userId,
            reason: reasonCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('立替経費を差し戻しました'),
            backgroundColor: palette.warning,
          ),
        );
        Navigator.pop(context);
      }
    }
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.initialRecord != null) {
      ref.listen<Map<String, ExpenseRecord>>(expenseProvider, (prev, next) {
        final prevRec = prev?[widget.initialRecord!.id];
        final nextRec = next[widget.initialRecord!.id];
        if (prevRec?.ocrStatus == OcrStatus.analyzing &&
            nextRec != null &&
            nextRec.ocrStatus != OcrStatus.analyzing) {
          setState(() {
            selectedDate = nextRec.date;
            vendorController.text = nextRec.vendor;
            titleController.text = nextRec.title;
            amountController.text = nextRec.amount > 0
                ? nextRec.amount.toStringAsFixed(0)
                : '';
            selectedTaxRate = nextRec.taxRate;
            taxAmountController.text = nextRec.taxAmount.toStringAsFixed(0);
            invoiceController.text = nextRec.invoiceNumber;
            selectedCategory = nextRec.category;
          });
        }
      });
    }

    // ==========================================
    // FILE: lib/features/expense/expense_edit_sheet.dart (6/11)
    // ==========================================
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final isValidInvoice = validateInvoiceNumber(invoiceController.text);
    final isEditing = widget.initialRecord != null;
    final isDraftRecord =
        isEditing && widget.initialRecord!.status == ApprovalStatus.draft;
    final isClosedYear = ref.watchIsDateClosed(selectedDate);

    final isSettlementLocked =
        isEditing &&
        widget.initialRecord!.isReimbursable &&
        widget.initialRecord!.settlementStatus != SettlementStatus.unsettled;
    final isReadOnly =
        widget.forceReadOnly || isClosedYear || isSettlementLocked;

    final canApproveInSheet =
        !isClosedYear &&
        widget.forceReadOnly &&
        isEditing &&
        appSettings.canApproveAndManagePayroll &&
        widget.initialRecord!.status == ApprovalStatus.pending;

    final applicantName = isEditing
        ? TenantMember.resolveDisplayName(
            appSettings.members,
            widget.initialRecord!.userId,
          )
        : '';

    final availableCategories = expenseSettings.categories
        .where((c) => !expenseSettings.hiddenCategoryIds.contains(c))
        .toList();
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.transparent,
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
                  SohoSheetHeader(
                    palette: palette,
                    typo: typo,
                    icon: ModuleType.expense.icon,
                    title: widget.forceReadOnly
                        ? '経費申請の確認（$applicantName）'
                        : (isDraftRecord
                              ? 'OCR仮登録の確認・確定'
                              : (isEditing ? '経費明細の編集' : '経費クイック登録')),
                    actions: [
                      if (isEditing && !isReadOnly)
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: palette.critical,
                          ),
                          tooltip: '論理削除',
                          onPressed: () =>
                              confirmDelete(context, widget.initialRecord!),
                        ),
                    ],
                  ),

                  if (isClosedYear) ...[
                    SohoLockBanner(
                      palette: palette,
                      message: '年度末繰越済みの過年度日付のため、編集・登録・削除はできません。',
                    ),
                    const SizedBox(height: 12),
                  ] else if (widget.forceReadOnly) ...[
                    SohoLockBanner(
                      palette: palette,
                      message:
                          'チーム集計モードから表示中のため閲覧専用です。内容を確認のうえ承認または差し戻しを行ってください。',
                    ),
                    const SizedBox(height: 12),
                  ] else if (isSettlementLocked) ...[
                    SohoLockBanner(
                      palette: palette,
                      message:
                          '「${widget.initialRecord!.settlementStatus.label}」状態のため編集・削除はロックされています。',
                    ),
                    const SizedBox(height: 12),
                  ],

                  // ==========================================
                  // FILE: lib/features/expense/expense_edit_sheet.dart (7/11)
                  // ==========================================
                  // 0. 証憑プレビュー ＆ 個別OCR読取・再読取
                  if ((widget.initialRecord != null &&
                          widget.initialRecord!.hasReceipt) ||
                      receiptIdList.isNotEmpty ||
                      (receiptBase64Data != null &&
                          receiptBase64Data!.trim().isNotEmpty)) ...[
                    Builder(
                      builder: (BuildContext context) {
                        final ExpenseRecord previewRecord =
                            widget.initialRecord != null
                            ? (ref.watch(
                                    expenseProvider,
                                  )[widget.initialRecord!.id] ??
                                  widget.initialRecord!)
                            : ExpenseRecord(
                                id: 'temp-preview',
                                tenantId: appSettings.tenantId,
                                userId: appSettings.userId,
                                date: selectedDate,
                                title: '',
                                amount: 0,
                                category: selectedCategory,
                                vendor: '',
                                storageType: selectedStorageType,
                                receiptIds: receiptIdList,
                                receiptBase64: receiptBase64Data,
                              );
                        final isAnalyzing = widget.initialRecord != null
                            ? previewRecord.ocrStatus == OcrStatus.analyzing
                            : isRunningLocalOcr;
                        final displayError = widget.initialRecord != null
                            ? previewRecord.ocrErrorMessage
                            : localOcrErrorMessage;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ExpenseReceiptPreviewBox(
                              record: previewRecord,
                              palette: palette,
                              height: 180,
                              headerTrailing: isReadOnly
                                  ? null
                                  : OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: palette.primary,
                                        side: BorderSide(
                                          color: palette.primary,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: isAnalyzing
                                          ? null
                                          : () async {
                                              if (widget.initialRecord ==
                                                  null) {
                                                await runLocalOcrOnAttachedFile();
                                                return;
                                              }
                                              final res = await ref
                                                  .read(
                                                    receiptOcrQueueProvider
                                                        .notifier,
                                                  )
                                                  .retryOcr(
                                                    targetRecordIds: [
                                                      previewRecord.id,
                                                    ],
                                                  );
                                              if (!context.mounted) return;
                                              if (res == -1) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                      SnackBar(
                                                        content: const Text(
                                                          'Gemini APIキーが未設定です。設定画面で登録してください。',
                                                        ),
                                                        backgroundColor:
                                                            palette.critical,
                                                      ),
                                                    );
                                              }
                                            },
                                      icon: isAnalyzing
                                          ? SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: palette.primary,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.refresh_rounded,
                                              size: 14,
                                            ),
                                      label: Text(
                                        isAnalyzing
                                            ? '解析中...'
                                            : (widget.initialRecord == null
                                                  ? 'OCR読取'
                                                  : 'OCR再読取'),
                                        style: typo.caption.copyWith(
                                          color: palette.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                            ),

                            // ==========================================
                            // FILE: lib/features/expense/expense_edit_sheet.dart (8/11)
                            // ==========================================
                            if (isAnalyzing) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.primary.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: palette.primary.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: palette.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'AIがレシートの内容を読み取っています...（数秒で自動入力されます）',
                                        style: typo.caption.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (displayError != null &&
                                displayError.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: palette.critical.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: palette.critical.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      color: palette.critical,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        displayError,
                                        style: typo.caption.copyWith(
                                          color: palette.critical,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                    ),
                  ],
                  // 1. easy_date_timeline 風 日付選択ヘッダーバー
                  buildEasyDateTimelineBar(
                    palette,
                    typo,
                    isReadOnly: isReadOnly,
                  ),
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
                              style: typo.caption.copyWith(
                                color: palette.textSecondary,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.border),
                                color: palette.background,
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton(
                                  value: selectedCategory.isNotEmpty
                                      ? selectedCategory
                                      : (availableCategories.isNotEmpty
                                            ? availableCategories.first
                                            : '雑費'),
                                  isExpanded: true,
                                  dropdownColor: palette.card,
                                  style: typo.bodyMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  items:
                                      {
                                        ...availableCategories,
                                        if (selectedCategory.isNotEmpty)
                                          selectedCategory,
                                      }.map((String cat) {
                                        return DropdownMenuItem(
                                          value: cat,
                                          child: Text(cat),
                                        );
                                      }).toList(),
                                  onChanged: isReadOnly
                                      ? null
                                      : (String? val) {
                                          if (val != null &&
                                              val != selectedCategory) {
                                            setState(() {
                                              if (!isEditing &&
                                                  isContinuousEntryMode) {
                                                resetFieldsForCategorySwitch(
                                                  val,
                                                );
                                              } else {
                                                selectedCategory = val;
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

                      // ==========================================
                      // FILE: lib/features/expense/expense_edit_sheet.dart (9/11)
                      // ==========================================
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '電帳法 保存区分:',
                              style: typo.caption.copyWith(
                                color: palette.textSecondary,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton(
                                segments: [
                                  ButtonSegment(
                                    value: ExpenseStorageType.scanner,
                                    label: Text('撮影/紙', style: typo.caption),
                                  ),
                                  ButtonSegment(
                                    value: ExpenseStorageType.electronic,
                                    label: Text('電子データ', style: typo.caption),
                                  ),
                                ],
                                selected: {selectedStorageType},
                                onSelectionChanged: isReadOnly
                                    ? null
                                    : (Set setVal) {
                                        setState(
                                          () => selectedStorageType =
                                              setVal.first,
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
                          controller: vendorController,
                          enabled: !isReadOnly,
                          style: typo.bodyMedium,
                          decoration: InputDecoration(
                            labelText: '支払先 (店舗・取引先)',
                            labelStyle: typo.bodySmall.copyWith(
                              color: palette.textSecondary,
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
                          controller: titleController,
                          enabled: !isReadOnly,
                          style: typo.bodyMedium,
                          decoration: InputDecoration(
                            labelText: '件名・摘要 (任意)',
                            labelStyle: typo.bodySmall.copyWith(
                              color: palette.textSecondary,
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
                                controller: amountController,
                                enabled: !isReadOnly,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                style: typo.headlineLarge.copyWith(
                                  fontFamily: 'Monospace',
                                  fontWeight: FontWeight.bold,
                                  color: palette.primary,
                                ),
                                decoration: InputDecoration(
                                  labelText: '税込金額 (円)',
                                  prefixText: '¥ ',
                                  labelStyle: typo.bodySmall.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                  isDense: true,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onChanged: (String val) =>
                                    setState(recalculateTax),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 5,
                              child: SegmentedButton<double>(
                                segments: [
                                  ButtonSegment(
                                    value: 0.10,
                                    label: Text(
                                      '10%',
                                      style: typo.caption.copyWith(
                                        fontFamily: 'Monospace',
                                      ),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: 0.08,
                                    label: Text(
                                      '8%',
                                      style: typo.caption.copyWith(
                                        fontFamily: 'Monospace',
                                      ),
                                    ),
                                  ),
                                ],
                                selected: {selectedTaxRate},
                                onSelectionChanged: isReadOnly
                                    ? null
                                    : (Set<double> setVal) {
                                        setState(() {
                                          selectedTaxRate = setVal.first;
                                          recalculateTax();
                                        });
                                      },
                              ),
                            ),
                          ],
                        ),

                        // ==========================================
                        // FILE: lib/features/expense/expense_edit_sheet.dart (10/11)
                        // ==========================================
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'うち消費税額 (自動計算):',
                              style: typo.caption.copyWith(
                                color: palette.textSecondary,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            SizedBox(
                              width: 100,
                              child: TextField(
                                controller: taxAmountController,
                                enabled: !isReadOnly,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                style: typo.bodySmall.copyWith(
                                  fontFamily: 'Monospace',
                                ),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  prefixText: '¥ ',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                ),
                                onChanged: (String val) =>
                                    isCustomTaxAmount = true,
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
                    controller: invoiceController,
                    enabled: !isReadOnly,
                    style: typo.bodyMedium.copyWith(fontFamily: 'Monospace'),
                    decoration: InputDecoration(
                      labelText: 'インボイス登録番号 (T+13桁 / 空欄可)',
                      hintText: 'T1234567890123',
                      labelStyle: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                      ),
                      isDense: true,
                      errorText: isValidInvoice
                          ? null
                          : 'T+13桁の半角数字形式で入力してください',
                      errorStyle: typo.caption.copyWith(color: palette.primary),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isValidInvoice
                              ? palette.border
                              : palette.primary,
                        ),
                      ),
                    ),
                    onChanged: (String val) => setState(() {}),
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
                        color: palette.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: palette.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '個人立替経費（給与等で精算する）',
                                  style: typo.bodyMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'ON：個人の財布・個人カードで立替払い（後日精算）\nOFF：法人カード・会社口座で直接決済',
                                  style: typo.caption.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          CupertinoSwitch(
                            value: isReimbursableFlag,
                            activeTrackColor: palette.primary,
                            onChanged: isReadOnly
                                ? null
                                : (bool val) =>
                                      setState(() => isReimbursableFlag = val),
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
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '※家事按分が必要な経費は、事業割合を計算した後の金額を入力してください',
                              style: typo.caption.copyWith(
                                color: palette.textSecondary,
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
                          controller: memoController,
                          enabled: !isReadOnly,
                          style: typo.bodySmall,
                          decoration: InputDecoration(
                            labelText: 'メモ・補足 (任意)',
                            labelStyle: typo.caption.copyWith(
                              color: palette.textSecondary,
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
                            color:
                                (receiptBase64Data != null ||
                                    receiptIdList.isNotEmpty)
                                ? palette.success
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
                            : () => showReceiptAttachmentDialog(
                                context,
                                palette,
                                typo,
                              ),
                        icon: Icon(
                          (receiptBase64Data != null ||
                                  receiptIdList.isNotEmpty)
                              ? Icons.check_circle_rounded
                              : Icons.camera_alt_rounded,
                          size: 18,
                          color:
                              (receiptBase64Data != null ||
                                  receiptIdList.isNotEmpty)
                              ? palette.success
                              : palette.primary,
                        ),
                        label: Text(
                          (receiptBase64Data != null ||
                                  receiptIdList.isNotEmpty)
                              ? '領収書添付済'
                              : '領収書添付',
                          style: typo.caption.copyWith(
                            color:
                                (receiptBase64Data != null ||
                                    receiptIdList.isNotEmpty)
                                ? palette.success
                                : palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // ==========================================
                  // FILE: lib/features/expense/expense_edit_sheet.dart (11/11)
                  // ==========================================
                  // アクションボタン
                  if (canApproveInSheet)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.critical,
                              side: BorderSide(color: palette.critical),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () => _handleRejectFromSheet(
                              widget.initialRecord!,
                              palette,
                              typo,
                            ),
                            icon: const Icon(Icons.undo_rounded, size: 18),
                            label: Text(
                              '差し戻し',
                              style: typo.bodyMedium.copyWith(
                                color: palette.critical,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: palette.success,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () => _handleApproveFromSheet(
                              widget.initialRecord!,
                              palette,
                            ),
                            icon: const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                            ),
                            label: Text(
                              '承認する',
                              style: typo.bodyMedium.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (isReadOnly)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          widget.forceReadOnly ? '閉じる' : '閉じる（ロック中）',
                          style: typo.bodySmall,
                        ),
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
                                    : palette.primary,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: isEditing
                                ? null
                                : () => saveRecord(
                                    palette,
                                    typo,
                                    keepForNext: true,
                                  ),
                            child: Text(
                              '保存して次を入力',
                              style: typo.bodyMedium.copyWith(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                color: isEditing
                                    ? palette.textSecondary.withValues(
                                        alpha: 0.5,
                                      )
                                    : palette.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: palette.primary,
                              foregroundColor: palette.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () =>
                                saveRecord(palette, typo, keepForNext: false),
                            child: Text(
                              isDraftRecord
                                  ? '本登録して確定'
                                  : (isEditing ? '変更内容を更新' : '保存して閉じる'),
                              style: typo.bodyMedium.copyWith(
                                color: palette.onPrimary,
                                fontFamily: 'Monospace',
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

  /// easy_date_timeline 風 日付選択タイムラインヘッダーバー
  Widget buildEasyDateTimelineBar(
    AppThemePalette palette,
    SohoTypography typo, {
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
                '発生日: ${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(selectedDate)}',
                style: typo.bodyMedium.copyWith(
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                children: [
                  buildQuickJumpChip(
                    '今日',
                    today,
                    palette,
                    typo,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 4),
                  buildQuickJumpChip(
                    '昨日',
                    yesterday,
                    palette,
                    typo,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 4),
                  buildQuickJumpChip(
                    '先月末',
                    lastMonthEnd,
                    palette,
                    typo,
                    isReadOnly: isReadOnly,
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: isReadOnly
                        ? null
                        : () => openCupertinoDatePicker(context, palette, typo),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: palette.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        size: 16,
                        color: palette.primary,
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
              itemBuilder: (BuildContext context, int index) {
                final day = selectedDate.add(Duration(days: index - 3));
                final isSelected =
                    day.year == selectedDate.year &&
                    day.month == selectedDate.month &&
                    day.day == selectedDate.day;
                return GestureDetector(
                  onTap: isReadOnly
                      ? null
                      : () => setState(() => selectedDate = day),
                  child: Container(
                    width: 44,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? palette.primary : palette.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? palette.primary : palette.border,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          DateFormat('E', 'ja_JP').format(day),
                          style: typo.caption.copyWith(
                            color: isSelected
                                ? palette.onPrimary
                                : palette.textSecondary,
                          ),
                        ),
                        Text(
                          '${day.day}',
                          style: typo.bodyMedium.copyWith(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? palette.onPrimary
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

  Widget buildQuickJumpChip(
    String label,
    DateTime targetDate,
    AppThemePalette palette,
    SohoTypography typo, {
    bool isReadOnly = false,
  }) {
    final isSelected =
        selectedDate.year == targetDate.year &&
        selectedDate.month == targetDate.month &&
        selectedDate.day == targetDate.day;
    return InkWell(
      onTap: isReadOnly
          ? null
          : () => setState(() => selectedDate = targetDate),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? palette.primary : palette.background,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? palette.primary : palette.border,
          ),
        ),
        child: Text(
          label,
          style: typo.caption.copyWith(
            fontWeight: FontWeight.bold,
            color: isSelected ? palette.onPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  void openCupertinoDatePicker(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    showCupertinoModalPopup(
      context: context,
      builder: (BuildContext popupCtx) => Container(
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
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: Text(
                      '完了',
                      style: typo.bodyMedium.copyWith(color: palette.primary),
                    ),
                    onPressed: () => Navigator.pop(popupCtx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: selectedDate,
                onDateTimeChanged: (DateTime dt) =>
                    setState(() => selectedDate = dt),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void showReceiptAttachmentDialog(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text('電帳法 証憑添付 (画像/PDF)', style: typo.titleMedium),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (receiptBase64Data != null) ...[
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
                    base64Decode(receiptBase64Data!),
                    fit: BoxFit.contain,
                    errorBuilder:
                        (
                          BuildContext errCtx,
                          Object error,
                          StackTrace? stack,
                        ) => Center(
                          child: Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 40,
                            color: palette.primary,
                          ),
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ] else if (receiptIdList.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: palette.success.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: palette.success,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '添付済みファイル: ${receiptIdList.first}',
                        style: typo.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
                  withData: true,
                );
                if (result == null || result.files.isEmpty) return;
                final picked = result.files.first;
                Uint8List? fileBytes = picked.bytes;
                if (fileBytes == null && picked.path != null) {
                  fileBytes = await File(picked.path!).readAsBytes();
                }
                if (fileBytes == null || fileBytes.isEmpty) return;
                final appSettings = ref.read(settingsProvider);
                final receiptRepo = ref.read(receiptStorageRepositoryProvider);
                final blobId = RecordHelper.generateRecordId('rcpt');
                final dotIdx = picked.name.lastIndexOf('.');
                final ext = (dotIdx != -1 && dotIdx < picked.name.length - 1)
                    ? picked.name.substring(dotIdx + 1).toLowerCase()
                    : '';
                final storedBlobId = ext.isNotEmpty ? '$blobId.$ext' : blobId;
                await receiptRepo.saveBinary(
                  tenantId: appSettings.tenantId,
                  blobId: storedBlobId,
                  bytes: fileBytes,
                );
                final detectedType = ExpenseStorageType.detectFromFile(
                  fileName: picked.name,
                );
                if (!mounted) return;
                setState(() {
                  receiptBase64Data = null;
                  receiptIdList = [storedBlobId];
                  selectedStorageType = detectedType;
                });
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
                await runLocalOcrOnAttachedFile();
              },
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                'ファイルを選択して添付 (画像/PDF)',
                style: typo.bodySmall.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (receiptBase64Data != null || receiptIdList.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  receiptBase64Data = null;
                  receiptIdList = [];
                  localOcrErrorMessage = null;
                });
                Navigator.pop(ctx);
              },
              child: Text(
                '添付を解除',
                style: typo.bodySmall.copyWith(color: palette.critical),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              '閉じる',
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
