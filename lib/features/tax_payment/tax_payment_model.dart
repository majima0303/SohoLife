import '../../core/models/base_record.dart';

/// 🏛️ 税目区分 Enum
enum TaxCategory {
  corporateTax('corporateTax', '法人税・地方法人税'),
  consumptionTax('consumptionTax', '消費税および地方消費税'),
  corporateInhabitantTax('corporateInhabitantTax', '法人住民税・事業税'),
  withholdingIncomeTax('withholdingIncomeTax', '源泉所得税 (納期特例含む)'),
  personalIncomeTax('personalIncomeTax', '申告所得税'),
  personalInhabitantTax('personalInhabitantTax', '個人住民税'),
  personalBusinessTax('personalBusinessTax', '個人事業税');

  const TaxCategory(this.code, this.label);
  final String code;
  final String label;

  static TaxCategory fromCode(String? code) {
    return TaxCategory.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxCategory.corporateTax,
    );
  }
}

/// 🏛️ 納付区分 Enum (第1段階: 中間・予定 vs 第2段階: 期末・確定 vs 定期)
enum TaxPaymentType {
  interim('interim', '中間納付・予定納税'),
  finalReturn('finalReturn', '期末確定申告・本納付'),
  periodic('periodic', '定期納付（源泉税・住民税等）');

  const TaxPaymentType(this.code, this.label);
  final String code;
  final String label;

  static TaxPaymentType fromCode(String? code) {
    return TaxPaymentType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxPaymentType.periodic,
    );
  }
}

/// 🏛️ 納税設定モデル (`TaxPaymentSettings` - 800万円2段階税率・標準税率プリセット変更対応)
class TaxPaymentSettings {
  final String autoPrefix;
  final bool isSpecialWithholdingProvision; // 源泉所得税 納期特例 (7/10・翌1/20)
  final bool autoReflectToAccounting;
  final int reminderBusinessDaysBefore;

  // 1人法人 2段階税率・標準プリセット（初期値・変更可能）
  final double corporateTaxRateUnder8M; // 法人税 年800万円以下 軽減税率 (初期値: 15.0%)
  final double corporateTaxRateOver8M; // 法人税 年800万円超 本則税率 (初期値: 23.2%)
  final double corporateInhabitantTaxRate; // 法人住民税 法人税割標準率 (初期値: 7.0%)
  final double corporateEqualizationTax; // 法人住民税 均等割年額 (初期値: 70,000円)
  final double corporateInterimThreshold; // 法人税中間申告判定基準額 (初期値: 200,000円)

  // 個人事業主・消費税プリセット（初期値・変更可能）
  final double personalBlueReturnDeduction; // 個人青色申告特別控除 (初期値: 650,000円)
  final double personalBusinessTaxRate; // 個人事業税 標準税率 (初期値: 5.0%)
  final double personalEstimatedTaxThreshold; // 予定納税判定基準額 (初期値: 150,000円)
  final double simplifiedConsumptionRatio; // 簡易課税 みなし仕入率 (初期値: 50.0%)

  const TaxPaymentSettings({
    this.autoPrefix = 'TAX-',
    this.isSpecialWithholdingProvision = true,
    this.autoReflectToAccounting = true,
    this.reminderBusinessDaysBefore = 10,
    this.corporateTaxRateUnder8M = 15.0,
    this.corporateTaxRateOver8M = 23.2,
    this.corporateInhabitantTaxRate = 7.0,
    this.corporateEqualizationTax = 70000.0,
    this.corporateInterimThreshold = 200000.0,
    this.personalBlueReturnDeduction = 650000.0,
    this.personalBusinessTaxRate = 5.0,
    this.personalEstimatedTaxThreshold = 150000.0,
    this.simplifiedConsumptionRatio = 50.0,
  });

