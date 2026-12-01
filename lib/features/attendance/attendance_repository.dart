import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/vault/vault_storage.dart';
import 'attendance_model.dart';

/// 💾 勤怠モジュール 9-Vault 永続化 Repository
class AttendanceRepository {
  final VaultStorage _vaultStorage;

  AttendanceRepository(this._vaultStorage);

  // ==========================================
  // 1. 打刻明細レコード CRUD
  // ==========================================

  /// 全打刻明細 Map (dateKey -> AttendanceRecord) 読み込み
  Future<Map<String, AttendanceRecord>> loadAttendanceMap() async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultAttendance);
    if (data == null || !data.containsKey('records')) return {};
    final map = data['records'] as Map<String, dynamic>?;
    if (map == null) return {};
    return map.map((k, v) => MapEntry(k, AttendanceRecord.fromJson(Map<String, dynamic>.from(v))));
  }

  /// 全打刻明細 Map (dateKey -> AttendanceRecord) 保存
  Future<void> saveAttendanceMap(Map<String, AttendanceRecord> records) async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultAttendance) ?? <String, dynamic>{};
    data['records'] = records.map((k, v) => MapEntry(k, v.toJson()));
    await _vaultStorage.writeVault(VaultStorage.vaultAttendance, data);
  }

  /// エイリアス: 全打刻明細 Map 取得
  Future<Map<String, AttendanceRecord>> fetchAllRecords() async {
    return loadAttendanceMap();
  }

  /// 特定日付の明細取得
  Future<AttendanceRecord?> fetchRecordByDate(String dateKey) async {
    final map = await loadAttendanceMap();
    return map[dateKey];
  }

  /// 単一明細の保存/更新
  Future<void> saveRecord(AttendanceRecord record) async {
    final map = await loadAttendanceMap();
    map[record.dateKey] = record;
    await saveAttendanceMap(map);
  }

  /// 単一明細の削除
  Future<void> deleteRecord(String dateKey) async {
    final map = await loadAttendanceMap();
    map.remove(dateKey);
    await saveAttendanceMap(map);
  }

  /// 月次集計明細リスト取得 (指定年月のリスト)
  Future<List<AttendanceRecord>> fetchMonthlyRecords(int year, int month) async {
    final map = await loadAttendanceMap();
    final prefix = '$year-${month.toString().padLeft(2, "0")}';
    final list = map.entries
        .where((e) => e.key.startsWith(prefix))
        .map((e) => e.value)
        .toList();
    list.sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return list;
  }

  // ==========================================
  // 2. 勤怠設定データ (AttendanceSettings) 永続化
  // ==========================================

  /// 設定の読み込み
  Future<AttendanceSettings> loadSettings() async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultAttendance);
    if (data == null || !data.containsKey('settings')) return AttendanceSettings();
    return AttendanceSettings.fromJson(Map<String, dynamic>.from(data['settings']));
  }

  /// 設定の保存
  Future<void> saveSettings(AttendanceSettings settings) async {
    final data = await _vaultStorage.readVault(VaultStorage.vaultAttendance) ?? <String, dynamic>{};
    data['settings'] = settings.toJson();
    await _vaultStorage.writeVault(VaultStorage.vaultAttendance, data);
  }

  /// エイリアス: 設定読み込み
  Future<AttendanceSettings> fetchSettings() async {
    return loadSettings();
  }
}

/// Repository Provider
final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  final vaultStorage = ref.watch(vaultStorageProvider);
  return AttendanceRepository(vaultStorage);
});
