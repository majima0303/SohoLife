import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_repository.dart';
import 'services/sales_pdf_generator.dart';

/// 選択中の対象月 Provider（ホームカード月次集計用）
final selectedSalesMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

/// 運営形態に応じた有効決算月 Provider（設定画面の決算月と完全連動）
final effectiveFiscalEndMonthProvider = Provider<int>((ref) {
  return ref.watch(settingsProvider.select((s) => s.effectiveFiscalEndMonth));
});

/// 詳細画面：選択中の対象年度 Provider
final selectedSalesFiscalYearProvider = StateProvider<int>((ref) {
  final endMonth = ref.watch(effectiveFiscalEndMonthProvider);
  return FiscalYearHelper.getCurrentFiscalYear(
    now: DateTime.now(),
    fiscalEndMonth: endMonth,
  );
});

/// 詳細画面：期間指定バーの選択月インデックス範囲 (0〜11, 初期値: 0〜11 全月)
final selectedSalesMonthRangeProvider = StateProvider<({int start, int end})>((
  ref,
) {
  return (start: 0, end: 11);
});

/// 販売レコードリスト StateNotifier (spec_core-v5.md 過年度ロックガード準拠)
class SalesRecordListNotifier extends StateNotifier<List<SalesRecord>> {
  final SalesRepository _repository;
  final Ref _ref;

  SalesRecordListNotifier(this._repository, this._ref) : super([]) {
    loadRecords();
  }

  bool _isClosedDate(DateTime? targetDate) {
    if (targetDate == null) return false;
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  DateTime _resolveRecordBaseDate(SalesRecord r) {
    return r.invoiceDate ?? r.estimateDate ?? r.createdAt;
  }

  /// 共通設定（AppSettings）から最新の発行者情報スナップショットを生成
  IssuerSnapshot _buildCurrentIssuerSnapshot() {
    final appSettings = _ref.read(settingsProvider);
    return IssuerSnapshot(
      companyName: appSettings.companyName,
      postalCode: appSettings.postalCode,
      address: appSettings.address,
      phoneNumber: appSettings.phoneNumber,
      invoiceNumber: appSettings.invoiceNumber,
      bankAccountInfo: appSettings.bankAccountInfo,
      companySealId: appSettings.companySealId,
    );
  }

  Future<void> loadRecords() async {
    final list = await _repository.loadSalesRecords();
    state = list;
  }

  /// 販売レコードの追加・更新（過年度ロックガード ＆ 訂正理由 auditReason 対応）
  Future<void> saveRecord(SalesRecord record, {String? auditReason}) async {
    final baseDate = _resolveRecordBaseDate(record);
    if (_isClosedDate(baseDate)) return;

    final appSettings = _ref.read(settingsProvider);
    final isNew = !state.any((r) => r.id == record.id);
    SalesRecord recordToSave = record.copyWith(tenantId: appSettings.tenantId);

    if (!isNew) {
      final existing = state.firstWhere((r) => r.id == record.id);
      if (_isClosedDate(_resolveRecordBaseDate(existing))) return;
      final operatorId = appSettings.userId;
      if (existing.salesStatus.hasAccountingEntry) {
        final cleanSnapshot = existing.copyWith(auditLogs: const []).toJson();
        final auditLog = SalesAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: operatorId,
          action: 'update',
          snapshotBefore: cleanSnapshot,
          reason: (auditReason != null && auditReason.trim().isNotEmpty)
              ? auditReason.trim()
              : '請求書内容訂正（第${existing.auditLogs.length + 2}版）',
        );
        final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs)
          ..add(auditLog);
        recordToSave = recordToSave.copyWith(auditLogs: updatedAuditLogs);
      }
    }

    await _repository.saveSalesRecord(recordToSave);
    await loadRecords();

