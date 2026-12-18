import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 🗄️ データ保存先・同期モード（第3階層 端末ローカル設定）
enum StorageLocationMode {
  local('local', '端末内に保存（ローカル完結）', '1台の端末内にのみデータを保存するシンプル運用向け'),
  cloudDrive(
    'cloudDrive',
    'クラウドドライブ連携（手動同期）',
    'iCloud / Google Drive 等の共有フォルダ経由で複数端末と連携',
  ),
  cloudDb('cloudDb', 'クラウドDB（自動同期）', '1人での複数端末利用や、複数人チームでのリアルタイム同期');

  final String code;
  final String label;
  final String description;

  const StorageLocationMode(this.code, this.label, this.description);

  static StorageLocationMode fromCode(String? code) {
    return StorageLocationMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => StorageLocationMode.local,
    );
  }
}

/// 💳 契約プラン区分（IAP・Stripe・開発用トグル共通抽象化）
enum SubscriptionPlan {
  free('free', 'Free プラン（無料）'),
  pro('pro', 'Pro プラン（有料・クラウドDB対応）');

  final String code;
  final String label;

  const SubscriptionPlan(this.code, this.label);

  bool get isPro => this == SubscriptionPlan.pro;

  static SubscriptionPlan fromCode(String? code) {
    return SubscriptionPlan.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SubscriptionPlan.free,
    );
  }
}

/// 📱 端末ローカル設定モデル（クラウド同期・統合JSONバックアップ対象外）
class LocalDeviceConfig {
  final String geminiApiKey;
  final SubscriptionPlan subscriptionPlan;
  final StorageLocationMode storageMode;
  final String cloudDriveDirectoryPath;
  final DateTime? lastImportedAt;
  final DateTime? lastImportedFileExportedAt;
  final DateTime? lastExportedAt;
  final DateTime? lastCloudDbSyncedAt;

  const LocalDeviceConfig({
    this.geminiApiKey = '',
    this.subscriptionPlan = SubscriptionPlan.free,
    this.storageMode = StorageLocationMode.local,
    this.cloudDriveDirectoryPath = '',
    this.lastImportedAt,
    this.lastImportedFileExportedAt,
    this.lastExportedAt,
    this.lastCloudDbSyncedAt,
  });

  bool get isProPlan => subscriptionPlan.isPro;
  bool get isCloudDriveMode => storageMode == StorageLocationMode.cloudDrive;
  bool get isCloudDriveActive =>
      storageMode == StorageLocationMode.cloudDrive &&
      cloudDriveDirectoryPath.trim().isNotEmpty;
  bool get isCloudDbMode => storageMode == StorageLocationMode.cloudDb;

  DateTime? get lastSyncBoundaryAt {
    if (lastImportedAt == null) return lastExportedAt;
    if (lastExportedAt == null) return lastImportedAt;
    return lastImportedAt!.isAfter(lastExportedAt!)
        ? lastImportedAt
        : lastExportedAt;
  }

  /// ②-1（cloudDrive）モード時のみ、最終同期以降に更新されているか判定
  bool hasUnsyncedLocalChanges(DateTime latestLocalUpdatedAt) {
    if (storageMode != StorageLocationMode.cloudDrive) return false;
    final boundary = lastSyncBoundaryAt;
    if (boundary == null) return false;
    return latestLocalUpdatedAt.isAfter(
      boundary.add(const Duration(seconds: 2)),
    );
  }

  LocalDeviceConfig copyWith({
    String? geminiApiKey,
    SubscriptionPlan? subscriptionPlan,
    StorageLocationMode? storageMode,
    String? cloudDriveDirectoryPath,
    DateTime? lastImportedAt,
    DateTime? lastImportedFileExportedAt,
    DateTime? lastExportedAt,
    DateTime? lastCloudDbSyncedAt,
  }) {
    return LocalDeviceConfig(
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      subscriptionPlan: subscriptionPlan ?? this.subscriptionPlan,
      storageMode: storageMode ?? this.storageMode,
      cloudDriveDirectoryPath:
          cloudDriveDirectoryPath ?? this.cloudDriveDirectoryPath,
      lastImportedAt: lastImportedAt ?? this.lastImportedAt,
      lastImportedFileExportedAt:
          lastImportedFileExportedAt ?? this.lastImportedFileExportedAt,
      lastExportedAt: lastExportedAt ?? this.lastExportedAt,
      lastCloudDbSyncedAt: lastCloudDbSyncedAt ?? this.lastCloudDbSyncedAt,
    );
  }
}

