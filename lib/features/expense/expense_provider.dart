import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'expense_model.dart';
import 'expense_repository.dart';

/// 📸 経費データ状態管理 Notifier
class ExpenseNotifier extends StateNotifier<Map<String, ExpenseRecord>> {
  final ExpenseRepository _repository;

  ExpenseNotifier(this._repository) : super({}) {
    loadExpenses();
  }

  /// Vaultから全経費レコードを読み込み (有効なデータ isDeleted == false のみ保持)
  Future<void> loadExpenses() async {
    try {
      final recordsMap = await _repository.loadExpensesMap();
      // UI状態には論理削除されていない有効レコードのみ反映
      final activeRecords = <String, ExpenseRecord>{};
      recordsMap.forEach((key, value) {
        if (!value.isDeleted) {
          activeRecords[key] = value;
        }
      });
      state = activeRecords;
    } catch (_) {
      state = {};
    }
  }

  /// 経費レコードの追加・更新 (upsert)
  Future<void> saveExpense(ExpenseRecord record) async {
    final newState = {...state, record.id: record};
    state = newState;
    await _repository.saveRecord(record);
  }

  /// 経費レコードの論理削除
  Future<void> deleteExpense(String id) async {
    final newState = Map<String, ExpenseRecord>.from(state);
    newState.remove(id);
    state = newState;
    await _repository.deleteRecord(id);
  }

  /// 重複登録のチェック (同一日付・同一金額・同一支払先または件名)
  bool isDuplicate(ExpenseRecord record) {
    final dateStr = DateFormat('yyyy-MM-dd').format(record.date);
    for (final existing in state.values) {
      if (existing.id == record.id || existing.isDeleted) continue;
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
  }) async {
    final now = settlementDate ?? DateTime.now();
    final Map<String, ExpenseRecord> updatedMap = Map.from(state);
    bool updated = false;

    for (final entry in state.entries) {
      final rec = entry.value;
      if (!rec.isDeleted && rec.isReimbursable && !rec.isSettled) {
        final settledRecord = rec.copyWith(
          isSettled: true,
          settlementMethod: settlementMethod,
          settlementDate: now,
          linkedSalaryId: linkedSalaryId,
          updatedAt: now,
        );
        updatedMap[entry.key] = settledRecord;
        await _repository.saveRecord(settledRecord);
        updated = true;
      }
    }

    if (updated) {
      state = updatedMap;
    }
  }

  /// 未完了タスク存在判定 (未精算の個人立替経費あり、または T番号形式不備あり)
  bool hasPendingTask({bool isCorporateMode = true}) {
    for (final rec in state.values) {
      if (rec.isDeleted) continue;
      if (isCorporateMode && rec.isReimbursable && !rec.isSettled) {
        return true;
      }
      if (!rec.isValidInvoiceNumber) {
        return true;
      }
    }
    return false;
  }
}

/// 経費データ Riverpod プロバイダ
final expenseProvider =
    StateNotifierProvider<ExpenseNotifier, Map<String, ExpenseRecord>>((ref) {
  final repo = ref.watch(expenseRepositoryProvider);
  return ExpenseNotifier(repo);
});

/// 🏢 定額固定費マスタ状態管理 Notifier
class FixedCostsNotifier extends StateNotifier<Map<String, FixedCostRecord>> {
  final ExpenseRepository _repository;

  FixedCostsNotifier(this._repository) : super({}) {
    loadFixedCosts();
  }

