import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 🗄️ SOHO LIFE 9-Vault 独立領域ストレージ (`spec_core-v5.md` 準拠)
/// 各領域をアプリのドキュメントディレクトリ配下の独立したJSONファイルとして永続化します。
class VaultStorage {
  static const String vaultSettings = 'vault_settings';
  static const String vaultAttendance = 'vault_attendance';
  static const String vaultExpenses = 'vault_expenses';
  static const String vaultFixedCosts = 'vault_fixed_costs';
  static const String vaultSales = 'vault_sales';
  static const String vaultPayroll = 'vault_payroll';
  static const String vaultAccounting = 'vault_accounting';
  static const String vaultYearEndTax = 'vault_year_end_tax';
  static const String vaultTaxPayment = 'vault_tax_payment';

  static const List<String> allVaultKeys = [
    vaultSettings,
    vaultAttendance,
    vaultExpenses,
    vaultFixedCosts,
    vaultSales,
    vaultPayroll,
    vaultAccounting,
    vaultYearEndTax,
    vaultTaxPayment,
  ];

  Future<Directory> _getVaultDir() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${baseDir.path}/soho_life_vaults');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    return vaultDir;
  }

  Future<File> _getVaultFile(String vaultKey) async {
    final dir = await _getVaultDir();
    final safeKey = vaultKey.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return File('${dir.path}/$safeKey.json');
  }

  /// 指定された Vault 領域のデータを Map として読み込む
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    try {
      final file = await _getVaultFile(vaultKey);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 指定された Vault 領域へデータを書き込む
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    final file = await _getVaultFile(vaultKey);
    await file.writeAsString(jsonEncode(data), flush: true);
  }

  /// 指定された Vault 領域のデータを削除する
  Future<void> deleteVault(String vaultKey) async {
    try {
      final file = await _getVaultFile(vaultKey);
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
          await writeVault(key, vaults[key] as Map<String, dynamic>);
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
