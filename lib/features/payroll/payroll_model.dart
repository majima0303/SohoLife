import '../../core/models/base_record.dart';

/// 👔 給与3ステップステータス (`spec_payroll-v5.md` 準拠)
enum PayrollStatus {
  planned('planned', '計画'),
  reserved('reserved', '振込予約'),
  paid('paid', '支払完了');

  final String code;
  final String label;
  const PayrollStatus(this.code, this.label);

  factory PayrollStatus.fromCode(String? code) {
    return PayrollStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PayrollStatus.planned,
    );
  }
}

/// 📅 支給月区分 (当月払い / 翌月払い)
enum PayrollPayMonthType {
  currentMonth('currentMonth', '当月払い'),
  nextMonth('nextMonth', '翌月払い');

  final String code;
  final String label;
  const PayrollPayMonthType(this.code, this.label);

  factory PayrollPayMonthType.fromCode(String? code) {
    return PayrollPayMonthType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PayrollPayMonthType.currentMonth,
    );
  }
}

/// ⚙️ 給与モジュール共通設定 (`PayrollSettings` / `vault_payroll` 保存)
class PayrollSettings {
  final String autoPrefix;
  final PayrollPayMonthType payMonthType;
  final int payDay; // 1〜28, または 31 (末日)
  final bool autoShiftWeekend; // 土日祝前倒し自動補正

  const PayrollSettings({
    this.autoPrefix = 'PAY-',
    this.payMonthType = PayrollPayMonthType.currentMonth,
    this.payDay = 25,
    this.autoShiftWeekend = true,
  });

  PayrollSettings copyWith({
    String? autoPrefix,
    PayrollPayMonthType? payMonthType,
    int? payDay,
    bool? autoShiftWeekend,
  }) {
    return PayrollSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      payMonthType: payMonthType ?? this.payMonthType,
      payDay: payDay ?? this.payDay,
      autoShiftWeekend: autoShiftWeekend ?? this.autoShiftWeekend,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'autoPrefix': autoPrefix,
      'payMonthType': payMonthType.code,
      'payDay': payDay,
      'autoShiftWeekend': autoShiftWeekend,
    };
  }

  factory PayrollSettings.fromJson(Map<String, dynamic> json) {
    return PayrollSettings(
      autoPrefix: json['autoPrefix'] as String? ?? 'PAY-',
      payMonthType: PayrollPayMonthType.fromCode(
        json['payMonthType'] as String?,
      ),
      payDay: (json['payDay'] as num?)?.toInt() ?? 25,
      autoShiftWeekend: json['autoShiftWeekend'] as bool? ?? true,
    );
  }
}

/// 👔 ユーザー別給与・固定控除事前マスタ (`UserPayrollMaster` - BaseRecord V3 準拠)
/// ※氏名 (employeeName)・税法上の扶養親族等の数 (dependentsCount) は AppSettings (vault_settings) から連動取得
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

  final String targetUserId; // 対象社員・役員ユーザーID (1人法人時は 'owner')
  final double defaultBaseSalary; // 標準役員報酬・基本給
  final double defaultAllowances; // 標準各種手当
  final double healthInsurance; // 健康保険料
  final double nursingCareInsurance; // 介護保険料
  final double welfarePension; // 厚生年金保険料
  final double employmentInsurance; // 雇用保険料
  final bool useAutoIncomeTax; // 電算機計算の特例による所得税自動計算フラグ (初期値 true)
  final double defaultIncomeTax; // 手動固定時の標準源泉所得税
  final Map<int, double> residentTaxByMonth; // 月別住民税 (1〜12月分事前登録用)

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
    this.defaultBaseSalary = 450000.0,
    this.defaultAllowances = 0.0,
    this.healthInsurance = 22500.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 41175.0,
    this.employmentInsurance = 0.0,
    this.useAutoIncomeTax = true,
    this.defaultIncomeTax = 0.0,
    Map<int, double>? residentTaxByMonth,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       residentTaxByMonth =
           residentTaxByMonth ?? {for (int m = 1; m <= 12; m++) m: 18000.0};

  /// 社会保険料合計
  double get totalSocialInsurance =>
      healthInsurance +
      nursingCareInsurance +
      welfarePension +
      employmentInsurance;

  /// 指定月 (1〜12) の住民税額を取得
  double getResidentTaxForMonth(int month) => residentTaxByMonth[month] ?? 0.0;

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
    bool? useAutoIncomeTax,
    double? defaultIncomeTax,
    Map<int, double>? residentTaxByMonth,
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
      useAutoIncomeTax: useAutoIncomeTax ?? this.useAutoIncomeTax,
      defaultIncomeTax: defaultIncomeTax ?? this.defaultIncomeTax,
      residentTaxByMonth: residentTaxByMonth ?? Map.of(this.residentTaxByMonth),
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
      'useAutoIncomeTax': useAutoIncomeTax,
      'defaultIncomeTax': defaultIncomeTax,
      'residentTaxByMonth': residentTaxByMonth.map(
        (key, value) => MapEntry(key.toString(), value),
      ),
    };
  }

  factory UserPayrollMaster.fromJson(Map<String, dynamic> json) {
    final rawTaxMap = json['residentTaxByMonth'] as Map<String, dynamic>?;
    final parsedTaxMap = <int, double>{};
    if (rawTaxMap != null) {
      rawTaxMap.forEach((k, v) {
        final month = int.tryParse(k);
        if (month != null && month >= 1 && month <= 12) {
          parsedTaxMap[month] = (v as num?)?.toDouble() ?? 0.0;
        }
      });
    }
    for (int m = 1; m <= 12; m++) {
      parsedTaxMap.putIfAbsent(m, () => 0.0);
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
      defaultBaseSalary: (json['defaultBaseSalary'] as num?)?.toDouble() ?? 0.0,
      defaultAllowances: (json['defaultAllowances'] as num?)?.toDouble() ?? 0.0,
      healthInsurance: (json['healthInsurance'] as num?)?.toDouble() ?? 0.0,
      nursingCareInsurance:
          (json['nursingCareInsurance'] as num?)?.toDouble() ?? 0.0,
      welfarePension: (json['welfarePension'] as num?)?.toDouble() ?? 0.0,
      employmentInsurance:
          (json['employmentInsurance'] as num?)?.toDouble() ?? 0.0,
      useAutoIncomeTax: json['useAutoIncomeTax'] as bool? ?? true,
      defaultIncomeTax: (json['defaultIncomeTax'] as num?)?.toDouble() ?? 0.0,
      residentTaxByMonth: parsedTaxMap,
    );
  }
}

