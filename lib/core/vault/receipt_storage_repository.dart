import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_device_settings_storage.dart';
import 'storage_directory_provider.dart';

/// 🖼️ バイナリ分離ストレージリポジトリ (`spec_core-v4.md` 準拠)
///
/// 経費領収書画像・控除証明書画像・自社印影透過PNG画像の実体バイナリを
/// Vault JSON本体から分離して専用ディレクトリ (`receipt_blobs_tenant_{tenantId}/`) に保存・管理。
class ReceiptStorageRepository {
  final StorageDirectoryService _directoryService;

  ReceiptStorageRepository([StorageDirectoryService? directoryService])
    : _directoryService =
          directoryService ??
          StorageDirectoryService(LocalDeviceSettingsStorage());

  Future<Directory> _getTenantBlobDirectory(String tenantId) {
    return _directoryService.resolveTenantBlobDirectory(tenantId);
  }

  File _resolveBlobFile(Directory dir, String blobId) {
    final safeId = blobId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');
    return File('${dir.path}/$safeId.bin');
  }

  /// バイナリデータを保存し、参照ID (`blobId`) を返す
  Future<String> saveBinary({
    required String tenantId,
    required String blobId,
    required Uint8List bytes,
  }) async {
    final dir = await _getTenantBlobDirectory(tenantId);
    final file = _resolveBlobFile(dir, blobId);
    await file.writeAsBytes(bytes, flush: true);
    return blobId;
  }

  /// 参照ID (`blobId`) からバイナリデータを読み込み (未存在時は null)
  Future<Uint8List?> loadBinary({
    required String tenantId,
    required String? blobId,
  }) async {
    if (blobId == null || blobId.trim().isEmpty) return null;
    try {
      final dir = await _getTenantBlobDirectory(tenantId);
      final file = _resolveBlobFile(dir, blobId);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// 参照ID (`blobId`) のバイナリファイルを削除
  Future<void> deleteBinary({
    required String tenantId,
    required String? blobId,
  }) async {
    if (blobId == null || blobId.trim().isEmpty) return;
    try {
      final dir = await _getTenantBlobDirectory(tenantId);
      final file = _resolveBlobFile(dir, blobId);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// 統合バックアップ用: テナント内の全バイナリを Base64 マップとしてエクスポート
  Future<Map<String, String>> exportAllAsBase64(String tenantId) async {
    final Map<String, String> result = {};
    final dir = await _getTenantBlobDirectory(tenantId);
    if (!await dir.exists()) return result;

    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.bin')) {
        final fileName = entity.uri.pathSegments.last;
        final blobId = fileName.substring(0, fileName.length - 4);
        final bytes = await entity.readAsBytes();
        result[blobId] = base64Encode(bytes);
      }
    }
    return result;
  }

  /// 統合リストア用: Base64 マップからバイナリファイルを一括復元
  Future<void> importAllFromBase64(
    String tenantId,
    Map<String, dynamic> base64Map,
  ) async {
    for (final entry in base64Map.entries) {
      if (entry.value is String) {
        final bytes = base64Decode(entry.value as String);
        await saveBinary(tenantId: tenantId, blobId: entry.key, bytes: bytes);
      }
    }
  }

  /// テナントのバイナリストレージを全消去 (データ全初期化用)
  Future<void> clearAllBlobs(String tenantId) async {
    try {
      final dir = await _getTenantBlobDirectory(tenantId);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

/// ReceiptStorageRepository Riverpod Provider
final receiptStorageRepositoryProvider = Provider<ReceiptStorageRepository>((
  ref,
) {
  final directoryService = ref.watch(storageDirectoryServiceProvider);
  return ReceiptStorageRepository(directoryService);
});
