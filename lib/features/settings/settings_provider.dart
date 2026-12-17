// ==========================================
// FILE: lib/features/settings/settings_provider.dart (1/8)
// ==========================================
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/record_helper.dart';
import '../../core/vault/local_device_settings_storage.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/vault/storage_directory_provider.dart';
import '../../core/vault/vault_migrator.dart';
import '../../core/vault/vault_storage.dart';
import 'tenant_member_model.dart';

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
  final String ruleId;
  final String moduleTitle;
  final bool isEnabled;
  final int daysBefore;
  final int notifyHour;
  final int notifyMinute;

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
    // ==========================================
    // FILE: lib/features/settings/settings_provider.dart (2/8)
    // ==========================================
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
    '3003': NotificationRuleConfig(
      ruleId: '3003',
      moduleTitle: '給与支給予定日超過アラート',
      daysBefore: 0,
      notifyHour: 9,
      notifyMinute: 0,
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

/// ⚙️ アプリ共通設定モデル (`spec_core-v5.md` / `10_multiuser_roadmap.md` 準拠)
class AppSettings {
  final String companyName;
  final String tenantId;
  final List<TenantMember> members;
  final String activeMemberId;
  final BusinessMode businessMode;
  final AppThemeMode themeMode;
  final SohoColorTheme colorTheme;
  final SohoFontScale fontScale;
  final Set<ModuleType> activeModules;
  final DateTime lastUpdatedAt;

  // --- 帳票発行者情報・印影参照ID (テナント共通基盤) ---
  final String postalCode;
  final String address;
  final String phoneNumber;
  final String invoiceNumber;
  final String bankAccountInfo;
  final String? companySealId;

  // --- 事業年度決算月 ---
  final int fiscalEndMonth;

  // --- 機能別OS通知ルール設定 ---
  final Map<String, NotificationRuleConfig> notificationRules;

  const AppSettings({
    required this.companyName,
    required this.tenantId,
    required this.members,
    required this.activeMemberId,
    required this.businessMode,
    required this.themeMode,
    this.colorTheme = SohoColorTheme.classic,
    this.fontScale = SohoFontScale.standard,
    required this.activeModules,
    required this.lastUpdatedAt,
    this.postalCode = '',
    this.address = '',
    this.phoneNumber = '',
    this.invoiceNumber = '',
    this.bankAccountInfo = '',
    this.companySealId,
    this.fiscalEndMonth = 3,
    this.notificationRules = const {},
  });

  List<TenantMember> get activeMembers =>
      members.where((m) => m.isActive).toList();

  bool get isMultiUserMode => activeMembers.length >= 2;

  TenantMember get currentMember {
    final active = activeMembers;
    if (active.isEmpty) {
      return members.isNotEmpty
          ? members.first
          : const TenantMember(
              id: 'mem-owner',
              userId: 'owner',
              displayName: 'オーナー',
              role: UserRole.admin,
            );
    }
    return active.firstWhere(
      (m) => m.id == activeMemberId,
      orElse: () => active.first,
    );
  }

  // 既存コード互換ゲッター
  String get userId => currentMember.userId;
  UserRole get userRole => currentMember.role;
  String get employeeName => currentMember.employeeName;
  int get dependentsCount => currentMember.dependentsCount;

  // ==========================================
  // FILE: lib/features/settings/settings_provider.dart (3/8)
  // ==========================================
  // 3ロール RBAC 権限判定ゲッター
  bool get isAdmin => userRole == UserRole.admin;
  bool get isAccountant => userRole == UserRole.accountant;
  bool get isMember => userRole == UserRole.member;
  bool get canApproveAndManagePayroll => isAdmin || isAccountant;
  bool get canSwitchTargetUser => isMultiUserMode && (isAdmin || isAccountant);
  bool get canEditTenantAndSeal => isAdmin;
  bool get canManageMembers => isAdmin;

  bool canAccessModule(ModuleType type) {
    if (!isMember) return true;
    return type == ModuleType.attendance ||
        type == ModuleType.expense ||
        type == ModuleType.payroll ||
        type == ModuleType.yearEndTax;
  }

  int get effectiveFiscalEndMonth =>
      businessMode == BusinessMode.soleProprietor ? 12 : fiscalEndMonth;

  /// 初回起動時は固有の tenantId を自動採番（1人複数端末クラウドドライブ紐付けの一意識別子）
  factory AppSettings.initial({String? customTenantId}) {
    const ownerMember = TenantMember(
      id: 'mem-owner',
      userId: 'owner',
      displayName: 'オーナー',
      employeeName: '',
      role: UserRole.admin,
    );
    final generatedTenantId =
        (customTenantId != null && customTenantId.trim().isNotEmpty)
        ? customTenantId.trim()
        : RecordHelper.generateRecordId('tnt');

    return AppSettings(
      companyName: 'SOHO LIFE Office',
      tenantId: generatedTenantId,
      members: const [ownerMember],
      activeMemberId: ownerMember.id,
      businessMode: BusinessMode.corporate,
      themeMode: AppThemeMode.navy,
      colorTheme: SohoColorTheme.classic,
      fontScale: SohoFontScale.standard,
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
    List<TenantMember>? members,
    String? activeMemberId,
    BusinessMode? businessMode,
    AppThemeMode? themeMode,
    SohoColorTheme? colorTheme,
    SohoFontScale? fontScale,
    Set<ModuleType>? activeModules,
    DateTime? lastUpdatedAt,
    String? postalCode,
    String? address,
    String? phoneNumber,
    String? invoiceNumber,
    String? bankAccountInfo,
    String? companySealId,
    bool clearCompanySeal = false,
    int? fiscalEndMonth,
    Map<String, NotificationRuleConfig>? notificationRules,
  }) {
    return AppSettings(
      companyName: companyName ?? this.companyName,
      tenantId: tenantId ?? this.tenantId,
      members: members ?? this.members,
      activeMemberId: activeMemberId ?? this.activeMemberId,
      businessMode: businessMode ?? this.businessMode,
      themeMode: themeMode ?? this.themeMode,
      colorTheme: colorTheme ?? this.colorTheme,
      fontScale: fontScale ?? this.fontScale,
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
      fiscalEndMonth: fiscalEndMonth ?? this.fiscalEndMonth,
      notificationRules: notificationRules ?? this.notificationRules,
    );
  }

  // ==========================================
  // FILE: lib/features/settings/settings_provider.dart (4/8)
  // ==========================================
  Map<String, dynamic> toJson() {
    return {
      'companyName': companyName,
      'tenantId': tenantId,
      'members': members.map((m) => m.toJson()).toList(),
      'activeMemberId': activeMemberId,
      'businessMode': businessMode.name,
      'themeMode': themeMode.name,
      'colorTheme': colorTheme.toJson(),
      'fontScale': fontScale.toJson(),
      'activeModules': activeModules.map((m) => m.name).toList(),
      'lastUpdatedAt': lastUpdatedAt.toIso8601String(),
      'postalCode': postalCode,
      'address': address,
      'phoneNumber': phoneNumber,
      'invoiceNumber': invoiceNumber,
      'bankAccountInfo': bankAccountInfo,
      'companySealId': companySealId,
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
    final colorTheme = SohoColorTheme.fromJson(json['colorTheme'] as String?);
    final fontScale = SohoFontScale.fromJson(json['fontScale'] as String?);

    final rawMembers = json['members'] as List<dynamic>?;
    final List<TenantMember> parsedMembers;
    if (rawMembers != null && rawMembers.isNotEmpty) {
      parsedMembers = rawMembers
          .whereType<Map>()
          .map((e) => TenantMember.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } else {
      final legacyUserId = json['userId'] as String? ?? 'owner';
      final legacyEmpName = json['employeeName'] as String? ?? '';
      final legacyRoleStr = json['userRole'] as String? ?? 'admin';
      final legacyRole = UserRole.values.firstWhere(
        (e) => e.name == legacyRoleStr,
        orElse: () => UserRole.admin,
      );
      parsedMembers = [
        TenantMember(
          id: 'mem-owner',
          userId: legacyUserId,
          displayName: legacyEmpName.isNotEmpty ? legacyEmpName : 'オーナー',
          employeeName: legacyEmpName,
          role: legacyRole,
          dependentsCount: (json['dependentsCount'] as num?)?.toInt() ?? 0,
        ),
      ];
    }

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

    final rawTenant = (json['tenantId'] as String? ?? '').trim();

    return AppSettings(
      companyName: json['companyName'] as String? ?? 'SOHO LIFE Office',
      tenantId: rawTenant.isEmpty ? 'default-tenant' : rawTenant,
      members: parsedMembers,
      activeMemberId:
          json['activeMemberId'] as String? ?? parsedMembers.first.id,
      businessMode: businessMode,
      themeMode: themeMode,
      colorTheme: colorTheme,
      fontScale: fontScale,
      activeModules: activeModules,
      lastUpdatedAt: updatedAtStr != null
          ? DateTime.tryParse(updatedAtStr) ?? DateTime.now()
          : DateTime.now(),
      postalCode: json['postalCode'] as String? ?? '',
      address: json['address'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      bankAccountInfo: json['bankAccountInfo'] as String? ?? '',
      companySealId: json['companySealId'] as String?,
      fiscalEndMonth: (json['fiscalEndMonth'] as num?)?.toInt() ?? 3,
      notificationRules: mergedRules,
    );
  }
}

// ==========================================
// FILE: lib/features/settings/settings_provider.dart (5/8)
// ==========================================
/// ⚙️ アプリ共通設定 StateNotifier (`spec_core-v5.md` / 1人複数端末クラウドドライブ対応)
class SettingsNotifier extends StateNotifier<AppSettings> {
  final VaultStorage _vaultStorage;
  final ReceiptStorageRepository _receiptStorage;
  final StorageDirectoryService _directoryService;
  final LocalDeviceConfigNotifier _deviceConfigNotifier;

  SettingsNotifier(
    this._vaultStorage,
    this._receiptStorage,
    this._directoryService,
    this._deviceConfigNotifier,
  ) : super(AppSettings.initial()) {
    _loadFromVault();
  }

  /// アプリ起動時・フォアグラウンド復帰時に設定を再読み込み
  Future<void> reloadFromVault() => _loadFromVault();

  Future<void> _loadFromVault() async {
    try {
      // クラウドドライブ有効時はマニフェストの tenantId を優先確認
      final activeBaseDir = await _directoryService
          .resolveActiveBaseDirectory();
      final manifest = await _directoryService.readTenantManifest(
        activeBaseDir,
      );
      final preferredTenantId = manifest?.tenantId;

      Map<String, dynamic>? json;
      if (preferredTenantId != null && preferredTenantId.isNotEmpty) {
        json = await _vaultStorage.readVaultForTenant(
          baseVaultKey: VaultStorage.vaultSettings,
          tenantId: preferredTenantId,
        );
      }
      json ??= await _vaultStorage.readVault(VaultStorage.vaultSettings);

      if (json != null) {
        final loaded = AppSettings.fromJson(json);
        await _migrateDefaultTenantIfNeeded(loaded);
      } else {
        // 初回新規起動：固有UUIDの tenantId を刻印して初期保存
        await _saveToVault();
      }
    } catch (_) {}
  }

  /// 旧 `'default-tenant'` で運用されていた場合、固有UUIDの `tenantId` へシームレス自動移行
  Future<void> _migrateDefaultTenantIfNeeded(AppSettings loaded) async {
    if (loaded.tenantId != 'default-tenant') {
      state = loaded;
      await _vaultStorage.writeVaultForTenant(
        baseVaultKey: VaultStorage.vaultSettings,
        tenantId: loaded.tenantId,
        data: loaded.toJson(),
      );
      return;
    }

    final newTenantId = RecordHelper.generateRecordId('tnt');
    try {
      final baseDir = await _directoryService.resolveActiveBaseDirectory();
      final legacyBlobDir = Directory(
        '${baseDir.path}/receipt_blobs_tenant_default-tenant',
      );
      final newBlobDir = Directory(
        '${baseDir.path}/receipt_blobs_tenant_$newTenantId',
      );
      if (await legacyBlobDir.exists() && !await newBlobDir.exists()) {
        await legacyBlobDir.rename(newBlobDir.path);
      }
    } catch (_) {}

    final migrated = loaded.copyWith(
      tenantId: newTenantId,
      lastUpdatedAt: DateTime.now(),
    );
    state = migrated;
    await _saveToVault();
  }

  Future<void> _saveToVault() async {
    final updated = state.copyWith(lastUpdatedAt: DateTime.now());
    state = updated;
    final payload = updated.toJson();

    await _vaultStorage.writeVault(VaultStorage.vaultSettings, payload);
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultSettings,
      tenantId: updated.tenantId,
      data: payload,
    );
    await _syncManifestIfCloudDriveActive(updated);
  }

  Future<void> _syncManifestIfCloudDriveActive(AppSettings current) async {
    try {
      final config = _deviceConfigNotifier.state;
      if (!config.isCloudDriveActive) return;
      final cloudDir = Directory(config.cloudDriveDirectoryPath);
      await _directoryService.writeTenantManifest(
        cloudDir,
        TenantManifest(
          tenantId: current.tenantId,
          companyName: current.companyName,
          schemaVersion: VaultMigrator.currentSchemaVersion,
          updatedAt: current.lastUpdatedAt.toIso8601String(),
        ),
      );
    } catch (_) {}
  }

  // ==========================================
  // FILE: lib/features/settings/settings_provider.dart (6/8)
  // ==========================================
  Future<TenantManifest?> inspectCloudDriveDirectory(String dirPath) async {
    final trimmed = dirPath.trim();
    if (trimmed.isEmpty) return null;
    return _directoryService.readTenantManifest(Directory(trimmed));
  }

  Future<bool> connectToCloudDriveAsHost(String cloudDirPath) async {
    try {
      final trimmed = cloudDirPath.trim();
      if (trimmed.isEmpty) return false;
      final targetDir = Directory(trimmed);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      final backupJsonStr = await exportBackupData(includeBinaries: true);

      await _deviceConfigNotifier.updateStorageLocation(
        mode: StorageLocationMode.cloudDrive,
        cloudDriveDirectoryPath: trimmed,
      );

      final imported = await importBackupData(backupJsonStr);
      if (!imported) return false;

      await _syncManifestIfCloudDriveActive(state);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> linkToExistingCloudDriveTenant(String cloudDirPath) async {
    try {
      final trimmed = cloudDirPath.trim();
      if (trimmed.isEmpty) return false;
      final targetDir = Directory(trimmed);
      final manifest = await _directoryService.readTenantManifest(targetDir);
      if (manifest == null || manifest.tenantId.isEmpty) return false;

      await _deviceConfigNotifier.updateStorageLocation(
        mode: StorageLocationMode.cloudDrive,
        cloudDriveDirectoryPath: trimmed,
      );

      await _loadFromVault();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnectCloudDriveToLocal({
    bool copyCloudDataToLocal = true,
  }) async {
    String? snapshotJson;
    if (copyCloudDataToLocal) {
      snapshotJson = await exportBackupData(includeBinaries: true);
    }

    await _deviceConfigNotifier.updateStorageLocation(
      mode: StorageLocationMode.local,
      cloudDriveDirectoryPath: '',
    );

    if (snapshotJson != null) {
      await importBackupData(snapshotJson);
    } else {
      await _loadFromVault();
    }
  }

  Future<void> updateCompanyName(String name) async {
    state = state.copyWith(companyName: name);
    await _saveToVault();
  }

  Future<void> switchSimulatedMember(String memberId) async {
    final target = state.activeMembers.where((m) => m.id == memberId);
    if (target.isEmpty) return;
    state = state.copyWith(activeMemberId: memberId);
    await _saveToVault();
  }

  Future<void> addTenantMember({
    required String displayName,
    String employeeName = '',
    UserRole role = UserRole.member,
    int dependentsCount = 0,
  }) async {
    if (!state.canManageMembers) return;
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return;

    final newMember = TenantMember(
      id: RecordHelper.generateRecordId('mem'),
      userId: RecordHelper.generateRecordId('usr'),
      displayName: trimmed,
      employeeName: employeeName.trim().isNotEmpty
          ? employeeName.trim()
          : trimmed,
      role: role,
      dependentsCount: dependentsCount.clamp(0, 20),
    );
    state = state.copyWith(members: [...state.members, newMember]);
    await _saveToVault();
  }

  Future<String?> updateTenantMember(TenantMember updatedMember) async {
    if (!state.canManageMembers) return '管理者権限が必要です';
    final activeAdmins = state.activeMembers
        .where((m) => m.role == UserRole.admin)
        .toList();
    final isLastAdmin =
        activeAdmins.length == 1 && activeAdmins.first.id == updatedMember.id;
    if (isLastAdmin &&
        (!updatedMember.isActive || updatedMember.role != UserRole.admin)) {
      return '最後の有効な管理者（Admin）はロール変更または無効化できません';
    }

    final nextMembers = state.members
        .map((m) => m.id == updatedMember.id ? updatedMember : m)
        .toList();
    var nextActiveId = state.activeMemberId;
    if (!updatedMember.isActive && updatedMember.id == nextActiveId) {
      final fallback = nextMembers.firstWhere((m) => m.isActive);
      nextActiveId = fallback.id;
    }
    state = state.copyWith(members: nextMembers, activeMemberId: nextActiveId);
    await _saveToVault();
    return null;
  }

  // ==========================================
  // FILE: lib/features/settings/settings_provider.dart (7/8)
  // ==========================================
  Future<void> updateEmployeeTaxProfile({
    String? employeeName,
    int? dependentsCount,
  }) async {
    final cur = state.currentMember;
    final updated = cur.copyWith(
      employeeName: employeeName ?? cur.employeeName,
      displayName: (employeeName != null && employeeName.trim().isNotEmpty)
          ? employeeName.trim()
          : cur.displayName,
      dependentsCount: dependentsCount != null
          ? dependentsCount.clamp(0, 20)
          : cur.dependentsCount,
    );
    final nextMembers = state.members
        .map((m) => m.id == cur.id ? updated : m)
        .toList();
    state = state.copyWith(members: nextMembers);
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
    await updateTenantMember(state.currentMember.copyWith(role: role));
  }

  Future<void> updateBusinessMode(BusinessMode mode) async {
    state = state.copyWith(businessMode: mode);
    await _saveToVault();
  }

  Future<void> updateThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _saveToVault();
  }

  /// 🎨 カラーテーマ（スタンダード / レイブリック / ν / Hi-ν / ユニコーン / サザビー等）の更新
  Future<void> updateColorTheme(SohoColorTheme theme) async {
    state = state.copyWith(colorTheme: theme);
    await _saveToVault();
  }

  /// 🔠 アプリ内文字サイズ倍率（標準 / 大きめ / 特大）の更新
  Future<void> updateFontScale(SohoFontScale scale) async {
    state = state.copyWith(fontScale: scale);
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

  // ==========================================
  // FILE: lib/features/settings/settings_provider.dart (8/8)
  // ==========================================
  Future<String> exportBackupData({bool includeBinaries = true}) async {
    final exportMap = await _vaultStorage.exportSingleJsonVault(
      tenantId: state.tenantId,
    );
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
      final success = await _vaultStorage.importSingleJsonVault(
        decoded,
        tenantId: state.tenantId,
      );
      if (success) {
        final blobs = decoded['receiptBlobs'];
        if (blobs is Map<String, dynamic>) {
          final vaults = decoded['vaults'];
          String restoredTenantId = state.tenantId;
          if (vaults is Map && vaults[VaultStorage.vaultSettings] is Map) {
            final t =
                (vaults[VaultStorage.vaultSettings]['tenantId'] as String? ??
                        '')
                    .trim();
            if (t.isNotEmpty) restoredTenantId = t;
          }
          await _receiptStorage.importAllFromBase64(restoredTenantId, blobs);
        }
        await _loadFromVault();
      }
      return success;
    } catch (_) {
      return false;
    }
  }

  Future<int> countLogicalDeletedRecords() async {
    int total = 0;
    try {
      final allVaults = await _vaultStorage.exportSingleJsonVault(
        tenantId: state.tenantId,
      );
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

  Future<void> purgeTrash() async {
    try {
      final allVaults = await _vaultStorage.exportSingleJsonVault(
        tenantId: state.tenantId,
      );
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
              } else {
                cleaned[key] = val;
              }
            });
            await _vaultStorage.writeVaultForTenant(
              baseVaultKey: vaultKey,
              tenantId: state.tenantId,
              data: cleaned,
            );
          } else if (vaultData is List) {
            final List<dynamic> cleaned = vaultData
                .where(
                  (item) =>
                      !(item is Map<String, dynamic> &&
                          item['isDeleted'] == true),
                )
                .toList();
            await _vaultStorage.writeVaultForTenant(
              baseVaultKey: vaultKey,
              tenantId: state.tenantId,
              data: {'items': cleaned},
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> resetAllData() async {
    final currentTenant = state.tenantId;
    await _vaultStorage.clearAllVaults(tenantId: currentTenant);
    await _receiptStorage.clearAllBlobs(currentTenant);
    state = AppSettings.initial();
    await _saveToVault();
  }

  Future<DateTime> resolveLocalLatestUpdatedAt() async {
    DateTime latest = state.lastUpdatedAt;
    for (final key in VaultStorage.allVaultKeys) {
      final data = key == VaultStorage.vaultSettings
          ? await _vaultStorage.readVault(key)
          : await _vaultStorage.readVaultForTenant(
              baseVaultKey: key,
              tenantId: state.tenantId,
            );
      final extracted = VaultStorage.extractLatestUpdatedAt(data);
      if (extracted != null && extracted.isAfter(latest)) {
        latest = extracted;
      }
    }
    return latest;
  }

  Future<({String jsonText, String suggestedFileName, DateTime exportedAt})>
  buildSingleJsonExport({
    required SingleJsonFileType fileType,
    LocalDeviceConfigNotifier? deviceConfigNotifier,
  }) async {
    final rootMap = await _vaultStorage.exportSingleJsonVault(
      tenantId: state.tenantId,
      fileType: fileType,
    );
    final receiptBlobs = await _receiptStorage.exportAllAsBase64(
      state.tenantId,
    );
    rootMap['receiptBlobs'] = receiptBlobs;

    final exportedAt =
        DateTime.tryParse(rootMap['exportedAt'] as String? ?? '') ??
        DateTime.now();

    if (fileType == SingleJsonFileType.sync && deviceConfigNotifier != null) {
      await deviceConfigNotifier.recordExport(exportedAt: exportedAt);
    }

    final fileName = VaultStorage.buildSingleJsonFileName(
      fileType: fileType,
      tenantId: state.tenantId,
      timestamp: exportedAt,
    );
    const encoder = JsonEncoder.withIndent('  ');
    return (
      jsonText: encoder.convert(rootMap),
      suggestedFileName: fileName,
      exportedAt: exportedAt,
    );
  }

  Future<BackupInspectionResult> inspectSingleJsonImport(
    String jsonString,
  ) async {
    final localLatest = await resolveLocalLatestUpdatedAt();
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) {
        return BackupInspectionResult(
          isValid: false,
          localLatestUpdatedAt: localLatest,
          errorMessage: 'JSONオブジェクト形式ではありません。',
        );
      }

      final vaults = decoded['vaults'];
      if (vaults is! Map<String, dynamic>) {
        return BackupInspectionResult(
          isValid: false,
          localLatestUpdatedAt: localLatest,
          errorMessage: 'SOHO LIFE の統合データ（vaults）が含まれていません。',
        );
      }

      final fileType = SingleJsonFileType.fromCode(
        decoded['fileType'] as String?,
      );
      String fileTenantId = (decoded['tenantId'] as String? ?? '').trim();
      if (fileTenantId.isEmpty && vaults[VaultStorage.vaultSettings] is Map) {
        final sMap = Map<String, dynamic>.from(
          vaults[VaultStorage.vaultSettings] as Map,
        );
        fileTenantId = (sMap['tenantId'] as String? ?? '').trim();
      }

      final fileExportedAt = DateTime.tryParse(
        decoded['exportedAt'] as String? ?? '',
      );
      final fileLatestUpdatedAt =
          DateTime.tryParse(decoded['latestDataUpdatedAt'] as String? ?? '') ??
          VaultStorage.extractLatestUpdatedAt(vaults) ??
          fileExportedAt;

      final isTenantMismatch =
          fileTenantId.isNotEmpty &&
          state.tenantId.isNotEmpty &&
          fileTenantId != state.tenantId;

      final isOlder =
          fileLatestUpdatedAt != null &&
          localLatest.isAfter(
            fileLatestUpdatedAt.add(const Duration(seconds: 2)),
          );

      return BackupInspectionResult(
        isValid: true,
        fileType: fileType,
        fileTenantId: fileTenantId,
        isTenantMismatch: isTenantMismatch,
        isDegradation: isOlder,
        fileExportedAt: fileExportedAt,
        fileLatestUpdatedAt: fileLatestUpdatedAt,
        localLatestUpdatedAt: localLatest,
      );
    } catch (e) {
      return BackupInspectionResult(
        isValid: false,
        localLatestUpdatedAt: localLatest,
        errorMessage: 'JSONの解析に失敗しました: $e',
      );
    }
  }

  Future<bool> executeSingleJsonImport(
    String jsonString, {
    LocalDeviceConfigNotifier? deviceConfigNotifier,
  }) async {
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is! Map<String, dynamic>) return false;

      final vaults = decoded['vaults'];
      if (vaults is! Map<String, dynamic>) return false;

      String targetTenantId = (decoded['tenantId'] as String? ?? '').trim();
      if (targetTenantId.isEmpty && vaults[VaultStorage.vaultSettings] is Map) {
        final sMap = Map<String, dynamic>.from(
          vaults[VaultStorage.vaultSettings] as Map,
        );
        targetTenantId = (sMap['tenantId'] as String? ?? '').trim();
      }
      if (targetTenantId.isEmpty) {
        targetTenantId = state.tenantId;
      }

      final ok = await _vaultStorage.importSingleJsonVault(
        decoded,
        tenantId: targetTenantId,
      );
      if (!ok) return false;

      final blobs = decoded['receiptBlobs'];
      if (blobs is Map<String, dynamic>) {
        await _receiptStorage.importAllFromBase64(targetTenantId, blobs);
      }

      await reloadFromVault();

      if (deviceConfigNotifier != null) {
        final fileExportedAt = DateTime.tryParse(
          decoded['exportedAt'] as String? ?? '',
        );
        await deviceConfigNotifier.recordImport(
          importedAt: DateTime.now(),
          fileExportedAt: fileExportedAt,
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  final vault = ref.watch(vaultStorageProvider);
  final receiptStorage = ref.watch(receiptStorageRepositoryProvider);
  final directoryService = ref.watch(storageDirectoryServiceProvider);
  final deviceConfigNotifier = ref.watch(localDeviceConfigProvider.notifier);
  return SettingsNotifier(
    vault,
    receiptStorage,
    directoryService,
    deviceConfigNotifier,
  );
});

/// 業務画面の閲覧対象ユーザーID（null = 全員表示 ※admin/accountantのみ許容）
final rawTargetUserIdProvider = StateProvider<String?>((ref) => null);

/// RBAC強制適用済みの閲覧対象ユーザーID（memberは強制的に自分自身のuserIdへロック）
final effectiveTargetUserIdProvider = Provider<String?>((ref) {
  final settings = ref.watch(settingsProvider);
  if (settings.isMember) return settings.userId;
  final raw = ref.watch(rawTargetUserIdProvider);
  if (raw == null) return null;
  final exists = settings.activeMembers.any((m) => m.userId == raw);
  return exists ? raw : null;
});

/// 統合JSONファイルの事前検証結果モデル（Stage 1.5 ガード判定用）
class BackupInspectionResult {
  final bool isValid;
  final SingleJsonFileType fileType;
  final String fileTenantId;
  final bool isTenantMismatch;
  final bool isDegradation;
  final DateTime? fileExportedAt;
  final DateTime? fileLatestUpdatedAt;
  final DateTime localLatestUpdatedAt;
  final String? errorMessage;
  const BackupInspectionResult({
    required this.isValid,
    this.fileType = SingleJsonFileType.backup,
    this.fileTenantId = '',
    this.isTenantMismatch = false,
    this.isDegradation = false,
    this.fileExportedAt,
    this.fileLatestUpdatedAt,
    required this.localLatestUpdatedAt,
    this.errorMessage,
  });
}
