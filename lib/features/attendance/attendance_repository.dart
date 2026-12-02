import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/vault/vault_storage.dart';
import 'attendance_model.dart';

/// 💾 勤怠モジュール リポジトリ (Vault 永続化 ＆ CRUD 操作)
///
/// `spec_core-v3.md` 確定仕様に100%準拠。
/// - ストレージ3階層分離 (Tenant / User / Records) 対応
/// - 物理削除から論理削除 (isDeleted = true) への刷新
/// - 旧 vault_attendance 単一キーからの透明な自動マイグレーション & 後方互換性
class AttendanceRepository {
  final VaultStorage _vaultStorage;

  AttendanceRepository(this._vaultStorage);

  // ==========================================
  // 🔑 ストレージキー解決ヘルパー
  // ==========================================

  /// テナント設定（自動採番・拠点・案件プリセット等）のVaultキー
  String _getTenantVaultKey(String tenantId) => 'attendance_tenant_$tenantId';

  /// ユーザー設定（個人別基本シフト等）のVaultキー
  String _getUserVaultKey(String tenantId, String userId) =>
      'attendance_user_${tenantId}_$userId';

  /// 勤怠明細レコードのVaultキー
  String _getRecordsVaultKey(String tenantId, String userId) =>
      'attendance_records_user_${tenantId}_$userId';

  /// 互換読み込み：3階層キーから読み込み、無ければ旧 vault_attendance から読み込む
  Future<Map<String, dynamic>> _loadVaultWithFallback(
    String key,
  ) async {
    final newVaultData = await _vaultStorage.readVault(key);
    if (newVaultData != null && newVaultData.isNotEmpty) {
      return newVaultData;
    }
    // 後方互換：旧キーから取得
    final legacyVaultData =
        await _vaultStorage.readVault(VaultStorage.vaultAttendance);
    return legacyVaultData ?? <String, dynamic>{};
  }

  // ==========================================
  // 1. 設定情報 (AttendanceSettings) CRUD
  // ==========================================

  /// 勤怠設定の取得 (未存在時は初期設定を返却)
  Future<AttendanceSettings> fetchSettings({
    String tenantId = 'default-tenant',
    String userId = 'owner',
  }) async {
    final raw = await _loadVaultWithFallback(_getTenantVaultKey(tenantId));
    final settingsJson = raw['settings'];
    if (settingsJson is Map<String, dynamic>) {
      return AttendanceSettings.fromJson(settingsJson);
    }
    return AttendanceSettings();
  }

  /// 勤怠設定の保存
  Future<void> saveSettings(
    AttendanceSettings settings, {
    String tenantId = 'default-tenant',
    String userId = 'owner',
  }) async {
    final tenantKey = _getTenantVaultKey(tenantId);
    final raw = (await _vaultStorage.readVault(tenantKey)) ??
        await _loadVaultWithFallback(tenantKey);

    raw['settings'] = settings.toJson();
    await _vaultStorage.writeVault(tenantKey, raw);
  }

  // ==========================================
  // 2. 打刻明細 (AttendanceRecord) CRUD
  // ==========================================

  /// すべての打刻明細レコードを取得 (dateKey -> AttendanceRecord)
  /// [includeDeleted] が false の場合は論理削除済み (isDeleted == true) のレコードを除外
  Future<Map<String, AttendanceRecord>> fetchAllRecords({
    String tenantId = 'default-tenant',
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final recordsKey = _getRecordsVaultKey(tenantId, userId);
    final raw = await _loadVaultWithFallback(recordsKey);
    final recordsJson = raw['records'];
    if (recordsJson is! Map<String, dynamic>) {
      return <String, AttendanceRecord>{};
    }

    final Map<String, AttendanceRecord> result = {};
    for (final entry in recordsJson.entries) {
      if (entry.value is Map<String, dynamic>) {
        final record = AttendanceRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        // 論理削除フィルター
        if (includeDeleted || !record.isDeleted) {
          result[entry.key] = record;
        }
      }
    }
    return result;
  }

  /// 指定日付 (YYYY-MM-DD) の打刻明細を取得
  Future<AttendanceRecord?> fetchRecordByDate(
    String dateKey, {
    String tenantId = 'default-tenant',
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final records = await fetchAllRecords(
      tenantId: tenantId,
      userId: userId,
      includeDeleted: includeDeleted,
    );
    return records[dateKey];
  }

  /// 打刻明細の作成・更新 (upsert)
  /// spec_core-v3.md に基づき、tenantId, userId, updatedAt, version を最新化して保存
  Future<void> saveRecord(
    AttendanceRecord record, {
    String tenantId = 'default-tenant',
    String userId = 'owner',
  }) async {
    final recordsKey = _getRecordsVaultKey(tenantId, userId);
    final raw = (await _vaultStorage.readVault(recordsKey)) ??
        await _loadVaultWithFallback(recordsKey);

    final recordsJson =
        (raw['records'] as Map<String, dynamic>?) ?? <String, dynamic>{};

    final updatedRecord = record.copyWith(
      tenantId: tenantId,
      userId: userId,
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );

    recordsJson[updatedRecord.dateKey] = updatedRecord.toJson();
    raw['records'] = recordsJson;

    await _vaultStorage.writeVault(recordsKey, raw);
  }

  /// 指定日付 (YYYY-MM-DD) の打刻明細を論理削除 (isDeleted = true)
  Future<void> deleteRecord(
    String dateKey, {
    String tenantId = 'default-tenant',
    String userId = 'owner',
  }) async {
    final existing = await fetchRecordByDate(
      dateKey,
      tenantId: tenantId,
      userId: userId,
      includeDeleted: true,
    );

    if (existing != null) {
      final deletedRecord = existing.copyWith(
        isDeleted: true,
        updatedAt: DateTime.now(),
        version: existing.version + 1,
      );
      await saveRecord(deletedRecord, tenantId: tenantId, userId: userId);
    }
  }

  /// 指定年月 (例: 2026年12月) の打刻明細リストを取得 (日付順昇順)
  Future<List<AttendanceRecord>> fetchMonthlyRecords(
    int year,
    int month, {
    String tenantId = 'default-tenant',
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final records = await fetchAllRecords(
      tenantId: tenantId,
      userId: userId,
      includeDeleted: includeDeleted,
    );
    final prefix = '$year-${month.toString().padLeft(2, '0')}';

    final monthly =
        records.values.where((r) => r.dateKey.startsWith(prefix)).toList();
    monthly.sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return monthly;
  }
}

/// 勤怠リポジトリ Riverpod Provider
final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return AttendanceRepository(vaultStorage);
});
