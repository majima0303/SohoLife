import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/base_record.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_repository.dart';

/// 📸 経費データ状態管理 Notifier (spec_expense-v6.md 準拠)
class ExpenseNotifier extends StateNotifier<Map<String, ExpenseRecord>> {
  final ExpenseRepository _repository;
  final Ref _ref;

  ExpenseNotifier(this._repository, this._ref) : super({}) {
    loadExpenses();
  }

  bool _isClosedDate(DateTime date) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: date,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// Vaultから有効な(isDeleted == false)全経費レコードを読み込み
  Future<void> loadExpenses() async {
    try {
      final records = await _repository.loadExpensesMap();
      state = records;
    } catch (_) {
      state = {};
    }
  }

  /// 経費レコードの追加・更新 (upsert / 過年度ロック＆編集保護ガード付き)
  Future<void> saveExpense(ExpenseRecord record) async {
    if (_isClosedDate(record.date)) return;
    final existing = state[record.id];
    if (existing != null) {
      if (_isClosedDate(existing.date)) return;
      if (existing.isReimbursable &&
          existing.settlementStatus != SettlementStatus.unsettled) {
        return;
      }
    }

    final appSettings = _ref.read(settingsProvider);
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final isReimb = isCorporate ? record.isReimbursable : false;
    final nextStatus = isReimb
        ? record.settlementStatus
        : SettlementStatus.settled;

    final normalized = record.copyWith(
      isReimbursable: isReimb,
      settlementStatus: nextStatus,
    );

    final newState = {...state, normalized.id: normalized};
    state = newState;
    await _repository.saveRecord(normalized);
  }

  /// OCR仮登録レコードの保存・更新（status == ApprovalStatus.draft 専用）
  Future<void> saveDraftExpense(ExpenseRecord record) async {
    final normalized = record.copyWith(
      status: ApprovalStatus.draft,
      settlementStatus: SettlementStatus.unsettled,
    );
    state = {...state, normalized.id: normalized};
    await _repository.saveRecord(normalized);
  }

  /// 経費レコードの論理削除 (過年度ロック＆編集保護ガード付き)
  Future<void> deleteExpense(
    String id, {
    String operatorUserId = 'owner',
    String? reason,
  }) async {
    final existing = state[id];
    if (existing != null) {
      if (_isClosedDate(existing.date)) return;
      if (existing.isReimbursable &&
          existing.settlementStatus != SettlementStatus.unsettled) {
        return;
      }
    }

    final newState = Map<String, ExpenseRecord>.from(state);
    newState.remove(id);
    state = newState;
    await _repository.deleteRecord(
      id,
      operatorUserId: operatorUserId,
      reason: reason,
    );
  }

  /// 重複登録のチェック (同一ユーザー・同一日付・同一金額・同一支払先または件名)
  bool isDuplicate(ExpenseRecord record) {
    final dateStr = DateFormat('yyyy-MM-dd').format(record.date);
    for (final existing in state.values) {
      if (existing.id == record.id) continue;
      if (existing.userId != record.userId) continue;
      final existingDateStr = DateFormat('yyyy-MM-dd').format(existing.date);
      if (existingDateStr == dateStr &&
          existing.amount == record.amount &&
          (existing.vendor.trim() == record.vendor.trim() ||
              existing.title.trim() == record.title.trim())) {
        return true;
      }
    }
    return false;
  }

