import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'attendance_model.dart';
import 'attendance_repository.dart';

/// ⏱️ 勤怠打刻 ＆ 状態管理 Notifier
class AttendanceNotifier extends StateNotifier<Map<String, AttendanceRecord>> {
  final AttendanceRepository _repository;

  AttendanceNotifier(this._repository) : super({}) {
    loadAttendance();
  }

  /// 9-Vault ストレージからの全打刻レコード読み込み
  Future<void> loadAttendance() async {
    state = await _repository.loadAttendanceMap();
  }

  /// 今日の dateKey (YYYY-MM-DD)
  static String todayKey() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// 出勤打刻の実行
  Future<void> clockIn({DateTime? customTime}) async {
    final key = todayKey();
    final existing = state[key] ?? AttendanceRecord(dateKey: key);
    final updated = existing.copyWith(clockIn: customTime ?? DateTime.now());
    state = {...state, key: updated};
    await _repository.saveAttendanceMap(state);
  }

  /// 退勤打刻の実行
  Future<void> clockOut({DateTime? customTime}) async {
    final key = todayKey();
    final existing = state[key] ?? AttendanceRecord(dateKey: key);
    final updated = existing.copyWith(clockOut: customTime ?? DateTime.now());
    state = {...state, key: updated};
    await _repository.saveAttendanceMap(state);
  }

  /// レコードの直接更新 (手動修正・工数配分変更)
  Future<void> updateRecord(AttendanceRecord record) async {
    state = {...state, record.dateKey: record};
    await _repository.saveAttendanceMap(state);
  }

  /// レコードの削除
  Future<void> deleteRecord(String dateKey) async {
    final newState = Map<String, AttendanceRecord>.from(state);
    newState.remove(dateKey);
    state = newState;
    await _repository.saveAttendanceMap(state);
  }

  /// 前日以前の退勤漏れ警告判定
  bool hasOvernightClockOutWarning() {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final key = DateFormat('yyyy-MM-dd').format(yesterday);
    final rec = state[key];
    return rec != null && rec.isClockedIn;
  }
}

/// 勤怠データ StateNotifierProvider
final attendanceProvider =
    StateNotifierProvider<AttendanceNotifier, Map<String, AttendanceRecord>>((ref) {
  final repo = ref.watch(attendanceRepositoryProvider);
  return AttendanceNotifier(repo);
});

/// 今日の打刻ステータス判定 Provider
final todayAttendanceProvider = Provider<AttendanceRecord?>((ref) {
  final map = ref.watch(attendanceProvider);
  final todayKey = AttendanceNotifier.todayKey();
  return map[todayKey];
});

/// ⚙️ 勤怠設定管理 Notifier
class AttendanceSettingsNotifier extends StateNotifier<AttendanceSettings> {
  final AttendanceRepository _repository;

  AttendanceSettingsNotifier(this._repository) : super(AttendanceSettings()) {
    loadSettings();
  }

  /// 設定の初期読み込み
  Future<void> loadSettings() async {
    state = await _repository.loadSettings();
  }

  /// 自動採番キープレフィックスの更新
  Future<void> updateAutoPrefix(String prefix) async {
    state = state.copyWith(autoPrefix: prefix);
    await _repository.saveSettings(state);
  }

  /// 端数丸め単位の更新 (0.1h vs 0.5h)
  Future<void> updateRoundingUnit(TimeRoundingUnit unit) async {
    state = state.copyWith(roundingUnit: unit);
    await _repository.saveSettings(state);
  }

  /// 標準シフト実労働時間の更新
  Future<void> updateDefaultShiftHours(double hours) async {
    state = state.copyWith(defaultShiftHours: hours);
    await _repository.saveSettings(state);
  }

  /// GPS 職場拠点プレセットの更新
  Future<void> updateGpsLocation(GpsPreset gps) async {
    state = state.copyWith(gpsLocation: gps);
    await _repository.saveSettings(state);
  }

  /// 案件マスタプリセットの新規追加
  Future<void> addTaskPreset(TaskPreset preset) async {
    final list = [...state.taskPresets, preset];
    state = state.copyWith(taskPresets: list);
    await _repository.saveSettings(state);
  }

  /// 案件マスタプリセットの更新
  Future<void> updateTaskPreset(TaskPreset preset) async {
    final list = [
      for (final p in state.taskPresets)
        if (p.id == preset.id) preset else p
    ];
    state = state.copyWith(taskPresets: list);
    await _repository.saveSettings(state);
  }

  /// 案件マスタプリセットの削除
  Future<void> deleteTaskPreset(String id) async {
    final list = state.taskPresets.where((p) => p.id != id).toList();
    state = state.copyWith(taskPresets: list);
    await _repository.saveSettings(state);
  }
}

/// 勤怠設定データ StateNotifierProvider
final attendanceSettingsProvider =
    StateNotifierProvider<AttendanceSettingsNotifier, AttendanceSettings>((ref) {
  final repo = ref.watch(attendanceRepositoryProvider);
  return AttendanceSettingsNotifier(repo);
});
