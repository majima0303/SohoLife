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

/// 📋 承認ステータス (spec_core-v3.md 準拠)
enum ApprovalStatus {
  draft('draft', '下書き'),
  pending('pending', '申請中'),
  approved('approved', '承認済'),
  rejected('rejected', '差戻し');

  const ApprovalStatus(this.code, this.label);
  final String code;
  final String label;

  factory ApprovalStatus.fromCode(String? code) {
    return ApprovalStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ApprovalStatus.approved,
    );
  }
}

/// 📅 勤務区分 Enum (spec_attendance-v6.md 準拠)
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

/// 🏷️ 案件工数ソース種別
enum TaskSourceType {
  preset, // 設定画面の案件プリセットマスタ由来
  sales,  // 売上管理モジュールの案件データ由来
}

/// 🏗️ 全データモデル共通基底インターフェース (spec_core-v3.md BaseRecord 準拠)
abstract class BaseRecord {
  String get id; // 内部主キー (UUID v4 等)
  String get displayCode; // 画面表示用シリアル (例: ATT-20261201)
  String get tenantId; // 組織・会社ID (初期値: 'default-tenant')
  String get userId; // 対象ユーザーID (初期値: 'owner')
  ApprovalStatus get status; // 承認状態 (初期値: approved)
  String get createdBy; // 作成者ID (初期値: 'owner')
  String get updatedBy; // 最終更新者ID (初期値: 'owner')
  DateTime get createdAt; // 作成日時 (ISO8601)
  DateTime get updatedAt; // 更新日時 (ISO8601)
  int get version; // 楽観的ロック用バージョン (初期値: 1)
  bool get isDeleted; // 論理削除フラグ (初期値: false)
}

/// 📊 案件別工数配分モデル
class TaskAllocation {
  final String taskPresetId;
  final TaskSourceType sourceType;
  final String taskName;
  final bool isBillable;
  final double hours;

  TaskAllocation({
    required this.taskPresetId,
    this.sourceType = TaskSourceType.preset,
    this.taskName = '',
    this.isBillable = true,
    required this.hours,
  });

  TaskAllocation copyWith({
    String? taskPresetId,
    TaskSourceType? sourceType,
    String? taskName,
    bool? isBillable,
    double? hours,
  }) {
    return TaskAllocation(
      taskPresetId: taskPresetId ?? this.taskPresetId,
      sourceType: sourceType ?? this.sourceType,
      taskName: taskName ?? this.taskName,
      isBillable: isBillable ?? this.isBillable,
      hours: hours ?? this.hours,
    );
  }

  Map<String, dynamic> toJson() => {
        'taskPresetId': taskPresetId,
        'sourceType': sourceType.name,
        'taskName': taskName,
        'isBillable': isBillable,
        'hours': hours,
      };

