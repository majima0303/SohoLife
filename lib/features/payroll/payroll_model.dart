import '../../core/models/base_record.dart';

/// 🎛️ 給与・役員報酬マスタ 初期値プリセット（変更・リセット用）
class PayrollDefaultPresets {
  PayrollDefaultPresets._();

  static const double baseSalary = 450000.0;
  static const double allowances = 0.0;
  static const double healthInsurance = 22500.0;
  static const double nursingCareInsurance = 0.0;
  static const double welfarePension = 41175.0;
  static const double employmentInsurance = 0.0;
}

/// 🧾 給与明細レコード区分（月次給与 vs 賞与）
enum PayrollRecordType {
  monthly('monthly', '月次給与'),
  bonus('bonus', '賞与');

  final String code;
  final String label;
  const PayrollRecordType(this.code, this.label);

  static PayrollRecordType fromCode(String? code) {
    return PayrollRecordType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PayrollRecordType.monthly,
    );
  }
}

/// 🗓️ 支給月区分（当月払い vs 翌月払い）
enum PayrollPayMonthType {
  currentMonth('currentMonth', '当月払い'),
  nextMonth('nextMonth', '翌月払い');

  final String code;
  final String label;
  const PayrollPayMonthType(this.code, this.label);

  static PayrollPayMonthType fromCode(String? code) {
    return PayrollPayMonthType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PayrollPayMonthType.currentMonth,
    );
  }
}

/// 🚦 給与明細 3ステップ進捗ステータス (`planned` -> `reserved` -> `paid`)
enum PayrollStatus {
  planned('planned', '計画'),
  reserved('reserved', '銀行振込予約済'),
  paid('paid', '支払完了');

  final String code;
  final String label;
  const PayrollStatus(this.code, this.label);

  static PayrollStatus fromCode(String? code) {
    return PayrollStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PayrollStatus.planned,
    );
  }
}

/// ⚙️ 会社単位の給与共通設定 (`PayrollSettings`)
class PayrollSettings {
  final String autoPrefix; // 伝票番号プレフィックス (初期値: 'PAY-')
  final String bonusPrefix; // 賞与伝票プレフィックス (初期値: 'BON-')
  final PayrollPayMonthType payMonthType; // 当月払い / 翌月払い
  final int payDay; // 毎月支給日 (10, 25, 31=末日)
  final bool autoShiftWeekend; // 土日祝の前倒し自動補正フラグ
  final bool useAutoIncomeTax; // 会社共通：電算機計算の特例による源泉所得税自動計算フラグ

  const PayrollSettings({
    this.autoPrefix = 'PAY-',
    this.bonusPrefix = 'BON-',
    this.payMonthType = PayrollPayMonthType.currentMonth,
    this.payDay = 25,
    this.autoShiftWeekend = true,
    this.useAutoIncomeTax = true,
  });

  PayrollSettings copyWith({
    String? autoPrefix,
    String? bonusPrefix,
    PayrollPayMonthType? payMonthType,
    int? payDay,
    bool? autoShiftWeekend,
    bool? useAutoIncomeTax,
  }) {
    return PayrollSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      bonusPrefix: bonusPrefix ?? this.bonusPrefix,
      payMonthType: payMonthType ?? this.payMonthType,
      payDay: payDay ?? this.payDay,
      autoShiftWeekend: autoShiftWeekend ?? this.autoShiftWeekend,
      useAutoIncomeTax: useAutoIncomeTax ?? this.useAutoIncomeTax,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'autoPrefix': autoPrefix,
      'bonusPrefix': bonusPrefix,
      'payMonthType': payMonthType.code,
      'payDay': payDay,
      'autoShiftWeekend': autoShiftWeekend,
      'useAutoIncomeTax': useAutoIncomeTax,
    };
  }

  factory PayrollSettings.fromJson(Map<String, dynamic> json) {
    return PayrollSettings(
      autoPrefix: json['autoPrefix'] as String? ?? 'PAY-',
      bonusPrefix: json['bonusPrefix'] as String? ?? 'BON-',
      payMonthType: PayrollPayMonthType.fromCode(
        json['payMonthType'] as String?,
      ),
      payDay: (json['payDay'] as num?)?.toInt() ?? 25,
      autoShiftWeekend: json['autoShiftWeekend'] as bool? ?? true,
      useAutoIncomeTax: json['useAutoIncomeTax'] as bool? ?? true,
    );
  }
}

