import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';

/// 📒 会計・決算 Vault リポジトリ (AccountingRepository)
class AccountingRepository {
  final VaultStorage _vaultStorage;

  AccountingRepository(this._vaultStorage);

  String _getVaultKey(String tenantId) => 'vault_accounting_$tenantId';

  Future<Map<String, dynamic>> _loadRawVault({
    String tenantId = 'default-tenant',
  }) async {
    final data = await _vaultStorage.readVault(_getVaultKey(tenantId));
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
    String tenantId = 'default-tenant',
  }) async {
    await _vaultStorage.writeVault(_getVaultKey(tenantId), data);
  }

  /// 会計設定・期首残高・繰越ロックの読み込み
  Future<AccountingSettings> loadSettings({
    String tenantId = 'default-tenant',
  }) async {
    final raw = await _loadRawVault(tenantId: tenantId);
    final settingsMap = raw['settings'] as Map? ?? {};
    if (settingsMap.isEmpty) {
      return AccountingSettings(tenantId: tenantId);
    }
    try {
      final normalized = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(settingsMap)) as Map,
      );
      return AccountingSettings.fromJson(normalized);
    } catch (_) {
      return AccountingSettings(tenantId: tenantId);
    }
  }

  /// 会計設定・期首残高・繰越ロックの保存
  Future<void> saveSettings(AccountingSettings settings) async {
    final raw = await _loadRawVault(tenantId: settings.tenantId);
    raw['settings'] = settings.toJson();
    await _saveRawVault(raw, tenantId: settings.tenantId);
  }

  /// 特例ダイレクト仕訳一覧の読み込み（論理削除除外・日付昇順）
  Future<List<ManualJournalEntry>> loadManualJournals({
    String tenantId = 'default-tenant',
  }) async {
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

  /// 特例ダイレクト仕訳の追加・更新
  Future<void> saveManualJournal(ManualJournalEntry entry) async {
    final raw = await _loadRawVault(tenantId: entry.tenantId);
    final journalsMap = Map<String, dynamic>.from(
      raw['manualJournals'] as Map? ?? {},
    );
    journalsMap[entry.id] = entry.toJson();
    raw['manualJournals'] = journalsMap;
    await _saveRawVault(raw, tenantId: entry.tenantId);
  }

  /// 特例ダイレクト仕訳の論理削除
  Future<void> deleteManualJournal(
    String id, {
    String tenantId = 'default-tenant',
  }) async {
    final raw = await _loadRawVault(tenantId: tenantId);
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
      await _saveRawVault(raw, tenantId: tenantId);
    }
  }
}

/// リポジトリ Provider
final accountingRepositoryProvider = Provider<AccountingRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return AccountingRepository(
    vaultStorage,
  ); // ※ loadSettings等でtenantIdを渡す箇所も統一する場合は後続で拡張可
});
