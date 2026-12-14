import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'local_device_settings_storage.dart';

/// 📋 クラウドドライブ共有フォルダ直下に配置するテナント識別マニフェスト (`soho_tenant_manifest.json`)
class TenantManifest {
  static const String fileName = 'soho_tenant_manifest.json';

  final String tenantId;
  final String companyName;
  final int schemaVersion;
  final String updatedAt;

  const TenantManifest({
    required this.tenantId,
    required this.companyName,
    required this.schemaVersion,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'tenantId': tenantId,
    'companyName': companyName,
    'schemaVersion': schemaVersion,
    'updatedAt': updatedAt,
  };

  factory TenantManifest.fromJson(Map<String, dynamic> json) {
    return TenantManifest(
      tenantId: (json['tenantId'] as String? ?? '').trim(),
      companyName: (json['companyName'] as String? ?? '').trim(),
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      updatedAt: (json['updatedAt'] as String? ?? '').trim(),
    );
  }
}

/// 📂 ストレージ保存先ディレクトリ解決サービス (`StorageDirectoryProvider`)
///
/// - 端末ローカルモード時は `getApplicationDocumentsDirectory()` を返す
/// - クラウドドライブモード時はユーザーが指定した同期フォルダを返す（アクセス不能時はローカルへ安全フォールバック）
class StorageDirectoryService {
  final LocalDeviceSettingsStorage _deviceSettingsStorage;

  Directory? _cachedLocalDocsDir;

  StorageDirectoryService(this._deviceSettingsStorage);

  /// 端末ローカルのベースドキュメントディレクトリを取得
  Future<Directory> getLocalDocumentsDirectory() async {
    _cachedLocalDocsDir ??= await getApplicationDocumentsDirectory();
    return _cachedLocalDocsDir!;
  }

  /// 現在有効なストレージベースディレクトリを取得（クラウドドライブ指定時はそちらを優先）
  Future<Directory> resolveActiveBaseDirectory() async {
    final config = await _deviceSettingsStorage.loadConfig();
    if (config.isCloudDriveActive) {
      final cloudDir = Directory(config.cloudDriveDirectoryPath);
      try {
        if (!await cloudDir.exists()) {
          await cloudDir.create(recursive: true);
        }
        return cloudDir;
      } catch (e) {
        debugPrint(
          'StorageDirectoryService: cloudDrive inaccessible ($e), falling back to local.',
        );
      }
    }
    return getLocalDocumentsDirectory();
  }

  /// 9-Vault JSON格納ディレクトリ (`{baseDir}/soho_life_vaults`) を取得
  Future<Directory> resolveVaultDirectory() async {
    final base = await resolveActiveBaseDirectory();
    final vaultDir = Directory('${base.path}/soho_life_vaults');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    return vaultDir;
  }

  /// 証憑・印影バイナリ格納ディレクトリ (`{baseDir}/receipt_blobs_tenant_{tenantId}`) を取得
  Future<Directory> resolveTenantBlobDirectory(String tenantId) async {
    final base = await resolveActiveBaseDirectory();
    final safeTenant = tenantId.trim().isEmpty
        ? 'default-tenant'
        : tenantId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final blobDir = Directory('${base.path}/receipt_blobs_tenant_$safeTenant');
    if (!await blobDir.exists()) {
      await blobDir.create(recursive: true);
    }
    return blobDir;
  }

  /// 指定フォルダ内の `soho_tenant_manifest.json` を読み込む（未存在・不正時は null）
  Future<TenantManifest?> readTenantManifest(Directory targetBaseDir) async {
    try {
      final file = File('${targetBaseDir.path}/${TenantManifest.fileName}');
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final manifest = TenantManifest.fromJson(decoded);
      return manifest.tenantId.isEmpty ? null : manifest;
    } catch (_) {
      return null;
    }
  }

  /// 指定フォルダへ `soho_tenant_manifest.json` を書き込む
  Future<void> writeTenantManifest(
    Directory targetBaseDir,
    TenantManifest manifest,
  ) async {
    if (!await targetBaseDir.exists()) {
      await targetBaseDir.create(recursive: true);
    }
    final file = File('${targetBaseDir.path}/${TenantManifest.fileName}');
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(manifest.toJson()), flush: true);
  }
}

final storageDirectoryServiceProvider = Provider<StorageDirectoryService>((
  ref,
) {
  final deviceStorage = ref.watch(localDeviceSettingsStorageProvider);
  return StorageDirectoryService(deviceStorage);
});