/// 👤 個人単位の給与・固定控除・住民税マスタ (`UserPayrollMaster` - BaseRecord V3 準拠)
class UserPayrollMaster implements BaseRecord {
  @override
  final String id;
  @override
  final String displayCode;
  @override
  final String tenantId;
  @override
  final String userId;
  @override
  final ApprovalStatus status;
  @override
  final String createdBy;
  @override
  final String updatedBy;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final int version;
  @override
  final bool isDeleted;

  final String targetUserId; // 紐づく対象ユーザーID（内部識別用・UI完全非表示）
  final double defaultBaseSalary; // 標準基本給・役員報酬
  final double defaultAllowances; // 標準各種手当
  final double healthInsurance; // 毎月標準健康保険料
  final double nursingCareInsurance; // 毎月標準介護保険料
  final double welfarePension; // 毎月標準厚生年金保険料
  final double employmentInsurance; // 毎月標準雇用保険料
  final double defaultIncomeTax; // 会社設定が手動時の標準源泉所得税

  /// 特別徴収税額通知書ベースの年月別住民税 (key: 'YYYY-MM', 未入力月はキーなし=ブランク)
  final Map<String, double> residentTaxByYearMonth;

  UserPayrollMaster({
    required this.id,
    required this.displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    required this.targetUserId,
    this.defaultBaseSalary = PayrollDefaultPresets.baseSalary,
    this.defaultAllowances = PayrollDefaultPresets.allowances,
    this.healthInsurance = PayrollDefaultPresets.healthInsurance,
    this.nursingCareInsurance = PayrollDefaultPresets.nursingCareInsurance,
    this.welfarePension = PayrollDefaultPresets.welfarePension,
    this.employmentInsurance = PayrollDefaultPresets.employmentInsurance,
    this.defaultIncomeTax = 0.0,
    Map<String, double>? residentTaxByYearMonth,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       residentTaxByYearMonth = Map<String, double>.unmodifiable(
         residentTaxByYearMonth ?? const {},
       );

  /// 社会保険料合計 (健康 + 介護 + 厚生年金 + 雇用)
  double get totalSocialInsurance =>
      healthInsurance +
      nursingCareInsurance +
      welfarePension +
      employmentInsurance;

  /// 指定年月 ('YYYY-MM') の住民税額を取得 (未入力時は null)
  double? getResidentTaxOrNull(String yearMonth) =>
      residentTaxByYearMonth[yearMonth];

  /// 指定年月 ('YYYY-MM') の住民税計算用金額を取得 (未入力時は 0.0)
  double getResidentTaxForYearMonth(String yearMonth) =>
      residentTaxByYearMonth[yearMonth] ?? 0.0;

  /// 支給・社保をすべて 0円 にクリアしたコピーを返す
  UserPayrollMaster resetToZero() => copyWith(
    defaultBaseSalary: 0.0,
    defaultAllowances: 0.0,
    healthInsurance: 0.0,
    nursingCareInsurance: 0.0,
    welfarePension: 0.0,
    employmentInsurance: 0.0,
    defaultIncomeTax: 0.0,
  );

  /// 支給・社保を標準プリセット値に戻したコピーを返す
  UserPayrollMaster resetToPresets() => copyWith(
    defaultBaseSalary: PayrollDefaultPresets.baseSalary,
    defaultAllowances: PayrollDefaultPresets.allowances,
    healthInsurance: PayrollDefaultPresets.healthInsurance,
    nursingCareInsurance: PayrollDefaultPresets.nursingCareInsurance,
    welfarePension: PayrollDefaultPresets.welfarePension,
    employmentInsurance: PayrollDefaultPresets.employmentInsurance,
  );

  UserPayrollMaster copyWith({
    String? displayCode,
    ApprovalStatus? status,
    String? updatedBy,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    double? defaultBaseSalary,
    double? defaultAllowances,
    double? healthInsurance,
    double? nursingCareInsurance,
    double? welfarePension,
    double? employmentInsurance,
    double? defaultIncomeTax,
    Map<String, double>? residentTaxByYearMonth,
  }) {
    return UserPayrollMaster(
      id: id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId,
      userId: userId,
      status: status ?? this.status,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      targetUserId: targetUserId,
      defaultBaseSalary: defaultBaseSalary ?? this.defaultBaseSalary,
      defaultAllowances: defaultAllowances ?? this.defaultAllowances,
      healthInsurance: healthInsurance ?? this.healthInsurance,
      nursingCareInsurance: nursingCareInsurance ?? this.nursingCareInsurance,
      welfarePension: welfarePension ?? this.welfarePension,
      employmentInsurance: employmentInsurance ?? this.employmentInsurance,
      defaultIncomeTax: defaultIncomeTax ?? this.defaultIncomeTax,
      residentTaxByYearMonth:
          residentTaxByYearMonth ?? this.residentTaxByYearMonth,
    );
  }

  Map<String, dynamic> toJson() {
    return {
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
      'targetUserId': targetUserId,
      'defaultBaseSalary': defaultBaseSalary,
      'defaultAllowances': defaultAllowances,
      'healthInsurance': healthInsurance,
      'nursingCareInsurance': nursingCareInsurance,
      'welfarePension': welfarePension,
      'employmentInsurance': employmentInsurance,
      'defaultIncomeTax': defaultIncomeTax,
      'residentTaxByYearMonth': residentTaxByYearMonth,
    };
  }

  factory UserPayrollMaster.fromJson(Map<String, dynamic> json) {
    final rawTaxMap = json['residentTaxByYearMonth'] as Map<String, dynamic>?;
    final parsedTaxMap = <String, double>{};
    if (rawTaxMap != null) {
      rawTaxMap.forEach((k, v) {
        if (v is num) {
          parsedTaxMap[k] = v.toDouble();
        }
      });
    }

    return UserPayrollMaster(
      id: json['id'] as String,
      displayCode: json['displayCode'] as String? ?? 'PMST-01',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      targetUserId: json['targetUserId'] as String? ?? 'owner',
      defaultBaseSalary:
          (json['defaultBaseSalary'] as num?)?.toDouble() ??
          PayrollDefaultPresets.baseSalary,
      defaultAllowances:
          (json['defaultAllowances'] as num?)?.toDouble() ??
          PayrollDefaultPresets.allowances,
      healthInsurance:
          (json['healthInsurance'] as num?)?.toDouble() ??
          PayrollDefaultPresets.healthInsurance,
      nursingCareInsurance:
          (json['nursingCareInsurance'] as num?)?.toDouble() ??
          PayrollDefaultPresets.nursingCareInsurance,
      welfarePension:
          (json['welfarePension'] as num?)?.toDouble() ??
          PayrollDefaultPresets.welfarePension,
      employmentInsurance:
          (json['employmentInsurance'] as num?)?.toDouble() ??
          PayrollDefaultPresets.employmentInsurance,
      defaultIncomeTax: (json['defaultIncomeTax'] as num?)?.toDouble() ?? 0.0,
      residentTaxByYearMonth: parsedTaxMap,
    );
  }
}

/// 👔 月次給与・賞与明細レコード (PayrollRecord - BaseRecord V3 準拠)
class PayrollRecord implements BaseRecord {
  @override
  final String id;
  @override
  final String displayCode;
  @override
  final String tenantId;
  @override
  final String userId;
  @override
  final ApprovalStatus status;
  @override
  final String createdBy;
  @override
  final String updatedBy;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final int version;
  @override
  final bool isDeleted;
  final PayrollRecordType recordType; // monthly(月次給与) / bonus(賞与)
  final String? bonusTitle; // 賞与名称（例: 夏季賞与 / 冬季賞与 / 決算賞与）
  final String employeeName;
  final int dependentsCountSnapshot;
  final String monthKey; // 'YYYY-MM'
  final double baseSalary; // 月次: 基本給・役員報酬 / 賞与: 賞与支給額
  final double overtimePay; // 月次のみ（賞与時は0）
  final double allowances; // 月次のみ（賞与時は0）
  final double healthInsurance;
  final double nursingCareInsurance;
  final double welfarePension;
  final double employmentInsurance;
  final double incomeTax;
  final double residentTax; // 賞与時は常に 0.0 固定
  final double otherDeductions;
  final double reimbursedExpenseTotal; // 賞与時は常に 0.0 固定
  final List settledExpenseIds;
  final double yearEndTaxAdjustment;
  final DateTime scheduledPayDate;
  final PayrollStatus payrollStatus;
  final String? settlementId;
  final String? memo;
  PayrollRecord({
    required this.id,
    required this.displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    this.recordType = PayrollRecordType.monthly,
    this.bonusTitle,
    this.employeeName = '',
    this.dependentsCountSnapshot = 0,
    required this.monthKey,
    this.baseSalary = 0.0,
    double overtimePay = 0.0,
    double allowances = 0.0,
    this.healthInsurance = 0.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 0.0,
    this.employmentInsurance = 0.0,
    this.incomeTax = 0.0,
    double residentTax = 0.0,
    this.otherDeductions = 0.0,
    double reimbursedExpenseTotal = 0.0,
    List? settledExpenseIds,
    this.yearEndTaxAdjustment = 0.0,
    required this.scheduledPayDate,
    this.payrollStatus = PayrollStatus.planned,
    this.settlementId,
    this.memo,
  }) : overtimePay = recordType == PayrollRecordType.bonus ? 0.0 : overtimePay,
       allowances = recordType == PayrollRecordType.bonus ? 0.0 : allowances,
       residentTax = recordType == PayrollRecordType.bonus ? 0.0 : residentTax,
       reimbursedExpenseTotal = recordType == PayrollRecordType.bonus
           ? 0.0
           : reimbursedExpenseTotal,
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       settledExpenseIds = List.unmodifiable(
         recordType == PayrollRecordType.bonus
             ? const []
             : (settledExpenseIds ?? const []),
       );
  bool get isBonus => recordType == PayrollRecordType.bonus;
  String get effectiveTitle {
    if (!isBonus) {
      return '${monthKey.replaceAll('-', '年')}月分 給与・役員報酬';
    }
    final title = (bonusTitle ?? '').trim();
    return title.isNotEmpty ? title : '賞与（ボーナス）';
  }

  double get grossPay => baseSalary + overtimePay + allowances;
  double get totalSocialInsurance =>
      healthInsurance +
      nursingCareInsurance +
      welfarePension +
      employmentInsurance;
  double get totalDeductions =>
      totalSocialInsurance + incomeTax + residentTax + otherDeductions;
  double get netPay =>
      grossPay -
      totalDeductions +
      reimbursedExpenseTotal +
      yearEndTaxAdjustment;
  PayrollRecord copyWith({
    String? displayCode,
    ApprovalStatus? status,
    String? updatedBy,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    PayrollRecordType? recordType,
    String? bonusTitle,
    String? employeeName,
    int? dependentsCountSnapshot,
    String? monthKey,
    double? baseSalary,
    double? overtimePay,
    double? allowances,
    double? healthInsurance,
    double? nursingCareInsurance,
    double? welfarePension,
    double? employmentInsurance,
    double? incomeTax,
    double? residentTax,
    double? otherDeductions,
    double? reimbursedExpenseTotal,
    List? settledExpenseIds,
    double? yearEndTaxAdjustment,
    DateTime? scheduledPayDate,
    PayrollStatus? payrollStatus,
    String? settlementId,
    bool clearSettlementId = false,
    String? memo,
  }) {
    final nextType = recordType ?? this.recordType;
    return PayrollRecord(
      id: id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId,
      userId: userId,
      status: status ?? this.status,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      recordType: nextType,
      bonusTitle: bonusTitle ?? this.bonusTitle,
      employeeName: employeeName ?? this.employeeName,
      dependentsCountSnapshot:
          dependentsCountSnapshot ?? this.dependentsCountSnapshot,
      monthKey: monthKey ?? this.monthKey,
      baseSalary: baseSalary ?? this.baseSalary,
      overtimePay: nextType == PayrollRecordType.bonus
          ? 0.0
          : (overtimePay ?? this.overtimePay),
      allowances: nextType == PayrollRecordType.bonus
          ? 0.0
          : (allowances ?? this.allowances),
      healthInsurance: healthInsurance ?? this.healthInsurance,
      nursingCareInsurance: nursingCareInsurance ?? this.nursingCareInsurance,
      welfarePension: welfarePension ?? this.welfarePension,
      employmentInsurance: employmentInsurance ?? this.employmentInsurance,
      incomeTax: incomeTax ?? this.incomeTax,
      residentTax: nextType == PayrollRecordType.bonus
          ? 0.0
          : (residentTax ?? this.residentTax),
      otherDeductions: otherDeductions ?? this.otherDeductions,
      reimbursedExpenseTotal: nextType == PayrollRecordType.bonus
          ? 0.0
          : (reimbursedExpenseTotal ?? this.reimbursedExpenseTotal),
      settledExpenseIds: nextType == PayrollRecordType.bonus
          ? const []
          : (settledExpenseIds ?? this.settledExpenseIds),
      yearEndTaxAdjustment: yearEndTaxAdjustment ?? this.yearEndTaxAdjustment,
      scheduledPayDate: scheduledPayDate ?? this.scheduledPayDate,
      payrollStatus: payrollStatus ?? this.payrollStatus,
      settlementId: clearSettlementId
          ? null
          : (settlementId ?? this.settlementId),
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() {
    return {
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
      'recordType': recordType.code,
      'bonusTitle': bonusTitle,
      'employeeName': employeeName,
      'dependentsCountSnapshot': dependentsCountSnapshot,
      'monthKey': monthKey,
      'baseSalary': baseSalary,
      'overtimePay': overtimePay,
      'allowances': allowances,
      'healthInsurance': healthInsurance,
      'nursingCareInsurance': nursingCareInsurance,
      'welfarePension': welfarePension,
      'employmentInsurance': employmentInsurance,
      'incomeTax': incomeTax,
      'residentTax': residentTax,
      'otherDeductions': otherDeductions,
      'reimbursedExpenseTotal': reimbursedExpenseTotal,
      'settledExpenseIds': settledExpenseIds,
      'yearEndTaxAdjustment': yearEndTaxAdjustment,
      'scheduledPayDate': scheduledPayDate.toIso8601String(),
      'payrollStatus': payrollStatus.code,
      'settlementId': settlementId,
      'memo': memo,
    };
  }

  factory PayrollRecord.fromJson(Map<String, dynamic> json) {
    return PayrollRecord(
      id: json['id'] as String,
      displayCode: json['displayCode'] as String? ?? 'PAY-000000-01',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      recordType: PayrollRecordType.fromCode(json['recordType'] as String?),
      bonusTitle: json['bonusTitle'] as String?,
      employeeName: json['employeeName'] as String? ?? '',
      dependentsCountSnapshot:
          (json['dependentsCountSnapshot'] as num?)?.toInt() ?? 0,
      monthKey: json['monthKey'] as String? ?? '2026-01',
      baseSalary: (json['baseSalary'] as num?)?.toDouble() ?? 0.0,
      overtimePay: (json['overtimePay'] as num?)?.toDouble() ?? 0.0,
      allowances: (json['allowances'] as num?)?.toDouble() ?? 0.0,
      healthInsurance: (json['healthInsurance'] as num?)?.toDouble() ?? 0.0,
      nursingCareInsurance:
          (json['nursingCareInsurance'] as num?)?.toDouble() ?? 0.0,
      welfarePension: (json['welfarePension'] as num?)?.toDouble() ?? 0.0,
      employmentInsurance:
          (json['employmentInsurance'] as num?)?.toDouble() ?? 0.0,
      incomeTax: (json['incomeTax'] as num?)?.toDouble() ?? 0.0,
      residentTax: (json['residentTax'] as num?)?.toDouble() ?? 0.0,
      otherDeductions: (json['otherDeductions'] as num?)?.toDouble() ?? 0.0,
      reimbursedExpenseTotal:
          (json['reimbursedExpenseTotal'] as num?)?.toDouble() ?? 0.0,
      settledExpenseIds:
          (json['settledExpenseIds'] as List?)?.cast() ?? const [],
      yearEndTaxAdjustment:
          (json['yearEndTaxAdjustment'] as num?)?.toDouble() ?? 0.0,
      scheduledPayDate:
          DateTime.tryParse(json['scheduledPayDate'] as String? ?? '') ??
          DateTime.now(),
      payrollStatus: PayrollStatus.fromCode(json['payrollStatus'] as String?),
      settlementId: json['settlementId'] as String?,
      memo: json['memo'] as String?,
    );
  }
}
