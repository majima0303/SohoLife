import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_device_settings_storage.dart';
import 'storage_directory_provider.dart';
import 'vault_migrator.dart';

/// 統合JSONファイルの種別（Stage 1.5 分離仕様）
enum SingleJsonFileType {
  sync('sync', 'クラウド最新データ（端末間受け渡し）'),
  backup('backup', '世代バックアップ（スナップショット）');

  final String code;
  final String label;
  const SingleJsonFileType(this.code, this.label);

  factory SingleJsonFileType.fromCode(String? code) {
    return SingleJsonFileType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SingleJsonFileType.backup,
    );
  }
}

/// 他端末の新しいバージョンアプリで保存されたファイルを開いた際にスローされる保護例外
class VaultSchemaVersionMismatchException implements Exception {
  final String vaultKey;
  final int fileVersion;
  final int supportedVersion;

  const VaultSchemaVersionMismatchException({
    required this.vaultKey,
    required this.fileVersion,
    required this.supportedVersion,
  });

  @override
  String toString() =>
      'VaultSchemaVersionMismatchException($vaultKey: file v$fileVersion > app v$supportedVersion)';
}

/// 🗄️ 9-Vault ストレージエンジン (01_common_foundation.md 準拠)
///
/// - 全9領域の JSON Vault ファイルの読み書き・統合バックアップ/リストアを担当
/// - StorageDirectoryService 経由で「端末ローカル / クラウドドライブ指定フォルダ」を透過的に切り替え
/// - ルート直下に予約メタキー `__schemaVersion` (int) を自動刻印し、段階マイグレーション・前方互換保護を実行
class VaultStorage {
  static const String vaultSettings = 'vault_settings';
  static const String vaultAttendance = 'vault_attendance';
  static const String vaultExpenses = 'vault_expenses';
  static const String vaultFixedCosts = 'vault_fixed_costs';
  static const String vaultPayroll = 'vault_payroll';
  static const String vaultSales = 'vault_sales';
  static const String vaultAccounting = 'vault_accounting';
  static const String vaultYearEndTax = 'vault_year_end_tax';
  static const String vaultTaxPayment = 'vault_tax_payment';

  static const List<String> allVaultKeys = [
    vaultSettings,
    vaultAttendance,
    vaultExpenses,
    vaultFixedCosts,
    vaultPayroll,
    vaultSales,
    vaultAccounting,
    vaultYearEndTax,
    vaultTaxPayment,
  ];

  /// 各Vaultファイルの現行スキーマ世代
  static const int currentVaultSchemaVersion =
      VaultMigrator.currentSchemaVersion;

  /// システム予約メタキー名
  static const String schemaVersionKey = VaultMigrator.schemaVersionKey;

  final StorageDirectoryService _directoryService;

  VaultStorage([StorageDirectoryService? directoryService])
    : _directoryService =
          directoryService ??
          StorageDirectoryService(LocalDeviceSettingsStorage());

  /// テナント単位の一意なVaultキーを生成する（例: `vault_expenses` + `uuid` -> `vault_expenses_uuid`）
  static String resolveTenantVaultKey(String baseVaultKey, String tenantId) {
    final safeTenant = tenantId.trim().isEmpty
        ? 'default-tenant'
        : tenantId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (baseVaultKey.endsWith('_$safeTenant')) return baseVaultKey;
    return '${baseVaultKey}_$safeTenant';
  }

  Future<File> getVaultFile(String vaultKey) async {
    final dir = await _directoryService.resolveVaultDirectory();
    final safeKey = vaultKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${dir.path}/$safeKey.json');
  }