  /// 個人立替経費の一括精算・消込処理 (給与連携・個別精算共通)
  Future<void> batchSettleReimbursableExpenses({
    required String settlementMethod,
    DateTime? settlementDate,
    String? linkedSalaryId,
    List<String>? targetIds,
  }) async {
    final now = settlementDate ?? DateTime.now();
    if (_isClosedDate(now)) return;

    final today = DateTime.now();
    final todayDateOnly = DateTime(today.year, today.month, today.day);
    final payDateOnly = DateTime(now.year, now.month, now.day);
    final isFuture = payDateOnly.isAfter(todayDateOnly);
    final targetStatus = isFuture
        ? SettlementStatus.scheduled
        : SettlementStatus.settled;
    final batchId = RecordHelper.generateRecordId('stl');

    final Map<String, ExpenseRecord> updatedMap = Map.from(state);
    bool updated = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      if (targetIds != null && !targetIds.contains(rec.id)) continue;
      if (_isClosedDate(rec.date)) continue;

      if (rec.isReimbursable &&
          rec.settlementStatus == SettlementStatus.unsettled) {
        final beforeSnap = rec.toJson()..['auditLogs'] = [];
        final auditLog = ExpenseAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: rec.userId,
          action: AuditActionType.update,
          snapshotBefore: beforeSnap,
          reason: '一括精算処理実行 (${targetStatus.label})',
        );

        final updatedLogs = List<ExpenseAuditLog>.from(rec.auditLogs)
          ..add(auditLog);

        updatedMap[entry.key] = rec.copyWith(
          settlementStatus: targetStatus,
          settlementId: batchId,
          settlementMethod: settlementMethod,
          settlementDate: now,
          linkedSalaryId: linkedSalaryId ?? rec.linkedSalaryId,
          auditLogs: updatedLogs,
        );
        updated = true;
      }
    }

    if (updated) {
      state = updatedMap;
      await _repository.saveExpensesMap(updatedMap);
    }
  }

  /// 支払日到来時の自動精算消込・確定処理 (autoSettleOnArrival - マルチユーザー書き込みガード)
  Future<void> autoSettleOnArrival({String currentUserId = 'owner'}) async {
    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    final Map<String, ExpenseRecord> updatedMap = Map.from(state);
    bool updated = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      // ログイン中ユーザー自身のレコードのみを自動更新
      if (rec.userId != currentUserId) continue;

      if (rec.settlementStatus == SettlementStatus.scheduled &&
          rec.settlementDate != null) {
        final sDate = DateTime(
          rec.settlementDate!.year,
          rec.settlementDate!.month,
          rec.settlementDate!.day,
        );
        if (!sDate.isAfter(todayOnly) && !_isClosedDate(sDate)) {
          final beforeSnap = rec.toJson()..['auditLogs'] = [];
          final auditLog = ExpenseAuditLog(
            id: RecordHelper.generateRecordId('aud'),
            timestamp: now,
            operatorUserId: currentUserId,
            action: AuditActionType.update,
            snapshotBefore: beforeSnap,
            reason: '支払日到来による自動精算確定',
          );

          final updatedLogs = List<ExpenseAuditLog>.from(rec.auditLogs)
            ..add(auditLog);

          updatedMap[entry.key] = rec.copyWith(
            settlementStatus: SettlementStatus.settled,
            auditLogs: updatedLogs,
          );
          updated = true;
        }
      }
    }

    if (updated) {
      state = updatedMap;
      await _repository.saveExpensesMap(updatedMap);
    }
  }

  /// 未完了タスク存在判定 (RBAC適用：member時は自分のデータのみ判定)
  bool hasPendingTask({bool isCorporateMode = true}) {
    final targetUserId = _ref.read(effectiveTargetUserIdProvider);
    for (final rec in state.values) {
      if (rec.isDeleted) continue;
      if (targetUserId != null && rec.userId != targetUserId) continue;
      // OCR仮登録（要確認・未読取・読み取りエラー）が存在する場合は未完了タスク扱い
      if (rec.status == ApprovalStatus.draft) {
        return true;
      }
      if (isCorporateMode &&
          rec.isReimbursable &&
          rec.settlementStatus == SettlementStatus.unsettled) {
        return true;
      }
      if (!rec.isValidInvoiceNumber) {
        return true;
      }
    }
    return false;
  }

  /// ① 給与明細への立替経費双方向紐づけ実行 (ケース2・ケース3共通)
  Future<void> linkExpensesToPayroll({
    required List<String> expenseIds,
    required String payrollId,
    required bool autoApprove,
    String operatorUserId = 'owner',
  }) async {
    final targetSet = expenseIds.toSet();
    final updatedMap = Map<String, ExpenseRecord>.from(state);
    bool changed = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      if (!targetSet.contains(rec.id) || rec.isDeleted) continue;

      final beforeSnap = rec.toJson()..['auditLogs'] = [];
      final auditLog = ExpenseAuditLog(
        id: RecordHelper.generateRecordId('aud'),
        timestamp: DateTime.now(),
        operatorUserId: operatorUserId,
        action: AuditActionType.update,
        snapshotBefore: beforeSnap,
        reason: autoApprove ? '給与明細へ立替経費を紐づけ（即承認）' : '給与明細へ立替経費を精算申請',
      );

      updatedMap[entry.key] = rec.copyWith(
        updatedBy: operatorUserId,
        linkedSalaryId: payrollId,
        settlementStatus: SettlementStatus.payrollLinked,
        settlementMethod: 'payroll',
        status: autoApprove ? ApprovalStatus.approved : ApprovalStatus.pending,
        auditLogs: [...rec.auditLogs, auditLog],
      );
      changed = true;
    }

    if (changed) {
      state = updatedMap;
      await _repository.saveExpensesMap(updatedMap);
    }
  }

  /// ② 給与明細からの立替経費紐づけ解除（または担当者差し戻し）
  Future<void> unlinkExpenseFromPayroll({
    required String expenseId,
    bool isRejected = false,
    String operatorUserId = 'owner',
  }) async {
    final rec = state[expenseId];
    if (rec == null || rec.isDeleted) return;

    final beforeSnap = rec.toJson()..['auditLogs'] = [];
    final auditLog = ExpenseAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId,
      action: AuditActionType.update,
      snapshotBefore: beforeSnap,
      reason: isRejected ? '担当者による立替経費差し戻し' : '給与明細からの立替経費紐づけ解除',
    );

    final updated = rec.copyWith(
      updatedBy: operatorUserId,
      clearLinkedSalaryId: true,
      clearSettlementId: true,
      settlementStatus: SettlementStatus.unsettled,
      status: isRejected ? ApprovalStatus.rejected : ApprovalStatus.approved,
      auditLogs: [...rec.auditLogs, auditLog],
    );

    final updatedMap = {...state, expenseId: updated};
    state = updatedMap;
    await _repository.saveExpensesMap(updatedMap);
  }

  /// ③ 給与「支払完了 (paid)」確定時の立替経費一斉消込 (`settled`)
  Future<void> completePayrollExpenseSettlement({
    required String payrollId,
    required String settlementId,
    required DateTime paidDate,
    String operatorUserId = 'owner',
  }) async {
    final updatedMap = Map<String, ExpenseRecord>.from(state);
    bool changed = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      if (!rec.isDeleted &&
          rec.linkedSalaryId == payrollId &&
          rec.status == ApprovalStatus.approved) {
        final beforeSnap = rec.toJson()..['auditLogs'] = [];
        final auditLog = ExpenseAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: operatorUserId,
          action: AuditActionType.update,
          snapshotBefore: beforeSnap,
          reason: '給与支払完了に伴う立替経費の一斉消込確定',
        );

        updatedMap[entry.key] = rec.copyWith(
          updatedBy: operatorUserId,
          settlementStatus: SettlementStatus.settled,
          settlementId: settlementId,
          settlementDate: paidDate,
          auditLogs: [...rec.auditLogs, auditLog],
        );
        changed = true;
      }
    }

    if (changed) {
      state = updatedMap;
      await _repository.saveExpensesMap(updatedMap);
    }
  }

  /// ④ 給与確定解除（管理者ロールバック）時の立替経費消込ロールバック
  Future<void> revertPayrollExpenseSettlement({
    required String payrollId,
    String operatorUserId = 'owner',
  }) async {
    final updatedMap = Map<String, ExpenseRecord>.from(state);
    bool changed = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      if (!rec.isDeleted && rec.linkedSalaryId == payrollId) {
        final beforeSnap = rec.toJson()..['auditLogs'] = [];
        final auditLog = ExpenseAuditLog(
          id: RecordHelper.generateRecordId('aud'),
          timestamp: DateTime.now(),
          operatorUserId: operatorUserId,
          action: AuditActionType.update,
          snapshotBefore: beforeSnap,
          reason: '給与支払確定解除に伴う立替経費の消込ロールバック',
        );

        updatedMap[entry.key] = rec.copyWith(
          updatedBy: operatorUserId,
          settlementStatus: SettlementStatus.payrollLinked,
          clearSettlementId: true,
          auditLogs: [...rec.auditLogs, auditLog],
        );
        changed = true;
      }
    }

    if (changed) {
      state = updatedMap;
      await _repository.saveExpensesMap(updatedMap);
    }
  }

  /// 管理者・経理による立替経費の承認 (`pending` -> `approved`)
  Future<void> approveExpense({
    required String expenseId,
    required String operatorUserId,
  }) async {
    final target = state[expenseId];
    if (target == null || target.isDeleted) return;

    final now = DateTime.now();
    final beforeSnap = target.toJson()..['auditLogs'] = [];
    final auditLog = ExpenseAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: now,
      operatorUserId: operatorUserId,
      action: AuditActionType.update,
      snapshotBefore: beforeSnap,
      reason: '立替経費の申請を承認',
    );
    final updated = target.copyWith(
      status: ApprovalStatus.approved,
      updatedBy: operatorUserId,
      updatedAt: now,
      auditLogs: [...target.auditLogs, auditLog],
    );
    await saveExpense(updated);
  }

  /// 管理者・経理による立替経費の差戻し (`pending` -> `rejected`)
  Future<void> rejectExpense({
    required String expenseId,
    required String operatorUserId,
    required String reason,
  }) async {
    final target = state[expenseId];
    if (target == null || target.isDeleted) return;

    final now = DateTime.now();
    final beforeSnap = target.toJson()..['auditLogs'] = [];
    final auditLog = ExpenseAuditLog(
      id: RecordHelper.generateRecordId('aud'),
      timestamp: now,
      operatorUserId: operatorUserId,
      action: AuditActionType.update,
      snapshotBefore: beforeSnap,
      reason: reason.trim().isNotEmpty ? '差戻し: ${reason.trim()}' : '立替経費を差戻し',
    );
    final updated = target.copyWith(
      status: ApprovalStatus.rejected,
      updatedBy: operatorUserId,
      updatedAt: now,
      auditLogs: [...target.auditLogs, auditLog],
    );
    await saveExpense(updated);
  }
}

