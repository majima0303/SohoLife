import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_model.dart';

/// 納税一括データバンドル型定義
typedef TaxPaymentBundle = ({
  TaxPaymentSettings settings,
  List<TaxPaymentRecord> records,
});

/// 🏛️ 納税モジュール永続化リポジトリ (SohoAggregateRepository<TaxPaymentBundle> 準拠)
class TaxPaymentRepository
    implements SohoAggregateRepository<TaxPaymentBundle> {
  final VaultStorage _vault;
  final String _tenantId;

  TaxPaymentRepository(this._vault, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  @override
  Future<TaxPaymentBundle> loadAll() async {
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

  @override
  Future<void> saveAll(TaxPaymentBundle bundle) async {
    final recordsMap = <String, dynamic>{};
    for (final rec in bundle.records) {
      recordsMap[rec.id] = rec.toJson();
    }

    await _vault.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultTaxPayment,
      tenantId: _tenantId,
      data: {'settings': bundle.settings.toJson(), 'records': recordsMap},
    );
  }
}

final taxPaymentRepositoryProvider = Provider<TaxPaymentRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return TaxPaymentRepository(vault, tenantId: tenantId);
});
