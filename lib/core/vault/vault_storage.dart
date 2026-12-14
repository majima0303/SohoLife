// ==========================================
// FILE: lib/core/vault/vault_storage.dart
// ==========================================
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 🗄️ 9-Vault ストレージエンジン (01_common_foundation.md 準拠)
///
/// - 全9領域の JSON Vault ファイルの読み書き・統合バックアップ/リストアを担当
/// - ルート直下に予約メタキー `__schemaVersion` (int) を自動刻印し、将来の破壊的変更に備える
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

  /// 各Vaultファイルの現行スキーマ世代（破壊的構造変更時のみインクリメント）
  static const int currentVaultSchemaVersion = 1;

  /// システム予約メタキー名
  static const String schemaVersionKey = '__schemaVersion';

  Directory? _baseDir;

  Future<Directory> _resolveBaseDirectory() async {
    if (_baseDir != null) return _baseDir!;
    final dir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${dir.path}/soho_life_vault');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    _baseDir = vaultDir;
    return vaultDir;
  }

  Future<File> getVaultFile(String vaultKey) async {
    final dir = await _resolveBaseDirectory();
    final safeKey = vaultKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${dir.path}/$safeKey.json');
  }

  /// 指定された Vault 領域の JSON を読み込む（世代判定・自動マイグレーション付き）
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    try {
      final file = await getVaultFile(vaultKey);
      if (!await file.exists()) return null;

      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;

      final decoded = jsonDecode(content);
      if (decoded is! Map) return null;

      final map = Map<String, dynamic>.from(decoded);
      final rawVersion = map[schemaVersionKey];
      final int fileVersion = rawVersion is int
          ? rawVersion
          : (int.tryParse(rawVersion?.toString() ?? '') ?? 1);

      if (fileVersion < currentVaultSchemaVersion) {
        final migrated = _migrateVaultData(
          vaultKey: vaultKey,
          data: map,
          fromVersion: fileVersion,
          toVersion: currentVaultSchemaVersion,
        );
        await writeVault(vaultKey, migrated);
        return migrated;
      }

      return map;
    } catch (e) {
      debugPrint('VaultStorage.readVault($vaultKey) error: $e');
      return null;
    }
  }

  /// 指定された Vault 領域へ JSON を書き込む（`__schemaVersion` を自動刻印）
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    try {
      final file = await getVaultFile(vaultKey);

      // 上位バージョンのアプリで生成されたファイルが存在する場合はデータ破損防止のため保護
      if (await file.exists()) {
        final existingContent = await file.readAsString();
        if (existingContent.trim().isNotEmpty) {
          final existingDecoded = jsonDecode(existingContent);
          if (existingDecoded is Map) {
            final existingVer = existingDecoded[schemaVersionKey];
            if (existingVer is int && existingVer > currentVaultSchemaVersion) {
              debugPrint(
                'VaultStorage.writeVault($vaultKey) blocked: file schemaVersion ($existingVer) > app ($currentVaultSchemaVersion)',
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

  /// 将来の破壊的変更用：段階マイグレーションパイプライン（fromVersion -> toVersion）
  Map<String, dynamic> _migrateVaultData({
    required String vaultKey,
    required Map<String, dynamic> data,
    required int fromVersion,
    required int toVersion,
  }) {
    var current = Map<String, dynamic>.from(data);
    var ver = fromVersion;

    while (ver < toVersion) {
      switch (ver) {
        case 1:
          // 例: 将来 v1 -> v2 の破壊的変更が発生した際にここへ変換処理を追加
          // current = _migrateV1ToV2(vaultKey, current);
          break;
      }
      ver++;
    }

    current[schemaVersionKey] = toVersion;
    return current;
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
  Future<Map<String, dynamic>> exportSingleJsonVault() async {
    final Map<String, dynamic> vaults = {};
    for (final key in allVaultKeys) {
      final data = await readVault(key);
      if (data != null) {
        vaults[key] = data;
      }
    }

    return {
      'schemaVersion': '5.0',
      'vaultSchemaVersion': currentVaultSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'vaults': vaults,
    };
  }

  /// 単一統合 JSON バックアップから全 9-Vault 領域へリストア
  Future<bool> importSingleJsonVault(Map<String, dynamic> rootJson) async {
    try {
      final vaults = rootJson['vaults'];
      if (vaults is! Map<String, dynamic>) return false;

      for (final key in allVaultKeys) {
        if (vaults.containsKey(key) && vaults[key] is Map<String, dynamic>) {
          final rawVault = Map<String, dynamic>.from(
            vaults[key] as Map<String, dynamic>,
          );
          final ver = rawVault[schemaVersionKey];
          final int parsedVer = ver is int
              ? ver
              : (int.tryParse(ver?.toString() ?? '') ?? 1);

          final normalized = parsedVer < currentVaultSchemaVersion
              ? _migrateVaultData(
                  vaultKey: key,
                  data: rawVault,
                  fromVersion: parsedVer,
                  toVersion: currentVaultSchemaVersion,
                )
              : rawVault;

          await writeVault(key, normalized);
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 全 9-Vault 領域（および旧レガシーキー）を完全初期化
  Future<void> clearAllVaults() async {
    for (final key in allVaultKeys) {
      await deleteVault(key);
    }
    await deleteVault('vault_meta');
  }
}

/// VaultStorage Riverpod プロバイダ
final vaultStorageProvider = Provider<VaultStorage>((ref) {
  return VaultStorage();
});