/// 経費データ Riverpod プロバイダ
final expenseProvider =
    StateNotifierProvider<ExpenseNotifier, Map<String, ExpenseRecord>>((ref) {
      final repo = ref.watch(expenseRepositoryProvider);
      return ExpenseNotifier(repo, ref);
    });

/// 🏢 定額固定費マスタ状態管理 Notifier/// RBAC ＆ 対象者切替ピル適用済みの有効経費リスト Provider
final visibleExpensesProvider = Provider<List<ExpenseRecord>>((ref) {
  final all = ref.watch(expenseProvider).values.where((e) => !e.isDeleted);
  final targetUserId = ref.watch(effectiveTargetUserIdProvider);
  if (targetUserId == null) {
    return all.toList();
  }
  return all.where((e) => e.userId == targetUserId).toList();
});

class FixedCostsNotifier extends StateNotifier<Map<String, FixedCostRecord>> {
  final ExpenseRepository _repository;

  FixedCostsNotifier(this._repository) : super({}) {
    loadFixedCosts();
  }

  /// Vaultから固定費マスタ全件(有効分)読み込み
  Future<void> loadFixedCosts() async {
    try {
      final records = await _repository.loadFixedCostsMap();
      state = records;
    } catch (_) {
      state = {};
    }
  }

  /// 固定費マスタの保存・更新
  Future<void> saveFixedCost(FixedCostRecord record) async {
    final newState = {...state, record.id: record};
    state = newState;
    await _repository.saveFixedCost(record);
  }

