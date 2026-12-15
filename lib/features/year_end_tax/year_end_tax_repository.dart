import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_model.dart';

/// 📑 年末調整リポジトリ (vault_year_end_tax_{tenantId})
class YearEndTaxRepository {
  YearEndTaxRepository(this._storage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  final VaultStorage _storage;
  final String _tenantId;
  static const String _recordsKey = 'year_end_tax_records';

  Future<List<YearEndTaxRecord>> loadAllRecords() async {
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
          .where((r) => !r.isDeleted)
          .toList();
    } catch (_) {
      return [];
    }
  }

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