    // 保存したレコードが一覧に必ず表示されるよう対象年度・月範囲を自動調整
    final savedFiscalYear = FiscalYearHelper.getCurrentFiscalYear(
      now: baseDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
    );
    if (_ref.read(selectedSalesFiscalYearProvider) != savedFiscalYear) {
      _ref.read(selectedSalesFiscalYearProvider.notifier).state =
          savedFiscalYear;
    }
    final range = _ref.read(selectedSalesMonthRangeProvider);
    if (range.start != 0 || range.end != 11) {
      _ref.read(selectedSalesMonthRangeProvider.notifier).state = (
        start: 0,
        end: 11,
      );
    }
  }

  /// 見積から単月請求書の作成 (1:N 紐づけ)
  Future<SalesRecord> createInvoiceFromEstimate(SalesRecord estimate) async {
    final now = DateTime.now();
    final monthKey = DateFormat('yyyy-MM').format(now);
    final dateStr = DateFormat('yyyyMMdd').format(now);
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: state.map((r) => r.displayCode),
      codeHead: 'INV-$dateStr-',
    );
    final displayCode = RecordHelper.generateDailyDisplayCode(
      prefix: 'INV-',
      date: now,
      sequenceNumber: nextSeq,
    );
    final newId = RecordHelper.generateRecordId('sal');

    final invoiceRecord = SalesRecord(
      id: newId,
      displayCode: displayCode,
      tenantId: estimate.tenantId,
      userId: estimate.userId,
      clientId: estimate.clientId,
      clientSnapshot: estimate.clientSnapshot,
      title: estimate.title,
      items: estimate.items.map((i) => i.copyWith()).toList(),
      taxMode: estimate.taxMode,
      sourceEstimateId: estimate.id,
      sourceEstimateDisplayCode: estimate.displayCode,
      subtotalAmount: estimate.subtotalAmount,
      taxAmount: estimate.taxAmount,
      withholdingTaxAmount: estimate.withholdingTaxAmount,
      totalClaimAmount: estimate.totalClaimAmount,
      currency: estimate.currency,
      exchangeRate: estimate.exchangeRate,
      billingMonth: monthKey,
      contractStartDate: estimate.contractStartDate,
      contractEndDate: estimate.contractEndDate,
      estimateDate: estimate.estimateDate ?? estimate.createdAt,
      invoiceDate: null,
      salesStatus: SalesStatus.ordered,
      issuerSnapshot: _buildCurrentIssuerSnapshot(),
      memo: estimate.memo,
    );

    await _repository.saveSalesRecord(invoiceRecord);
    await loadRecords();
    return invoiceRecord;
  }

  /// 請求書レコードがカバーしている対象年月キー（'yyyy-MM'）を正規化して取得する
  String? resolveCoveredBillingMonthKey(SalesRecord inv) {
    // 1. 請求書に単月の契約開始日が設定されている場合はその年月を最優先
    if (inv.contractStartDate != null) {
      return DateFormat('yyyy-MM').format(inv.contractStartDate!);
    }
    // 2. billingMonth（'2026-10' や '2026/10' 等）が設定されている場合はハイフン区切りに正規化
    final rawBilling = inv.billingMonth.trim().replaceAll('/', '-');
    if (RegExp(r'^\d{4}-\d{2}$').hasMatch(rawBilling)) {
      return rawBilling;
    }
    // 3. いずれも未設定の場合のみ請求日・作成日から算出
    final fallbackDate = inv.invoiceDate ?? inv.createdAt;
    return DateFormat('yyyy-MM').format(fallbackDate);
  }

  /// 見積の契約期間内に未請求の月が残っているかを判定する（true = 作成可能 / false = 全期間請求済）
  bool canCreateInvoiceFromEstimate(SalesRecord estimate) {
    final childInvoices = state
        .where(
          (r) =>
              !r.isDeleted &&
              r.sourceEstimateId == estimate.id &&
              r.salesStatus != SalesStatus.cancelled,
        )
        .toList();

    if (estimate.contractStartDate != null &&
        estimate.contractEndDate != null) {
      final start = DateTime(
        estimate.contractStartDate!.year,
        estimate.contractStartDate!.month,
        1,
      );
      final end = DateTime(
        estimate.contractEndDate!.year,
        estimate.contractEndDate!.month,
        1,
      );
      if (end.isBefore(start)) return childInvoices.isEmpty;

      final requiredMonths = <String>{};
      var cursor = start;
      while (!cursor.isAfter(end)) {
        requiredMonths.add(DateFormat('yyyy-MM').format(cursor));
        cursor = DateTime(cursor.year, cursor.month + 1, 1);
      }

      for (final inv in childInvoices) {
        final key = resolveCoveredBillingMonthKey(inv);
        if (key != null) {
          requiredMonths.remove(key);
        }
      }

      return requiredMonths.isNotEmpty;
    }

    return childInvoices.isEmpty;
  }

  /// 見積から未請求の最初の月を自動特定するヘルパー
  DateTime _resolveNextUnbilledMonth(SalesRecord estimate) {
    final now = DateTime.now();
    if (estimate.contractStartDate == null ||
        estimate.contractEndDate == null) {
      return DateTime(now.year, now.month, 1);
    }

    final start = DateTime(
      estimate.contractStartDate!.year,
      estimate.contractStartDate!.month,
      1,
    );
    final end = DateTime(
      estimate.contractEndDate!.year,
      estimate.contractEndDate!.month,
      1,
    );
    if (end.isBefore(start)) return start;

    final billedMonths = <String>{};
    for (final inv in state) {
      if (!inv.isDeleted &&
          inv.sourceEstimateId == estimate.id &&
          inv.salesStatus != SalesStatus.cancelled) {
        final key = resolveCoveredBillingMonthKey(inv);
        if (key != null) {
          billedMonths.add(key);
        }
      }
    }

    var cursor = start;
    while (!cursor.isAfter(end)) {
      final key = DateFormat('yyyy-MM').format(cursor);
      if (!billedMonths.contains(key)) {
        return cursor;
      }
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }

    return start;
  }

  /// 見積から単月請求書の下書きオブジェクトを生成 (SalesQuickSheet 起動用：未請求の最初の月を自動セット)
  SalesRecord buildDraftInvoiceFromEstimate(SalesRecord estimate) {
    final now = DateTime.now();
    final targetMonth = _resolveNextUnbilledMonth(estimate);
    final monthKey = DateFormat('yyyy-MM').format(targetMonth);

    // 契約期間がある場合は該当月の初日〜末日を単月請求期間としてセット
    final DateTime? draftStart = estimate.contractStartDate != null
        ? DateTime(targetMonth.year, targetMonth.month, 1)
        : null;
    final DateTime? draftEnd = estimate.contractStartDate != null
        ? DateTime(targetMonth.year, targetMonth.month + 1, 0)
        : null;

    final dateStr = DateFormat('yyyyMMdd').format(now);
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: state.map((r) => r.displayCode),
      codeHead: 'INV-$dateStr-',
    );
    final displayCode = RecordHelper.generateDailyDisplayCode(
      prefix: 'INV-',
      date: now,
      sequenceNumber: nextSeq,
    );
    final newId = RecordHelper.generateRecordId('sal');

    return SalesRecord(
      id: newId,
      displayCode: displayCode,
      tenantId: estimate.tenantId,
      userId: estimate.userId,
      clientId: estimate.clientId,
      clientSnapshot: estimate.clientSnapshot,
      title: estimate.title,
      items: estimate.items.map((i) => i.copyWith()).toList(),
      taxMode: estimate.taxMode,
      sourceEstimateId: estimate.id,
      sourceEstimateDisplayCode: estimate.displayCode,
      subtotalAmount: estimate.subtotalAmount,
      taxAmount: estimate.taxAmount,
      withholdingTaxAmount: estimate.withholdingTaxAmount,
      totalClaimAmount: estimate.totalClaimAmount,
      currency: estimate.currency,
      exchangeRate: estimate.exchangeRate,
      billingMonth: monthKey,
      contractStartDate: draftStart,
      contractEndDate: draftEnd,
      estimateDate: estimate.estimateDate ?? estimate.createdAt,
      invoiceDate: null,
      salesStatus: SalesStatus.ordered,
      issuerSnapshot: _buildCurrentIssuerSnapshot(),
      memo: estimate.memo,
    );
  }

  /// レコード複製 (コピー)
  Future<SalesRecord> duplicateRecord(
    SalesRecord source, {
    required bool isEstimateCopy,
  }) async {
    final now = DateTime.now();
    final monthKey = DateFormat('yyyy-MM').format(now);
    final prefix = isEstimateCopy ? 'EST-' : 'INV-';
    final dateStr = DateFormat('yyyyMMdd').format(now);
    final nextSeq = RecordHelper.getNextSequenceNumber(
      existingDisplayCodes: state.map((r) => r.displayCode),
      codeHead: '$prefix$dateStr-',
    );
    final displayCode = RecordHelper.generateDailyDisplayCode(
      prefix: prefix,
      date: now,
      sequenceNumber: nextSeq,
    );
    final newId = RecordHelper.generateRecordId('sal');

    DateTime? nextContractStart;
    DateTime? nextContractEnd;
    if (source.contractStartDate != null) {
      final curStart = source.contractStartDate!;
      nextContractStart = DateTime(curStart.year, curStart.month + 1, 1);
      nextContractEnd = DateTime(curStart.year, curStart.month + 2, 0);
    }

    final newRecord = SalesRecord(
      id: newId,
      displayCode: displayCode,
      tenantId: source.tenantId,
      userId: source.userId,
      clientId: source.clientId,
      clientSnapshot: source.clientSnapshot,
      title: source.title,
      items: source.items.map((i) => i.copyWith()).toList(),
      taxMode: source.taxMode,
      sourceEstimateId: isEstimateCopy ? null : source.sourceEstimateId,
      sourceEstimateDisplayCode: isEstimateCopy
          ? null
          : source.sourceEstimateDisplayCode,
      subtotalAmount: source.subtotalAmount,
      taxAmount: source.taxAmount,
      withholdingTaxAmount: source.withholdingTaxAmount,
      totalClaimAmount: source.totalClaimAmount,
      currency: source.currency,
      exchangeRate: source.exchangeRate,
      billingMonth: monthKey,
      contractStartDate: nextContractStart ?? source.contractStartDate,
      contractEndDate: nextContractEnd ?? source.contractEndDate,
      estimateDate: isEstimateCopy ? now : source.estimateDate,
      invoiceDate: isEstimateCopy ? null : source.invoiceDate,
      salesStatus: isEstimateCopy ? SalesStatus.estimated : SalesStatus.ordered,
      issuerSnapshot: _buildCurrentIssuerSnapshot(),
      memo: source.memo,
    );

    await _repository.saveSalesRecord(newRecord);
    await loadRecords();
    return newRecord;
  }

  /// 請求確定 (confirmBill) -> billed（共通設定 AppSettings の発行者スナップショットを焼付）
  Future<void> confirmBill(String id, DateTime targetInvoiceDate) async {
    if (_isClosedDate(targetInvoiceDate)) return;
    final record = state.firstWhere((r) => r.id == id);
    if (_isClosedDate(_resolveRecordBaseDate(record))) return;

    final monthKey = DateFormat('yyyy-MM').format(targetInvoiceDate);
    final rawDueDate = DateTime(
      targetInvoiceDate.year,
      targetInvoiceDate.month + 2,
      0,
    );
    final expectedPayDate = BusinessDayHelper.adjustForward(rawDueDate);
    final operatorId = _ref.read(settingsProvider).userId;
    final cleanSnap = record.copyWith(auditLogs: const []).toJson();
    final auditLog = SalesAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: DateTime.now(),
      operatorUserId: operatorId,
      action: 'confirmBill',
      snapshotBefore: cleanSnap,
      reason: '請求確定',
    );

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs)
      ..add(auditLog);

    final updated = record.copyWith(
      billingMonth: monthKey,
      invoiceDate: targetInvoiceDate,
      expectedPayDate: expectedPayDate,
      salesStatus: SalesStatus.billed,
      issuerSnapshot: _buildCurrentIssuerSnapshot(),
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await _repository.saveSalesRecord(updated);
    await loadRecords();
  }

  /// 入金登録・消込 (recordPayment)
  Future<void> recordPayment(
    String id,
    SalesPaymentEntry entry,
    bool markAsReceived,
  ) async {
    if (_isClosedDate(entry.paidDate)) return;
    final record = state.firstWhere((r) => r.id == id);
    if (_isClosedDate(_resolveRecordBaseDate(record))) return;

    final updatedHistory = List<SalesPaymentEntry>.from(record.paymentHistory)
      ..add(entry);

    final double newReceivedTotal =
        record.actualReceivedAmount + entry.receivedAmount;
    final double newTransferFeeTotal = record.transferFee + entry.transferFee;
    final SalesStatus newStatus = markAsReceived
        ? SalesStatus.received
        : SalesStatus.billed;
    final operatorId = _ref.read(settingsProvider).userId;
    final cleanSnap = record.copyWith(auditLogs: const []).toJson();
    final auditLog = SalesAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: DateTime.now(),
      operatorUserId: operatorId,
      action: markAsReceived ? 'statusChange' : 'paymentEntry',
      snapshotBefore: cleanSnap,
      reason: '着金消込処理 (${entry.receivedAmount.toInt()}円)',
    );

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs)
      ..add(auditLog);

    final updated = record.copyWith(
      paymentHistory: updatedHistory,
      actualReceivedAmount: newReceivedTotal,
      transferFee: newTransferFeeTotal,
      actualPayDate: markAsReceived ? entry.paidDate : record.actualPayDate,
      salesStatus: newStatus,
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await _repository.saveSalesRecord(updated);
    await loadRecords();
  }

  /// 売上取消・赤伝発行 (cancelSales)
  Future<void> cancelSales(
    String id,
    String reason,
    DateTime cancelledAt,
  ) async {
    if (_isClosedDate(cancelledAt)) return;
    final record = state.firstWhere((r) => r.id == id);
    if (_isClosedDate(_resolveRecordBaseDate(record))) return;
    final operatorId = _ref.read(settingsProvider).userId;
    final cleanSnap = record.copyWith(auditLogs: const []).toJson();
    final auditLog = SalesAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: DateTime.now(),
      operatorUserId: operatorId,
      action: 'cancel',
      snapshotBefore: cleanSnap,
      reason: reason,
    );

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs)
      ..add(auditLog);

    final updated = record.copyWith(
      salesStatus: SalesStatus.cancelled,
      cancelledAt: cancelledAt,
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await _repository.saveSalesRecord(updated);
    await loadRecords();
  }

  /// 貸倒処理 (markBadDebt)
  Future<void> markBadDebt(String id, String reason) async {
    final record = state.firstWhere((r) => r.id == id);
    if (_isClosedDate(_resolveRecordBaseDate(record))) return;
    final operatorId = _ref.read(settingsProvider).userId;
    final cleanSnap = record.copyWith(auditLogs: const []).toJson();
    final auditLog = SalesAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: DateTime.now(),
      operatorUserId: operatorId,
      action: 'badDebt',
      snapshotBefore: cleanSnap,
      reason: reason,
    );

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs)
      ..add(auditLog);

    final updated = record.copyWith(
      salesStatus: SalesStatus.badDebt,
      cancelledAt: DateTime.now(),
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await _repository.saveSalesRecord(updated);
    await loadRecords();
  }

  /// 論理削除 (deleteRecord)
  Future<void> deleteRecord(String id) async {
    final idx = state.indexWhere((r) => r.id == id);
    if (idx != -1 && _isClosedDate(_resolveRecordBaseDate(state[idx]))) return;
    await _repository.deleteSalesRecord(id);
    await loadRecords();
  }
}

