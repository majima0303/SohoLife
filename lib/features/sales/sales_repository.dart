import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';

/// 💰 販売・売上管理 Vault リポジトリ (SalesRepository / テナント単位一意Vault対応)
class SalesRepository {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  SalesRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  Future<Map<String, dynamic>> _loadRawSalesVault({String? tenantId}) async {
    final targetTenant = (tenantId != null && tenantId.isNotEmpty)
        ? tenantId
        : _tenantId;
    final data = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultSales,
      tenantId: targetTenant,
    );
    return data ?? <String, dynamic>{};
  }

  Future<void> _saveRawSalesVault(
    Map<String, dynamic> rawData, {
    String? tenantId,
  }) async {
    final targetTenant = (tenantId != null && tenantId.isNotEmpty)
        ? tenantId
        : _tenantId;
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultSales,
      tenantId: targetTenant,
      data: rawData,
    );
  }

  /// 販売モジュール設定読み込み
  Future<SalesSettings> loadSalesSettings({String? tenantId}) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final settingsJson = raw['settings'];
    if (settingsJson is Map) {
      return SalesSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(settingsJson)) as Map),
      );
    }
    return SalesSettings();
  }

  /// 販売モジュール設定保存
  Future<void> saveSalesSettings(
    SalesSettings settings, {
    String? tenantId,
  }) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    raw['settings'] = settings.toJson();
    await _saveRawSalesVault(raw, tenantId: tenantId);
  }

  /// 全販売レコード読み込み (削除済み除外)
  Future<List<SalesRecord>> loadSalesRecords({String? tenantId}) async {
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

  /// 販売レコード作成・更新 (upsert)
  Future<void> saveSalesRecord(SalesRecord record, {String? tenantId}) async {
    final targetTenant = (tenantId != null && tenantId.isNotEmpty)
        ? tenantId
        : _tenantId;
    final raw = await _loadRawSalesVault(tenantId: targetTenant);
    final recordsMap = raw['records'] is Map
        ? Map<String, dynamic>.from(raw['records'] as Map)
        : <String, dynamic>{};

    recordsMap[record.id] = record.toJson();
    raw['records'] = recordsMap;
    await _saveRawSalesVault(raw, tenantId: targetTenant);
  }

  /// 販売レコード論理削除 (soft delete)
  Future<void> deleteSalesRecord(String id, {String? tenantId}) async {
    final raw = await _loadRawSalesVault(tenantId: tenantId);
    final recordsMap = raw['records'] is Map
        ? Map<String, dynamic>.from(raw['records'] as Map)
        : <String, dynamic>{};

    if (recordsMap.containsKey(id) && recordsMap[id] is Map) {
      final normalized = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(recordsMap[id])) as Map,
      );
      final rec = SalesRecord.fromJson(normalized)
          .copyWith(isDeleted: true, updatedAt: DateTime.now());
      recordsMap[id] = rec.toJson();
      raw['records'] = recordsMap;
      await _saveRawSalesVault(raw, tenantId: tenantId);
    }
  }
}

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return SalesRepository(vaultStorage, tenantId: tenantId);
});
