import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'sales_model.dart';
import 'sales_repository.dart';

// ==========================================
// 1. 販売設定 Provider (SalesSettings)
// ==========================================

class SalesSettingsNotifier extends StateNotifier<SalesSettings> {
  final SalesRepository _repository;

  SalesSettingsNotifier(this._repository) : super(SalesSettings()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    state = await _repository.loadSettings();
  }

  Future<void> updateSettings(SalesSettings newSettings) async {
    state = newSettings;
    await _repository.saveSettings(newSettings);
  }

  Future<void> addOrUpdateClientPreset(ClientPreset preset) async {
    final list = List<ClientPreset>.from(state.clientPresets);
    final index = list.indexWhere((c) => c.id == preset.id);
    if (index >= 0) {
      list[index] = preset;
    } else {
      list.add(preset);
    }
    final updated = state.copyWith(clientPresets: list);
    await updateSettings(updated);
  }

  Future<void> deleteClientPreset(String presetId) async {
    final list = List<ClientPreset>.from(state.clientPresets);
    final index = list.indexWhere((c) => c.id == presetId);
    if (index >= 0) {
      list[index] = list[index].copyWith(isDeleted: true);
      final updated = state.copyWith(clientPresets: list);
      await updateSettings(updated);
    }
  }
}

final salesSettingsProvider =
    StateNotifierProvider<SalesSettingsNotifier, SalesSettings>((ref) {
  final repo = ref.watch(salesRepositoryProvider);
  return SalesSettingsNotifier(repo);
});

// ==========================================
// 2. 定期売上マスタ Provider (RecurringSalesMaster)
// ==========================================

class RecurringSalesNotifier extends StateNotifier<Map<String, RecurringSalesMaster>> {
  final SalesRepository _repository;

  RecurringSalesNotifier(this._repository) : super({}) {
    _loadMasters();
  }

  Future<void> _loadMasters() async {
    state = await _repository.loadRecurringMastersMap();
  }

  Future<void> saveMaster(RecurringSalesMaster master) async {
    await _repository.saveRecurringMaster(master);
    await _loadMasters();
  }

  Future<void> deleteMaster(String id) async {
    await _repository.deleteRecurringMaster(id);
    await _loadMasters();
  }
}

final recurringSalesProvider =
    StateNotifierProvider<RecurringSalesNotifier, Map<String, RecurringSalesMaster>>((ref) {
  final repo = ref.watch(salesRepositoryProvider);
  return RecurringSalesNotifier(repo);
});

// ==========================================
// 3. 販売明細レコード Provider (SalesRecord Map)
// ==========================================

class SalesNotifier extends StateNotifier<Map<String, SalesRecord>> {
  final SalesRepository _repository;
  final Ref _ref;

  SalesNotifier(this._repository, this._ref) : super({}) {
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final map = await _repository.loadSalesMap();
    state = map;
    // ロード時に定期売上の自動起票判定を実行
    await rollInRecurringSales();
  }

