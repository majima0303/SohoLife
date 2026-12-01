import 'package:intl/intl.dart';

/// ⏱️ 端数丸め単位 Enum (0.1h = 6分単位, 0.5h = 30分単位)
enum TimeRoundingUnit {
  pointOne(0.1, '0.1h (6分単位)'),
  pointFive(0.5, '0.5h (30分単位)');

  final double value;
  final String label;
  const TimeRoundingUnit(this.value, this.label);

  factory TimeRoundingUnit.fromValue(double val) {
    if (val == 0.5) return TimeRoundingUnit.pointFive;
    return TimeRoundingUnit.pointOne;
  }
}

/// 📅 勤務区分 Enum
enum AttendanceDayType {
  work('work', '通常勤務', 8.0),
  paidLeave('paidLeave', '有給休暇', 8.0),
  halfPaidLeave('halfPaidLeave', '半日有休', 4.0),
  specialLeave('specialLeave', '特別休暇', 8.0),
  legalHoliday('legalHoliday', '公休・休日', 0.0),
  absent('absent', '欠勤', 0.0);

  const AttendanceDayType(this.code, this.label, this.defaultHours);
  final String code;
  final String label;
  final double defaultHours;

  factory AttendanceDayType.fromCode(String? code) {
    return AttendanceDayType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AttendanceDayType.work,
    );
  }
}

/// 🏢 案件データソース識別 Enum
enum TaskSourceType {
  preset, // 設定画面の案件プリセットマスタ
  sales,  // 売上モジュールの案件データ
}

/// 📊 案件別工数配分モデル
class TaskAllocation {
  final String taskId;
  final TaskSourceType sourceType;
  final String taskName;
  final bool isBillable;
  final double hours;

  TaskAllocation({
    required this.taskId,
    this.sourceType = TaskSourceType.preset,
    this.taskName = '',
    this.isBillable = true,
    required this.hours,
  });

  TaskAllocation copyWith({
    String? taskId,
    TaskSourceType? sourceType,
    String? taskName,
    bool? isBillable,
    double? hours,
  }) {
    return TaskAllocation(
      taskId: taskId ?? this.taskId,
      sourceType: sourceType ?? this.sourceType,
      taskName: taskName ?? this.taskName,
      isBillable: isBillable ?? this.isBillable,
      hours: hours ?? this.hours,
    );
  }

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'sourceType': sourceType.name,
        'taskName': taskName,
        'isBillable': isBillable,
        'hours': hours,
      };

  factory TaskAllocation.fromJson(Map<String, dynamic> json) => TaskAllocation(
        taskId: json['taskId'] as String? ?? json['taskPresetId'] as String? ?? '',
        sourceType: TaskSourceType.values.firstWhere(
          (e) => e.name == json['sourceType'],
          orElse: () => TaskSourceType.preset,
        ),
        taskName: json['taskName'] as String? ?? '',
        isBillable: json['isBillable'] as bool? ?? true,
        hours: (json['hours'] as num?)?.toDouble() ?? 0.0,
      );
}

/// 🏢 案件プリセットマスタ
class TaskPreset {
  final String id;
  final String name;
  final bool isBillable;

  TaskPreset({
    required this.id,
    required this.name,
    this.isBillable = true,
  });

  TaskPreset copyWith({
    String? id,
    String? name,
    bool? isBillable,
  }) {
    return TaskPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      isBillable: isBillable ?? this.isBillable,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isBillable': isBillable,
      };

  factory TaskPreset.fromJson(Map<String, dynamic> json) => TaskPreset(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        isBillable: json['isBillable'] as bool? ?? true,
      );
}

/// 📍 GPS職場拠点マスタ
class GpsPreset {
  final String name;
  final double latitude;
  final double longitude;
  final double radiusMeters;

  GpsPreset({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.radiusMeters = 100.0,
  });

