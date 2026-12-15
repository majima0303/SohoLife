import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/vault/base_repository.dart';
import '../../core/vault/vault_storage.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';

/// 💾 勤怠モジュール リポジトリ (SohoRecordRepository / SohoSettingsRepository 準拠)
class AttendanceRepository
    implements
        SohoRecordRepository<AttendanceRecord>,
        SohoSettingsRepository<AttendanceSettings> {
  final VaultStorage _vaultStorage;
  final String _tenantId;

  AttendanceRepository(this._vaultStorage, {String tenantId = 'default-tenant'})
    : _tenantId = tenantId;

  String _resolveTenantId(String? tenantId) =>
      (tenantId != null && tenantId.isNotEmpty) ? tenantId : _tenantId;

  /// 互換読み込み：新テナント一意Vault (`vault_attendance_{tenantId}`) を優先し、
  /// 未存在時は旧3階層キー（`attendance_tenant_...` / `attendance_records_user_...`）から自動移行
  Future<Map<String, dynamic>> _loadUnifiedAttendanceVault({
    String? tenantId,
    String userId = 'owner',
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    final currentData = await _vaultStorage.readVaultForTenant(
      baseVaultKey: VaultStorage.vaultAttendance,
      tenantId: targetTenant,
    );
    if (currentData != null && currentData.isNotEmpty) {
      return Map<String, dynamic>.from(currentData);
    }

    // 旧3階層キー（attendance_tenant_* / attendance_records_user_*）からのレガシー引き継ぎ
    final merged = <String, dynamic>{};
    final legacyTenant = await _vaultStorage.readVault(
      'attendance_tenant_$targetTenant',
    );
    if (legacyTenant != null && legacyTenant['settings'] != null) {
      merged['settings'] = legacyTenant['settings'];
    }
    final legacyRecords = await _vaultStorage.readVault(
      'attendance_records_user_${targetTenant}_$userId',
    );
    if (legacyRecords != null && legacyRecords['records'] != null) {
      merged['records'] = legacyRecords['records'];
    }

    if (merged.isNotEmpty) {
      await _vaultStorage.writeVaultForTenant(
        baseVaultKey: VaultStorage.vaultAttendance,
        tenantId: targetTenant,
        data: merged,
      );
    }
    return merged;
  }

  Future<void> _saveUnifiedAttendanceVault(
    Map<String, dynamic> data, {
    String? tenantId,
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    await _vaultStorage.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultAttendance,
      tenantId: targetTenant,
      data: data,
    );
  }

  // =========================================================================
  // 1. SohoSettingsRepository<AttendanceSettings> 実装
  // =========================================================================

  @override
  Future<AttendanceSettings> loadSettings({
    String? tenantId,
    String userId = 'owner',
  }) async {
    final raw = await _loadUnifiedAttendanceVault(
      tenantId: tenantId,
      userId: userId,
    );
    final settingsJson = raw['settings'];
    if (settingsJson is Map) {
      return AttendanceSettings.fromJson(
        Map<String, dynamic>.from(settingsJson),
      );
    }
    return AttendanceSettings(tenantId: _resolveTenantId(tenantId));
  }

  @override
  Future<void> saveSettings(
    AttendanceSettings settings, {
    String? tenantId,
    String userId = 'owner',
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    final raw = await _loadUnifiedAttendanceVault(
      tenantId: targetTenant,
      userId: userId,
    );
    raw['settings'] = settings.copyWith(tenantId: targetTenant).toJson();
    await _saveUnifiedAttendanceVault(raw, tenantId: targetTenant);
  }

  // =========================================================================
  // 2. SohoRecordRepository<AttendanceRecord> 実装
  // =========================================================================

  /// 有効な勤怠レコード一覧を取得（日付昇順）
  @override
  Future<List<AttendanceRecord>> loadAllRecords({
    String? tenantId,
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final map = await loadRecordsMap(
      tenantId: tenantId,
      userId: userId,
      includeDeleted: includeDeleted,
    );
    final list = map.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return list;
  }

  /// 日付キー (`YYYY-MM-DD`) をキーとした Map 形式で勤怠レコードを取得
  Future<Map<String, AttendanceRecord>> loadRecordsMap({
    String? tenantId,
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final raw = await _loadUnifiedAttendanceVault(
      tenantId: tenantId,
      userId: userId,
    );
    final recordsJson = raw['records'];
    if (recordsJson is! Map) {
      return <String, AttendanceRecord>{};
    }

    final Map<String, AttendanceRecord> result = {};
    for (final entry in recordsJson.entries) {
      if (entry.value is Map) {
        final record = AttendanceRecord.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (includeDeleted || !record.isDeleted) {
          result[entry.key.toString()] = record;
        }
      }
    }
    return result;
  }

  /// 指定日付 (YYYY-MM-DD) の打刻明細を取得
  Future<AttendanceRecord?> loadRecordByDate(
    String dateKey, {
    String? tenantId,
    String userId = 'owner',
    bool includeDeleted = false,
  }) async {
    final records = await loadRecordsMap(
      tenantId: tenantId,
      userId: userId,
      includeDeleted: includeDeleted,
    );
    return records[dateKey];
  }

  @override
  Future<void> saveRecord(
    AttendanceRecord record, {
    String? tenantId,
    String userId = 'owner',
  }) async {
    final targetTenant = _resolveTenantId(tenantId);
    final raw = await _loadUnifiedAttendanceVault(
      tenantId: targetTenant,
      userId: userId,
    );

    final recordsJson = raw['records'] is Map
        ? Map<String, dynamic>.from(raw['records'] as Map)
        : <String, dynamic>{};

    final updatedRecord = record.copyWith(
      tenantId: targetTenant,
      userId: record.userId.isNotEmpty ? record.userId : userId,
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );

    recordsJson[updatedRecord.dateKey] = updatedRecord.toJson();
    raw['records'] = recordsJson;

    await _saveUnifiedAttendanceVault(raw, tenantId: targetTenant);
  }

  /// 指定日付 (YYYY-MM-DD) の打刻明細を論理削除 (`isDeleted = true`)
  @override
  Future<void> deleteRecord(
    String dateKey, {
    String? tenantId,
    String userId = 'owner',
  }) async {
    final existing = await loadRecordByDate(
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

  // =========================================================================
  // 3. 後方互換エイリアス（段階移行用）
  // =========================================================================

  @Deprecated('Use loadSettings() instead.')
  Future<AttendanceSettings> fetchSettings({
    String? tenantId,
    String userId = 'owner',
  }) => loadSettings(tenantId: tenantId, userId: userId);

  @Deprecated('Use loadRecordsMap() or loadAllRecords() instead.')
  Future<Map<String, AttendanceRecord>> fetchAllRecords({
    String? tenantId,
    String userId = 'owner',
    bool includeDeleted = false,
  }) => loadRecordsMap(
    tenantId: tenantId,
    userId: userId,
    includeDeleted: includeDeleted,
  );
}

/// 勤怠リポジトリ Riverpod Provider
final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  final tenantId = ref.watch(settingsProvider.select((s) => s.tenantId));
  return AttendanceRepository(vaultStorage, tenantId: tenantId);
});