  /// Vaultから固定費マスタ全件読み込み (isDeleted == false のみ)
  Future<void> loadFixedCosts() async {
    try {
      final recordsMap = await _repository.loadFixedCostsMap();
      final activeRecords = <String, FixedCostRecord>{};
      recordsMap.forEach((key, value) {
        if (!value.isDeleted) {
          activeRecords[key] = value;
        }
      });
      state = activeRecords;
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

  /// 固定費マスタの削除
  Future<void> deleteFixedCost(String id) async {
    final newState = Map<String, FixedCostRecord>.from(state);
    newState.remove(id);
    state = newState;
    await _repository.deleteFixedCost(id);
  }
}

/// 固定費マスタ Riverpod プロバイダ
final fixedCostsProvider =
    StateNotifierProvider<FixedCostsNotifier, Map<String, FixedCostRecord>>(
        (ref) {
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

  /// 勘定科目マスタ選択肢の削除
  Future<void> removeCategory(String category) async {
    final updatedList =
        state.categories.where((c) => c != category).toList();
    final updated = state.copyWith(categories: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 定額固定費のさかのぼり自動起票ロジック (rollInFixedCosts)
  ///
  /// アプリ起動時および経費画面表示時に実行。
  /// 前回起票済み年月から当月までの未起票月をさかのぼり一括起票。
  /// 支払日が土日祝(holiday_jp)の場合は翌営業日(平日)へ自動後ろ倒し補正。
  Future<void> rollInFixedCosts({bool isCorporateMode = true}) async {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);

    final lastRollIn = state.lastRollInMonth ?? currentMonth;
    
    List<DateTime> targetMonths = [];
    DateTime pointer = DateTime(lastRollIn.year, lastRollIn.month, 1);

    if (state.lastRollInMonth == null) {
      targetMonths.add(currentMonth);
    } else {
      while (pointer.isBefore(currentMonth) ||
          pointer.isAtSameMomentAs(currentMonth)) {
        if (state.lastRollInMonth == null ||
            pointer.isAfter(DateTime(state.lastRollInMonth!.year,
                state.lastRollInMonth!.month, 1))) {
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

    final expenseNotifier = _ref.read(expenseProvider.notifier);

    for (final targetMonth in targetMonths) {
      final daysInMonth =
          DateTime(targetMonth.year, targetMonth.month + 1, 0).day;

      for (final fixedCost in fixedCostsMap.values) {
        if (fixedCost.isDeleted) continue;

        int targetDay = fixedCost.isMonthEnd ? daysInMonth : fixedCost.payDay;
        if (targetDay > daysInMonth) targetDay = daysInMonth;

        DateTime targetDate =
            DateTime(targetMonth.year, targetMonth.month, targetDay);

        // 休日後倒し補正 (土曜日 -> 月曜日 / 日曜日 -> 月曜日)
        while (targetDate.weekday == DateTime.saturday ||
            targetDate.weekday == DateTime.sunday) {
          targetDate = targetDate.add(const Duration(days: 1));
        }

        final dateKey = DateFormat('yyyyMMdd').format(targetDate);
        final expenseId = 'EXP-FIX-${fixedCost.id}-$dateKey';

        final currentExpenses = _ref.read(expenseProvider);
        if (currentExpenses.containsKey(expenseId)) continue;

        final newExpense = ExpenseRecord(
          id: expenseId,
          displayCode: expenseId,
          date: targetDate,
          title: fixedCost.title,
          amount: fixedCost.amount,
          category: fixedCost.category,
          vendor: fixedCost.vendor,
          invoiceNumber: fixedCost.invoiceNumber,
          taxRate: fixedCost.taxRate,
          taxAmount: fixedCost.taxAmount,
          isReimbursable: isCorporateMode ? fixedCost.defaultIsReimbursable : false,
          isSettled: false,
          settlementMethod: 'payroll',
          fixedCostMasterId: fixedCost.id,
          memo: fixedCost.memo != null ? '【自動起票】 ${fixedCost.memo}' : '【自動起票】',
        );

        await expenseNotifier.saveExpense(newExpense);
      }
    }

    final updatedSettings = state.copyWith(lastRollInMonth: currentMonth);
    state = updatedSettings;
    await _repository.saveSettings(updatedSettings);
  }
}

/// 経費設定 Riverpod プロバイダ
final expenseSettingsProvider =
    StateNotifierProvider<ExpenseSettingsNotifier, ExpenseSettings>((ref) {
  final repo = ref.watch(expenseRepositoryProvider);
  return ExpenseSettingsNotifier(repo, ref);
});
