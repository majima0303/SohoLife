import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_model.dart';

/// 🏛️ 納税モジュール永続化リポジトリ (vault_tax_payment_{tenantId} 管理)
class TaxPaymentRepository {
  final VaultStorage _vault;
  final String _tenantId;

  TaxPaymentRepository(this._vault, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  Future<({TaxPaymentSettings settings, List<TaxPaymentRecord> records})>
  loadAll() async {
    final raw = await _vault.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultTaxPayment,
      tenantId: _tenantId,
    );
    if (raw == null) {
      return (
        settings: const TaxPaymentSettings(),
        records: <TaxPaymentRecord>[],
      );
    }

    final settingsRaw = raw['settings'];
    final settings = settingsRaw is Map
        ? TaxPaymentSettings.fromJson(Map<String, dynamic>.from(settingsRaw))
        : const TaxPaymentSettings();

    final records = <TaxPaymentRecord>[];
    final recordsRaw = raw['records'];
    if (recordsRaw is Map) {
      recordsRaw.forEach((_, value) {
        if (value is Map) {
          final rec = TaxPaymentRecord.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (!rec.isDeleted) {
            records.add(rec);
          }
        }
      });
    } else if (recordsRaw is List) {
      for (final value in recordsRaw) {
        if (value is Map) {
          final rec = TaxPaymentRecord.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (!rec.isDeleted) {
            records.add(rec);
          }
        }
      }
    }

    records.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return (settings: settings, records: records);
  }

  Future<void> saveAll({
    required TaxPaymentSettings settings,
    required List<TaxPaymentRecord> records,
  }) async {
    final recordsMap = <String, dynamic>{};
    for (final rec in records) {
      recordsMap[rec.id] = rec.toJson();
    }

    await _vault.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultTaxPayment,
      tenantId: _tenantId,
      data: {'settings': settings.toJson(), 'records': recordsMap},
    );
  }
}

final taxPaymentRepositoryProvider = Provider<TaxPaymentRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return TaxPaymentRepository(vault, tenantId: tenantId);
});
