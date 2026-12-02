import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/vault/vault_storage.dart';
import 'expense_model.dart';

/// 💾 経費モジュール リポジトリ (Vault 永続化 ＆ 電帳法分離ストレージ CRUD)
///
/// `spec_expense-v5.md` 確定仕様に100%準拠。
/// `vault_expenses` および `vault_fixed_costs` 領域に対する永続化・論理削除・監査アクセスを担当。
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
  // 4. 経費明細 (ExpenseRecord) CRUD & 論理削除
  // ==========================================

  /// すべての経費明細を取得 (ID -> ExpenseRecord マップ, 論理削除含む全データ)
  Future<Map<String, ExpenseRecord>> loadAllExpensesMapIncludingDeleted() async {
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

  /// 有効な経費明細を取得 (ID -> ExpenseRecord マップ, isDeleted == false のみ)
  Future<Map<String, ExpenseRecord>> loadExpensesMap() async {
    final allMap = await loadAllExpensesMapIncludingDeleted();
    final Map<String, ExpenseRecord> activeMap = {};
    for (final entry in allMap.entries) {
      if (!entry.value.isDeleted) {
        activeMap[entry.key] = entry.value;
      }
    }
    return activeMap;
  }

  /// 有効な経費明細をリストで取得 (日付降順)
  Future<List<ExpenseRecord>> fetchAllRecords() async {
    final map = await loadExpensesMap();
    final list = map.values.toList();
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

  /// 経費明細の作成・更新 (upsert)
  Future<void> saveRecord(ExpenseRecord record) async {
    final map = await loadAllExpensesMapIncludingDeleted();
    map[record.id] = record;
    await saveExpensesMap(map);
  }

  /// 経費明細の論理削除 (soft delete & 不可逆監査ログの刻印)
  Future<void> deleteRecord(String id, {String operatorUserId = 'owner', String? reason}) async {
    final map = await loadAllExpensesMapIncludingDeleted();
    final existing = map[id];
    if (existing != null) {
      final auditLog = ExpenseAuditLog(
        id: 'AUDIT-${DateTime.now().millisecondsSinceEpoch}',
        timestamp: DateTime.now(),
        operatorUserId: operatorUserId,
        action: AuditActionType.softDelete,
        snapshotBefore: existing.toJson(),
        reason: reason ?? 'ユーザーによる明細の論理削除',
      );

      final updatedLogs = List<ExpenseAuditLog>.from(existing.auditLogs)..add(auditLog);

      final deletedRecord = existing.copyWith(
        isDeleted: true,
        auditLogs: updatedLogs,
      );

      map[id] = deletedRecord;
      await saveExpensesMap(map);
    }
  }

  /// 指定年月 (例: 2026年12月) の有効経費明細リストを取得 (日付降順)
  Future<List<ExpenseRecord>> fetchMonthlyRecords(int year, int month) async {
    final list = await fetchAllRecords();
    return list
        .where((r) => r.date.year == year && r.date.month == month)
        .toList();
  }

  // ==========================================
  // 5. 定額固定費マスタ (FixedCostRecord) CRUD
  // ==========================================

  /// すべての定額固定費マスタを取得 (isDeleted == false のみ)
  Future<Map<String, FixedCostRecord>> loadFixedCostsMap() async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is! Map<String, dynamic>) {
      return <String, FixedCostRecord>{};
    }

    final Map<String, FixedCostRecord> result = {};
    for (final entry in listJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        final fc = FixedCostRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (!fc.isDeleted) {
          result[entry.key] = fc;
        }
      }
    }
    return result;
  }

  /// すべての定額固定費マスタをリストで取得
  Future<List<FixedCostRecord>> fetchAllFixedCosts() async {
    final map = await loadFixedCostsMap();
    return map.values.toList();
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
    map[record.id] = record;
    await saveFixedCostsMap(map);
  }

  /// 定額固定費マスタの論理削除
  Future<void> deleteFixedCost(String id) async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is Map<String, dynamic> && listJson.containsKey(id)) {
      final existingJson = listJson[id];
      if (existingJson is Map<String, dynamic>) {
        final fc = FixedCostRecord.fromJson(Map<String, dynamic>.from(existingJson));
        final deletedFc = fc.copyWith(isDeleted: true);
        listJson[id] = deletedFc.toJson();
        raw['fixed_costs'] = listJson;
        await _saveRawFixedCostsVault(raw);
      }
    }
  }

  // ==========================================
  // 6. 電帳法 証憑分離ストレージ (receipt_blobs) 低レベル CRUD
  // ==========================================

  /// 証憑バイナリデータ (Base64等) の保存
  Future<void> saveReceiptBlob(String receiptId, String blobData) async {
    final raw = await _loadRawExpensesVault();
    final blobs = (raw['receipt_blobs'] as Map<String, dynamic>?) ?? {};
    blobs[receiptId] = blobData;
    raw['receipt_blobs'] = blobs;
    await _saveRawExpensesVault(raw);
  }

  /// 証憑バイナリデータの読み込み
  Future<String?> loadReceiptBlob(String receiptId) async {
    final raw = await _loadRawExpensesVault();
    final blobs = raw['receipt_blobs'];
    if (blobs is Map<String, dynamic>) {
      return blobs[receiptId] as String?;
    }
    return null;
  }
}

/// 経費リポジトリ Riverpod Provider
final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return ExpenseRepository(vaultStorage);
});