  GpsPreset copyWith({
    String? name,
    double? latitude,
    double? longitude,
    double? radiusMeters,
  }) {
    return GpsPreset(
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'radiusMeters': radiusMeters,
      };

  factory GpsPreset.fromJson(Map<String, dynamic> json) => GpsPreset(
        name: json['name'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
        radiusMeters: (json['radiusMeters'] as num?)?.toDouble() ?? 100.0,
      );
}

/// ⚙️ 勤怠モジュール設定モデル
class AttendanceSettings {
  final String autoPrefix;
  final TimeRoundingUnit roundingUnit;
  final double defaultShiftHours;
  final GpsPreset? gpsLocation;
  final List<TaskPreset> taskPresets;

  AttendanceSettings({
    this.autoPrefix = 'ATT-',
    this.roundingUnit = TimeRoundingUnit.pointOne,
    this.defaultShiftHours = 8.0,
    this.gpsLocation,
    List<TaskPreset>? taskPresets,
  }) : taskPresets = taskPresets ?? [
          TaskPreset(id: 'TP-01', name: '受託案件開発', isBillable: true),
          TaskPreset(id: 'TP-02', name: '社内業務・打合せ', isBillable: false),
        ];

  AttendanceSettings copyWith({
    String? autoPrefix,
    TimeRoundingUnit? roundingUnit,
    double? defaultShiftHours,
    GpsPreset? gpsLocation,
    List<TaskPreset>? taskPresets,
  }) {
    return AttendanceSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      roundingUnit: roundingUnit ?? this.roundingUnit,
      defaultShiftHours: defaultShiftHours ?? this.defaultShiftHours,
      gpsLocation: gpsLocation ?? this.gpsLocation,
      taskPresets: taskPresets ?? List.from(this.taskPresets),
    );
  }

  Map<String, dynamic> toJson() => {
        'autoPrefix': autoPrefix,
        'roundingUnit': roundingUnit.value,
        'defaultShiftHours': defaultShiftHours,
        'gpsLocation': gpsLocation?.toJson(),
        'taskPresets': taskPresets.map((t) => t.toJson()).toList(),
      };

  factory AttendanceSettings.fromJson(Map<String, dynamic> json) => AttendanceSettings(
        autoPrefix: json['autoPrefix'] as String? ?? 'ATT-',
        roundingUnit: TimeRoundingUnit.fromValue(
          (json['roundingUnit'] as num?)?.toDouble() ?? 0.1,
        ),
        defaultShiftHours: (json['defaultShiftHours'] as num?)?.toDouble() ?? 8.0,
        gpsLocation: json['gpsLocation'] != null
            ? GpsPreset.fromJson(Map<String, dynamic>.from(json['gpsLocation'] as Map))
            : null,
        taskPresets: (json['taskPresets'] as List?)
            ?.map((t) => TaskPreset.fromJson(Map<String, dynamic>.from(t as Map)))
            .toList(),
      );
}

/// 📅 勤怠明細レコード (spec_attendance-v5.md 確定仕様準拠)
class AttendanceRecord {
  final String id;
  final String dateKey; // YYYY-MM-DD
  final AttendanceDayType dayType;
  final double expectedHours; // 初期値: 0.0 (手動設定または一括設定前は0.0h)
  final DateTime? clockIn;
  final DateTime? clockOut;
  final double breakHours;
  final bool isOvernight;
  final List<TaskAllocation> allocations;
  final String? siteId;
  final String? siteLabel;
  final bool isAutoClockedIn;
  final String? memo;

  AttendanceRecord({
    String? id,
    required this.dateKey,
    this.dayType = AttendanceDayType.work,
    this.expectedHours = 0.0, // 未設定時は 0.0h (無条件8.0h固定生成を廃止)
    this.clockIn,
    this.clockOut,
    this.breakHours = 1.0,
    this.isOvernight = false,
    List<TaskAllocation>? allocations,
    this.siteId,
    this.siteLabel,
    this.isAutoClockedIn = false,
    this.memo,
  })  : id = id ?? 'ATT-${dateKey.replaceAll("-", "")}',
        allocations = allocations ?? [];