/// 販売レコードリスト Provider
final salesRecordListProvider =
    StateNotifierProvider<SalesRecordListNotifier, List<SalesRecord>>((ref) {
      final repo = ref.watch(salesRepositoryProvider);
      return SalesRecordListNotifier(repo, ref);
    });

/// 指定期間 (start〜end) にレコードが該当するかを判定する共通関数
bool _matchesPeriodRange(SalesRecord r, DateTime start, DateTime end) {
  bool inRange(DateTime? dt) {
    if (dt == null) return false;
    return !dt.isBefore(start) && !dt.isAfter(end);
  }

  if (inRange(r.invoiceDate) ||
      inRange(r.estimateDate) ||
      inRange(r.expectedPayDate) ||
      inRange(r.actualPayDate)) {
    return true;
  }

  if (r.contractStartDate != null) {
    final cStart = r.contractStartDate!;
    final cEnd = r.contractEndDate ?? cStart;
    if (!cStart.isAfter(end) && !cEnd.isBefore(start)) {
      return true;
    }
  }

  if (r.billingMonth.length == 7) {
    final parsed = DateTime.tryParse('${r.billingMonth}-01');
    if (parsed != null) {
      final mStart = DateTime(parsed.year, parsed.month, 1);
      final mEnd = DateTime(parsed.year, parsed.month + 1, 0, 23, 59, 59);
      if (!mStart.isAfter(end) && !mEnd.isBefore(start)) {
        return true;
      }
    }
  }

  return false;
}

