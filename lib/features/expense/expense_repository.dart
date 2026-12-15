import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';

/// 💾 経費モジュール リポジトリ (Vault 永続化 ＆ 電帳法監査対応 / テナント一意Vault)
class ExpenseRepository {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  ExpenseRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  // =========================================================================
  // 1. 経費 Vault (vault_expenses_{tenantId}) 低レベルアクセス
  // =========================================================================

  Future<Map<String, dynamic>> _loadRawExpensesVault() async {
    final data = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultExpenses,
      tenantId: _tenantId,
    );
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawExpensesVault(Map<String, dynamic> rawData) async {
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultExpenses,
      tenantId: _tenantId,
      data: rawData,
    );
  }

  // =========================================================================
  // 2. 定額固定費 Vault (vault_fixed_costs_{tenantId}) 低レベルアクセス
  // =========================================================================

  Future<Map<String, dynamic>> _loadRawFixedCostsVault() async {
    final data = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultFixedCosts,
      tenantId: _tenantId,
    );
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawFixedCostsVault(Map<String, dynamic> rawData) async {
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultFixedCosts,
      tenantId: _tenantId,
      data: rawData,
    );
  }

  // =========================================================================
  // 3. 経費設定情報 (ExpenseSettings) CRUD
  // =========================================================================

  Future<ExpenseSettings> loadSettings() async {
    final raw = await _loadRawExpensesVault();
    final settingsJson = raw['settings'];
    if (settingsJson is Map<String, dynamic>) {
      return ExpenseSettings.fromJson(settingsJson);
    }
    return ExpenseSettings();
  }

  Future<void> saveSettings(ExpenseSettings settings) async {
    final raw = await _loadRawExpensesVault();
    raw['settings'] = settings.toJson();
    await _saveRawExpensesVault(raw);
  }

  // =========================================================================
  // 4. 経費明細 (ExpenseRecord) CRUD & 論理削除（電帳法監査ログ刻印）
  // =========================================================================

  Future<Map<String, ExpenseRecord>>
  loadAllExpensesMapIncludingDeleted() async {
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

  Future<List<ExpenseRecord>> fetchAllRecords() async {
    final map = await loadExpensesMap();
    final list = map.values.toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> saveExpensesMap(Map<String, ExpenseRecord> map) async {
    final raw = await _loadRawExpensesVault();
    final Map<String, dynamic> recordsJson = {};
    for (final entry in map.entries) {
      recordsJson[entry.key] = entry.value.toJson();
    }
    raw['records'] = recordsJson;
    await _saveRawExpensesVault(raw);
  }

  Future<void> saveRecord(ExpenseRecord record) async {
    final map = await loadAllExpensesMapIncludingDeleted();
    map[record.id] = record;
    await saveExpensesMap(map);
  }

  /// 経費明細の論理削除 (soft delete & 不可逆監査ログの刻印)
  Future<void> deleteRecord(
    String id, {
    String operatorUserId = 'owner',
    String? reason,
  }) async {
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

      final updatedLogs = List<ExpenseAuditLog>.from(existing.auditLogs)
        ..add(auditLog);

      final deletedRecord = existing.copyWith(
        isDeleted: true,
        auditLogs: updatedLogs,
      );

      map[id] = deletedRecord;
      await saveExpensesMap(map);
    }
  }

  Future<List<ExpenseRecord>> fetchMonthlyRecords(int year, int month) async {
    final list = await fetchAllRecords();
    return list
        .where((r) => r.date.year == year && r.date.month == month)
        .toList();
  }

  // =========================================================================
  // 5. 定額固定費マスタ (FixedCostRecord) CRUD
  // =========================================================================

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

  Future<List<FixedCostRecord>> fetchAllFixedCosts() async {
    final map = await loadFixedCostsMap();
    return map.values.toList();
  }

  Future<void> saveFixedCostsMap(Map<String, FixedCostRecord> map) async {
    final raw = await _loadRawFixedCostsVault();
    final Map<String, dynamic> listJson = {};
    for (final entry in map.entries) {
      listJson[entry.key] = entry.value.toJson();
    }
    raw['fixed_costs'] = listJson;
    await _saveRawFixedCostsVault(raw);
  }

  Future<void> saveFixedCost(FixedCostRecord record) async {
    final map = await loadFixedCostsMap();
    map[record.id] = record;
    await saveFixedCostsMap(map);
  }

  Future<void> deleteFixedCost(String id) async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is Map<String, dynamic> && listJson.containsKey(id)) {
      final existingJson = listJson[id];
      if (existingJson is Map<String, dynamic>) {
        final fc = FixedCostRecord.fromJson(
          Map<String, dynamic>.from(existingJson),
        );
        final deletedFc = fc.copyWith(isDeleted: true);
        listJson[id] = deletedFc.toJson();
        raw['fixed_costs'] = listJson;
        await _saveRawFixedCostsVault(raw);
      }
    }
  }
}

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return ExpenseRepository(vaultStorage, tenantId: tenantId);
});
