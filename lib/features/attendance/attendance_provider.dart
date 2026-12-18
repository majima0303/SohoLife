// ==========================================
// FILE: lib/features/attendance/attendance_provider.dart (1/4)
// ==========================================
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/business_day_helper.dart';
import '../../core/vault/receipt_storage_repository.dart';
import '../../core/utils/soho_domain_guard.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_repository.dart';
import 'services/attendance_pdf_service.dart';

/// 📅 勤怠データ状態管理 Notifier (`spec_core-v5.md` 過年度ロック ＆ マルチユーザー対応)
class AttendanceNotifier extends StateNotifier<Map<String, AttendanceRecord>> {
  final AttendanceRepository _repository;
  final Ref _ref;

  AttendanceNotifier(this._repository, this._ref) : super({}) {
    loadAttendance();
  }

  /// ユーザーID ＋ 日付キーから一意なマップキーを生成
  static String composeRecordKey(String userId, String dateKey) =>
      '${userId}_$dateKey';

  String get _currentUserId {
    final s = _ref.read(settingsProvider);
    return s.activeMemberId.isNotEmpty ? s.activeMemberId : s.userId;
  }

  /// Vaultから全勤怠レコードを読み込み (旧形式の単一日付キーもユーザーID付きへ互換正規化)
  Future<void> loadAttendance() async {
    try {
      final rawRecords = await _repository.loadRecordsMap();
      final defaultUserId = _currentUserId;
      final normalized = <String, AttendanceRecord>{};

      for (final entry in rawRecords.entries) {
        final rec = entry.value;
        final effectiveUserId = rec.userId.isNotEmpty
            ? rec.userId
            : defaultUserId;
        final normalizedRec = rec.userId == effectiveUserId
            ? rec
            : rec.copyWith(userId: effectiveUserId);
        final compositeKey = composeRecordKey(
          effectiveUserId,
          normalizedRec.dateKey,
        );
        normalized[compositeKey] = normalizedRec;
      }
      state = normalized;
    } catch (_) {
      state = {};
    }
  }

  /// 今日の日付キー (YYYY-MM-DD)
  static String todayKey() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// 指定ユーザー・指定日のレコード取得ヘルパー
  AttendanceRecord? findRecord({
    required String userId,
    required String dateKey,
  }) {
    return state[composeRecordKey(userId, dateKey)];
  }

  /// 当月全日のカレンダー枠レコードが存在しない場合、事前に0.0h（未設定）で一括補完生成
  Future<void> ensureMonthRecordsExist(
    DateTime month, {
    String? targetUserId,
  }) async {
    if (_ref.isDateClosed(DateTime(month.year, month.month, 15))) return;

    final uid = targetUserId ?? _currentUserId;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    bool needsUpdate = false;
    final Map<String, AttendanceRecord> updatedMap = Map.from(state);

    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(month.year, month.month, day);
      final dateKey =
          '${month.year}-${month.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final compositeKey = composeRecordKey(uid, dateKey);

      if (!updatedMap.containsKey(compositeKey)) {
        needsUpdate = true;
        final isHolidayOrWeekend = !BusinessDayHelper.isBusinessDay(dateObj);

        final rec = AttendanceRecord(
          userId: uid,
          dateKey: dateKey,
          dayType: isHolidayOrWeekend
              ? AttendanceDayType.legalHoliday
              : AttendanceDayType.work,
          expectedHours: 0.0,
          breakHours: 1.0,
        );
        updatedMap[compositeKey] = rec;
        await _repository.saveRecord(rec);
      }
    }

    if (needsUpdate) {
      state = updatedMap;
    }
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_provider.dart (2/4)
  // ==========================================
  /// 指定月の平日予定・休日（土日祝）を一括適用 (BatchScheduleDialog用)
  Future<void> batchApplySchedule({
    required DateTime targetMonth,
    required double weekdayHours,
    required bool overwriteExisting,
    String? targetUserId,
  }) async {
    if (_ref.isDateClosed(DateTime(targetMonth.year, targetMonth.month, 15))) {
      return;
    }

    final uid = targetUserId ?? _currentUserId;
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
      final compositeKey = composeRecordKey(uid, dateKey);
      final isHolidayOrWeekend = !BusinessDayHelper.isBusinessDay(dateObj);
      final existing = updatedMap[compositeKey];
      final isUnsetWorkDay =
          existing == null ||
          (existing.dayType == AttendanceDayType.work &&
              existing.expectedHours == 0.0);

      if (isHolidayOrWeekend) {
        if (overwriteExisting || isUnsetWorkDay) {
          final rec =
              (existing ?? AttendanceRecord(userId: uid, dateKey: dateKey))
                  .copyWith(
                    userId: uid,
                    dayType: AttendanceDayType.legalHoliday,
                    expectedHours: 0.0,
                    updatedAt: DateTime.now(),
                  );
          updatedMap[compositeKey] = rec;
          await _repository.saveRecord(rec);
        }
      } else {
        if (overwriteExisting || isUnsetWorkDay) {
          final rec =
              (existing ?? AttendanceRecord(userId: uid, dateKey: dateKey))
                  .copyWith(
                    userId: uid,
                    dayType: AttendanceDayType.work,
                    expectedHours: weekdayHours,
                    updatedAt: DateTime.now(),
                  );
          updatedMap[compositeKey] = rec;
          await _repository.saveRecord(rec);
        }
      }
    }