/// 詳細画面：当年度全体の販売レコード Provider（上の 2x2 KPI カード集計用）
final fiscalYearSalesProvider = Provider<List<SalesRecord>>((ref) {
  final all = ref.watch(salesRecordListProvider);
  final fiscalYear = ref.watch(selectedSalesFiscalYearProvider);
  final endMonth = ref.watch(effectiveFiscalEndMonthProvider);
  final bounds = FiscalYearHelper.getRangeBounds(
    fiscalYear: fiscalYear,
    fiscalEndMonth: endMonth,
    startIndex: 0,
    endIndex: 11,
  );

  return all
      .where(
        (r) => !r.isDeleted && _matchesPeriodRange(r, bounds.start, bounds.end),
      )
      .toList();
});

/// 詳細画面：12ヶ月範囲バーで絞り込まれた販売レコード Provider（明細一覧用）
final periodFilteredSalesProvider = Provider<List<SalesRecord>>((ref) {
  final all = ref.watch(salesRecordListProvider);
  final fiscalYear = ref.watch(selectedSalesFiscalYearProvider);
  final endMonth = ref.watch(effectiveFiscalEndMonthProvider);
  final range = ref.watch(selectedSalesMonthRangeProvider);
  final bounds = FiscalYearHelper.getRangeBounds(
    fiscalYear: fiscalYear,
    fiscalEndMonth: endMonth,
    startIndex: range.start,
    endIndex: range.end,
  );

  return all
      .where(
        (r) => !r.isDeleted && _matchesPeriodRange(r, bounds.start, bounds.end),
      )
      .toList();
});

