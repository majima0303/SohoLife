import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/vault/vault_storage.dart';
import '../../core/constants/module_type.dart';

/// 🏢 運営形態モード Enum
enum BusinessMode {
  corporate('1人法人モード', '役員報酬・社保・立替経費消込'),
  soleProprietor('個人事業主モード', '12月決算・事業主貸借・単独確定');

  final String label;
  final String description;
  const BusinessMode(this.label, this.description);
}

/// ⚙️ アプリ共通設定モデル
class AppSettings {
  final String companyName;
  final BusinessMode businessMode;
  final AppThemeMode themeMode;
  final Set<ModuleType> activeModules;
  final DateTime lastUpdatedAt;

  const AppSettings({
    required this.companyName,
    required this.businessMode,
    required this.themeMode,
    required this.activeModules,
    required this.lastUpdatedAt,
  });

  /// 初期設定（初期状態: OSデフォルトテーマ、モジュールトグルはすべてOFF）
  factory AppSettings.initial() {
    return AppSettings(
      companyName: 'SOHO LIFE Office',
      businessMode: BusinessMode.corporate,
      themeMode: AppThemeMode.system,
      activeModules: const {},
      lastUpdatedAt: DateTime.now(),
    );
  }

  AppSettings copyWith({
    String? companyName,
    BusinessMode? businessMode,
    AppThemeMode? themeMode,
    Set<ModuleType>? activeModules,
    DateTime? lastUpdatedAt,
  }) {
    return AppSettings(
      companyName: companyName ?? this.companyName,
      businessMode: businessMode ?? this.businessMode,
      themeMode: themeMode ?? this.themeMode,
      activeModules: activeModules ?? this.activeModules,
      lastUpdatedAt: lastUpdatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'companyName': companyName,
      'businessMode': businessMode.name,
      'themeMode': themeMode.name,
      'activeModules': activeModules.map((m) => m.name).toList(),
      'lastUpdatedAt': lastUpdatedAt.toIso8601String(),
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final modeStr = json['businessMode'] as String? ?? 'corporate';
    final businessMode = BusinessMode.values.firstWhere(
      (e) => e.name == modeStr,
      orElse: () => BusinessMode.corporate,
    );

    final themeStr = json['themeMode'] as String? ?? 'system';
    final themeMode = AppThemeMode.values.firstWhere(
      (e) => e.name == themeStr,
      orElse: () => AppThemeMode.system,
    );

    final activeList = (json['activeModules'] as List<dynamic>?) ?? [];
    final activeModules = activeList
        .map((e) => ModuleType.values.firstWhere(
              (m) => m.name == e.toString(),
              orElse: () => ModuleType.attendance,
            ))
        .toSet();

    final updatedAtStr = json['lastUpdatedAt'] as String?;
    final lastUpdatedAt = updatedAtStr != null
        ? DateTime.tryParse(updatedAtStr) ?? DateTime.now()
        : DateTime.now();

    return AppSettings(
      companyName: json['companyName'] as String? ?? 'SOHO LIFE Office',
      businessMode: businessMode,
      themeMode: themeMode,
      activeModules: activeModules,
      lastUpdatedAt: lastUpdatedAt,
    );
  }
}

/// ⚙️ アプリ共通設定 StateNotifier
class SettingsNotifier extends StateNotifier<AppSettings> {
  final VaultStorage _vaultStorage;

  SettingsNotifier(this._vaultStorage) : super(AppSettings.initial()) {
    _loadFromVault();
  }

  /// Vault ストレージから設定読み込み
  Future<void> _loadFromVault() async {
    try {
      final json = await _vaultStorage.readVault(VaultStorage.vaultSettings);
      if (json != null) {
        state = AppSettings.fromJson(json);
      }
    } catch (_) {
      // ロード失敗時は初期値保持
    }
  }

  /// Vault ストレージへ設定保存
  Future<void> _saveToVault() async {
    final updated = state.copyWith(lastUpdatedAt: DateTime.now());
    state = updated;
    await _vaultStorage.writeVault(VaultStorage.vaultSettings, updated.toJson());
  }

  /// 事業者名 / 会社名の更新
  Future<void> updateCompanyName(String name) async {
    state = state.copyWith(companyName: name);
    await _saveToVault();
  }

  /// 運営形態モードの更新
  Future<void> updateBusinessMode(BusinessMode mode) async {
    state = state.copyWith(businessMode: mode);
    await _saveToVault();
  }

  /// UIテーマモードの更新（両方のメソッド名をサポート）
  Future<void> updateThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _saveToVault();
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    await updateThemeMode(mode);
  }

  /// 機能モジュールのON/OFFトグル切替
  Future<void> toggleModule(ModuleType type, bool isEnabled) async {
    final newActive = Set<ModuleType>.from(state.activeModules);
    if (isEnabled) {
      newActive.add(type);
    } else {
      newActive.remove(type);
    }
    state = state.copyWith(activeModules: newActive);
    await _saveToVault();
  }

  /// 9-Vault 統合JSONデータのエクスポート
  Future<String> exportBackupData() async {
    final Map<String, dynamic> exportMap = await _vaultStorage.exportSingleJsonVault();
    return const JsonEncoder.withIndent('  ').convert(exportMap);
  }

  /// 9-Vault 統合JSONデータのリストア
  Future<bool> importBackupData(String jsonString) async {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }
      final success = await _vaultStorage.importSingleJsonVault(decoded);
      if (success) {
        await _loadFromVault();
      }
      return success;
    } catch (_) {
      return false;
    }
  }

  /// 全Vaultデータの完全初期化
  Future<void> resetAllData() async {
    await _vaultStorage.clearAllVaults();
    state = AppSettings.initial();
    await _saveToVault();
  }
}

/// 共通設定 Riverpod プロバイダ
final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  final vault = ref.watch(vaultStorageProvider);
  return SettingsNotifier(vault);
});
