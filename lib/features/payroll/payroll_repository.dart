import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import 'payroll_model.dart';

/// 🗄️ 給与モジュール永続化リポジトリ (`PayrollRepository` / `vault_payroll`)
///
/// 9-Vault 独立領域 (`VaultStorage.vaultPayroll`) へ以下の3構造を統合保存する:
/// - `settings`: PayrollSettings (支払日ルール・自動採番プレフィックス)
/// - `masters`: Map<targetUserId, UserPayrollMaster> (ユーザー別給与・固定控除・住民税12ヶ月マスタ)
/// - `records`: Map<recordId, PayrollRecord> (月次給与明細レコード)
class PayrollRepository {
  final VaultStorage _vaultStorage;

  PayrollRepository(this._vaultStorage);

  /// Vault から給与データ一式（設定・マスタ・明細リスト）を読み込む
  Future<
    ({
      PayrollSettings settings,
      Map<String, UserPayrollMaster> masters,
      List<PayrollRecord> records,
    })
  >
  loadAll() async {
    try {
      final raw = await _vaultStorage.readVault(VaultStorage.vaultPayroll);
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

  /// 給与データ一式を `vault_payroll` へ保存する
  Future<void> saveAll({
    required PayrollSettings settings,
    required Map<String, UserPayrollMaster> masters,
    required List<PayrollRecord> records,
  }) async {
    final mastersJson = <String, dynamic>{};
    masters.forEach((userId, master) {
      mastersJson[userId] = master.toJson();
    });

    final recordsJson = <String, dynamic>{};
    for (final rec in records) {
      recordsJson[rec.id] = rec.toJson();
    }

    await _vaultStorage.writeVault(VaultStorage.vaultPayroll, {
      'settings': settings.toJson(),
      'masters': mastersJson,
      'records': recordsJson,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }
}

final payrollRepositoryProvider = Provider<PayrollRepository>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  return PayrollRepository(vault);
});
