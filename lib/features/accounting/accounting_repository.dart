import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';

/// 📒 会計・決算 Vault リポジトリ (SohoRecordRepository / SohoSettingsRepository 準拠)
class AccountingRepository
    implements
        SohoRecordRepository<ManualJournalEntry>,
        SohoSettingsRepository<AccountingSettings> {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  AccountingRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  String _resolveTenantId(String? tenantId) =>
      (tenantId != null && tenantId.isNotEmpty) ? tenantId : _tenantId;

  Future<Map<String, dynamic>> _loadRawVault({String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final data = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultAccounting,
      tenantId: targetTenant,
    );
    if (data == null) {
      return {
        'settings': <String, dynamic>{},
        'manualJournals': <String, dynamic>{},
      };
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> _saveRawVault(
    Map<String, dynamic> data, {
    String? tenantId,
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultAccounting,
      tenantId: targetTenant,
      data: data,
    );
  }

  // =========================================================================
  // 1. SohoSettingsRepository<AccountingSettings> 実装
  // =========================================================================

  @override
  Future<AccountingSettings> loadSettings({String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final raw = await _loadRawVault(tenantId: targetTenant);
    final settingsMap = raw['settings'] as Map? ?? {};
    if (settingsMap.isEmpty) {
      return AccountingSettings(tenantId: targetTenant);
    }
    try {
      final normalized = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(settingsMap)) as Map,
      );
      return AccountingSettings.fromJson(normalized);
    } catch (_) {
      return AccountingSettings(tenantId: targetTenant);
    }
  }

  @override
  Future<void> saveSettings(AccountingSettings settings) async {
    final targetTenant = _resolveTenantId(settings.tenantId);
    final raw = await _loadRawVault(tenantId: targetTenant);
    raw['settings'] = settings.copyWith(tenantId: targetTenant).toJson();
    await _saveRawVault(raw, tenantId: targetTenant);
  }

  // =========================================================================
  // 2. SohoRecordRepository<ManualJournalEntry> 実装
  // =========================================================================

  /// 特例ダイレクト仕訳一覧の読み込み（論理削除除外・日付昇順）
  @override
  Future<List<ManualJournalEntry>> loadAllRecords({String? tenantId}) async {
    final raw = await _loadRawVault(tenantId: tenantId);
    final journalsMap = raw['manualJournals'] as Map? ?? {};
    final list = <ManualJournalEntry>[];

    for (final entry in journalsMap.entries) {
      try {
        final normalized = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(entry.value)) as Map,
        );
        final item = ManualJournalEntry.fromJson(normalized);
        if (!item.isDeleted) {
          list.add(item);
        }
      } catch (_) {}
    }

    list.sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  /// 特例ダイレクト仕訳の追加・更新 (upsert)
  @override
  Future<void> saveRecord(ManualJournalEntry entry) async {
    final targetTenant = _resolveTenantId(entry.tenantId);
    final raw = await _loadRawVault(tenantId: targetTenant);
    final journalsMap = Map<String, dynamic>.from(
      raw['manualJournals'] as Map? ?? {},
    );
    journalsMap[entry.id] = entry.toJson();
    raw['manualJournals'] = journalsMap;
    await _saveRawVault(raw, tenantId: targetTenant);
  }

  /// 特例ダイレクト仕訳の論理削除
  @override
  Future<void> deleteRecord(String id, {String? tenantId}) async {
    final targetTenant = _resolveTenantId(tenantId);
    final raw = await _loadRawVault(tenantId: targetTenant);
    final journalsMap = Map<String, dynamic>.from(
      raw['manualJournals'] as Map? ?? {},
    );
    final target = journalsMap[id];
    if (target is Map) {
      final item = ManualJournalEntry.fromJson(
        Map<String, dynamic>.from(target),
      );
      journalsMap[id] = item
          .copyWith(isDeleted: true, updatedAt: DateTime.now())
          .toJson();
      raw['manualJournals'] = journalsMap;
      await _saveRawVault(raw, tenantId: targetTenant);
    }
  }

  // =========================================================================
  // 3. 後方互換エイリアス（段階移行用）
  // =========================================================================

  @Deprecated('Use loadAllRecords() instead.')
  Future<List<ManualJournalEntry>> loadManualJournals({String? tenantId}) =>
      loadAllRecords(tenantId: tenantId);

  @Deprecated('Use saveRecord() instead.')
  Future<void> saveManualJournal(ManualJournalEntry entry) => saveRecord(entry);

  @Deprecated('Use deleteRecord() instead.')
  Future<void> deleteManualJournal(String id, {String? tenantId}) =>
      deleteRecord(id, tenantId: tenantId);
}

/// リポジトリ Provider
final accountingRepositoryProvider = Provider<AccountingRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return AccountingRepository(vaultStorage, tenantId: tenantId);
});