  /// 固定費マスタの論理削除
  Future<void> deleteFixedCost(String id) async {
    final newState = Map<String, FixedCostRecord>.from(state);
    newState.remove(id);
    state = newState;
    await _repository.deleteFixedCost(id);
  }
}

/// 固定費マスタ Riverpod プロバイダ
final fixedCostsProvider =
    StateNotifierProvider<FixedCostsNotifier, Map<String, FixedCostRecord>>((
      ref,
    ) {
      final repo = ref.watch(expenseRepositoryProvider);
      return FixedCostsNotifier(repo);
    });

/// ⚙️ 経費設定状態管理 Notifier
class ExpenseSettingsNotifier extends StateNotifier<ExpenseSettings> {
  final ExpenseRepository _repository;
  final Ref _ref;

  ExpenseSettingsNotifier(this._repository, this._ref)
    : super(ExpenseSettings()) {
    loadSettings();
  }

  /// Vaultから設定を読み込み
  Future<void> loadSettings() async {
    try {
      final settings = await _repository.loadSettings();
      state = settings;
    } catch (_) {
      state = ExpenseSettings();
    }
  }

  /// 経費設定の更新・保存
  Future<void> updateSettings(ExpenseSettings settings) async {
    state = settings;
    await _repository.saveSettings(settings);
  }

