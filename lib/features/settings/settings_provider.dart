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
  final String postalCode; // 郵便番号 (例: 100-0001)
  final String address; // 所在地
  final String phoneNumber; // 電話番号
  final String invoiceNumber; // 適格請求書発行事業者登録番号 (T+13桁)
  final String bankAccountInfo; // 振込先口座情報テキスト
  final String? companySealId; // 印影透過PNG参照ID (null時は帳票PDF印影枠非表示)

  // --- ユーザー共通労務・税務属性 (給与・年末調整・源泉徴収票共通参照) ---
  final String employeeName; // 氏名 (給与支払明細書・源泉徴収票印字用)
  final int dependentsCount; // 税法上の扶養親族等の数 (電算機計算の特例・年末調整共通)
  final int fiscalEndMonth;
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
      postalCode: '',
      address: '',
      phoneNumber: '',
      invoiceNumber: '',
      bankAccountInfo: '',
      companySealId: null,
    );
  }

  /// 互換性ヘルパー: 1人法人判定
  bool get isSoloCorporation => businessMode == BusinessMode.corporate;

  /// 互換性ヘルパー: モジュール有効化判定
  bool isModuleEnabled(ModuleType type) => activeModules.contains(type);

  /// T+13桁 インボイス登録番号の形式検証 (空欄は正常扱い)
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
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
    await _vaultStorage.writeVault(
      VaultStorage.vaultSettings,
      updated.toJson(),
    );
  }

  /// 事業者名 / 会社名の更新
  Future<void> updateCompanyName(String name) async {
    state = state.copyWith(companyName: name);
    await _saveToVault();
  }

  /// ユーザー共通労務・税務属性（氏名・税法上の扶養親族等の数）の更新
  /// ※給与設定画面・年末調整画面のどちらからでも呼び出し可能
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

  /// 帳票発行者情報（郵便番号・所在地・電話番号・インボイス番号・振込先口座）の一括更新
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

  /// 自社印影画像の登録・更新 (分離ストレージへ保存し参照IDを更新)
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

  /// 自社印影画像の削除 (帳票PDF出力時は印影枠非表示にフォールバック)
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

  /// 現在の自社印影バイナリを取得 (未登録時は null)
  Future<Uint8List?> loadCurrentCompanySealBytes() async {
    return _receiptStorage.loadBinary(
      tenantId: state.tenantId,
      blobId: state.companySealId,
    );
  }

  /// テナントID / ユーザーID の更新
  Future<void> updateSessionIdentifiers({
    String? tenantId,
    String? userId,
  }) async {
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
    final mode = isSoloCorporation
        ? BusinessMode.corporate
        : BusinessMode.soleProprietor;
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

  /// 9-Vault 統合JSONデータのエクスポート (分離バイナリ含む)
  Future<String> exportBackupData({bool includeBinaries = true}) async {
    final Map<String, dynamic> exportMap = await _vaultStorage
        .exportSingleJsonVault();
    if (includeBinaries) {
      exportMap['receiptBlobs'] = await _receiptStorage.exportAllAsBase64(
        state.tenantId,
      );
    }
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

  /// 決算月の更新（1〜12月 ※個人事業主モード時は12月固定）
  Future<void> updateFiscalEndMonth(int month) async {
    state = state.copyWith(fiscalEndMonth: month.clamp(1, 12));
    await _saveToVault();
  }
}

/// 共通設定 Riverpod プロバイダ
final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  final vault = ref.watch(vaultStorageProvider);
  final receiptStorage = ref.watch(receiptStorageRepositoryProvider);
  return SettingsNotifier(vault, receiptStorage);
});
