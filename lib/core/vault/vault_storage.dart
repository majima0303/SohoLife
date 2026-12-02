import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart'; // debugPrint用

/// 🔒 SOHO LIFE 9-Vault 統合ローカルストレージエンジン
/// 
/// `spec_core-v2.md` 確定仕様に100%準拠。
/// 完全オフライン完結。データを9つのVault領域に分割・管理。
class VaultStorage {
  // 9つのVault識別キー (標準定数)
  static const String vaultMeta = 'vault_meta';
  static const String vaultSettings = 'vault_settings';
  static const String vaultAttendance = 'vault_attendance';
  static const String vaultExpenses = 'vault_expenses';
  static const String vaultFixedCosts = 'vault_fixed_costs';
  static const String vaultSales = 'vault_sales';
  static const String vaultPayroll = 'vault_payroll';
  static const String vaultYearEndTax = 'vault_year_end_tax';
  static const String vaultTaxPayments = 'vault_tax_payments';

  // 互換用エイリアス定数
  static const String keyMeta = vaultMeta;
  static const String keySettings = vaultSettings;
  static const String keyAttendance = vaultAttendance;
  static const String keyExpenses = vaultExpenses;
  static const String keyFixedCosts = vaultFixedCosts;
  static const String keySales = vaultSales;
  static const String keyPayroll = vaultPayroll;
  static const String keyYearEndTax = vaultYearEndTax;
  static const String keyTaxPayments = vaultTaxPayments;

  static const List<String> allVaultKeys = [
    vaultMeta,
    vaultSettings,
    vaultAttendance,
    vaultExpenses,
    vaultFixedCosts,
    vaultSales,
    vaultPayroll,
    vaultYearEndTax,
    vaultTaxPayments,
  ];

  Directory? _documentsDir;

  /// 初期化：ローカルドキュメントディレクトリの取得
  Future<void> initialize() async {
    _documentsDir ??= await getApplicationDocumentsDirectory();
      // // 1. 保存先を出力
      // debugPrint('==================================================');
      // debugPrint('💾 [file] : $_documentsDir');
      // debugPrint('==================================================');
  }

  File _getVaultFile(String vaultKey) {
    if (_documentsDir == null) {
      throw StateError('VaultStorage is not initialized. Call initialize() first.');
    }
    return File('${_documentsDir!.path}/$vaultKey.json');
  }

  /// 指定された Vault のデータを読み込み (Map<String, dynamic>?)
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    try {
      await initialize();
      final file = _getVaultFile(vaultKey);
      if (!await file.exists()) {
        return null;
      }
      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (e) {
      return null;
    }
  }

  /// 指定された Vault へデータを書き込み (永続化)
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    await initialize();
    final file = _getVaultFile(vaultKey);
    final jsonString = const JsonEncoder.withIndent('  ').convert(data);
    await file.writeAsString(jsonString);
  }

  /// 9Vault統合エクスポート：1つの統合JSONマップを作成
  Future<Map<String, dynamic>> exportSingleJsonVault() async {
    await initialize();
    final Map<String, dynamic> exportData = {
      'appId': 'SOHO_LIFE',
      'version': '8.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'vaults': <String, dynamic>{},
    };

    final Map<String, dynamic> vaultsMap = {};
    for (final key in allVaultKeys) {
      final content = await readVault(key);
      if (content != null) {
        vaultsMap[key] = content;
      }
    }

    exportData['vaults'] = vaultsMap;
    return exportData;
  }

  /// 9Vault統合リストア：デグレードチェック (`lastUpdatedAt`) を伴う一括復元
  Future<bool> importSingleJsonVault(Map<String, dynamic> importedData) async {
    await initialize();
    if (importedData['appId'] != 'SOHO_LIFE' || importedData['vaults'] is! Map) {
      return false;
    }

    final vaultsMap = importedData['vaults'] as Map<String, dynamic>;

    // デグレード防止チェック：メタデータのタイムスタンプ判定
    final currentMeta = await readVault(vaultMeta);
    if (currentMeta != null && currentMeta.containsKey('lastUpdatedAt')) {
      final currentLastUpdated = DateTime.tryParse(currentMeta['lastUpdatedAt'] as String);
      final importedLastUpdated = DateTime.tryParse(importedData['exportedAt'] as String ?? '');

      if (currentLastUpdated != null &&
          importedLastUpdated != null &&
          importedLastUpdated.isBefore(currentLastUpdated)) {
        throw FormatException('復元しようとしているバックアップデータは、現在のデータより古いタイムスタンプです。');
      }
    }

    // 各Vaultの一括書き込み
    for (final entry in vaultsMap.entries) {
      if (allVaultKeys.contains(entry.key) && entry.value is Map<String, dynamic>) {
        await writeVault(entry.key, entry.value as Map<String, dynamic>);
      }
    }

    // メタデータの更新
    await writeVault(vaultMeta, {
      'lastUpdatedAt': DateTime.now().toIso8601String(),
      'version': '8.0',
    });

    return true;
  }

  /// 全Vaultデータの初期化（消去）
  Future<void> clearAllVaults() async {
    await initialize();
    for (final key in allVaultKeys) {
      final file = _getVaultFile(key);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }
}

/// VaultStorage Riverpod Provider
final vaultStorageProvider = Provider<VaultStorage>((ref) {
  return VaultStorage();
});