  TaxPaymentSettings copyWith({
    String? autoPrefix,
    bool? isSpecialWithholdingProvision,
    bool? autoReflectToAccounting,
    int? reminderBusinessDaysBefore,
    double? corporateTaxRateUnder8M,
    double? corporateTaxRateOver8M,
    double? corporateInhabitantTaxRate,
    double? corporateEqualizationTax,
    double? corporateInterimThreshold,
    double? personalBlueReturnDeduction,
    double? personalBusinessTaxRate,
    double? personalEstimatedTaxThreshold,
    double? simplifiedConsumptionRatio,
  }) {
    return TaxPaymentSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      isSpecialWithholdingProvision:
          isSpecialWithholdingProvision ?? this.isSpecialWithholdingProvision,
      autoReflectToAccounting:
          autoReflectToAccounting ?? this.autoReflectToAccounting,
      reminderBusinessDaysBefore:
          reminderBusinessDaysBefore ?? this.reminderBusinessDaysBefore,
      corporateTaxRateUnder8M:
          corporateTaxRateUnder8M ?? this.corporateTaxRateUnder8M,
      corporateTaxRateOver8M:
          corporateTaxRateOver8M ?? this.corporateTaxRateOver8M,
      corporateInhabitantTaxRate:
          corporateInhabitantTaxRate ?? this.corporateInhabitantTaxRate,
      corporateEqualizationTax:
          corporateEqualizationTax ?? this.corporateEqualizationTax,
      corporateInterimThreshold:
          corporateInterimThreshold ?? this.corporateInterimThreshold,
      personalBlueReturnDeduction:
          personalBlueReturnDeduction ?? this.personalBlueReturnDeduction,
      personalBusinessTaxRate:
          personalBusinessTaxRate ?? this.personalBusinessTaxRate,
      personalEstimatedTaxThreshold:
          personalEstimatedTaxThreshold ?? this.personalEstimatedTaxThreshold,
      simplifiedConsumptionRatio:
          simplifiedConsumptionRatio ?? this.simplifiedConsumptionRatio,
    );
  }

  Map<String, dynamic> toJson() => {
    'autoPrefix': autoPrefix,
    'isSpecialWithholdingProvision': isSpecialWithholdingProvision,
    'autoReflectToAccounting': autoReflectToAccounting,
    'reminderBusinessDaysBefore': reminderBusinessDaysBefore,
    'corporateTaxRateUnder8M': corporateTaxRateUnder8M,
    'corporateTaxRateOver8M': corporateTaxRateOver8M,
    'corporateInhabitantTaxRate': corporateInhabitantTaxRate,
    'corporateEqualizationTax': corporateEqualizationTax,
    'corporateInterimThreshold': corporateInterimThreshold,
    'personalBlueReturnDeduction': personalBlueReturnDeduction,
    'personalBusinessTaxRate': personalBusinessTaxRate,
    'personalEstimatedTaxThreshold': personalEstimatedTaxThreshold,
    'simplifiedConsumptionRatio': simplifiedConsumptionRatio,
  };

  factory TaxPaymentSettings.fromJson(Map<String, dynamic> json) {
    return TaxPaymentSettings(
      autoPrefix: json['autoPrefix'] as String? ?? 'TAX-',
      isSpecialWithholdingProvision:
          json['isSpecialWithholdingProvision'] as bool? ?? true,
      autoReflectToAccounting: json['autoReflectToAccounting'] as bool? ?? true,
      reminderBusinessDaysBefore:
          (json['reminderBusinessDaysBefore'] as num?)?.toInt() ?? 10,
      corporateTaxRateUnder8M:
          (json['corporateTaxRateUnder8M'] as num?)?.toDouble() ?? 15.0,
      corporateTaxRateOver8M:
          (json['corporateTaxRateOver8M'] as num?)?.toDouble() ?? 23.2,
      corporateInhabitantTaxRate:
          (json['corporateInhabitantTaxRate'] as num?)?.toDouble() ?? 7.0,
      corporateEqualizationTax:
          (json['corporateEqualizationTax'] as num?)?.toDouble() ?? 70000.0,
      corporateInterimThreshold:
          (json['corporateInterimThreshold'] as num?)?.toDouble() ?? 200000.0,
      personalBlueReturnDeduction:
          (json['personalBlueReturnDeduction'] as num?)?.toDouble() ?? 650000.0,
      personalBusinessTaxRate:
          (json['personalBusinessTaxRate'] as num?)?.toDouble() ?? 5.0,
      personalEstimatedTaxThreshold:
          (json['personalEstimatedTaxThreshold'] as num?)?.toDouble() ??
          150000.0,
      simplifiedConsumptionRatio:
          (json['simplifiedConsumptionRatio'] as num?)?.toDouble() ?? 50.0,
    );
  }
}