    state = updatedMap;
  }

  /// 出勤処理（指定ユーザーまたは操作中ユーザーに紐づけて保存）
  Future<void> clockIn({DateTime? customTime, String? targetUserId}) async {
    final now = customTime ?? DateTime.now();
    if (_ref.isDateClosed(now)) return;

    final uid = targetUserId ?? _currentUserId;
    final key = todayKey();
    final compositeKey = composeRecordKey(uid, key);
    final existing =
        state[compositeKey] ?? AttendanceRecord(userId: uid, dateKey: key);

    final updated = existing.copyWith(
      userId: uid,
      clockIn: now,
      clearClockOut: true,
      updatedAt: DateTime.now(),
    );

    state = {...state, compositeKey: updated};
    await _repository.saveRecord(updated);
  }

  /// 退勤処理（指定ユーザーまたは操作中ユーザーに紐づけて保存）
  Future<void> clockOut({DateTime? customTime, String? targetUserId}) async {
    final now = customTime ?? DateTime.now();
    if (_ref.isDateClosed(now)) return;

    final uid = targetUserId ?? _currentUserId;
    final key = todayKey();
    final compositeKey = composeRecordKey(uid, key);
    final existing =
        state[compositeKey] ?? AttendanceRecord(userId: uid, dateKey: key);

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
      userId: uid,
      clockIn: clockInTime,
      clockOut: now,
      updatedAt: DateTime.now(),
    );

    state = {...state, compositeKey: updated};
    await _repository.saveRecord(updated);
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_provider.dart (3/4)
  // ==========================================
  /// 勤怠レコードの直接更新・保存
  Future<void> updateRecord(AttendanceRecord record) async {
    final targetDate = DateTime.tryParse(record.dateKey) ?? DateTime.now();
    if (_ref.isDateClosed(targetDate)) return;

    final uid = record.userId.isNotEmpty ? record.userId : _currentUserId;
    final compositeKey = composeRecordKey(uid, record.dateKey);
    final updated = record.copyWith(
      userId: uid,
      updatedAt: DateTime.now(),
      version: record.version + 1,
    );
    state = {...state, compositeKey: updated};
    await _repository.saveRecord(updated);
  }

  /// 指定ユーザー・指定日付のレコード論理削除
  Future<void> deleteRecord(String dateKey, {String? targetUserId}) async {
    final targetDate = DateTime.tryParse(dateKey) ?? DateTime.now();
    if (_ref.isDateClosed(targetDate)) return;

    final uid = targetUserId ?? _currentUserId;
    final compositeKey = composeRecordKey(uid, dateKey);
    final newState = Map<String, AttendanceRecord>.from(state);
    newState.remove(compositeKey);
    state = newState;
    await _repository.deleteRecord(compositeKey);
  }

  /// 前日以前の退勤漏れ（未退勤）アラートチェック（現在ログインユーザー分）
  bool hasOvernightClockOutWarning() {
    final todayStr = todayKey();
    final uid = _currentUserId;
    for (final rec in state.values) {
      if (!rec.isDeleted &&
          rec.userId == uid &&
          rec.dateKey != todayStr &&
          rec.isClockedIn) {
        return true;
      }
    }
    return false;
  }

  /// 今日の勤怠レコードを取得（現在ログインユーザー分）
  AttendanceRecord getTodayRecord() {
    final uid = _currentUserId;
    final key = todayKey();
    return state[composeRecordKey(uid, key)] ??
        AttendanceRecord(userId: uid, dateKey: key);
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

/// 今日の勤怠レコードを提供するセレクトプロバイダ（現在ログインユーザーに連動）
final todayAttendanceProvider = Provider<AttendanceRecord>((ref) {
  final map = ref.watch(attendanceProvider);
  final uid = ref.watch(
    settingsProvider.select(
      (s) => s.activeMemberId.isNotEmpty ? s.activeMemberId : s.userId,
    ),
  );

  final key = AttendanceNotifier.todayKey();
  return map[AttendanceNotifier.composeRecordKey(uid, key)] ??
      AttendanceRecord(userId: uid, dateKey: key);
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
      final settings = await _repository.loadSettings();
      state = settings;
    } catch (_) {
      state = AttendanceSettings();
    }
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_provider.dart (4/4)
  // ==========================================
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
final attendancePdfGeneratorProvider = Provider<AttendancePdfService>((ref) {
  return AttendancePdfService(ref.watch(receiptStorageRepositoryProvider));
});
