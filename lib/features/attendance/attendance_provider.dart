import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/business_day_helper.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_repository.dart';
import 'services/attendance_pdf_generator.dart';

/// 📅 勤怠データ状態管理 Notifier (`spec_core-v5.md` 過年度ロック準拠)
class AttendanceNotifier extends StateNotifier<Map<String, AttendanceRecord>> {
  final AttendanceRepository _repository;
  final Ref _ref;

  AttendanceNotifier(this._repository, this._ref) : super({}) {
    loadAttendance();
  }

  bool _isDateLocked(DateTime date) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: date,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// Vaultから全勤怠レコードを読み込み (論理削除除外)
  Future<void> loadAttendance() async {
    try {
      final records = await _repository.fetchAllRecords();
      state = records;
    } catch (_) {
      state = {};
    }
  }

  /// 今日の日付キー (YYYY-MM-DD)
  static String todayKey() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// 当月全日のカレンダー枠レコードが存在しない場合、事前に0.0h（未設定）で一括補完生成
  Future<void> ensureMonthRecordsExist(DateTime month) async {
    if (_isDateLocked(DateTime(month.year, month.month, 15))) return;

    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    bool needsUpdate = false;
    final Map<String, AttendanceRecord> updatedMap = Map.from(state);

    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(month.year, month.month, day);
      final dateKey =
          '${month.year}-${month.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

      if (!updatedMap.containsKey(dateKey)) {
        needsUpdate = true;
        final isHolidayOrWeekend = !BusinessDayHelper.isBusinessDay(dateObj);

        final rec = AttendanceRecord(
          dateKey: dateKey,
          dayType: isHolidayOrWeekend
              ? AttendanceDayType.legalHoliday
              : AttendanceDayType.work,
          expectedHours: 0.0,
          breakHours: 1.0,
        );
        updatedMap[dateKey] = rec;
        await _repository.saveRecord(rec);
      }
    }

    if (needsUpdate) {
      state = updatedMap;
    }
  }

  /// 指定月の平日予定・休日（土日祝）を一括適用 (BatchScheduleDialog用)
  Future<void> batchApplySchedule({
    required DateTime targetMonth,
    required double weekdayHours,
    required bool overwriteExisting,
  }) async {
    if (_isDateLocked(DateTime(targetMonth.year, targetMonth.month, 15))) {
      return;
    }

    final daysInMonth = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      0,
    ).day;
    final Map<String, AttendanceRecord> updatedMap = Map.from(state);
    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(targetMonth.year, targetMonth.month, day);
      final dateKey =
          '${targetMonth.year}-${targetMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final isHolidayOrWeekend = !BusinessDayHelper.isBusinessDay(dateObj);
      final existing = updatedMap[dateKey];
      final isUnsetWorkDay =
          existing == null ||
          (existing.dayType == AttendanceDayType.work &&
              existing.expectedHours == 0.0);

      if (isHolidayOrWeekend) {
        if (overwriteExisting || isUnsetWorkDay) {
          final rec = (existing ?? AttendanceRecord(dateKey: dateKey)).copyWith(
            dayType: AttendanceDayType.legalHoliday,
            expectedHours: 0.0,
            updatedAt: DateTime.now(),
          );
          updatedMap[dateKey] = rec;
          await _repository.saveRecord(rec);
        }
      } else {
        if (overwriteExisting || isUnsetWorkDay) {
          final rec = (existing ?? AttendanceRecord(dateKey: dateKey)).copyWith(
            dayType: AttendanceDayType.work,
            expectedHours: weekdayHours,
            updatedAt: DateTime.now(),
          );
          updatedMap[dateKey] = rec;
          await _repository.saveRecord(rec);
        }
      }
    }

    state = updatedMap;
  }

  /// 出刻処理（リアルタイム / 時刻指定）
  Future<void> clockIn({DateTime? customTime}) async {
    final now = customTime ?? DateTime.now();
    if (_isDateLocked(now)) return;

    final key = todayKey();
    final existing = state[key] ?? AttendanceRecord(dateKey: key);

    final updated = existing.copyWith(
      clockIn: now,
      clearClockOut: true,
      updatedAt: DateTime.now(),
    );

    final newState = {...state, key: updated};
    state = newState;
    await _repository.saveRecord(updated);
  }

  /// 退勤処理（リアルタイム / 時刻指定）
  Future<void> clockOut({DateTime? customTime}) async {
    final now = customTime ?? DateTime.now();
    if (_isDateLocked(now)) return;

    final key = todayKey();
    final existing = state[key] ?? AttendanceRecord(dateKey: key);

    // 当日の出勤打刻がない場合（前日以前の退勤忘れのまま当日退勤を押した場合など）は
    // 当日内で完結する標準シフト逆算時刻を出勤時刻として補完し、48h超の異常計算を防ぐ
    final rawClockIn = existing.clockIn;
    final isSameDayClockIn =
        rawClockIn != null &&
        rawClockIn.year == now.year &&
        rawClockIn.month == now.month &&
        rawClockIn.day == now.day;

    final clockInTime = isSameDayClockIn
        ? rawClockIn
        : now.subtract(const Duration(hours: 8));

    final updated = existing.copyWith(
      clockIn: clockInTime,
      clockOut: now,
      updatedAt: DateTime.now(),
    );

    final newState = {...state, key: updated};
    state = newState;
    await _repository.saveRecord(updated);
  }

  /// 勤怠レコードの直接更新・保存
  Future<void> updateRecord(AttendanceRecord record) async {
    final targetDate = DateTime.tryParse(record.dateKey) ?? DateTime.now();
    if (_isDateLocked(targetDate)) return;

    final updated = record.copyWith(
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );
    final newState = {...state, updated.dateKey: updated};
    state = newState;
    await _repository.saveRecord(updated);
  }

  /// 指定日付のレコード論理削除
  Future<void> deleteRecord(String dateKey) async {
    final targetDate = DateTime.tryParse(dateKey) ?? DateTime.now();
    if (_isDateLocked(targetDate)) return;

    final newState = Map<String, AttendanceRecord>.from(state);
    newState.remove(dateKey);
    state = newState;
    await _repository.deleteRecord(dateKey);
  }

  /// 前日以前の退勤漏れ（未退勤）アラートチェック
  bool hasOvernightClockOutWarning() {
    final todayStr = todayKey();
    for (final entry in state.entries) {
      if (entry.key != todayStr && entry.value.isClockedIn) {
        return true;
      }
    }
    return false;
  }

  /// 今日の勤怠レコードを取得（存在しなければ初期作成用オブジェクトを返却）
  AttendanceRecord getTodayRecord() {
    final key = todayKey();
    return state[key] ?? AttendanceRecord(dateKey: key);
  }
}

