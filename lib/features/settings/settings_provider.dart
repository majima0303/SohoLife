import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/vault/vault_storage.dart';

/// 👤 ユーザー権限ロール Enum (`spec_core-v5.md` 準拠)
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

/// 🔔 機能別OSローカル通知ルール設定モデル (`spec_core-v5.md` 第7.2項準拠)
class NotificationRuleConfig {
  final String ruleId; // '1001', '200000', '3001', '4001', '5001'
  final String moduleTitle;
  final bool isEnabled;
  final int daysBefore; // ○営業日前
  final int notifyHour; // 通知時刻（時: 0〜23）
  final int notifyMinute; // 通知時刻（分: 0〜59）

  const NotificationRuleConfig({
    required this.ruleId,
    required this.moduleTitle,
    this.isEnabled = true,
    required this.daysBefore,
    this.notifyHour = 8,
    this.notifyMinute = 0,
  });

  NotificationRuleConfig copyWith({
    bool? isEnabled,
    int? daysBefore,
    int? notifyHour,
    int? notifyMinute,
  }) {
    return NotificationRuleConfig(
      ruleId: ruleId,
      moduleTitle: moduleTitle,
      isEnabled: isEnabled ?? this.isEnabled,
      daysBefore: daysBefore ?? this.daysBefore,
      notifyHour: notifyHour ?? this.notifyHour,
      notifyMinute: notifyMinute ?? this.notifyMinute,
    );
  }

  Map<String, dynamic> toJson() => {
    'ruleId': ruleId,
    'moduleTitle': moduleTitle,
    'isEnabled': isEnabled,
    'daysBefore': daysBefore,
    'notifyHour': notifyHour,
    'notifyMinute': notifyMinute,
  };