  /// 定期売上マスタのさかのぼり冪等自動起票 (rollInRecurringSales)
  Future<void> rollInRecurringSales() async {
    final activeMasters = await _repository.fetchActiveRecurringMasters();
    if (activeMasters.isEmpty) return;

    final now = DateTime.now();
    final currentMonthStr = DateFormat('yyyy-MM').format(now);
    final currentSettings = _ref.read(salesSettingsProvider);

    Map<String, SalesRecord> currentMap = Map.from(state);
    bool modified = false;

    for (final master in activeMasters) {
      // 最終起票月をチェック (未起票の場合は当月)
      final startMonthDate = master.lastCreatedMonth ?? DateTime(now.year, now.month, 1);
      DateTime checkDate = DateTime(startMonthDate.year, startMonthDate.month, 1);

      while (!checkDate.isAfter(now)) {
        final monthKey = DateFormat('yyyy-MM').format(checkDate);
        final idempotencyKey = 'REC-\${master.id}-\$monthKey';

        // 冪等性チェック: 同一キーまたは同一マスタで当月起票済みが存在するか
        bool alreadyExists = currentMap.values.any((r) =>
            !r.isDeleted &&
            r.recurringMasterId == master.id &&
            r.billingMonth == monthKey);

        if (!alreadyExists) {
          int day = master.isMonthEnd
              ? DateTime(checkDate.year, checkDate.month + 1, 0).day
              : master.issueDay.clamp(1, 28);
          final issueDate = DateTime(checkDate.year, checkDate.month, day);
          final expectedPayDate = issueDate.add(const Duration(days: 30)); // 30日後想定

          final newRecord = SalesRecord(
            id: 'SAL-\$monthKey-\${master.id}',
            displayCode: 'SAL-${monthKey.replaceAll('-', '')}-${master.id.substring(0, master.id.length.clamp(0, 4))}',
            tenantId: master.tenantId,
            userId: master.userId,
            clientId: master.clientId,
            clientSnapshot: master.clientSnapshot,
            title: master.title,
            items: master.items,
            taxMode: master.taxMode,
            recurringMasterId: master.id,
            billingMonth: monthKey,
            issueDate: issueDate,
            expectedPayDate: expectedPayDate,
            salesStatus: master.initialStatus,
            issuerSnapshot: currentSettings.createIssuerSnapshot(),
          );

          currentMap[newRecord.id] = newRecord;
          modified = true;

          // マスタ側の最終起票月を更新
          final updatedMaster = master.copyWith(
            lastCreatedMonth: DateTime(checkDate.year, checkDate.month, 1),
          );
          await _repository.saveRecurringMaster(updatedMaster);
        }

        // 次月へ進める
        checkDate = DateTime(checkDate.year, checkDate.month + 1, 1);
      }
    }

    if (modified) {
      state = currentMap;
      await _repository.saveSalesMap(currentMap);
    }
  }

  /// 販売明細の作成・更新 (upsert) 監査ログフフック付き
  Future<void> saveSalesRecord(SalesRecord record, {String? operatorUserId, String? reason}) async {
    final existing = state[record.id];
    SalesRecord recordToSave = record;

    // billed 以降の確定状態レコード更新時は不可逆監査ログを追記
    if (existing != null && existing.salesStatus.hasAccountingEntry) {
      final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
      updatedAuditLogs.add(SalesAuditLog(
        id: 'AUDIT-\${DateTime.now().millisecondsSinceEpoch}',
        timestamp: DateTime.now(),
        operatorUserId: operatorUserId ?? 'owner',
        action: 'update',
        snapshotBefore: existing.toJson(),
        reason: reason ?? '明細内容の訂正更新',
      ));
      recordToSave = record.copyWith(
        auditLogs: updatedAuditLogs,
        updatedAt: DateTime.now(),
      );
    }

    final newMap = Map<String, SalesRecord>.from(state)..[recordToSave.id] = recordToSave;
    state = newMap;
    await _repository.saveRecord(recordToSave);
  }