/// 勤怠データ Riverpod プロバイダ
final attendanceProvider =
    StateNotifierProvider<AttendanceNotifier, Map<String, AttendanceRecord>>((
      ref,
    ) {
      final repo = ref.watch(attendanceRepositoryProvider);
      return AttendanceNotifier(repo, ref);
    });

/// 今日の勤怠レコードを提供するセレクトプロバイダ
final todayAttendanceProvider = Provider<AttendanceRecord>((ref) {
  final map = ref.watch(attendanceProvider);
  final key = AttendanceNotifier.todayKey();
  return map[key] ?? AttendanceRecord(dateKey: key);
});

/// ⚙️ 勤怠設定状態管理 Notifier
class AttendanceSettingsNotifier extends StateNotifier<AttendanceSettings> {
  final AttendanceRepository _repository;

  AttendanceSettingsNotifier(this._repository) : super(AttendanceSettings()) {
    loadSettings();
  }

  /// Vaultから設定を読み込み
  Future<void> loadSettings() async {
    try {
      final settings = await _repository.fetchSettings();
      state = settings;
    } catch (_) {
      state = AttendanceSettings();
    }
  }

  /// 勤怠設定の更新・保存
  Future<void> updateSettings(AttendanceSettings settings) async {
    state = settings;
    await _repository.saveSettings(settings);
  }

  /// 自動採番プレフィックスの更新
  Future<void> updateAutoPrefix(String prefix) async {
    final updated = state.copyWith(autoPrefix: prefix);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 標準シフト実労働時間の更新
  Future<void> updateDefaultShiftHours(double hours) async {
    final updated = state.copyWith(defaultShiftHours: hours);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 案件プリセットの追加
  Future<void> addTaskPreset(TaskPreset preset) async {
    final updatedList = List<TaskPreset>.from(state.taskPresets)..add(preset);
    final updated = state.copyWith(taskPresets: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 案件プリセットの更新
  Future<void> updateTaskPreset(TaskPreset preset) async {
    final updatedList = state.taskPresets
        .map((p) => p.id == preset.id ? preset : p)
        .toList();
    final updated = state.copyWith(taskPresets: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// 案件プリセットの削除（削除／除去エイリアス）
  Future<void> deleteTaskPreset(String presetId) async {
    final updatedList = state.taskPresets
        .where((p) => p.id != presetId)
        .toList();
    final updated = state.copyWith(taskPresets: updatedList);
    state = updated;
    await _repository.saveSettings(updated);
  }

  Future<void> removeTaskPreset(String presetId) async =>
      deleteTaskPreset(presetId);

  /// 丸め単位の更新
  Future<void> updateRoundingUnit(TimeRoundingUnit unit) async {
    final updated = state.copyWith(roundingUnit: unit);
    state = updated;
    await _repository.saveSettings(updated);
  }

  /// GPS拠点の更新
  Future<void> updateGpsLocation(GpsPreset? location) async {
    final updated = state.copyWith(gpsLocation: location);
    state = updated;
    await _repository.saveSettings(updated);
  }
}

/// 勤怠設定 Riverpod プロバイダ
final attendanceSettingsProvider =
    StateNotifierProvider<AttendanceSettingsNotifier, AttendanceSettings>((
      ref,
    ) {
      final repo = ref.watch(attendanceRepositoryProvider);
      return AttendanceSettingsNotifier(repo);
    });

/// 月次勤務表・作業報告書 PDF 生成プロバイダ
final attendancePdfGeneratorProvider = Provider<AttendancePdfGenerator>((ref) {
  return AttendancePdfGenerator(ref.watch(receiptStorageRepositoryProvider));
});
