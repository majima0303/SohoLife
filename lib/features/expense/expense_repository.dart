import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/vault/vault_storage.dart';
import 'expense_model.dart';

/// 💾 経費モジュール リポジトリ (Vault 永続化 ＆ CRUD 操作)
///
/// `spec_expense-v3.md` 確定仕様 ＆ `spec_core-v3.md` メタデータ/論理削除規約に100%準拠。
/// `vault_expenses` および `vault_fixed_costs` 領域に対する永続化・アクセスを担当。
class ExpenseRepository {
  final VaultStorage _vaultStorage;

  ExpenseRepository(this._vaultStorage);

  // ==========================================
  // 1. 経費 Vault (vault_expenses) 低レベルアクセス
  // ==========================================

  Future<Map<String, dynamic>> _loadRawExpensesVault() async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultExpenses);
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawExpensesVault(Map<String, dynamic> rawData) async {
    await _vaultStorage.writeVault(VaultStorage.vaultExpenses, rawData);
  }

  // ==========================================
  // 2. 定額固定費 Vault (vault_fixed_costs) 低レベルアクセス
  // ==========================================

  Future<Map<String, dynamic>> _loadRawFixedCostsVault() async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultFixedCosts);
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawFixedCostsVault(Map<String, dynamic> rawData) async {
    await _vaultStorage.writeVault(VaultStorage.vaultFixedCosts, rawData);
  }

  // ==========================================
  // 3. 経費設定情報 (ExpenseSettings) CRUD
  // ==========================================

  /// 経費設定の取得
  Future<ExpenseSettings> loadSettings() async {
    final raw = await _loadRawExpensesVault();
    final settingsJson = raw['settings'];
    if (settingsJson is Map<String, dynamic>) {
      return ExpenseSettings.fromJson(settingsJson);
    }
    return ExpenseSettings();
  }

  /// 経費設定の保存
  Future<void> saveSettings(ExpenseSettings settings) async {
    final raw = await _loadRawExpensesVault();
    raw['settings'] = settings.toJson();
    await _saveRawExpensesVault(raw);
  }

  // ==========================================
  // 4. 経費明細 (ExpenseRecord) CRUD
  // ==========================================

  /// すべての経費明細を取得 (ID -> ExpenseRecord マップ、論理削除含む)
  Future<Map<String, ExpenseRecord>> loadExpensesMap() async {
    final raw = await _loadRawExpensesVault();
    final recordsJson = raw['records'];
    if (recordsJson is! Map<String, dynamic>) {
      return <String, ExpenseRecord>{};
    }

    final Map<String, ExpenseRecord> result = {};
    for (final entry in recordsJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = ExpenseRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return result;
  }

  /// 有効な経費明細のみを取得（isDeleted == false、日付降順）
  Future<List<ExpenseRecord>> fetchAllRecords() async {
    final map = await loadExpensesMap();
    final list = map.values.where((r) => !r.isDeleted).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// 全経費明細マップの一括保存
  Future<void> saveExpensesMap(Map<String, ExpenseRecord> map) async {
    final raw = await _loadRawExpensesVault();
    final Map<String, dynamic> recordsJson = {};
    for (final entry in map.entries) {
      recordsJson[entry.key] = entry.value.toJson();
    }
    raw['records'] = recordsJson;
    await _saveRawExpensesVault(raw);
  }

  /// 経費明細の作成・更新 (upsert: メタデータ更新日時・リビジョン刻印)
  Future<void> saveRecord(ExpenseRecord record) async {
    final map = await loadExpensesMap();
    final updated = record.copyWith(
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );
    map[updated.id] = updated;
    await saveExpensesMap(map);
  }

  /// 経費明細の論理削除 (isDeleted: true)
  Future<void> deleteRecord(String id) async {
    final map = await loadExpensesMap();
    final existing = map[id];
    if (existing != null) {
      final deleted = existing.copyWith(
        isDeleted: true,
        updatedAt: DateTime.now(),
        version: existing.version + 1,
      );
      map[id] = deleted;
      await saveExpensesMap(map);
    }
  }

  /// 物理消去（ゴミ箱を空にする）
  Future<void> purgeTrash() async {
    final map = await loadExpensesMap();
    map.removeWhere((key, record) => record.isDeleted);
    await saveExpensesMap(map);
  }

  /// 論理削除件数のカウント
  Future<int> countLogicalDeletedRecords() async {
    final map = await loadExpensesMap();
    return map.values.where((r) => r.isDeleted).length;
  }

  /// 指定年月 (例: 2026年12月) の有効な経費明細リストを取得 (日付降順)
  Future<List<ExpenseRecord>> fetchMonthlyRecords(int year, int month) async {
    final list = await fetchAllRecords();
    return list
        .where((r) => r.date.year == year && r.date.month == month)
        .toList();
  }

  // ==========================================
  // 5. 定額固定費マスタ (FixedCostRecord) CRUD
  // ==========================================

  /// すべての定額固定費マスタを取得 (ID -> FixedCostRecord マップ、論理削除含む)
  Future<Map<String, FixedCostRecord>> loadFixedCostsMap() async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is! Map<String, dynamic>) {
      return <String, FixedCostRecord>{};
    }

    final Map<String, FixedCostRecord> result = {};
    for (final entry in listJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = FixedCostRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return result;
  }

  /// 有効な定額固定費マスタをリストで取得（isDeleted == false）
  Future<List<FixedCostRecord>> fetchAllFixedCosts() async {
    final map = await loadFixedCostsMap();
    return map.values.where((r) => !r.isDeleted).toList();
  }

  /// 全固定費マスタマップの一括保存
  Future<void> saveFixedCostsMap(Map<String, FixedCostRecord> map) async {
    final raw = await _loadRawFixedCostsVault();
    final Map<String, dynamic> listJson = {};
    for (final entry in map.entries) {
      listJson[entry.key] = entry.value.toJson();
    }
    raw['fixed_costs'] = listJson;
    await _saveRawFixedCostsVault(raw);
  }

  /// 定額固定費マスタの作成・更新 (upsert)
  Future<void> saveFixedCost(FixedCostRecord record) async {
    final map = await loadFixedCostsMap();
    final updated = record.copyWith(
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );
    map[updated.id] = updated;
    await saveFixedCostsMap(map);
  }

  /// 定額固定費マスタの論理削除 (isDeleted: true)
  Future<void> deleteFixedCost(String id) async {
    final map = await loadFixedCostsMap();
    final existing = map[id];
    if (existing != null) {
      final deleted = existing.copyWith(
        isDeleted: true,
        updatedAt: DateTime.now(),
        version: existing.version + 1,
      );
      map[id] = deleted;
      await saveFixedCostsMap(map);
    }
  }
}

/// 経費リポジトリ Riverpod Provider
final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return ExpenseRepository(vaultStorage);
});
