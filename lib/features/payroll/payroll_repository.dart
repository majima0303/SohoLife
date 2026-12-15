import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'payroll_model.dart';

/// 👔 給与・役員報酬 永続化リポジトリ (`spec_core-v5.md` / テナント単位一意Vault対応)
class PayrollRepository {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  PayrollRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  Future<
    ({
      PayrollSettings settings,
      Map<String, UserPayrollMaster> masters,
      List<PayrollRecord> records,
    })
  >
  loadAll() async {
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

      // 1. 給与共通設定
      final settingsRaw = raw['settings'];
      final settings = settingsRaw is Map
          ? PayrollSettings.fromJson(Map<String, dynamic>.from(settingsRaw))
          : const PayrollSettings();

      // 2. ユーザー別給与マスタ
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

      // 3. 月次給与明細リスト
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

  Future<void> saveAll({
    required PayrollSettings settings,
    required Map<String, UserPayrollMaster> masters,
    required List<PayrollRecord> records,
  }) async {
    final existing =
        await _vaultStorage.readVaultForTenant(
          baseVaultKey: VaultStorage.vaultPayroll,
          tenantId: _tenantId,
        ) ??
        <String, dynamic>{};

    final mastersMap = <String, dynamic>{};
    masters.forEach((key, master) {
      mastersMap[master.id] = master.toJson();
    });

    final recordsMap = existing['records'] is Map
        ? Map<String, dynamic>.from(existing['records'] as Map)
        : <String, dynamic>{};
    for (final rec in records) {
      recordsMap[rec.id] = rec.toJson();
    }

    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultPayroll,
      tenantId: _tenantId,
      data: {
        'settings': settings.toJson(),
        'masters': mastersMap,
        'records': recordsMap,
      },
    );
  }
}

final payrollRepositoryProvider = Provider<PayrollRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return PayrollRepository(vault, tenantId: tenantId);
});