  /// 自動採番プレフィックスの更新
  Future<void> updateAutoPrefix(String prefix) async {
    final updated = state.copyWith(autoPrefix: prefix);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 優先精算モードの更新 ('payroll' vs 'individual')
  Future<void> updatePreferredSettlementMode(String mode) async {
    final updated = state.copyWith(preferredSettlementMode: mode);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 勘定科目マスタ選択肢の追加
  Future<void> addCategory(String category) async {
    if (state.categories.contains(category)) return;
    final updatedList = List<String>.from(state.categories)..add(category);
    final updated = state.copyWith(categories: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 勘定科目マスタ選択肢の削除 (使用中チェック)
  Future<bool> removeCategory(String category) async {
    final expenses = _ref.read(expenseProvider);
    final isUsed = expenses.values.any(
      (e) => e.category == category && !e.isDeleted,
    );
    if (isUsed) {
      return false;
    }

    final updatedList = state.categories.where((c) => c != category).toList();
    final updated = state.copyWith(categories: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
    return true;
  }

  /// ユーザー個人別勘定科目の非表示トグル (UserSettings.hiddenCategoryIds)
  Future<void> toggleCategoryVisibility(String category) async {
    final hiddenList = List<String>.from(state.hiddenCategoryIds);
    if (hiddenList.contains(category)) {
      hiddenList.remove(category);
    } else {
      hiddenList.add(category);
    }
    final updated = state.copyWith(hiddenCategoryIds: hiddenList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 定額固定費のさかのぼり自動起票ロジック (rollInFixedCosts - マルチユーザー書き込みガード)
  Future<void> rollInFixedCosts({
    bool isCorporateMode = true,
    String currentUserId = 'owner',
  }) async {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    final lastRollIn = state.lastRollInMonth ?? currentMonth;

    final List<DateTime> targetMonths = [];
    DateTime pointer = DateTime(lastRollIn.year, lastRollIn.month, 1);

    if (state.lastRollInMonth == null) {
      targetMonths.add(currentMonth);
    } else {
      while (pointer.isBefore(currentMonth) ||
          pointer.isAtSameMomentAs(currentMonth)) {
        if (pointer.isAfter(
          DateTime(
            state.lastRollInMonth!.year,
            state.lastRollInMonth!.month,
            1,
          ),
        )) {
          targetMonths.add(pointer);
        }
        pointer = DateTime(pointer.year, pointer.month + 1, 1);
      }
    }

    if (targetMonths.isEmpty) return;

    final fixedCostsMap = _ref.read(fixedCostsProvider);
    if (fixedCostsMap.isEmpty) {
      final updatedSettings = state.copyWith(lastRollInMonth: currentMonth);
      state = updatedSettings;
      await _repository.saveSettings(updatedSettings);
      return;
    }

    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    final expenseNotifier = _ref.read(expenseProvider.notifier);

    for (final targetMonth in targetMonths) {
      final daysInMonth = DateTime(
        targetMonth.year,
        targetMonth.month + 1,
        0,
      ).day;

      for (final fixedCost in fixedCostsMap.values) {
        if (fixedCost.isDeleted || fixedCost.userId != currentUserId) continue;

        int targetDay = fixedCost.isMonthEnd ? daysInMonth : fixedCost.payDay;
        if (targetDay > daysInMonth) targetDay = daysInMonth;

        DateTime targetDate = DateTime(
          targetMonth.year,
          targetMonth.month,
          targetDay,
        );

        // 土日祝の翌営業日へ後ろ倒し補正 (BusinessDayHelper 共通基盤利用)
        targetDate = BusinessDayHelper.adjustForward(targetDate);

        // 過年度ロック判定
        if (BusinessDayHelper.isClosedFiscalYear(
          targetDate: targetDate,
          fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
          closedFiscalYears: accSettings.closedFiscalYears,
        )) {
          continue;
        }

        final dateKey = DateFormat('yyyyMMdd').format(targetDate);
        final expenseId = 'EXP-FIX-${fixedCost.id}-$dateKey';

        final currentExpenses = _ref.read(expenseProvider);
        if (currentExpenses.containsKey(expenseId)) continue;

        final seq = RecordHelper.getNextSequenceNumber(
          codeHead: 'FIX-$dateKey-',
          existingDisplayCodes: currentExpenses.values.map(
            (e) => e.displayCode,
          ),
        );

        final isReimb = isCorporateMode
            ? fixedCost.defaultIsReimbursable
            : false;

        final newExpense = ExpenseRecord(
          id: expenseId,
          displayCode: RecordHelper.generateDailyDisplayCode(
            prefix: 'FIX-',
            date: targetDate,
            sequenceNumber: seq,
          ),
          tenantId: fixedCost.tenantId,
          userId: currentUserId,
          date: targetDate,
          title: fixedCost.title,
          amount: fixedCost.amount,
          category: fixedCost.category,
          vendor: fixedCost.vendor,
          invoiceNumber: fixedCost.invoiceNumber,
          taxRate: fixedCost.taxRate,
          taxAmount: fixedCost.taxAmount,
          isReimbursable: isReimb,
          settlementStatus: isReimb
              ? SettlementStatus.unsettled
              : SettlementStatus.settled,
          settlementMethod: 'payroll',
          fixedCostMasterId: fixedCost.id,
          storageType: ExpenseStorageType.electronic,
          memo: fixedCost.memo != null ? '【自動起票】 ${fixedCost.memo}' : '【自動起票】',
        );

        await expenseNotifier.saveExpense(newExpense);
      }
    }

    final updatedSettings = state.copyWith(lastRollInMonth: currentMonth);
    state = updatedSettings;
    await _repository.saveSettings(updatedSettings);

    // 支払日到来分の自動消込をあわせてチェック実行
    await expenseNotifier.autoSettleOnArrival(currentUserId: currentUserId);
  }
}

/// 経費設定 Riverpod プロバイダ
final expenseSettingsProvider =
    StateNotifierProvider<ExpenseSettingsNotifier, ExpenseSettings>((ref) {
      final repo = ref.watch(expenseRepositoryProvider);
      return ExpenseSettingsNotifier(repo, ref);
    });