/// 🏛️ 納税明細モデル (`TaxPaymentRecord` - BaseRecord V3 準拠)
class TaxPaymentRecord implements BaseRecord {
  @override
  final String id; // 内部UUID
  @override
  final String displayCode; // 管理コード (例: TAX-2026-01)
  @override
  final String tenantId; // 組織ID
  @override
  final String userId; // 対象ユーザーID (UI完全非表示)
  @override
  final ApprovalStatus status; // 承認ステータス
  @override
  final String createdBy; // 作成者ID
  @override
  final String updatedBy; // 最終更新者ID
  @override
  final DateTime createdAt; // 作成日時
  @override
  final DateTime updatedAt; // 最終更新日時
  @override
  final int version; // バージョン番号
  @override
  final bool isDeleted; // 論理削除フラグ

  final int targetFiscalYear; // 対象会計年度 (例: 2026)
  final TaxCategory taxCategory; // 税目区分
  final TaxPaymentType paymentType; // 納付区分 (interim / finalReturn / periodic)
  final bool isApplicable; // 対象有無 (false時は「該当なし」グレーアウト表示)
  final String targetPeriod; // 対象期間ラベル (例: "2026年度 中間納付" / "2026年度 期末確定")
  final DateTime dueDate; // 法定納付期限日 (土日祝後ろ倒し補正済)
  final DateTime? fiscalClosingDate; // 決算期末日 (決算未払計上仕訳の発生日基準)

  // 税額・中間控除・確定額
  final double estimatedTaxAmount; // システム仮算出税額 (前年確定額または800万2段階税率試算値)
  final double annualConfirmedTax; // 申告書確定 年税額総額
  final double interimDeductedTax; // 控除済み中間納付額
  final double actualTaxAmount; // 確定・実納付税額 (通帳一致用)
  final bool isTaxConfirmed; // 申告書確定フラグ (true時に決算未払計上仕訳を合成)

  // 納付実行ステータス
  final bool isPaid; // 納付完了フラグ (true時に預金出金仕訳を合成)
  final DateTime? paidDate; // 実際納付日
  final String? memo; // メモ

