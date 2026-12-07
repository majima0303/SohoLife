import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import 'tax_payment_model.dart';

/// 🏛️ 納税モジュール永続化リポジトリ (`vault_tax_payment` 管理)
class TaxPaymentRepository {
  final VaultStorage _vault;

  TaxPaymentRepository(this._vault);

  Future<({TaxPaymentSettings settings, List<TaxPaymentRecord> records})>
  loadAll() async {
    final raw = await _vault.readVault(VaultStorage.vaultTaxPayment);
    if (raw == null) {
      return (
        settings: const TaxPaymentSettings(),
        records: <TaxPaymentRecord>[],
      );
    }

    final settingsMap = raw['settings'];
    final settings = settingsMap is Map
        ? TaxPaymentSettings.fromJson(Map<String, dynamic>.from(settingsMap))
        : const TaxPaymentSettings();

    final rawList = raw['records'];
    final records = <TaxPaymentRecord>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map) {
          records.add(
            TaxPaymentRecord.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return (settings: settings, records: records);
  }

  Future<void> saveAll({
    required TaxPaymentSettings settings,
    required List<TaxPaymentRecord> records,
  }) async {
    await _vault.writeVault(VaultStorage.vaultTaxPayment, {
      'settings': settings.toJson(),
      'records': records.map((r) => r.toJson()).toList(),
      'lastUpdatedAt': DateTime.now().toIso8601String(),
    });
  }
}

final taxPaymentRepositoryProvider = Provider<TaxPaymentRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  return TaxPaymentRepository(vault);
});