/// ホームカード用：今月の販売レコード Provider
final currentMonthSalesProvider = Provider<List<SalesRecord>>((ref) {
  final all = ref.watch(salesRecordListProvider);
  final targetMonth = ref.watch(selectedSalesMonthProvider);
  final start = DateTime(targetMonth.year, targetMonth.month, 1);
  final end = DateTime(targetMonth.year, targetMonth.month + 1, 0, 23, 59, 59);

  return all
      .where((r) => !r.isDeleted && _matchesPeriodRange(r, start, end))
      .toList();
});

/// ホームカード用：今月の確定売上高 (発生主義: billed + received)
final currentMonthConfirmedSalesTotalProvider = Provider<double>((ref) {
  final records = ref.watch(currentMonthSalesProvider);
  double sum = 0.0;
  for (final r in records) {
    if (r.salesStatus == SalesStatus.billed ||
        r.salesStatus == SalesStatus.received) {
      sum += r.totalClaimAmount;
    }
  }
  return sum;
});

/// 未完了タスク警告 Provider (入金遅延 / 受注済未請求)
final salesPendingTaskWarningProvider = Provider<bool>((ref) {
  final all = ref.watch(salesRecordListProvider);
  final now = DateTime.now();

  for (final r in all) {
    if (r.isDeleted) continue;
    if (r.salesStatus == SalesStatus.billed && r.expectedPayDate != null) {
      if (r.expectedPayDate!.isBefore(now)) return true;
    }
    if (r.salesStatus == SalesStatus.ordered) return true;
  }
  return false;
});