  /// 出勤切り上げ・退勤切り捨ての実労働時間計算
  double calculateNetWorkHours({TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne}) {
    if (clockIn == null || clockOut == null) return 0.0;

    final stepMinutes = roundingUnit == TimeRoundingUnit.pointFive ? 30 : 6;

    // 1. 出勤時刻：次のまるめ単位へ切り上げ (Ceil)
    final inMinuteMod = clockIn!.minute % stepMinutes;
    final inHasSeconds = inMinuteMod > 0 || clockIn!.second > 0 || clockIn!.millisecond > 0;
    final roundedIn = inHasSeconds
        ? DateTime(
            clockIn!.year,
            clockIn!.month,
            clockIn!.day,
            clockIn!.hour,
            clockIn!.minute - inMinuteMod + stepMinutes,
          )
        : DateTime(
            clockIn!.year,
            clockIn!.month,
            clockIn!.day,
            clockIn!.hour,
            clockIn!.minute,
          );

    // 2. 退勤時刻：前のまるめ単位へ切り捨て (Floor)
    final outMinuteMod = clockOut!.minute % stepMinutes;
    final roundedOut = DateTime(
      clockOut!.year,
      clockOut!.month,
      clockOut!.day,
      clockOut!.hour,
      clockOut!.minute - outMinuteMod,
    );

    final diffMinutes = roundedOut.difference(roundedIn).inMinutes;
    final rawHours = (diffMinutes / 60.0) - breakHours;
    if (rawHours <= 0) return 0.0;

    return double.parse(rawHours.toStringAsFixed(1));
  }

  double get netWorkHours => calculateNetWorkHours(roundingUnit: TimeRoundingUnit.pointOne);

  bool get isClockedIn => clockIn != null && clockOut == null;

  AttendanceRecord copyWith({
    String? id,
    String? dateKey,
    AttendanceDayType? dayType,
    double? expectedHours,
    DateTime? clockIn,
    DateTime? clockOut,
    bool clearClockIn = false,
    bool clearClockOut = false,
    double? breakHours,
    bool? isOvernight,
    List<TaskAllocation>? allocations,
    String? siteId,
    String? siteLabel,
    bool? isAutoClockedIn,
    String? memo,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      dayType: dayType ?? this.dayType,
      expectedHours: expectedHours ?? this.expectedHours,
      clockIn: clearClockIn ? null : (clockIn ?? this.clockIn),
      clockOut: clearClockOut ? null : (clockOut ?? this.clockOut),
      breakHours: breakHours ?? this.breakHours,
      isOvernight: isOvernight ?? this.isOvernight,
      allocations: allocations ?? List.from(this.allocations),
      siteId: siteId ?? this.siteId,
      siteLabel: siteLabel ?? this.siteLabel,
      isAutoClockedIn: isAutoClockedIn ?? this.isAutoClockedIn,
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateKey': dateKey,
        'dayType': dayType.code,
        'expectedHours': expectedHours,
        'clockIn': clockIn?.toIso8601String(),
        'clockOut': clockOut?.toIso8601String(),
        'breakHours': breakHours,
        'isOvernight': isOvernight,
        'allocations': allocations.map((a) => a.toJson()).toList(),
        'siteId': siteId,
        'siteLabel': siteLabel,
        'isAutoClockedIn': isAutoClockedIn,
        'memo': memo,
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) => AttendanceRecord(
        id: json['id'] as String?,
        dateKey: json['dateKey'] as String? ?? DateFormat('yyyy-MM-dd').format(DateTime.now()),
        dayType: AttendanceDayType.fromCode(json['dayType'] as String?),
        expectedHours: (json['expectedHours'] as num?)?.toDouble() ?? 0.0,
        clockIn: json['clockIn'] != null ? DateTime.tryParse(json['clockIn'] as String) : null,
        clockOut: json['clockOut'] != null ? DateTime.tryParse(json['clockOut'] as String) : null,
        breakHours: (json['breakHours'] as num?)?.toDouble() ?? 1.0,
        isOvernight: json['isOvernight'] as bool? ?? false,
        allocations: (json['allocations'] as List?)
                ?.map((item) => TaskAllocation.fromJson(Map<String, dynamic>.from(item as Map)))
                .toList() ??
            [],
        siteId: json['siteId'] as String?,
        siteLabel: json['siteLabel'] as String?,
        isAutoClockedIn: json['isAutoClockedIn'] as bool? ?? false,
        memo: json['memo'] as String?,
      );
}