  factory TaskAllocation.fromJson(Map<String, dynamic> json) => TaskAllocation(
        taskPresetId: json['taskPresetId'] as String? ?? '',
        sourceType: json['sourceType'] == 'sales'
            ? TaskSourceType.sales
            : TaskSourceType.preset,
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
  final bool isDeleted;

  TaskPreset({
    required this.id,
    required this.name,
    this.isBillable = true,
    this.isDeleted = false,
  });

  TaskPreset copyWith({
    String? id,
    String? name,
    bool? isBillable,
    bool? isDeleted,
  }) {
    return TaskPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      isBillable: isBillable ?? this.isBillable,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isBillable': isBillable,
        'isDeleted': isDeleted,
      };

  factory TaskPreset.fromJson(Map<String, dynamic> json) => TaskPreset(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        isBillable: json['isBillable'] as bool? ?? true,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

/// 📍 GPS職場拠点マスタ
class GpsPreset {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final bool isGpsEnabled;

  GpsPreset({
    String? id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.radiusMeters = 100.0,
    this.isGpsEnabled = true,
  }) : id = id ?? 'SITE-${DateTime.now().millisecondsSinceEpoch}';

  GpsPreset copyWith({
    String? id,
    String? name,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    bool? isGpsEnabled,
  }) {
    return GpsPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      isGpsEnabled: isGpsEnabled ?? this.isGpsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'radiusMeters': radiusMeters,
        'isGpsEnabled': isGpsEnabled,
      };

  factory GpsPreset.fromJson(Map<String, dynamic> json) => GpsPreset(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
        radiusMeters: (json['radiusMeters'] as num?)?.toDouble() ?? 100.0,
        isGpsEnabled: json['isGpsEnabled'] as bool? ?? true,
      );
}

/// ⚙️ 勤怠モジュール設定モデル
class AttendanceSettings {
  final String tenantId;
  final String userId;
  final String autoPrefix;
  final TimeRoundingUnit roundingUnit;
  final double defaultShiftHours;
  final GpsPreset? gpsLocation;
  final List<TaskPreset> taskPresets;

  AttendanceSettings({
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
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
    String? tenantId,
    String? userId,
    String? autoPrefix,
    TimeRoundingUnit? roundingUnit,
    double? defaultShiftHours,
    GpsPreset? gpsLocation,
    List<TaskPreset>? taskPresets,
  }) {
    return AttendanceSettings(
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      autoPrefix: autoPrefix ?? this.autoPrefix,
      roundingUnit: roundingUnit ?? this.roundingUnit,
      defaultShiftHours: defaultShiftHours ?? this.defaultShiftHours,
      gpsLocation: gpsLocation ?? this.gpsLocation,
      taskPresets: taskPresets ?? List.from(this.taskPresets),
    );
  }

  Map<String, dynamic> toJson() => {
        'tenantId': tenantId,
        'userId': userId,
        'autoPrefix': autoPrefix,
        'roundingUnit': roundingUnit.value,
        'defaultShiftHours': defaultShiftHours,
        'gpsLocation': gpsLocation?.toJson(),
        'taskPresets': taskPresets.map((t) => t.toJson()).toList(),
      };

  factory AttendanceSettings.fromJson(Map<String, dynamic> json) => AttendanceSettings(
        tenantId: json['tenantId'] as String? ?? 'default-tenant',
        userId: json['userId'] as String? ?? 'owner',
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

/// 📅 勤怠明細レコード (spec_core-v3.md BaseRecord 実装)
class AttendanceRecord implements BaseRecord {
  @override
  final String id; // 内部主キー (UUID または ATT-YYYYMMDD)

  @override
  final String displayCode; // 画面表示用シリアル (例: ATT-20261201)

  @override
  final String tenantId; // 組織・会社ID

  @override
  final String userId; // 対象ユーザーID

  @override
  final ApprovalStatus status; // 承認状態

  @override
  final String createdBy; // 作成者ID

  @override
  final String updatedBy; // 最終更新者ID

  @override
  final DateTime createdAt; // 作成日時

  @override
  final DateTime updatedAt; // 更新日時

  @override
  final int version; // 楽観的ロック用バージョン

  @override
  final bool isDeleted; // 論理削除フラグ

  final String dateKey; // YYYY-MM-DD
  final AttendanceDayType dayType; // 勤務区分
  final DateTime? clockIn;
  final DateTime? clockOut;
  final double breakHours;
  final double expectedHours;
  final bool isOvernight;
  final List<TaskAllocation> allocations;
  final String? siteId;
  final String? siteLabel;
  final bool isAutoClockedIn;
  final String? memo;

  AttendanceRecord({
    String? id,
    String? displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    required this.dateKey,
    this.dayType = AttendanceDayType.work,
    this.clockIn,
    this.clockOut,
    this.breakHours = 1.0,
    this.expectedHours = 0.0,
    this.isOvernight = false,
    List<TaskAllocation>? allocations,
    this.siteId,
    this.siteLabel,
    this.isAutoClockedIn = false,
    this.memo,
  })  : id = id ?? 'ATT-${dateKey.replaceAll('-', '')}',
        displayCode = displayCode ?? 'ATT-${dateKey.replaceAll('-', '')}',
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        allocations = allocations ?? [];

  /// 出勤時刻の丸め単位切り上げ (Ceil)
  static DateTime roundClockIn(DateTime dt, TimeRoundingUnit unit) {
    final unitMin = unit == TimeRoundingUnit.pointFive ? 30 : 6;
    final minutes = dt.minute;
    final seconds = dt.second + dt.millisecond / 1000.0;
    if (minutes % unitMin == 0 && seconds == 0) return dt;
    final remainder = minutes % unitMin;
    final addMin = unitMin - remainder;
    return dt.add(Duration(minutes: addMin)).copyWith(second: 0, millisecond: 0, microsecond: 0);
  }

  /// 退勤時刻の丸め単位切り捨て (Floor)
  static DateTime roundClockOut(DateTime dt, TimeRoundingUnit unit, {bool isOvernight = false, }) {
    final unitMinutes = unit == TimeRoundingUnit.pointFive ? 30 : 6;
    var targetDt = dt;
    if (isOvernight) {
      targetDt = dt.add(const Duration(days: 1));
    }
    final totalSeconds = targetDt.minute * 60 + targetDt.second;
    final unitSeconds = unitMinutes * 60;
    final remainder = totalSeconds % unitSeconds;
    return targetDt.subtract(Duration(
      seconds: remainder,
      milliseconds: targetDt.millisecond,
      microseconds: targetDt.microsecond,
    )
    );
  }

  /// 📊 任意のパラメータから端数丸め後の純労働時間を計算 (Staticヘルパー)
  static double calculateHours({
    required DateTime? clockIn,
    required DateTime? clockOut,
    required double breakHours,
    bool isOvernight = false,
    TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne,
  }) {
    if (clockIn == null || clockOut == null) return 0.0;

    final roundedIn = roundClockIn(clockIn, roundingUnit);
    var roundedOut = roundClockOut(clockOut, roundingUnit, isOvernight: isOvernight);

    // 日跨ぎフラグがON、かつ日付差がまだ反映されていない場合の安全補正
    if (isOvernight && !roundedOut.isAfter(roundedIn)) {
      roundedOut = roundedOut.add(const Duration(days: 1));
    }

    final diffMinutes = roundedOut.difference(roundedIn).inMinutes;
    final netHours = (diffMinutes / 60.0) - breakHours;
    if (netHours <= 0) return 0.0;

    return double.parse(netHours.toStringAsFixed(1));
  }
  /// 端数丸め対応の実労働時間計算
  double calculateNetWorkHours({TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne}) {
    return calculateHours(
      clockIn: clockIn,
      clockOut: clockOut,
      breakHours: breakHours,
      isOvernight: isOvernight,
      roundingUnit: roundingUnit,
    );
  }

  /// デフォルト丸め単位 (0.1h単位) での実労働時間ゲッター
  double get netWorkHours => calculateNetWorkHours(roundingUnit: TimeRoundingUnit.pointOne);

  /// 打刻中フラグ (出勤済みかつ未退勤)
  bool get isClockedIn => clockIn != null && clockOut == null;

  AttendanceRecord copyWith({
    String? id,
    String? displayCode,
    String? tenantId,
    String? userId,
    ApprovalStatus? status,
    String? createdBy,
    String? updatedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    String? dateKey,
    AttendanceDayType? dayType,
    DateTime? clockIn,
    bool clearClockIn = false,
    DateTime? clockOut,
    bool clearClockOut = false,
    double? breakHours,
    double? expectedHours,
    bool? isOvernight,
    List<TaskAllocation>? allocations,
    String? siteId,
    String? siteLabel,
    bool? isAutoClockedIn,
    String? memo,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      dateKey: dateKey ?? this.dateKey,
      dayType: dayType ?? this.dayType,
      clockIn: clearClockIn ? null : (clockIn ?? this.clockIn),
      clockOut: clearClockOut ? null : (clockOut ?? this.clockOut),
      breakHours: breakHours ?? this.breakHours,
      expectedHours: expectedHours ?? this.expectedHours,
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
        'displayCode': displayCode,
        'tenantId': tenantId,
        'userId': userId,
        'status': status.code,
        'createdBy': createdBy,
        'updatedBy': updatedBy,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'version': version,
        'isDeleted': isDeleted,
        'dateKey': dateKey,
        'dayType': dayType.code,
        'clockIn': clockIn?.toIso8601String(),
        'clockOut': clockOut?.toIso8601String(),
        'breakHours': breakHours,
        'expectedHours': expectedHours,
        'isOvernight': isOvernight,
        'allocations': allocations.map((a) => a.toJson()).toList(),
        'siteId': siteId,
        'siteLabel': siteLabel,
        'isAutoClockedIn': isAutoClockedIn,
        'memo': memo,
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    final dateKey = json['dateKey'] as String? ??
        DateFormat('yyyy-MM-DD').format(DateTime.now());
    final defaultCode = 'ATT-${dateKey.replaceAll('-', '')}';

    return AttendanceRecord(
      id: json['id'] as String? ?? defaultCode,
      displayCode: json['displayCode'] as String? ?? defaultCode,
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      version: json['version'] as int? ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      dateKey: dateKey,
      dayType: AttendanceDayType.fromCode(json['dayType'] as String?),
      clockIn: json['clockIn'] != null ? DateTime.tryParse(json['clockIn'] as String) : null,
      clockOut: json['clockOut'] != null ? DateTime.tryParse(json['clockOut'] as String) : null,
      breakHours: (json['breakHours'] as num?)?.toDouble() ?? 1.0,
      expectedHours: (json['expectedHours'] as num?)?.toDouble() ?? 0.0,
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
}
