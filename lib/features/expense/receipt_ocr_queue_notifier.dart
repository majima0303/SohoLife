import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/base_record.dart';
import '../../core/utils/record_helper.dart';
import '../../core/vault/local_device_settings_storage.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'gemini_receipt_ocr_engine.dart';

/// 📎 一括取り込み対象ファイルモデル
class ImportedReceiptFile {
  final String fileName;
  final Uint8List bytes;
  final String? mimeType;
  final bool isFromCamera;

  const ImportedReceiptFile({
    required this.fileName,
    required this.bytes,
    this.mimeType,
    this.isFromCamera = false,
  });

  /// 電帳法保存区分を自動判定
  ExpenseStorageType get detectedStorageType =>
      ExpenseStorageType.detectFromFile(
        fileName: fileName,
        mimeType: mimeType,
        isFromCamera: isFromCamera,
      );
}

/// 🤖 直列バックグラウンドOCR解析キュー ＆ リトライ管理 Notifier
class ReceiptOcrQueueNotifier extends StateNotifier<bool> {
  final Ref _ref;
  final Queue<String> _queue = Queue<String>();
  bool _isProcessing = false;

  /// state = true の間はバックグラウンドOCR処理中
  ReceiptOcrQueueNotifier(this._ref) : super(false);

  /// 1. 複数ファイル一括仮登録 ＆ OCRキュー投入
  /// - バイナリは ReceiptStorageRepository へ分離保存
  /// - 拡張子/カメラ経路から電帳法保存区分（scanner / electronic）を自動判定
  /// - APIキー設定済時は即座に解析キューへ投入、未設定時は unprocessed（未読取）で待機
  Future<List<ExpenseRecord>> enqueueBatchImport(
    List<ImportedReceiptFile> files,
  ) async {
    if (files.isEmpty) return [];

    final appSettings = _ref.read(settingsProvider);
    final expenseSettings = _ref.read(expenseSettingsProvider);
    final receiptRepo = _ref.read(receiptStorageRepositoryProvider);
    final expenseNotifier = _ref.read(expenseProvider.notifier);
    final apiKey = _ref.read(geminiApiKeyProvider).trim();

    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final hasApiKey = apiKey.isNotEmpty;
    final today = DateTime.now();
    final dateStr = DateFormat('yyyyMMdd').format(today);
    final codeHead = '${expenseSettings.autoPrefix}$dateStr-';

    final List<ExpenseRecord> createdRecords = [];

    for (final file in files) {
      if (file.bytes.isEmpty) continue;

      final recordId = RecordHelper.generateRecordId('exp');
      final blobId = RecordHelper.generateRecordId('rcpt');

      // バイナリ分離保存（原ファイル名を拡張子付きで保持するため blobId に拡張子を付与）
      final ext = _extractExtension(file.fileName);
      final storedBlobId = ext.isNotEmpty ? '$blobId.$ext' : blobId;

      await receiptRepo.saveBinary(
        tenantId: appSettings.tenantId,
        blobId: storedBlobId,
        bytes: file.bytes,
      );

      final existingCodes = _ref
          .read(expenseProvider)
          .values
          .map((e) => e.displayCode);
      final nextSeq = RecordHelper.getNextSequenceNumber(
        existingDisplayCodes: existingCodes,
        codeHead: codeHead,
      );
      final displayCode = RecordHelper.generateDailyDisplayCode(
        prefix: expenseSettings.autoPrefix,
        date: today,
        sequenceNumber: nextSeq,
      );

      final storageType = file.detectedStorageType;

      final draftRecord = ExpenseRecord(
        id: recordId,
        displayCode: displayCode,
        tenantId: appSettings.tenantId,
        userId: appSettings.userId,
        status: ApprovalStatus.draft, // 仮登録（集計・会計仕訳・精算から除外）
        createdBy: appSettings.userId,
        updatedBy: appSettings.userId,
        date: today,
        title: file.fileName,
        amount: 0.0,
        category: '雑費',
        vendor: '',
        isReimbursable: isCorporate, // 1人法人は立替ON、個人事業主はOFFを初期セット
        settlementStatus: SettlementStatus.unsettled,
        storageType: storageType,
        ocrStatus: hasApiKey ? OcrStatus.analyzing : OcrStatus.unprocessed,
        ocrErrorMessage: hasApiKey
            ? null
            : 'Gemini APIキーが未設定のため未読取です。設定画面で登録後、OCRリトライを実行してください。',
        receiptIds: [storedBlobId],
      );

      await expenseNotifier.saveDraftExpense(draftRecord);
      createdRecords.add(draftRecord);

      if (hasApiKey) {
        _enqueueId(recordId);
      }
    }

    if (hasApiKey && _queue.isNotEmpty) {
      unawaited(_processQueue());
    }

    return createdRecords;
  }

  /// 2. アプリ起動・フォアグラウンド復帰・オンライン復帰時の未完了キュー自動再開
  Future<void> resumePendingQueue() async {
    final apiKey = _ref.read(geminiApiKeyProvider).trim();
    if (apiKey.isEmpty) return;

    final expensesMap = _ref.read(expenseProvider);
    final pendingIds = <String>[];

    for (final rec in expensesMap.values) {
      if (rec.isDeleted || rec.status != ApprovalStatus.draft) continue;
      if (!rec.hasReceipt) continue;

      // 中断された解析中レコード、またはオフライン待機中(unprocessed)レコードを再開
      if (rec.ocrStatus == OcrStatus.analyzing ||
          rec.ocrStatus == OcrStatus.unprocessed) {
        pendingIds.add(rec.id);
      }
    }

    if (pendingIds.isEmpty) return;

    for (final id in pendingIds) {
      final current = _ref.read(expenseProvider)[id];
      if (current != null && current.ocrStatus != OcrStatus.analyzing) {
        await _ref
            .read(expenseProvider.notifier)
            .saveDraftExpense(
              current.copyWith(
                ocrStatus: OcrStatus.analyzing,
                clearOcrErrorMessage: true,
              ),
            );
      }
      _enqueueId(id);
    }

    unawaited(_processQueue());
  }