  TaxPaymentRecord({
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
    required this.targetFiscalYear,
    required this.taxCategory,
    this.paymentType = TaxPaymentType.periodic,
    this.isApplicable = true,
    required this.targetPeriod,
    required this.dueDate,
    this.fiscalClosingDate,
    this.estimatedTaxAmount = 0.0,
    this.annualConfirmedTax = 0.0,
    this.interimDeductedTax = 0.0,
    this.actualTaxAmount = 0.0,
    this.isTaxConfirmed = false,
    this.isPaid = false,
    this.paidDate,
    this.memo,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  /// 乖離額 (参考値 vs 確定・実納付額)
  double get varianceAmount => actualTaxAmount - estimatedTaxAmount;

  /// 有効な納付見込額（確定済なら actualTaxAmount、未確定なら estimatedTaxAmount）
  double get effectiveAmount =>
      (isTaxConfirmed || isPaid || actualTaxAmount > 0)
      ? actualTaxAmount
      : estimatedTaxAmount;
  TaxPaymentRecord copyWith({
    String? displayCode,
    ApprovalStatus? status,
    String? updatedBy,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    int? targetFiscalYear,
    TaxCategory? taxCategory,
    TaxPaymentType? paymentType,
    bool? isApplicable,
    String? targetPeriod,
    DateTime? dueDate,
    DateTime? fiscalClosingDate,
    double? estimatedTaxAmount,
    double? annualConfirmedTax,
    double? interimDeductedTax,
    double? actualTaxAmount,
    bool? isTaxConfirmed,
    bool? isPaid,
    DateTime? paidDate,
    bool clearPaidDate = false,
    String? memo,
  }) {
    return TaxPaymentRecord(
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
      targetFiscalYear: targetFiscalYear ?? this.targetFiscalYear,
      taxCategory: taxCategory ?? this.taxCategory,
      paymentType: paymentType ?? this.paymentType,
      isApplicable: isApplicable ?? this.isApplicable,
      targetPeriod: targetPeriod ?? this.targetPeriod,
      dueDate: dueDate ?? this.dueDate,
      fiscalClosingDate: fiscalClosingDate ?? this.fiscalClosingDate,
      estimatedTaxAmount: estimatedTaxAmount ?? this.estimatedTaxAmount,
      annualConfirmedTax: annualConfirmedTax ?? this.annualConfirmedTax,
      interimDeductedTax: interimDeductedTax ?? this.interimDeductedTax,
      actualTaxAmount: actualTaxAmount ?? this.actualTaxAmount,
      isTaxConfirmed: isTaxConfirmed ?? this.isTaxConfirmed,
      isPaid: isPaid ?? this.isPaid,
      paidDate: clearPaidDate ? null : (paidDate ?? this.paidDate),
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
    'targetFiscalYear': targetFiscalYear,
    'taxCategory': taxCategory.code,
    'paymentType': paymentType.code,
    'isApplicable': isApplicable,
    'targetPeriod': targetPeriod,
    'dueDate': dueDate.toIso8601String(),
    'fiscalClosingDate': fiscalClosingDate?.toIso8601String(),
    'estimatedTaxAmount': estimatedTaxAmount,
    'annualConfirmedTax': annualConfirmedTax,
    'interimDeductedTax': interimDeductedTax,
    'actualTaxAmount': actualTaxAmount,
    'isTaxConfirmed': isTaxConfirmed,
    'isPaid': isPaid,
    'paidDate': paidDate?.toIso8601String(),
    'memo': memo,
  };
  factory TaxPaymentRecord.fromJson(Map<String, dynamic> json) {
    return TaxPaymentRecord(
      id: json['id'] as String? ?? '',
      displayCode: json['displayCode'] as String? ?? 'TAX-0000-01',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      targetFiscalYear:
          (json['targetFiscalYear'] as num?)?.toInt() ?? DateTime.now().year,
      taxCategory: TaxCategory.fromCode(json['taxCategory'] as String?),
      paymentType: TaxPaymentType.fromCode(json['paymentType'] as String?),
      isApplicable: json['isApplicable'] as bool? ?? true,
      targetPeriod: json['targetPeriod'] as String? ?? '',
      dueDate:
          DateTime.tryParse(json['dueDate'] as String? ?? '') ?? DateTime.now(),
      fiscalClosingDate: DateTime.tryParse(
        json['fiscalClosingDate'] as String? ?? '',
      ),
      estimatedTaxAmount:
          (json['estimatedTaxAmount'] as num?)?.toDouble() ?? 0.0,
      annualConfirmedTax:
          (json['annualConfirmedTax'] as num?)?.toDouble() ?? 0.0,
      interimDeductedTax:
          (json['interimDeductedTax'] as num?)?.toDouble() ?? 0.0,
      actualTaxAmount: (json['actualTaxAmount'] as num?)?.toDouble() ?? 0.0,
      isTaxConfirmed: json['isTaxConfirmed'] as bool? ?? false,
      isPaid: json['isPaid'] as bool? ?? false,
      paidDate: DateTime.tryParse(json['paidDate'] as String? ?? ''),
      memo: json['memo'] as String?,
    );
  }
}
