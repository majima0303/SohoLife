import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';

/// 💰 販売・売上管理 Vault リポジトリ (SohoRecordRepository / SohoSettingsRepository 準拠)
class SalesRepository
    implements
        SohoRecordRepository<SalesRecord>,
        SohoSettingsRepository<SalesSettings> {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  SalesRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  String _resolveTenantId(String? tenantId) =>
      (tenantId != null && tenantId.isNotEmpty) ? tenantId : _tenantId;

  Future<Map<String, dynamic>> _loadRawSalesVault({String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final data = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultSales,
      tenantId: targetTenant,
    );
    if (data == null) {
      return {'records': <String, dynamic>{}, 'settings': <String, dynamic>{}};
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> _saveRawSalesVault(
    Map<String, dynamic> data, {
    String? tenantId,
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultSales,
      tenantId: targetTenant,
      data: data,
    );
  }

  // =========================================================================
  // 1. SohoRecordRepository<SalesRecord> 実装
  // =========================================================================

  /// 全販売レコード読み込み (削除済み除外・日付昇順)
  @override
  Future<List<SalesRecord>> loadAllRecords({String? tenantId}) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final recordsMap = raw['records'] as Map? ?? {};
    final list = <SalesRecord>[];

    for (final entry in recordsMap.entries) {
      try {
        final normalized = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(entry.value)) as Map,
        );
        final rec = SalesRecord.fromJson(normalized);
        if (!rec.isDeleted) {
          list.add(rec);
        }
      } catch (_) {}
    }

    list.sort((a, b) {
      final dateA = a.invoiceDate ?? a.estimateDate ?? a.createdAt;
      final dateB = b.invoiceDate ?? b.estimateDate ?? b.createdAt;
      return dateA.compareTo(dateB);
    });
    return list;
  }

  /// 販売レコードマップの読み込み（論理削除含む全件）
  Future<Map<String, SalesRecord>> loadRecordsMap({String? tenantId}) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final recordsMap = raw['records'] as Map? ?? {};
    final result = <String, SalesRecord>{};

    for (final entry in recordsMap.entries) {
      try {
        final normalized = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(entry.value)) as Map,
        );
        final rec = SalesRecord.fromJson(normalized);
        result[rec.id] = rec;
      } catch (_) {}
    }
    return result;
  }

  /// 販売レコードマップ全体の保存
  Future<void> saveRecordsMap(
    Map<String, SalesRecord> map, {
    String? tenantId,
  }) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final recordsJson = <String, dynamic>{};
    for (final entry in map.entries) {
      recordsJson[entry.key] = entry.value.toJson();
    }
    raw['records'] = recordsJson;
    await _saveRawSalesVault(raw, tenantId: tenantId);
  }

  /// 単一販売レコードの追加・更新 (upsert)
  @override
  Future<void> saveRecord(SalesRecord record, {String? tenantId}) async {
    final targetTenant = _resolveTenantId(
      (tenantId != null && tenantId.isNotEmpty) ? tenantId : record.tenantId,
    );
    final map = await loadRecordsMap(tenantId: targetTenant);
    map[record.id] = record.copyWith(tenantId: targetTenant);
    await saveRecordsMap(map, tenantId: targetTenant);
  }

  /// 販売レコードの論理削除 (softDelete)
  @override
  Future<void> deleteRecord(String id, {String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final map = await loadRecordsMap(tenantId: targetTenant);
    final record = map[id];
    if (record != null) {
      map[id] = record.copyWith(isDeleted: true, updatedAt: DateTime.now());
      await saveRecordsMap(map, tenantId: targetTenant);
    }
  }

  // =========================================================================
  // 2. SohoSettingsRepository<SalesSettings> 実装
  // =========================================================================

  @override
  Future<SalesSettings> loadSettings({String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final raw = await _loadRawSalesVault(tenantId: targetTenant);
    final settingsMap = raw['settings'] as Map? ?? {};
    if (settingsMap.isEmpty) {
      return SalesSettings(tenantId: targetTenant);
    }
    try {
      return SalesSettings.fromJson(Map<String, dynamic>.from(settingsMap));
    } catch (_) {
      return SalesSettings(tenantId: targetTenant);
    }
  }

  @override
  Future<void> saveSettings(SalesSettings settings, {String? tenantId}) async {
    final targetTenant = _resolveTenantId(
      (tenantId != null && tenantId.isNotEmpty) ? tenantId : settings.tenantId,
    );
    final raw = await _loadRawSalesVault(tenantId: targetTenant);
    raw['settings'] = settings.copyWith(tenantId: targetTenant).toJson();
    await _saveRawSalesVault(raw, tenantId: targetTenant);
  }

  // =========================================================================
  // 3. 後方互換エイリアス（段階移行用）
  // =========================================================================

  @Deprecated('Use loadAllRecords() instead.')
  Future<List<SalesRecord>> loadSalesRecords({String? tenantId}) =>
      loadAllRecords(tenantId: tenantId);

  @Deprecated('Use saveRecord() instead.')
  Future<void> saveSalesRecord(SalesRecord record, {String? tenantId}) =>
      saveRecord(record, tenantId: tenantId);

  @Deprecated('Use deleteRecord() instead.')
  Future<void> deleteSalesRecord(String id, {String? tenantId}) =>
      deleteRecord(id, tenantId: tenantId);

  @Deprecated('Use loadSettings() instead.')
  Future<SalesSettings> loadSalesSettings({String? tenantId}) =>
      loadSettings(tenantId: tenantId);

  @Deprecated('Use saveSettings() instead.')
  Future<void> saveSalesSettings(SalesSettings settings, {String? tenantId}) =>
      saveSettings(settings, tenantId: tenantId);
}

/// リポジトリ Provider
final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return SalesRepository(vaultStorage, tenantId: tenantId);
});
