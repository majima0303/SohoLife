import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_model.dart';

/// 📑 年末調整リポジトリ (SohoRecordRepository<YearEndTaxRecord> 準拠)
class YearEndTaxRepository implements SohoRecordRepository<YearEndTaxRecord> {
  YearEndTaxRepository(this._storage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  final VaultStorage _storage;
  final String _tenantId;
  static const String _recordsKey = 'year_end_tax_records';

  Future<List<YearEndTaxRecord>> _loadRawAllRecordsIncludingDeleted() async {
    final vaultData = await _storage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultYearEndTax,
      tenantId: _tenantId,
    );
    if (vaultData == null || vaultData[_recordsKey] is! List) return [];
    try {
      final rawList = vaultData[_recordsKey] as List<dynamic>;
      return rawList
          .map(
            (e) =>
                YearEndTaxRecord.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<YearEndTaxRecord>> loadAllRecords() async {
    final all = await _loadRawAllRecordsIncludingDeleted();
    return all.where((r) => !r.isDeleted).toList();
  }

  @override
  Future<void> saveRecord(YearEndTaxRecord record) async {
    final all = await _loadRawAllRecordsIncludingDeleted();
    final idx = all.indexWhere((r) => r.id == record.id);
    final updated = record.copyWith(tenantId: _tenantId);
    if (idx == -1) {
      all.add(updated);
    } else {
      all[idx] = updated;
    }
    await saveAllRecords(all);
  }

  @override
  Future<void> deleteRecord(String id) async {
    final all = await _loadRawAllRecordsIncludingDeleted();
    final idx = all.indexWhere((r) => r.id == id);
    if (idx != -1) {
      all[idx] = all[idx].copyWith(
        isDeleted: true,
        updatedAt: DateTime.now(),
        version: all[idx].version + 1,
      );
      await saveAllRecords(all);
    }
  }

  /// 一括保存（全レコードリストの永続化）
  Future<void> saveAllRecords(List<YearEndTaxRecord> records) async {
    await _storage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultYearEndTax,
      tenantId: _tenantId,
      data: {
        'updatedAt': DateTime.now().toIso8601String(),
        _recordsKey: records.map((r) => r.toJson()).toList(),
      },
    );
  }
}

final yearEndTaxRepositoryProvider = Provider<YearEndTaxRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return YearEndTaxRepository(vault, tenantId: tenantId);
});