  factory NotificationRuleConfig.fromJson(Map<String, dynamic> json) {
    return NotificationRuleConfig(
      ruleId: json['ruleId'] as String? ?? '',
      moduleTitle: json['moduleTitle'] as String? ?? '',
      isEnabled: json['isEnabled'] as bool? ?? true,
      daysBefore: (json['daysBefore'] as num?)?.toInt() ?? 3,
      notifyHour: (json['notifyHour'] as num?)?.toInt() ?? 8,
      notifyMinute: (json['notifyMinute'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<String, NotificationRuleConfig> defaults() => const {
    '1001': NotificationRuleConfig(
      ruleId: '1001',
      moduleTitle: '勤怠管理（月次締め・打刻漏れ）',
      daysBefore: 3,
    ),
    '200000': NotificationRuleConfig(
      ruleId: '200000',
      moduleTitle: '販売管理（入金期日リマインド）',
      daysBefore: 3,
    ),
    '3001': NotificationRuleConfig(
      ruleId: '3001',
      moduleTitle: '給与・立替経費精算期限',
      daysBefore: 7,
    ),
    '4001': NotificationRuleConfig(
      ruleId: '4001',
      moduleTitle: '年末調整（控除申告・提出期限）',
      daysBefore: 7,
    ),
    '5001': NotificationRuleConfig(
      ruleId: '5001',
      moduleTitle: '納税管理（国税・地方税納付期限）',
      daysBefore: 10,
    ),
  };
}

/// ⚙️ アプリ共通設定モデル (`spec_core-v5.md` 準拠)
class AppSettings {
  final String companyName;
  final String tenantId;
  final String userId;
  final UserRole userRole;
  final BusinessMode businessMode;
  final AppThemeMode themeMode;
  final Set<ModuleType> activeModules;
  final DateTime lastUpdatedAt;

  // --- 帳票発行者情報・印影参照ID (テナント共通基盤) ---
  final String postalCode;
  final String address;
  final String phoneNumber;
  final String invoiceNumber;
  final String bankAccountInfo;
  final String? companySealId;

  // --- ユーザー共通労務・税務属性 ---
  final String employeeName;
  final int dependentsCount;
  final int fiscalEndMonth;

  // --- 機能別OS通知ルール設定 ---
  final Map<String, NotificationRuleConfig> notificationRules;

  int get effectiveFiscalEndMonth =>
      businessMode == BusinessMode.soleProprietor ? 12 : fiscalEndMonth;

  const AppSettings({
    required this.companyName,
    required this.tenantId,
    required this.userId,
    required this.userRole,
    required this.businessMode,
    required this.themeMode,
    required this.activeModules,
    required this.lastUpdatedAt,
    this.postalCode = '',
    this.address = '',
    this.phoneNumber = '',
    this.invoiceNumber = '',
    this.bankAccountInfo = '',
    this.companySealId,
    this.employeeName = '',
    this.dependentsCount = 0,
    this.fiscalEndMonth = 3,
    this.notificationRules = const {},
  });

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
      notificationRules: NotificationRuleConfig.defaults(),
    );
  }

  bool get isSoloCorporation => businessMode == BusinessMode.corporate;
  bool isModuleEnabled(ModuleType type) => activeModules.contains(type);

  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  NotificationRuleConfig getNotificationRule(String ruleId) {
    return notificationRules[ruleId] ??
        NotificationRuleConfig.defaults()[ruleId] ??
        NotificationRuleConfig(
          ruleId: ruleId,
          moduleTitle: '通知ルール',
          daysBefore: 3,
        );
  }

  AppSettings copyWith({
    String? companyName,
    String? tenantId,
    String? userId,
    UserRole? userRole,
    BusinessMode? businessMode,
    AppThemeMode? themeMode,
    Set<ModuleType>? activeModules,
    DateTime? lastUpdatedAt,
    String? postalCode,
    String? address,
    String? phoneNumber,
    String? invoiceNumber,
    String? bankAccountInfo,
    String? companySealId,
    bool clearCompanySeal = false,
    String? employeeName,
    int? dependentsCount,
    int? fiscalEndMonth,
    Map<String, NotificationRuleConfig>? notificationRules,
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
      postalCode: postalCode ?? this.postalCode,
      address: address ?? this.address,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      bankAccountInfo: bankAccountInfo ?? this.bankAccountInfo,
      companySealId: clearCompanySeal
          ? null
          : (companySealId ?? this.companySealId),
      employeeName: employeeName ?? this.employeeName,
      dependentsCount: dependentsCount ?? this.dependentsCount,
      fiscalEndMonth: fiscalEndMonth ?? this.fiscalEndMonth,
      notificationRules: notificationRules ?? this.notificationRules,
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
      'postalCode': postalCode,
      'address': address,
      'phoneNumber': phoneNumber,
      'invoiceNumber': invoiceNumber,
      'bankAccountInfo': bankAccountInfo,
      'companySealId': companySealId,
      'employeeName': employeeName,
      'dependentsCount': dependentsCount,
      'fiscalEndMonth': fiscalEndMonth,
      'notificationRules': notificationRules.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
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
        .map(
          (e) => ModuleType.values.firstWhere(
            (m) => m.name == e.toString(),
            orElse: () => ModuleType.attendance,
          ),
        )
        .toSet();
    final updatedAtStr = json['lastUpdatedAt'] as String?;
    final lastUpdatedAt = updatedAtStr != null
        ? DateTime.tryParse(updatedAtStr) ?? DateTime.now()
        : DateTime.now();

    final mergedRules = Map<String, NotificationRuleConfig>.from(
      NotificationRuleConfig.defaults(),
    );
    final rawRules = json['notificationRules'];
    if (rawRules is Map<String, dynamic>) {
      rawRules.forEach((key, val) {
        if (val is Map<String, dynamic>) {
          mergedRules[key] = NotificationRuleConfig.fromJson(val);
        }
      });
    }

    return AppSettings(
      companyName: json['companyName'] as String? ?? 'SOHO LIFE Office',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      userRole: userRole,
      businessMode: businessMode,
      themeMode: themeMode,
      activeModules: activeModules,
      lastUpdatedAt: lastUpdatedAt,
      postalCode: json['postalCode'] as String? ?? '',
      address: json['address'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      bankAccountInfo: json['bankAccountInfo'] as String? ?? '',
      companySealId: json['companySealId'] as String?,
      employeeName: json['employeeName'] as String? ?? '',
      dependentsCount: (json['dependentsCount'] as num?)?.toInt() ?? 0,
      fiscalEndMonth: (json['fiscalEndMonth'] as num?)?.toInt() ?? 3,
      notificationRules: mergedRules,
    );
  }
}

/// ⚙️ アプリ共通設定 StateNotifier (`spec_core-v5.md` 準拠)
class SettingsNotifier extends StateNotifier<AppSettings> {
  final VaultStorage _vaultStorage;
  final ReceiptStorageRepository _receiptStorage;

  SettingsNotifier(this._vaultStorage, this._receiptStorage)
    : super(AppSettings.initial()) {
    _loadFromVault();
  }

  Future<void> _loadFromVault() async {
    try {
      final json = await _vaultStorage.readVault(VaultStorage.vaultSettings);
      if (json != null) {
        state = AppSettings.fromJson(json);
      }
    } catch (_) {}
  }

  Future<void> _saveToVault() async {
    final updated = state.copyWith(lastUpdatedAt: DateTime.now());
    state = updated;
    await _vaultStorage.writeVault(
      VaultStorage.vaultSettings,
      updated.toJson(),
    );
  }

  Future<void> updateCompanyName(String name) async {
    state = state.copyWith(companyName: name);
    await _saveToVault();
  }

  Future<void> updateEmployeeTaxProfile({
    String? employeeName,
    int? dependentsCount,
  }) async {
    state = state.copyWith(
      employeeName: employeeName ?? state.employeeName,
      dependentsCount: dependentsCount != null
          ? dependentsCount.clamp(0, 20)
          : state.dependentsCount,
    );
    await _saveToVault();
  }

  Future<void> updateIssuerDetails({
    String? postalCode,
    String? address,
    String? phoneNumber,
    String? invoiceNumber,
    String? bankAccountInfo,
  }) async {
    state = state.copyWith(
      postalCode: postalCode ?? state.postalCode,
      address: address ?? state.address,
      phoneNumber: phoneNumber ?? state.phoneNumber,
      invoiceNumber: invoiceNumber ?? state.invoiceNumber,
      bankAccountInfo: bankAccountInfo ?? state.bankAccountInfo,
    );
    await _saveToVault();
  }

  Future<void> updateCompanySeal(Uint8List imageBytes) async {
    final oldSealId = state.companySealId;
    final newSealId =
        'seal_${state.tenantId}_${DateTime.now().millisecondsSinceEpoch}';

    await _receiptStorage.saveBinary(
      tenantId: state.tenantId,
      blobId: newSealId,
      bytes: imageBytes,
    );

    if (oldSealId != null && oldSealId != newSealId) {
      await _receiptStorage.deleteBinary(
        tenantId: state.tenantId,
        blobId: oldSealId,
      );
    }

    state = state.copyWith(companySealId: newSealId);
    await _saveToVault();
  }

  Future<void> removeCompanySeal() async {
    final oldSealId = state.companySealId;
    if (oldSealId != null) {
      await _receiptStorage.deleteBinary(
        tenantId: state.tenantId,
        blobId: oldSealId,
      );
    }
    state = state.copyWith(clearCompanySeal: true);
    await _saveToVault();
  }

  Future<Uint8List?> loadCurrentCompanySealBytes() async {
    return _receiptStorage.loadBinary(
      tenantId: state.tenantId,
      blobId: state.companySealId,
    );
  }

  Future<void> updateUserRole(UserRole role) async {
    state = state.copyWith(userRole: role);
    await _saveToVault();
  }

  Future<void> updateBusinessMode(BusinessMode mode) async {
    state = state.copyWith(businessMode: mode);
    await _saveToVault();
  }

  Future<void> updateThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _saveToVault();
  }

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

  Future<void> updateFiscalEndMonth(int month) async {
    state = state.copyWith(fiscalEndMonth: month.clamp(1, 12));
    await _saveToVault();
  }

  Future<void> updateNotificationRule(NotificationRuleConfig rule) async {
    final nextMap = Map<String, NotificationRuleConfig>.from(
      state.notificationRules,
    )..[rule.ruleId] = rule;
    state = state.copyWith(notificationRules: nextMap);
    await _saveToVault();
  }

  /// リストア事前検証：バックアップ内の更新日時が現在より古い（先祖返り）かを判定
  ({bool isValid, bool isDegradation, DateTime? backupDate})
  checkBackupDegradation(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) {
        return (isValid: false, isDegradation: false, backupDate: null);
      }
      final vaults = decoded['vaults'];
      if (vaults is! Map<String, dynamic>) {
        return (isValid: false, isDegradation: false, backupDate: null);
      }
      DateTime? backupDate;
      final settingsVault = vaults[VaultStorage.vaultSettings];
      if (settingsVault is Map<String, dynamic> &&
          settingsVault['lastUpdatedAt'] is String) {
        backupDate = DateTime.tryParse(
          settingsVault['lastUpdatedAt'] as String,
        );
      }
      backupDate ??= DateTime.tryParse(decoded['exportedAt'] as String? ?? '');
      final isOlder =
          backupDate != null && backupDate.isBefore(state.lastUpdatedAt);
      return (isValid: true, isDegradation: isOlder, backupDate: backupDate);
    } catch (_) {
      return (isValid: false, isDegradation: false, backupDate: null);
    }
  }

  Future<String> exportBackupData({bool includeBinaries = true}) async {
    final exportMap = await _vaultStorage.exportSingleJsonVault();
    if (includeBinaries) {
      exportMap['receiptBlobs'] = await _receiptStorage.exportAllAsBase64(
        state.tenantId,
      );
    }
    return const JsonEncoder.withIndent('  ').convert(exportMap);
  }

  Future<bool> importBackupData(String jsonString) async {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) return false;
      final success = await _vaultStorage.importSingleJsonVault(decoded);
      if (success) {
        final blobs = decoded['receiptBlobs'];
        if (blobs is Map<String, dynamic>) {
          await _receiptStorage.importAllFromBase64(state.tenantId, blobs);
        }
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
      final vaults = allVaults['vaults'];
      if (vaults is Map<String, dynamic>) {
        for (final entry in vaults.entries) {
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
      }
    } catch (_) {}
    return total;
  }

  /// ゴミ箱を空にする (論理削除されたデータを物理消去)
  Future<void> purgeTrash() async {
    try {
      final allVaults = await _vaultStorage.exportSingleJsonVault();
      final vaults = allVaults['vaults'];
      if (vaults is Map<String, dynamic>) {
        for (final entry in vaults.entries) {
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
          } else if (vaultData is List) {
            final List<dynamic> cleaned = vaultData
                .where(
                  (item) =>
                      !(item is Map<String, dynamic> &&
                          item['isDeleted'] == true),
                )
                .toList();
            await _vaultStorage.writeVault(vaultKey, {'items': cleaned});
          }
        }
      }
    } catch (_) {}
  }

  /// 全Vaultデータの完全初期化
  Future<void> resetAllData() async {
    final currentTenant = state.tenantId;
    await _vaultStorage.clearAllVaults();
    await _receiptStorage.clearAllBlobs(currentTenant);
    state = AppSettings.initial();
    await _saveToVault();
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  final vault = ref.watch(vaultStorageProvider);
  final receiptStorage = ref.watch(receiptStorageRepositoryProvider);
  return SettingsNotifier(vault, receiptStorage);
});
