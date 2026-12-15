import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// ストレージ保存先モード（端末ローカル / 個人クラウドドライブ指定フォルダ）
enum StorageLocationMode {
  local('local', '端末ローカル保存'),
  cloudDrive('cloudDrive', 'クラウドドライブ同期');

  final String code;
  final String label;
  const StorageLocationMode(this.code, this.label);

  factory StorageLocationMode.fromCode(String? code) {
    return StorageLocationMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => StorageLocationMode.local,
    );
  }
}

/// 端末固有ストレージ設定モデル（クラウド同期・JSONバックアップ対象外）
class LocalDeviceConfig {
  final String geminiApiKey;
  final StorageLocationMode storageMode;
  final String cloudDriveDirectoryPath;

  const LocalDeviceConfig({
    this.geminiApiKey = '',
    this.storageMode = StorageLocationMode.local,
    this.cloudDriveDirectoryPath = '',
  });

  bool get isCloudDriveActive =>
      storageMode == StorageLocationMode.cloudDrive &&
      cloudDriveDirectoryPath.trim().isNotEmpty;

  LocalDeviceConfig copyWith({
    String? geminiApiKey,
    StorageLocationMode? storageMode,
    String? cloudDriveDirectoryPath,
  }) {
    return LocalDeviceConfig(
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      storageMode: storageMode ?? this.storageMode,
      cloudDriveDirectoryPath:
          cloudDriveDirectoryPath ?? this.cloudDriveDirectoryPath,
    );
  }
}

/// 🔐 端末ローカル設定ストレージ (第3階層 LocalDeviceSettings)
/// 統合JSONバックアップやクラウド同期対象外とし、端末ローカルのみに安全保持する。
class LocalDeviceSettingsStorage {
  static const String _fileName = 'soho_local_device_settings.json';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keyStorageMode = 'storage_mode';
  static const String _keyCloudDrivePath = 'cloud_drive_directory_path';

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

  /// 端末固有設定一式の読み込み
  Future<LocalDeviceConfig> loadConfig() async {
    final data = await _readAll();
    return LocalDeviceConfig(
      geminiApiKey: (data[_keyGeminiApiKey] as String? ?? '').trim(),
      storageMode: StorageLocationMode.fromCode(
        data[_keyStorageMode] as String?,
      ),
      cloudDriveDirectoryPath: (data[_keyCloudDrivePath] as String? ?? '')
          .trim(),
    );
  }

  /// Gemini APIキーの取得
  Future<String> loadGeminiApiKey() async {
    final config = await loadConfig();
    return config.geminiApiKey;
  }

  /// Gemini APIキーの保存
  Future<void> saveGeminiApiKey(String apiKey) async {
    final data = await _readAll();
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      data.remove(_keyGeminiApiKey);
    } else {
      data[_keyGeminiApiKey] = trimmed;
    }
    await _writeAll(data);
  }

  /// ストレージ保存先設定の保存
  Future<void> saveStorageLocation({
    required StorageLocationMode mode,
    String? cloudDriveDirectoryPath,
  }) async {
    final data = await _readAll();
    data[_keyStorageMode] = mode.code;
    if (cloudDriveDirectoryPath != null) {
      final trimmed = cloudDriveDirectoryPath.trim();
      if (trimmed.isEmpty) {
        data.remove(_keyCloudDrivePath);
      } else {
        data[_keyCloudDrivePath] = trimmed;
      }
    }
    await _writeAll(data);
  }

  /// 端末固有設定をすべて初期化（ファイル削除）
  Future<void> clearAll() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

/// 端末固有設定状態管理 Notifier
class LocalDeviceConfigNotifier extends StateNotifier<LocalDeviceConfig> {
  final LocalDeviceSettingsStorage _storage;

  LocalDeviceConfigNotifier(this._storage) : super(const LocalDeviceConfig()) {
    _init();
  }

  Future<void> _init() async {
    state = await _storage.loadConfig();
  }

  Future<void> reload() async {
    state = await _storage.loadConfig();
  }

  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    await _storage.saveGeminiApiKey(trimmed);
    state = state.copyWith(geminiApiKey: trimmed);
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

  /// 端末固有設定を工場出荷状態へリセット
  Future<void> resetAll() async {
    await _storage.clearAll();
    state = const LocalDeviceConfig();
  }
}

final localDeviceSettingsStorageProvider = Provider<LocalDeviceSettingsStorage>(
  (ref) {
    return LocalDeviceSettingsStorage();
  },
);

final localDeviceConfigProvider =
    StateNotifierProvider<LocalDeviceConfigNotifier, LocalDeviceConfig>((ref) {
      final storage = ref.watch(localDeviceSettingsStorageProvider);
      return LocalDeviceConfigNotifier(storage);
    });

/// 既存コード互換用 Notifier（expense_settings_section.dart の .notifier.saveApiKey 互換）
class GeminiApiKeyNotifier extends StateNotifier<String> {
  final LocalDeviceConfigNotifier _configNotifier;

  GeminiApiKeyNotifier(this._configNotifier)
    : super(_configNotifier.state.geminiApiKey) {
    _configNotifier.addListener((cfg) {
      if (mounted && state != cfg.geminiApiKey) {
        state = cfg.geminiApiKey;
      }
    });
  }

  Future<void> saveApiKey(String apiKey) async {
    await _configNotifier.saveApiKey(apiKey);
    state = apiKey.trim();
  }
}

final geminiApiKeyProvider =
    StateNotifierProvider<GeminiApiKeyNotifier, String>((ref) {
      final configNotifier = ref.watch(localDeviceConfigProvider.notifier);
      return GeminiApiKeyNotifier(configNotifier);
    });