  /// 指定された Vault 領域の JSON を読み込む（世代判定・自動マイグレーション・前方互換ガード付き）
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    try {
      final file = await getVaultFile(vaultKey);
      if (!await file.exists()) return null;

      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;

      final decoded = jsonDecode(content);
      if (decoded is! Map) return null;

      final map = Map<String, dynamic>.from(decoded);

      // 前方互換ガード：他端末の新しいアプリで更新済みの場合は破損防止のためブロック
      if (VaultMigrator.isNewerThanSupported(map)) {
        throw VaultSchemaVersionMismatchException(
          vaultKey: vaultKey,
          fileVersion: VaultMigrator.extractVersion(map),
          supportedVersion: currentVaultSchemaVersion,
        );
      }

      // 旧世代マイグレーション実行
      final migrated = VaultMigrator.migrateIfNeeded(
        vaultKey: vaultKey,
        rawData: map,
      );
      if (migrated.wasMigrated) {
        await writeVault(vaultKey, migrated.data);
      }

      return migrated.data;
    } on VaultSchemaVersionMismatchException {
      rethrow;
    } catch (e) {
      debugPrint('VaultStorage.readVault($vaultKey) error: $e');
      return null;
    }
  }

  /// テナント単位のVaultキーから読み込み、未存在時は旧固定ファイル名から自動移行する
  Future<Map<String, dynamic>?> readVaultForTenant({
    required String baseVaultKey,
    required String tenantId,
  }) async {
    final tenantKey = resolveTenantVaultKey(baseVaultKey, tenantId);
    final current = await readVault(tenantKey);
    if (current != null) return current;

    // 旧固定キー（例: vault_expenses.json）が存在する場合は新キーへ自動移行
    if (tenantKey != baseVaultKey) {
      final legacy = await readVault(baseVaultKey);
      if (legacy != null && legacy.isNotEmpty) {
        await writeVault(tenantKey, legacy);
        await deleteVault(baseVaultKey);
        return legacy;
      }
    }
    return null;
  }

  /// テナント単位のVaultキーへ JSON を書き込む
  Future<void> writeVaultForTenant({
    required String baseVaultKey,
    required String tenantId,
    required Map<String, dynamic> data,
  }) async {
    final tenantKey = resolveTenantVaultKey(baseVaultKey, tenantId);
    await writeVault(tenantKey, data);
  }

  /// 指定された Vault 領域へ JSON を書き込む（`__schemaVersion` を自動刻印）
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    try {
      final file = await getVaultFile(vaultKey);

      // 上位バージョンのアプリで生成されたファイルが存在する場合は上書きブロック
      if (await file.exists()) {
        final existingContent = await file.readAsString();
        if (existingContent.trim().isNotEmpty) {
          final existingDecoded = jsonDecode(existingContent);
          if (existingDecoded is Map) {
            final existingMap = Map<String, dynamic>.from(existingDecoded);
            if (VaultMigrator.isNewerThanSupported(existingMap)) {
              debugPrint(
                'VaultStorage.writeVault($vaultKey) blocked: file schemaVersion > app ($currentVaultSchemaVersion)',
              );
              return;
            }
          }
        }
      }

      final payload = Map<String, dynamic>.from(data);
      payload[schemaVersionKey] = currentVaultSchemaVersion;

      const encoder = JsonEncoder.withIndent('  ');
      await file.writeAsString(encoder.convert(payload), flush: true);
    } catch (e) {
      debugPrint('VaultStorage.writeVault($vaultKey) error: $e');
    }
  }

  /// 指定された Vault 領域のデータを削除する
  Future<void> deleteVault(String vaultKey) async {
    try {
      final file = await getVaultFile(vaultKey);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// 全 9-Vault 領域のデータを単一統合 JSON (スキーマ 5.0) としてエクスポート
  Future<Map<String, dynamic>> exportSingleJsonVault({
    String? tenantId,
    SingleJsonFileType fileType = SingleJsonFileType.backup,
  }) async {
    final Map<String, dynamic> vaults = {};
    final resolvedTenant = (tenantId ?? '').trim().isEmpty
        ? 'default-tenant'
        : tenantId!.trim();

    for (final key in allVaultKeys) {
      Map<String, dynamic>? data;
      if (key == vaultSettings) {
        data = await readVault(key);
      } else {
        data = await readVaultForTenant(
          baseVaultKey: key,
          tenantId: resolvedTenant,
        );
      }
      if (data != null) {
        vaults[key] = data;
      }
    }

    final now = DateTime.now();
    final latestDataUpdatedAt = extractLatestUpdatedAt(vaults) ?? now;

    return {
      'schemaVersion': '5.0',
      'vaultSchemaVersion': currentVaultSchemaVersion,
      'fileType': fileType.code,
      'tenantId': resolvedTenant,
      'exportedAt': now.toIso8601String(),
      'latestDataUpdatedAt': latestDataUpdatedAt.toIso8601String(),
      'vaults': vaults,
    };
  }

  /// 単一統合 JSON バックアップから全 9-Vault 領域へリストア
  Future<bool> importSingleJsonVault(
    Map<String, dynamic> rootJson, {
    String? tenantId,
  }) async {
    try {
      final vaults = rootJson['vaults'];
      if (vaults is! Map<String, dynamic>) return false;

      // バックアップ内の設定から復元先 tenantId を解決
      String resolvedTenantId = (tenantId ?? '').trim();
      if (resolvedTenantId.isEmpty && vaults[vaultSettings] is Map) {
        final sMap = Map<String, dynamic>.from(vaults[vaultSettings] as Map);
        resolvedTenantId = (sMap['tenantId'] as String? ?? '').trim();
      }

      for (final key in allVaultKeys) {
        if (vaults.containsKey(key) && vaults[key] is Map<String, dynamic>) {
          final rawVault = Map<String, dynamic>.from(
            vaults[key] as Map<String, dynamic>,
          );

          final migrated = VaultMigrator.migrateIfNeeded(
            vaultKey: key,
            rawData: rawVault,
          );

          if (key != vaultSettings && resolvedTenantId.isNotEmpty) {
            await writeVaultForTenant(
              baseVaultKey: key,
              tenantId: resolvedTenantId,
              data: migrated.data,
            );
          } else {
            await writeVault(key, migrated.data);
          }
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 全 9-Vault 領域（および旧レガシーキー）を完全初期化
  Future<void> clearAllVaults({String? tenantId}) async {
    for (final key in allVaultKeys) {
      await deleteVault(key);
      if (tenantId != null && tenantId.isNotEmpty) {
        await deleteVault(resolveTenantVaultKey(key, tenantId));
      }
    }
    await deleteVault('vault_meta');
  }

  /// テナントIDをファイル名安全な形式へサニタイズ
  static String sanitizeTenantId(String tenantId) {
    final trimmed = tenantId.trim();
    if (trimmed.isEmpty) return 'default-tenant';
    return trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  /// 用途に応じた推奨ファイル名を生成する
  /// - sync: `soho_life_sync_{tenantId}.json`
  /// - backup: `soho_life_backup_{tenantId}_{yyyyMMdd_HHmm}.json`
  static String buildSingleJsonFileName({
    required SingleJsonFileType fileType,
    required String tenantId,
    DateTime? timestamp,
  }) {
    final safeTenant = sanitizeTenantId(tenantId);
    if (fileType == SingleJsonFileType.sync) {
      return 'soho_life_sync_$safeTenant.json';
    }
    final dt = timestamp ?? DateTime.now();
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return 'soho_life_backup_${safeTenant}_$y${m}${d}_$hh$mm.json';
  }

  /// Vaultツリー内の全レコード・設定から最大の `updatedAt` / `lastUpdatedAt` を再帰走査して抽出
  static DateTime? extractLatestUpdatedAt(dynamic node) {
    DateTime? latest;
    void scan(dynamic current) {
      if (current is Map) {
        for (final entry in current.entries) {
          final k = entry.key.toString();
          final v = entry.value;
          if ((k == 'updatedAt' || k == 'lastUpdatedAt') && v is String) {
            final parsed = DateTime.tryParse(v);
            if (parsed != null && (latest == null || parsed.isAfter(latest!))) {
              latest = parsed;
            }
          } else if (v is Map || v is List) {
            scan(v);
          }
        }
      } else if (current is List) {
        for (final item in current) {
          scan(item);
        }
      }
    }

    scan(node);
    return latest;
  }
}

/// VaultStorage Riverpod プロバイダ
final vaultStorageProvider = Provider<VaultStorage>((ref) {
  final directoryService = ref.watch(storageDirectoryServiceProvider);
  return VaultStorage(directoryService);
});
