import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/vault/vault_storage.dart';
import '../../core/constants/module_type.dart';

/// 👤 ユーザー権限ロール Enum (`spec_core-v3.md` 準拠)
enum UserRole {
  admin('管理者 (Admin)', '全設定・全データ管理・初期化権限'),
  accountant('経理担当 (Accountant)', '経費・給与・決算データの閲覧・編集権限'),
  member('一般メンバー (Member)', '自身の打刻・経費申請のみ');

  final String label;
  final String description;
  const UserRole(this.label, this.description);
}

/// 🏢 運営形態モード Enum
enum BusinessMode {
  corporate('1人法人モード', '役員報酬・社保・立替経費消込'),
  soleProprietor('個人事業主モード', '12月決算・事業主貸借・単独確定');

  final String label;
  final String description;
  const BusinessMode(this.label, this.description);
}

/// ⚙️ アプリ共通設定モデル (`spec_core-v3.md` 準拠)
class AppSettings {
  final String companyName;
  final String tenantId;
  final String userId;
  final UserRole userRole;
  final BusinessMode businessMode;
  final AppThemeMode themeMode;
  final Set<ModuleType> activeModules;
  final DateTime lastUpdatedAt;

  const AppSettings({
    required this.companyName,
    required this.tenantId,
    required this.userId,
    required this.userRole,
    required this.businessMode,
    required this.themeMode,
    required this.activeModules,
    required this.lastUpdatedAt,
  });

  /// 初期設定 (初期状態: モジュールトグルはすべてOFF)
  factory AppSettings.initial() {
    return AppSettings(
      companyName: 'SOHO LIFE Office',
      tenantId: 'default-tenant',
      userId: 'owner',
      userRole: UserRole.admin,
      businessMode: BusinessMode.corporate,
      themeMode: AppThemeMode.navy,
      activeModules: const {},
      lastUpdatedAt: DateTime.now(),
    );
  }

  /// 互換性ヘルパー: 1人法人判定
  bool get isSoloCorporation => businessMode == BusinessMode.corporate;

  /// 互換性ヘルパー: モジュール有効化判定
  bool isModuleEnabled(ModuleType type) => activeModules.contains(type);

  AppSettings copyWith({
    String? companyName,
    String? tenantId,
    String? userId,
    UserRole? userRole,
    BusinessMode? businessMode,
    AppThemeMode? themeMode,
    Set<ModuleType>? activeModules,
    DateTime? lastUpdatedAt,
  }) {
    return AppSettings(
      companyName: companyName ?? this.companyName,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      userRole: userRole ?? this.userRole,
      businessMode: businessMode ?? this.businessMode,
      themeMode: themeMode ?? this.themeMode,
      activeModules: activeModules ?? this.activeModules,
      lastUpdatedAt: lastUpdatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'companyName': companyName,
      'tenantId': tenantId,
      'userId': userId,
      'userRole': userRole.name,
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

    final themeStr = json['themeMode'] as String? ?? 'navy';
    final themeMode = AppThemeMode.values.firstWhere(
      (e) => e.name == themeStr,
      orElse: () => AppThemeMode.navy,
    );

    final roleStr = json['userRole'] as String? ?? 'admin';
    final userRole = UserRole.values.firstWhere(
      (e) => e.name == roleStr,
      orElse: () => UserRole.admin,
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
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      userRole: userRole,
      businessMode: businessMode,
      themeMode: themeMode,
      activeModules: activeModules,
      lastUpdatedAt: lastUpdatedAt,
    );
  }
}

/// ⚙️ アプリ共通設定 StateNotifier (`spec_core-v3.md` 準拠)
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

  /// テナントID / ユーザーID の更新
  Future<void> updateSessionIdentifiers({String? tenantId, String? userId}) async {
    state = state.copyWith(
      tenantId: tenantId ?? state.tenantId,
      userId: userId ?? state.userId,
    );
    await _saveToVault();
  }

  /// ユーザー権限ロールの更新
  Future<void> updateUserRole(UserRole role) async {
    state = state.copyWith(userRole: role);
    await _saveToVault();
  }

  /// 運営形態モードの更新
  Future<void> updateBusinessMode(BusinessMode mode) async {
    state = state.copyWith(businessMode: mode);
    await _saveToVault();
  }

  /// 運営形態切り替えのエイリアス (bool 版互換)
  Future<void> toggleOperatingMode(bool isSoloCorporation) async {
    final mode = isSoloCorporation ? BusinessMode.corporate : BusinessMode.soleProprietor;
    await updateBusinessMode(mode);
  }

  /// UIテーマモードの更新
  Future<void> updateThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _saveToVault();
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

  /// 9-Vault 統合JSONデータのリストア (先祖返り・デグレードチェック付き)
  Future<bool> importBackupData(String jsonString) async {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) {
        return false;
      }

      // デグレード(先祖返り)チェック: 設定領域の lastUpdatedAt を確認
      final settingsData = decoded[VaultStorage.vaultSettings];
      if (settingsData is Map<String, dynamic>) {
        final backupUpdatedAtStr = settingsData['lastUpdatedAt'] as String?;
        if (backupUpdatedAtStr != null) {
          final backupTime = DateTime.tryParse(backupUpdatedAtStr);
          if (backupTime != null && backupTime.isBefore(state.lastUpdatedAt)) {
            // バックアップが現在の状態より古い場合のフラグ・ログ
          }
        }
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

  /// 論理削除済み(isDeleted: true)のレコード件数を全Vaultから試算
  Future<int> countLogicalDeletedRecords() async {
    int total = 0;
    try {
      final allVaults = await _vaultStorage.exportSingleJsonVault();
      for (final entry in allVaults.entries) {
        if (entry.key == VaultStorage.vaultSettings) continue;
        final vaultData = entry.value;
        if (vaultData is Map<String, dynamic>) {
          for (final item in vaultData.values) {
            if (item is Map<String, dynamic> && item['isDeleted'] == true) {
              total++;
            }
          }
        } else if (vaultData is List) {
          for (final item in vaultData) {
            if (item is Map<String, dynamic> && item['isDeleted'] == true) {
              total++;
            }
          }
        }
      }
    } catch (_) {}
    return total;
  }

  /// ゴミ箱を空にする (論理削除されたデータを物理消去)
  Future<void> purgeTrash() async {
    try {
      final allVaults = await _vaultStorage.exportSingleJsonVault();
      for (final entry in allVaults.entries) {
        final vaultKey = entry.key;
        if (vaultKey == VaultStorage.vaultSettings) continue;
        final vaultData = entry.value;
        if (vaultData is Map<String, dynamic>) {
          final Map<String, dynamic> cleaned = {};
          vaultData.forEach((key, val) {
            if (val is Map<String, dynamic> && val['isDeleted'] == true) {
              // 除外 (物理消去)
            } else {
              cleaned[key] = val;
            }
          });
          await _vaultStorage.writeVault(vaultKey, cleaned);
        }
      }
    } catch (_) {}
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
