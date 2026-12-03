import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import 'sales_model.dart';

import 'package:flutter/foundation.dart';

/// 💰 販売・売上管理 Vault リポジトリ (SalesRepository)
class SalesRepository {
  final VaultStorage _vaultStorage;

  SalesRepository(this._vaultStorage);

  String _getSalesVaultKey(String tenantId) => 'vault_sales_$tenantId';

  Future<Map<String, dynamic>> _loadRawSalesVault({
    String tenantId = 'default-tenant',
  }) async {
    final data = await _vaultStorage.readVault(_getSalesVaultKey(tenantId));
    if (data == null) {
      return {'records': <String, dynamic>{}, 'settings': <String, dynamic>{}};
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> _saveRawSalesVault(
    Map<String, dynamic> data, {
    String tenantId = 'default-tenant',
  }) async {
    await _vaultStorage.writeVault(_getSalesVaultKey(tenantId), data);
  }

  /// 全販売レコード読み込み (削除済み除外)
  Future<List<SalesRecord>> loadSalesRecords({
    String tenantId = 'default-tenant',
  }) async {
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

    // 日付昇順ソート (請求日 invoiceDate > 見積日 estimateDate > createdAt)
    list.sort((a, b) {
      final dateA = a.invoiceDate ?? a.estimateDate ?? a.createdAt;
      final dateB = b.invoiceDate ?? b.estimateDate ?? b.createdAt;
      return dateA.compareTo(dateB);
    });
    return list;
  }

  /// 販売レコードマップの読み込み
  Future<Map<String, SalesRecord>> loadSalesRecordsMap({
    String tenantId = 'default-tenant',
  }) async {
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
  Future<void> saveSalesRecordsMap(
    Map<String, SalesRecord> map, {
    String tenantId = 'default-tenant',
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
  Future<void> saveSalesRecord(SalesRecord record) async {
    final map = await loadSalesRecordsMap(tenantId: record.tenantId);
    map[record.id] = record;
    await saveSalesRecordsMap(map, tenantId: record.tenantId);
  }

  /// 販売レコードの論理削除 (softDelete)
  Future<void> deleteSalesRecord(
    String id, {
    String tenantId = 'default-tenant',
  }) async {
    final map = await loadSalesRecordsMap(tenantId: tenantId);
    final record = map[id];
    if (record != null) {
      map[id] = record.copyWith(isDeleted: true, updatedAt: DateTime.now());
      await saveSalesRecordsMap(map, tenantId: tenantId);
    }
  }

  /// 販売設定の読み込み
  Future<SalesSettings> loadSalesSettings({
    String tenantId = 'default-tenant',
  }) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final settingsMap = raw['settings'] as Map? ?? {};
    if (settingsMap.isEmpty) {
      return SalesSettings(tenantId: tenantId);
    }
    try {
      return SalesSettings.fromJson(Map<String, dynamic>.from(settingsMap));
    } catch (_) {
      return SalesSettings(tenantId: tenantId);
    }
  }

  /// 販売設定の保存
  Future<void> saveSalesSettings(SalesSettings settings) async {
    final raw = await _loadRawSalesVault(tenantId: settings.tenantId);
    raw['settings'] = settings.toJson();
    await _saveRawSalesVault(raw, tenantId: settings.tenantId);
  }
}

/// リポジトリ Provider
final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return SalesRepository(vaultStorage);
});
