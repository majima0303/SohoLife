import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';

/// 💾 経費モジュール リポジトリ (SohoRecordRepository / SohoSettingsRepository 準拠)
class ExpenseRepository
    implements
        SohoRecordRepository<ExpenseRecord>,
        SohoSettingsRepository<ExpenseSettings> {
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
  // 3. SohoSettingsRepository<ExpenseSettings> 実装
  // =========================================================================

  @override
  Future<ExpenseSettings> loadSettings() async {
    final raw = await _loadRawExpensesVault();
    final settingsJson = raw['settings'];
    if (settingsJson is Map) {
      return ExpenseSettings.fromJson(Map<String, dynamic>.from(settingsJson));
    }
    return ExpenseSettings();
  }

  @override
  Future<void> saveSettings(ExpenseSettings settings) async {
    final raw = await _loadRawExpensesVault();
    raw['settings'] = settings.toJson();
    await _saveRawExpensesVault(raw);
  }

  // =========================================================================
  // 4. SohoRecordRepository<ExpenseRecord> 実装
  // =========================================================================

  /// すべての経費明細を取得 (ID -> ExpenseRecord マップ, 論理削除含む全データ)
  Future<Map<String, ExpenseRecord>> loadAllRecordsMapIncludingDeleted() async {
    final raw = await _loadRawExpensesVault();
    final recordsJson = raw['records'];
    if (recordsJson is! Map) {
      return <String, ExpenseRecord>{};
    }

    final Map<String, ExpenseRecord> result = {};
    for (final entry in recordsJson.entries) {
      if (entry.value is Map) {
        result[entry.key.toString()] = ExpenseRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return result;
  }

  /// 有効な経費明細を Map 形式で取得 (`isDeleted == false` のみ)
  Future<Map<String, ExpenseRecord>> loadRecordsMap() async {
    final allMap = await loadAllRecordsMapIncludingDeleted();
    final Map<String, ExpenseRecord> activeMap = {};
    for (final entry in allMap.entries) {
      if (!entry.value.isDeleted) {
        activeMap[entry.key] = entry.value;
      }
    }
    return activeMap;
  }

  /// 有効な経費明細一覧を取得 (日付降順)
  @override
  Future<List<ExpenseRecord>> loadAllRecords() async {
    final map = await loadRecordsMap();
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

  @override
  Future<void> saveRecord(ExpenseRecord record) async {
    final map = await loadAllRecordsMapIncludingDeleted();
    map[record.id] = record.copyWith(tenantId: _tenantId);
    await saveExpensesMap(map);
  }

  /// 経費明細の論理削除 (soft delete & 不可逆監査ログの刻印)
  @override
  Future<void> deleteRecord(
    String id, {
    String operatorUserId = 'owner',
    String? reason,
  }) async {
    final map = await loadAllRecordsMapIncludingDeleted();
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

  // =========================================================================
  // 5. 定額固定費マスタ (FixedCostRecord) CRUD
  // =========================================================================

  /// 有効な定額固定費マスタを Map 形式で取得 (`isDeleted == false` のみ)
  Future<Map<String, FixedCostRecord>> loadFixedCostsMap() async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is! Map) {
      return <String, FixedCostRecord>{};
    }

    final Map<String, FixedCostRecord> result = {};
    for (final entry in listJson.entries) {
      if (entry.value is Map) {
        final fc = FixedCostRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (!fc.isDeleted) {
          result[entry.key.toString()] = fc;
        }
      }
    }
    return result;
  }

  /// 有効な定額固定費マスタ一覧を取得
  Future<List<FixedCostRecord>> loadAllFixedCosts() async {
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
    map[record.id] = record.copyWith(tenantId: _tenantId);
    await saveFixedCostsMap(map);
  }

  /// 定額固定費マスタの論理削除
  Future<void> deleteFixedCost(String id) async {
    final raw = await _loadRawFixedCostsVault();
    final listJson = raw['fixed_costs'];
    if (listJson is Map && listJson.containsKey(id)) {
      final existingJson = listJson[id];
      if (existingJson is Map) {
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

  // =========================================================================
  // 6. 後方互換エイリアス（段階移行用）
  // =========================================================================

  @Deprecated('Use loadRecordsMap() instead.')
  Future<Map<String, ExpenseRecord>> loadExpensesMap() => loadRecordsMap();

  @Deprecated('Use loadAllRecords() instead.')
  Future<List<ExpenseRecord>> fetchAllRecords() => loadAllRecords();

  @Deprecated('Use loadAllFixedCosts() instead.')
  Future<List<FixedCostRecord>> fetchAllFixedCosts() => loadAllFixedCosts();
}

/// 経費リポジトリ Riverpod Provider
final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return ExpenseRepository(vaultStorage, tenantId: tenantId);
});