  /// 3. OCRリトライ実行（一括リトライ ／ 個別リトライ共通）
  /// - targetRecordIds が null の場合は unprocessed / error の全仮登録明細を対象
  /// - 戻り値: リトライキューへ投入した件数（APIキー未設定時は -1）
  Future<int> retryOcr({List<String>? targetRecordIds}) async {
    final apiKey = _ref.read(geminiApiKeyProvider).trim();
    if (apiKey.isEmpty) {
      return -1;
    }

    final expensesMap = _ref.read(expenseProvider);
    final targets = expensesMap.values.where((e) {
      if (e.isDeleted || e.status != ApprovalStatus.draft) return false;
      if (!e.hasReceipt) return false;
      if (targetRecordIds != null) {
        return targetRecordIds.contains(e.id);
      }
      return e.ocrStatus.isRetryable;
    }).toList();

    if (targets.isEmpty) return 0;

    for (final rec in targets) {
      await _ref
          .read(expenseProvider.notifier)
          .saveDraftExpense(
            rec.copyWith(
              ocrStatus: OcrStatus.analyzing,
              clearOcrErrorMessage: true,
            ),
          );
      _enqueueId(rec.id);
    }

    unawaited(_processQueue());
    return targets.length;
  }

  void _enqueueId(String recordId) {
    if (!_queue.contains(recordId)) {
      _queue.addLast(recordId);
    }
  }

  /// 直列キュー実行ループ（レート制限 429 回避のため1件ずつ順次処理）
  Future<void> _processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;
    state = true;

    try {
      while (_queue.isNotEmpty) {
        final recordId = _queue.removeFirst();
        await _analyzeSingleRecord(recordId);

        // 連続リクエスト時のバースト抑制
        if (_queue.isNotEmpty) {
          await Future.delayed(const Duration(milliseconds: 600));
        }
      }
    } finally {
      _isProcessing = false;
      state = false;
    }
  }

  Future<void> _analyzeSingleRecord(String recordId) async {
    final current = _ref.read(expenseProvider)[recordId];
    if (current == null ||
        current.isDeleted ||
        current.status != ApprovalStatus.draft) {
      return;
    }

    final apiKey = _ref.read(geminiApiKeyProvider).trim();
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    final expenseSettings = _ref.read(expenseSettingsProvider);
    final receiptRepo = _ref.read(receiptStorageRepositoryProvider);

    // 証憑バイナリの読み込み
    Uint8List? fileBytes;
    String fileName = 'receipt.jpg';

    if (current.receiptIds.isNotEmpty) {
      final blobId = current.receiptIds.first;
      fileName = blobId;
      fileBytes = await receiptRepo.loadBinary(
        tenantId: current.tenantId,
        blobId: blobId,
      );
    }

    if (fileBytes == null || fileBytes.isEmpty) {
      await _ref
          .read(expenseProvider.notifier)
          .saveDraftExpense(
            current.copyWith(
              ocrStatus: OcrStatus.error,
              ocrErrorMessage: '証憑ファイルが見つからないため読み取れませんでした。',
            ),
          );
      return;
    }

    final engine = GeminiReceiptOcrEngine(apiKey: apiKey);
    final result = await engine.analyzeReceipt(
      bytes: fileBytes,
      fileName: fileName,
      availableCategories: expenseSettings.categories,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );

    // 解析中にユーザーがすでに手動保存(approved)または削除した場合は上書きしない
    final latest = _ref.read(expenseProvider)[recordId];
    if (latest == null ||
        latest.isDeleted ||
        latest.status != ApprovalStatus.draft) {
      return;
    }

    // 過年度日付検知時はデッドロック防止のため date をアップロード当日のまま保持
    final nextDate =
        (result.extractedDate != null && !result.isClosedFiscalYearDate)
        ? result.extractedDate!
        : latest.date;

    final updated = latest.copyWith(
      date: nextDate,
      vendor: result.vendor.isNotEmpty ? result.vendor : latest.vendor,
      title: result.title.isNotEmpty ? result.title : latest.title,
      amount: result.amount > 0 ? result.amount : latest.amount,
      taxRate: result.taxRate,
      taxAmount: result.taxAmount,
      invoiceNumber: result.invoiceNumber.isNotEmpty
          ? result.invoiceNumber
          : latest.invoiceNumber,
      category: result.suggestedCategory.isNotEmpty
          ? result.suggestedCategory
          : latest.category,
      ocrStatus: result.status,
      ocrErrorMessage: result.errorMessage,
      clearOcrErrorMessage: result.errorMessage == null,
    );

    await _ref.read(expenseProvider.notifier).saveDraftExpense(updated);
  }

  String _extractExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == fileName.length - 1) return '';
    return fileName.substring(dotIndex + 1).toLowerCase();
  }
}

/// バックグラウンドOCRキュー Riverpod プロバイダ（state: 解析中フラグ）
final receiptOcrQueueProvider =
    StateNotifierProvider<ReceiptOcrQueueNotifier, bool>((ref) {
      return ReceiptOcrQueueNotifier(ref);
    });
