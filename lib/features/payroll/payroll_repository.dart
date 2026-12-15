import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'payroll_model.dart';

/// 給与一括データバンドル型定義
typedef PayrollBundle = ({
  PayrollSettings settings,
  Map<String, UserPayrollMaster> masters,
  List<PayrollRecord> records,
});

/// 🗄️ 給与モジュール永続化リポジトリ (SohoAggregateRepository<PayrollBundle> 準拠)
class PayrollRepository implements SohoAggregateRepository<PayrollBundle> {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  PayrollRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  @override
  Future<PayrollBundle> loadAll() async {
    try {
      final raw = await _vaultStorage.readVaultForTenant(
        baseVaultKey: VaultStorage.vaultPayroll,
        tenantId: _tenantId,
      );
      if (raw == null) {
        return (
          settings: const PayrollSettings(),
          masters: <String, UserPayrollMaster>{},
          records: <PayrollRecord>[],
        );
      }

      final settingsRaw = raw['settings'];
      final settings = settingsRaw is Map
          ? PayrollSettings.fromJson(Map<String, dynamic>.from(settingsRaw))
          : const PayrollSettings();

      final masters = <String, UserPayrollMaster>{};
      final mastersRaw = raw['masters'];
      if (mastersRaw is Map) {
        mastersRaw.forEach((key, value) {
          if (value is Map) {
            final master = UserPayrollMaster.fromJson(
              Map<String, dynamic>.from(value),
            );
            if (!master.isDeleted) {
              masters[master.targetUserId] = master;
            }
          }
        });
      }

      final records = <PayrollRecord>[];
      final recordsRaw = raw['records'];
      if (recordsRaw is Map) {
        recordsRaw.forEach((_, value) {
          if (value is Map) {
            final record = PayrollRecord.fromJson(
              Map<String, dynamic>.from(value),
            );
            if (!record.isDeleted) {
              records.add(record);
            }
          }
        });
      }

      records.sort((a, b) => a.monthKey.compareTo(b.monthKey));
      return (settings: settings, masters: masters, records: records);
    } catch (_) {
      return (
        settings: const PayrollSettings(),
        masters: <String, UserPayrollMaster>{},
        records: <PayrollRecord>[],
      );
    }
  }

  @override
  Future<void> saveAll(PayrollBundle bundle) async {
    final mastersJson = <String, dynamic>{};
    bundle.masters.forEach((userId, master) {
      mastersJson[userId] = master.toJson();
    });

    final recordsJson = <String, dynamic>{};
    for (final rec in bundle.records) {
      recordsJson[rec.id] = rec.toJson();
    }

    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultPayroll,
      tenantId: _tenantId,
      data: {
        'settings': bundle.settings.toJson(),
        'masters': mastersJson,
        'records': recordsJson,
        'updatedAt': DateTime.now().toIso8601String(),
      },
    );
  }
}

final payrollRepositoryProvider = Provider<PayrollRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return PayrollRepository(vault, tenantId: tenantId);
});
