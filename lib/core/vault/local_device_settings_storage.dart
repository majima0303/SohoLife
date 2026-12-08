import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 🔐 端末ローカル設定ストレージ (第3階層 LocalDeviceSettings)
/// 統合JSONバックアップやクラウド同期対象外とし、端末ローカルのみに安全保持する。
class LocalDeviceSettingsStorage {
  static const String _fileName = 'soho_local_device_settings.json';
  static const String _keyGeminiApiKey = 'gemini_api_key';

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

  /// Gemini APIキーの取得
  Future<String> loadGeminiApiKey() async {
    final data = await _readAll();
    return (data[_keyGeminiApiKey] as String? ?? '').trim();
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
}

/// Gemini APIキー状態管理 Notifier
class GeminiApiKeyNotifier extends StateNotifier<String> {
  final LocalDeviceSettingsStorage _storage;

  GeminiApiKeyNotifier(this._storage) : super('') {
    _init();
  }

  Future<void> _init() async {
    state = await _storage.loadGeminiApiKey();
  }

  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    await _storage.saveGeminiApiKey(trimmed);
    state = trimmed;
  }

  bool get hasApiKey => state.isNotEmpty;
}

final localDeviceSettingsStorageProvider =
    Provider<LocalDeviceSettingsStorage>((ref) {
  return LocalDeviceSettingsStorage();
});

final geminiApiKeyProvider =
    StateNotifierProvider<GeminiApiKeyNotifier, String>((ref) {
  final storage = ref.watch(localDeviceSettingsStorageProvider);
  return GeminiApiKeyNotifier(storage);
});
