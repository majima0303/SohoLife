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

/// 📊 案件別工数配分
class TaskAllocation {
  final String taskPresetId;
  final double hours;

  TaskAllocation({
    required this.taskPresetId,
    required this.hours,
  });

  TaskAllocation copyWith({
    String? taskPresetId,
    double? hours,
  }) {
    return TaskAllocation(
      taskPresetId: taskPresetId ?? this.taskPresetId,
      hours: hours ?? this.hours,
    );
  }

  Map<String, dynamic> toJson() => {
        'taskPresetId': taskPresetId,
        'hours': hours,
      };

  factory TaskAllocation.fromJson(Map<String, dynamic> json) => TaskAllocation(
        taskPresetId: json['taskPresetId'] ?? '',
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
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        isBillable: json['isBillable'] ?? true,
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

  Map<String, dynamic> toJson() => {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'radiusMeters': radiusMeters,
      };

  factory GpsPreset.fromJson(Map<String, dynamic> json) => GpsPreset(
        name: json['name'] ?? '',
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
        autoPrefix: json['autoPrefix'] ?? 'ATT-',
        roundingUnit: TimeRoundingUnit.fromValue((json['roundingUnit'] as num?)?.toDouble() ?? 0.1),
        defaultShiftHours: (json['defaultShiftHours'] as num?)?.toDouble() ?? 8.0,
        gpsLocation: json['gpsLocation'] != null ? GpsPreset.fromJson(Map<String, dynamic>.from(json['gpsLocation'])) : null,
        taskPresets: (json['taskPresets'] as List?)?.map((t) => TaskPreset.fromJson(Map<String, dynamic>.from(t))).toList(),
      );
}

/// 📅 勤怠明細レコード
class AttendanceRecord {
  final String dateKey; // YYYY-MM-DD
  final DateTime? clockIn;
  final DateTime? clockOut;
  final double breakHours;
  final double expectedHours;
  final bool isOvernight;
  final List<TaskAllocation> allocations;
  final String? memo;

  AttendanceRecord({
    required this.dateKey,
    this.clockIn,
    this.clockOut,
    this.breakHours = 1.0,
    this.expectedHours = 8.0,
    this.isOvernight = false,
    List<TaskAllocation>? allocations,
    this.memo,
  }) : allocations = allocations ?? [];

  /// 端数丸め対応の実労働時間計算（出勤切り上げ・退勤切り捨て方式）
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
    String? dateKey,
    DateTime? clockIn,
    DateTime? clockOut,
    double? breakHours,
    double? expectedHours,
    bool? isOvernight,
    List<TaskAllocation>? allocations,
    String? memo,
  }) {
    return AttendanceRecord(
      dateKey: dateKey ?? this.dateKey,
      clockIn: clockIn ?? this.clockIn,
      clockOut: clockOut ?? this.clockOut,
      breakHours: breakHours ?? this.breakHours,
      expectedHours: expectedHours ?? this.expectedHours,
      isOvernight: isOvernight ?? this.isOvernight,
      allocations: allocations ?? List.from(this.allocations),
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'clockIn': clockIn?.toIso8601String(),
        'clockOut': clockOut?.toIso8601String(),
        'breakHours': breakHours,
        'expectedHours': expectedHours,
        'isOvernight': isOvernight,
        'allocations': allocations.map((a) => a.toJson()).toList(),
        'memo': memo,
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) => AttendanceRecord(
        dateKey: json['dateKey'] ?? DateFormat('yyyy-MM-dd').format(DateTime.now()),
        clockIn: json['clockIn'] != null ? DateTime.tryParse(json['clockIn']) : null,
        clockOut: json['clockOut'] != null ? DateTime.tryParse(json['clockOut']) : null,
        breakHours: (json['breakHours'] as num?)?.toDouble() ?? 1.0,
        expectedHours: (json['expectedHours'] as num?)?.toDouble() ?? 8.0,
        isOvernight: json['isOvernight'] ?? false,
        allocations: (json['allocations'] as List?)
                ?.map((item) => TaskAllocation.fromJson(Map<String, dynamic>.from(item)))
                .toList() ??
            [],
        memo: json['memo'],
      );
}