/// 👔 給与明細モデル (`PayrollRecord` - BaseRecord V3 準拠)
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

  final String employeeName; // 支給対象者氏名スナップショット
  final int dependentsCountSnapshot; // 計算時の税法上扶養親族等数スナップショット
  final String monthKey; // 支給対象年月 (YYYY-MM)
  final double baseSalary; // 基本給・役員報酬
  final double overtimePay; // 残業手当 (金額直接入力)
  final double allowances; // 各種手当

  // 控除詳細項目
  final double healthInsurance; // 健康保険料
  final double nursingCareInsurance; // 介護保険料
  final double welfarePension; // 厚生年金保険料
  final double employmentInsurance; // 雇用保険料
  final double incomeTax; // 源泉所得税控除 (電算機計算の特例自動算出 / 手修正可)
  final double residentTax; // 住民税控除 (12ヶ月マスタより自動取得)
  final double otherDeductions; // その他控除

  // 経費精算・年調連動 (※status == approved の立替経費のみ合算反映)
  final List<String> settledExpenseIds; // 紐づけ・承認済みの立替経費IDリスト
  final double reimbursedExpenseTotal; // 合算立替経費総額 (非課税実費精算)
  final double yearEndTaxAdjustment; // 年末調整過不足額 (+還付 / -徴収)

  // 日付・ステータス
  final DateTime scheduledPayDate; // 年月より自動算出＆土日前倒し補正後支払日
  final PayrollStatus payrollStatus; // 3ステップステータス (planned / reserved / paid)
  final String? settlementId; // 経費一斉消込バッチID
  final String? memo; // メモ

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
    this.employeeName = '',
    this.dependentsCountSnapshot = 0,
    required this.monthKey,
    required this.baseSalary,
    this.overtimePay = 0.0,
    this.allowances = 0.0,
    this.healthInsurance = 0.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 0.0,
    this.employmentInsurance = 0.0,
    this.incomeTax = 0.0,
    this.residentTax = 0.0,
    this.otherDeductions = 0.0,
    List<String>? settledExpenseIds,
    this.reimbursedExpenseTotal = 0.0,
    this.yearEndTaxAdjustment = 0.0,
    required this.scheduledPayDate,
    this.payrollStatus = PayrollStatus.planned,
    this.settlementId,
    this.memo,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       settledExpenseIds = settledExpenseIds ?? [];

  /// 課税総支給額 (基本給 + 残業手当 + 各種手当)
  double get grossPay => baseSalary + overtimePay + allowances;

  /// 社会保険料合計 (年末調整の社会保険料控除集計へ自動連携)
  double get socialInsuranceTotal =>
      healthInsurance +
      nursingCareInsurance +
      welfarePension +
      employmentInsurance;

  /// 控除合計額
  double get totalDeductions =>
      socialInsuranceTotal + incomeTax + residentTax + otherDeductions;

  /// 差引手取支給額 (手取り = 課税総支給額 - 控除合計 + 承認済立替経費 + 年調調整)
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
    List<String>? settledExpenseIds,
    double? reimbursedExpenseTotal,
    double? yearEndTaxAdjustment,
    DateTime? scheduledPayDate,
    PayrollStatus? payrollStatus,
    String? settlementId,
    bool clearSettlementId = false,
    String? memo,
  }) {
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
      employeeName: employeeName ?? this.employeeName,
      dependentsCountSnapshot:
          dependentsCountSnapshot ?? this.dependentsCountSnapshot,
      monthKey: monthKey ?? this.monthKey,
      baseSalary: baseSalary ?? this.baseSalary,
      overtimePay: overtimePay ?? this.overtimePay,
      allowances: allowances ?? this.allowances,
      healthInsurance: healthInsurance ?? this.healthInsurance,
      nursingCareInsurance: nursingCareInsurance ?? this.nursingCareInsurance,
      welfarePension: welfarePension ?? this.welfarePension,
      employmentInsurance: employmentInsurance ?? this.employmentInsurance,
      incomeTax: incomeTax ?? this.incomeTax,
      residentTax: residentTax ?? this.residentTax,
      otherDeductions: otherDeductions ?? this.otherDeductions,
      settledExpenseIds: settledExpenseIds ?? List.of(this.settledExpenseIds),
      reimbursedExpenseTotal:
          reimbursedExpenseTotal ?? this.reimbursedExpenseTotal,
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
      'settledExpenseIds': settledExpenseIds,
      'reimbursedExpenseTotal': reimbursedExpenseTotal,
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
      displayCode: json['displayCode'] as String? ?? 'PAY-000000',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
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
      settledExpenseIds:
          (json['settledExpenseIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      reimbursedExpenseTotal:
          (json['reimbursedExpenseTotal'] as num?)?.toDouble() ?? 0.0,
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