  /// 請求確定 (confirmBill) 処理
  Future<void> confirmBill(String recordId, {String? operatorUserId}) async {
    final record = state[recordId];
    if (record == null) return;

    final settings = _ref.read(salesSettingsProvider);
    final issuerSnapshot = settings.createIssuerSnapshot();

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
    updatedAuditLogs.add(SalesAuditLog(
      id: 'AUDIT-\${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId ?? 'owner',
      action: 'confirmBill',
      snapshotBefore: record.toJson(),
      reason: '適格請求書の確定発行',
    ));

    final confirmedRecord = record.copyWith(
      salesStatus: SalesStatus.billed,
      issuerSnapshot: issuerSnapshot,
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await saveSalesRecord(confirmedRecord);
  }

  /// 着金・一部入金登録 (recordPayment)
  Future<void> recordPayment({
    required String recordId,
    required SalesPaymentEntry entry,
    bool isOverpayment = false,
    String? operatorUserId,
  }) async {
    final record = state[recordId];
    if (record == null) return;

    final updatedHistory = List<SalesPaymentEntry>.from(record.paymentHistory)..add(entry);
    final newActualReceived = record.actualReceivedAmount + entry.receivedAmount;
    final newTransferFee = record.transferFee + entry.transferFee;

    // 新しい消込後残高を計算
    double totalSettled = 0.0;
    for (final p in updatedHistory) {
      totalSettled += p.totalSettledReceivable;
    }
    final remaining = (record.totalClaimAmount - totalSettled).clamp(0.0, double.infinity);

    // 完全消込 (received) への移行判定
    final isNowFullyPaid = remaining <= 0 || isOverpayment;
    final newStatus = isNowFullyPaid ? SalesStatus.received : SalesStatus.billed;

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
    updatedAuditLogs.add(SalesAuditLog(
      id: 'AUDIT-\${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId ?? 'owner',
      action: 'paymentRecord',
      snapshotBefore: record.toJson(),
      reason: '着金・入金消込処理 (\${entry.receivedAmount}円)',
    ));

    final updatedRecord = record.copyWith(
      paymentHistory: updatedHistory,
      actualReceivedAmount: newActualReceived,
      transferFee: newTransferFee,
      actualPayDate: isNowFullyPaid ? entry.paidDate : record.actualPayDate,
      salesStatus: newStatus,
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await saveSalesRecord(updatedRecord);
  }

  /// 売上取消 (赤伝発行・cancelSales)
  Future<void> cancelSales({
    required String recordId,
    required String reason,
    required DateTime cancelledAt,
    String? operatorUserId,
  }) async {
    final record = state[recordId];
    if (record == null) return;

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
    updatedAuditLogs.add(SalesAuditLog(
      id: 'AUDIT-\${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId ?? 'owner',
      action: 'cancel',
      snapshotBefore: record.toJson(),
      reason: reason,
    ));

    final cancelledRecord = record.copyWith(
      salesStatus: SalesStatus.cancelled,
      cancelledAt: cancelledAt,
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await saveSalesRecord(cancelledRecord);
  }

  /// 貸倒処理 (markBadDebt)
  Future<void> markBadDebt({
    required String recordId,
    required String reason,
    String? operatorUserId,
  }) async {
    final record = state[recordId];
    if (record == null) return;

    final updatedAuditLogs = List<SalesAuditLog>.from(record.auditLogs);
    updatedAuditLogs.add(SalesAuditLog(
      id: 'AUDIT-\${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId ?? 'owner',
      action: 'badDebt',
      snapshotBefore: record.toJson(),
      reason: reason,
    ));

    final badDebtRecord = record.copyWith(
      salesStatus: SalesStatus.badDebt,
      cancelledAt: DateTime.now(),
      auditLogs: updatedAuditLogs,
      updatedAt: DateTime.now(),
    );

    await saveSalesRecord(badDebtRecord);
  }

  /// 論理削除 (deleteSalesRecord)
  Future<void> deleteSalesRecord(String id, {String? operatorUserId, String? reason}) async {
    await _repository.deleteRecord(id, operatorUserId: operatorUserId, reason: reason);
    _loadRecords();
  }
}

final salesProvider =
    StateNotifierProvider<SalesNotifier, Map<String, SalesRecord>>((ref) {
  final repo = ref.watch(salesRepositoryProvider);
  return SalesNotifier(repo, ref);
});

// ==========================================
// 4. セレクター・フィルター Providers
// ==========================================

/// 当月対象の有効な販売レコード一覧 (日付降順)
final currentMonthSalesProvider = Provider<List<SalesRecord>>((ref) {
  final map = ref.watch(salesProvider);
  final currentMonthStr = DateFormat('yyyy-MM').format(DateTime.now());

  final activeList = map.values.where((r) => !r.isDeleted && r.billingMonth == currentMonthStr).toList();
  activeList.sort((a, b) => b.issueDate.compareTo(a.issueDate));
  return activeList;
});

/// 今月の確定売上高 (発生主義: billed + received の totalClaimAmount 合計)
final currentMonthConfirmedSalesTotalProvider = Provider<double>((ref) {
  final list = ref.watch(currentMonthSalesProvider);
  double total = 0.0;
  for (final r in list) {
    if (r.salesStatus == SalesStatus.billed || r.salesStatus == SalesStatus.received) {
      total += r.totalClaimAmount;
    }
  }
  return total;
});

/// 未処理タスク (入金遅延、未請求受注等) 警告フラグ
final salesPendingTaskWarningProvider = Provider<bool>((ref) {
  final map = ref.watch(salesProvider);
  final now = DateTime.now();

  for (final record in map.values) {
    if (record.isDeleted) continue;

    // 1. 請求済だが入金予定日を超過して未消込
    if (record.salesStatus == SalesStatus.billed && record.expectedPayDate.isBefore(now)) {
      return true;
    }
    // 2. 受注済のまま放置されている案件が存在
    if (record.salesStatus == SalesStatus.ordered) {
      return true;
    }
  }
  return false;
});