/// 販売設定 StateNotifier
class SalesSettingsNotifier extends StateNotifier<SalesSettings> {
  final SalesRepository _repo;

  SalesSettingsNotifier(this._repo) : super(SalesSettings()) {
    loadSettings();
  }

  Future<void> loadSettings() async {
    final settings = await _repo.loadSalesSettings();
    state = settings;
  }

  Future<void> saveSettings(SalesSettings settings) async {
    await _repo.saveSalesSettings(settings);
    state = settings;
  }

  Future<void> addClientPreset(ClientPreset preset) async {
    final list = List<ClientPreset>.from(state.clientPresets)..add(preset);
    final updated = state.copyWith(clientPresets: list);
    await saveSettings(updated);
  }

  Future<void> updateClientPreset(ClientPreset preset) async {
    final list = state.clientPresets
        .map((c) => c.id == preset.id ? preset : c)
        .toList();
    final updated = state.copyWith(clientPresets: list);
    await saveSettings(updated);
  }

  Future<void> deleteClientPreset(String id) async {
    final list = state.clientPresets.where((c) => c.id != id).toList();
    final updated = state.copyWith(clientPresets: list);
    await saveSettings(updated);
  }
}

/// 販売設定 Provider
final salesSettingsProvider =
    StateNotifierProvider<SalesSettingsNotifier, SalesSettings>((ref) {
      final repo = ref.watch(salesRepositoryProvider);
      return SalesSettingsNotifier(repo);
    });

final salesPdfGeneratorProvider = Provider<SalesPdfGenerator>((ref) {
  return SalesPdfGenerator(ref.watch(receiptStorageRepositoryProvider));
});