/// 🔐 端末ローカル設定ストレージ (第3階層 LocalDeviceSettings)
class LocalDeviceSettingsStorage {
  static const String _fileName = 'soho_local_device_settings.json';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keySubscriptionPlan = 'subscription_plan';
  static const String _keyStorageMode = 'storage_location_mode';
  static const String _keyCloudDrivePath = 'cloud_drive_directory_path';
  static const String _keyLastImportedAt = 'last_imported_at';
  static const String _keyLastImportedFileExportedAt =
      'last_imported_file_exported_at';
  static const String _keyLastExportedAt = 'last_exported_at';
  static const String _keyLastCloudDbSyncedAt = 'last_cloud_db_synced_at';

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  Future<Map<String, dynamic>> _readAll() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) return {};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeAll(Map<String, dynamic> data) async {
    final file = await _getFile();
    await file.writeAsString(jsonEncode(data), flush: true);
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim());
    }
    return null;
  }

  Future<LocalDeviceConfig> loadConfig() async {
    final data = await _readAll();
    return LocalDeviceConfig(
      geminiApiKey: (data[_keyGeminiApiKey] as String? ?? '').trim(),
      subscriptionPlan: SubscriptionPlan.fromCode(
        data[_keySubscriptionPlan] as String?,
      ),
      storageMode: StorageLocationMode.fromCode(
        data[_keyStorageMode] as String?,
      ),
      cloudDriveDirectoryPath: (data[_keyCloudDrivePath] as String? ?? '')
          .trim(),
      lastImportedAt: _parseDate(data[_keyLastImportedAt]),
      lastImportedFileExportedAt: _parseDate(
        data[_keyLastImportedFileExportedAt],
      ),
      lastExportedAt: _parseDate(data[_keyLastExportedAt]),
      lastCloudDbSyncedAt: _parseDate(data[_keyLastCloudDbSyncedAt]),
    );
  }

  Future<String> loadGeminiApiKey() async => (await loadConfig()).geminiApiKey;

  Future<void> saveGeminiApiKey(String apiKey) async {
    final data = await _readAll();
    final trimmed = apiKey.trim();
    trimmed.isEmpty
        ? data.remove(_keyGeminiApiKey)
        : data[_keyGeminiApiKey] = trimmed;
    await _writeAll(data);
  }

  Future<void> saveSubscriptionPlan(SubscriptionPlan plan) async {
    final data = await _readAll();
    data[_keySubscriptionPlan] = plan.code;
    await _writeAll(data);
  }

  Future<void> saveStorageLocation({
    required StorageLocationMode mode,
    String? cloudDriveDirectoryPath,
  }) async {
    final data = await _readAll();
    data[_keyStorageMode] = mode.code;
    if (cloudDriveDirectoryPath != null) {
      final trimmed = cloudDriveDirectoryPath.trim();
      trimmed.isEmpty
          ? data.remove(_keyCloudDrivePath)
          : data[_keyCloudDrivePath] = trimmed;
    }
    await _writeAll(data);
  }

  Future<void> recordImportHistory({
    required DateTime importedAt,
    DateTime? fileExportedAt,
  }) async {
    final data = await _readAll();
    data[_keyLastImportedAt] = importedAt.toIso8601String();
    if (fileExportedAt != null) {
      data[_keyLastImportedFileExportedAt] = fileExportedAt.toIso8601String();
    }
    await _writeAll(data);
  }

  Future<void> recordExportHistory({required DateTime exportedAt}) async {
    final data = await _readAll();
    data[_keyLastExportedAt] = exportedAt.toIso8601String();
    await _writeAll(data);
  }

  Future<void> recordCloudDbSync({required DateTime syncedAt}) async {
    final data = await _readAll();
    data[_keyLastCloudDbSyncedAt] = syncedAt.toIso8601String();
    await _writeAll(data);
  }

  Future<void> clearAll() async {
    try {
      final file = await _getFile();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

class LocalDeviceConfigNotifier extends StateNotifier<LocalDeviceConfig> {
  final LocalDeviceSettingsStorage _storage;
  LocalDeviceConfigNotifier(this._storage) : super(const LocalDeviceConfig()) {
    _init();
  }

  Future<void> _init() async => state = await _storage.loadConfig();
  Future<void> reload() async => state = await _storage.loadConfig();

  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    await _storage.saveGeminiApiKey(trimmed);
    state = state.copyWith(geminiApiKey: trimmed);
  }

  Future<void> updateSubscriptionPlan(SubscriptionPlan plan) async {
    await _storage.saveSubscriptionPlan(plan);
    if (plan == SubscriptionPlan.free &&
        state.storageMode == StorageLocationMode.cloudDb) {
      await _storage.saveStorageLocation(mode: StorageLocationMode.cloudDrive);
      state = state.copyWith(
        subscriptionPlan: plan,
        storageMode: StorageLocationMode.cloudDrive,
      );
      return;
    }
    state = state.copyWith(subscriptionPlan: plan);
  }

  Future<void> updateStorageLocation({
    required StorageLocationMode mode,
    String? cloudDriveDirectoryPath,
  }) async {
    await _storage.saveStorageLocation(
      mode: mode,
      cloudDriveDirectoryPath: cloudDriveDirectoryPath,
    );
    state = state.copyWith(
      storageMode: mode,
      cloudDriveDirectoryPath:
          cloudDriveDirectoryPath?.trim() ?? state.cloudDriveDirectoryPath,
    );
  }

  Future<void> recordImport({
    required DateTime importedAt,
    DateTime? fileExportedAt,
  }) async {
    await _storage.recordImportHistory(
      importedAt: importedAt,
      fileExportedAt: fileExportedAt,
    );
    state = state.copyWith(
      lastImportedAt: importedAt,
      lastImportedFileExportedAt:
          fileExportedAt ?? state.lastImportedFileExportedAt,
    );
  }

  Future<void> recordExport({required DateTime exportedAt}) async {
    await _storage.recordExportHistory(exportedAt: exportedAt);
    state = state.copyWith(lastExportedAt: exportedAt);
  }

  Future<void> recordCloudDbSync({required DateTime syncedAt}) async {
    await _storage.recordCloudDbSync(syncedAt: syncedAt);
    state = state.copyWith(lastCloudDbSyncedAt: syncedAt);
  }

  Future<void> resetAll() async {
    await _storage.clearAll();
    state = const LocalDeviceConfig();
  }
}

class GeminiApiKeyNotifier extends StateNotifier<String> {
  final LocalDeviceConfigNotifier _configNotifier;
  GeminiApiKeyNotifier(this._configNotifier)
    : super(_configNotifier.state.geminiApiKey) {
    _configNotifier.addListener((cfg) {
      if (mounted && state != cfg.geminiApiKey) state = cfg.geminiApiKey;
    });
  }
  Future<void> saveApiKey(String apiKey) async {
    await _configNotifier.saveApiKey(apiKey);
    state = apiKey.trim();
  }

  bool get hasApiKey => state.isNotEmpty;
}

final localDeviceSettingsStorageProvider = Provider<LocalDeviceSettingsStorage>(
  (ref) => LocalDeviceSettingsStorage(),
);

final localDeviceConfigProvider =
    StateNotifierProvider<LocalDeviceConfigNotifier, LocalDeviceConfig>(
      (ref) => LocalDeviceConfigNotifier(
        ref.watch(localDeviceSettingsStorageProvider),
      ),
    );

final storageLocationModeProvider = Provider<StorageLocationMode>(
  (ref) => ref.watch(localDeviceConfigProvider.select((c) => c.storageMode)),
);

final subscriptionPlanProvider = Provider<SubscriptionPlan>(
  (ref) =>
      ref.watch(localDeviceConfigProvider.select((c) => c.subscriptionPlan)),
);

final geminiApiKeyProvider =
    StateNotifierProvider<GeminiApiKeyNotifier, String>(
      (ref) =>
          GeminiApiKeyNotifier(ref.watch(localDeviceConfigProvider.notifier)),
    );
