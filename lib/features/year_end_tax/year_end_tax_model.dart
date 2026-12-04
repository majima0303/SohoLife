import '../../core/models/base_record.dart';
import '../../core/utils/record_helper.dart';

/// 📑 年末調整ワークフローステータス
enum YearEndTaxStatus {
  draft('draft', '入力中'),
  pendingApproval('pendingApproval', '入力完了・承認待ち'),
  rejected('rejected', '差し戻し'),
  completed('completed', '完了');

  const YearEndTaxStatus(this.code, this.label);
  final String code;
  final String label;

  static YearEndTaxStatus fromCode(String? code) {
    return YearEndTaxStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => YearEndTaxStatus.draft,
    );
  }
}

/// 📑 年末調整還流先区分
enum TaxAdjustmentTargetMonth {
  decemberPayroll('decemberPayroll', '12月給与の源泉徴収還付へ反映'),
  nextJanuaryPayroll('nextJanuaryPayroll', '翌年1月給与の源泉徴収還付へ反映（締切後・再年調）');

  const TaxAdjustmentTargetMonth(this.code, this.label);
  final String code;
  final String label;

  static TaxAdjustmentTargetMonth fromCode(String? code) {
    return TaxAdjustmentTargetMonth.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxAdjustmentTargetMonth.decemberPayroll,
    );
  }
}

/// 📑 障害者控除区分（本人・配偶者・扶養親族共通）
enum DisabilityCategory {
  none('none', '該当なし', 0.0),
  general('general', '一般障害者', 270000.0),
  special('special', '特別障害者', 400000.0),
  cohabitingSpecial('cohabitingSpecial', '同居特別障害者', 750000.0);

  const DisabilityCategory(this.code, this.label, this.deductionAmount);
  final String code;
  final String label;
  final double deductionAmount;

  static DisabilityCategory fromCode(String? code) {
    return DisabilityCategory.values.firstWhere(
      (e) => e.code == code,
      orElse: () => DisabilityCategory.none,
    );
  }
}

/// 📑 住宅借入金等特別控除区分
enum HousingLoanCategory {
  general('general', '一般住宅（住）'),
  certified('certified', '認定長期優良・低炭素住宅（認）'),
  zehOrEnergySaving('zehOrEnergySaving', 'ZEH水準・省エネ基準適合住宅'),
  renovation('renovation', '特定増改築等（増）');

  const HousingLoanCategory(this.code, this.label);
  final String code;
  final String label;

  static HousingLoanCategory fromCode(String? code) {
    return HousingLoanCategory.values.firstWhere(
      (e) => e.code == code,
      orElse: () => HousingLoanCategory.general,
    );
  }
}

/// 📑 年末調整明細モデル (YearEndTaxRecord - BaseRecord V3 準拠・源泉徴収簿全項目対応)
class YearEndTaxRecord implements BaseRecord {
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

  final String employeeName;
  final String yearKey;
  final YearEndTaxStatus workflowStatus;
  final String? rejectionReason;

  // 給与実績集計（本社分 + 前職分）
  final double totalGrossIncome;
  final double totalSocialInsurance;
  final double totalWithheldTax;
  final double previousJobGrossIncome;
  final double previousJobSocialInsurance;
  final double previousJobWithheldTax;
  final String? previousJobPayerName;
  final DateTime? previousJobRetirementDate;

  // ① 本人属性（人的控除）・配偶者・扶養親族・特定親族区分
  final double otherIncomeEstimate;
  final DisabilityCategory selfDisability;
  final bool isSingleParent;
  final bool isWidow;
  final bool isWorkingStudent;

  final bool hasSpouse;
  final double spouseEstimatedIncome;
  final bool isElderlySpouse;
  final DisabilityCategory spouseDisability;

  final int generalDependentsCount;
  final int specificDependentsCount;
  final int cohabitingElderlyDependentsCount;
  final int otherElderlyDependentsCount;
  final int under16DependentsCount;
  final int specialRelativeCount;
  final double specialRelativeTotalIncome;
  final int generalDisabledDependentsCount;
  final int specialDisabledDependentsCount;
  final int cohabitingSpecialDisabledDependentsCount;

  // ② 控除証明書画像/PDF ID & 証明書ベースの支払金額入力フィールド
  final List<String> certificateImageIds;
  final double otherSocialInsurancePaid;
  final double idecoPaid;
  final double generalLifeInsurancePaid;
  final double oldGeneralLifeInsurancePaid;
  final double medicalCareInsurancePaid;
  final double pensionInsurancePaid;
  final double oldPensionInsurancePaid;
  final double earthquakeInsurancePaid;
  final double oldLongTermDamageInsurancePaid;
  final HousingLoanCategory housingLoanCategory;
  final DateTime? housingLoanMoveInDate;
  final double housingLoanYearEndBalance;
  final double housingLoanDeductionLimit;

  // ③ 税制パラメータテーブル＆計算式により自動確定された各種控除額
  final String appliedTaxRuleVersion;
  final double afterEmploymentIncomeDeduction;
  final double basicDeduction;
  final double socialInsuranceTotalDeduction;
  final double lifeInsuranceDeduction;
  final double earthquakeInsuranceDeduction;
  final double spouseDeduction;
  final double dependentDeduction;
  final double personalAttributeDeduction;
  final double housingLoanTaxCredit;

  // ④ 算出税額・承認完了・給与源泉徴収還付への反映
  final double taxableIncome;
  final double calculatedAnnualTax;
  final double adjustmentAmount;
  final double alreadyReflectedAmount;
  final TaxAdjustmentTargetMonth targetMonth;
  final String? approvedByUserId;
  final DateTime? approvedAt;
  final String? memo;
  YearEndTaxRecord({
    String? id,
    String? displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.draft,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    this.employeeName = '',
    required this.yearKey,
    this.workflowStatus = YearEndTaxStatus.draft,
    this.rejectionReason,
    this.totalGrossIncome = 0.0,
    this.totalSocialInsurance = 0.0,
    this.totalWithheldTax = 0.0,
    this.previousJobGrossIncome = 0.0,
    this.previousJobSocialInsurance = 0.0,
    this.previousJobWithheldTax = 0.0,
    this.previousJobPayerName,
    this.previousJobRetirementDate,
    this.otherIncomeEstimate = 0.0,
    this.selfDisability = DisabilityCategory.none,
    this.isSingleParent = false,
    this.isWidow = false,
    this.isWorkingStudent = false,
    this.hasSpouse = false,
    this.spouseEstimatedIncome = 0.0,
    this.isElderlySpouse = false,
    this.spouseDisability = DisabilityCategory.none,
    this.generalDependentsCount = 0,
    this.specificDependentsCount = 0,
    this.cohabitingElderlyDependentsCount = 0,
    this.otherElderlyDependentsCount = 0,
    this.under16DependentsCount = 0,
    this.specialRelativeCount = 0,
    this.specialRelativeTotalIncome = 0.0,
    this.generalDisabledDependentsCount = 0,
    this.specialDisabledDependentsCount = 0,
    this.cohabitingSpecialDisabledDependentsCount = 0,
    List<String>? certificateImageIds,
    this.otherSocialInsurancePaid = 0.0,
    this.idecoPaid = 0.0,
    this.generalLifeInsurancePaid = 0.0,
    this.oldGeneralLifeInsurancePaid = 0.0,
    this.medicalCareInsurancePaid = 0.0,
    this.pensionInsurancePaid = 0.0,
    this.oldPensionInsurancePaid = 0.0,
    this.earthquakeInsurancePaid = 0.0,
    this.oldLongTermDamageInsurancePaid = 0.0,
    this.housingLoanCategory = HousingLoanCategory.general,
    this.housingLoanMoveInDate,
    this.housingLoanYearEndBalance = 0.0,
    this.housingLoanDeductionLimit = 0.0,
    this.appliedTaxRuleVersion = '2026.1',
    this.afterEmploymentIncomeDeduction = 0.0,
    this.basicDeduction = 0.0,
    this.socialInsuranceTotalDeduction = 0.0,
    this.lifeInsuranceDeduction = 0.0,
    this.earthquakeInsuranceDeduction = 0.0,
    this.spouseDeduction = 0.0,
    this.dependentDeduction = 0.0,
    this.personalAttributeDeduction = 0.0,
    this.housingLoanTaxCredit = 0.0,
    this.taxableIncome = 0.0,
    this.calculatedAnnualTax = 0.0,
    this.adjustmentAmount = 0.0,
    this.alreadyReflectedAmount = 0.0,
    this.targetMonth = TaxAdjustmentTargetMonth.decemberPayroll,
    this.approvedByUserId,
    this.approvedAt,
    this.memo,
  }) : id = id ?? RecordHelper.generateRecordId('YET'),
       displayCode =
           displayCode ??
           RecordHelper.generateYearlyDisplayCode(
             prefix: 'YET-',
             year: int.tryParse(yearKey) ?? DateTime.now().year,
           ),

       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       certificateImageIds = certificateImageIds ?? [];

  double get combinedGrossIncome => totalGrossIncome + previousJobGrossIncome;
  double get combinedWithheldTax => totalWithheldTax + previousJobWithheldTax;

  double get totalIncomeDeductions =>
      basicDeduction +
      socialInsuranceTotalDeduction +
      lifeInsuranceDeduction +
      earthquakeInsuranceDeduction +
      spouseDeduction +
      dependentDeduction +
      personalAttributeDeduction;

  bool get isCompleted => workflowStatus == YearEndTaxStatus.completed;
  double get pendingReflectionDelta =>
      adjustmentAmount - alreadyReflectedAmount;

  int get calculatedTaxDependentsCount {
    int count = 0;
    if (hasSpouse && spouseEstimatedIncome <= 580000) {
      count += 1;
      if (spouseDisability != DisabilityCategory.none) count += 1;
    }
    count +=
        generalDependentsCount +
        specificDependentsCount +
        cohabitingElderlyDependentsCount +
        otherElderlyDependentsCount +
        specialRelativeCount +
        generalDisabledDependentsCount +
        specialDisabledDependentsCount +
        cohabitingSpecialDisabledDependentsCount;
    if (selfDisability != DisabilityCategory.none) count += 1;
    if (isSingleParent || isWidow || isWorkingStudent) count += 1;
    return count;
  }

  YearEndTaxRecord copyWith({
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
    String? employeeName,
    String? yearKey,
    YearEndTaxStatus? workflowStatus,
    String? rejectionReason,
    bool clearRejectionReason = false,
    double? totalGrossIncome,
    double? totalSocialInsurance,
    double? totalWithheldTax,
    double? previousJobGrossIncome,
    double? previousJobSocialInsurance,
    double? previousJobWithheldTax,
    String? previousJobPayerName,
    DateTime? previousJobRetirementDate,
    bool clearPreviousJobRetirementDate = false,
    double? otherIncomeEstimate,
    DisabilityCategory? selfDisability,
    bool? isSingleParent,
    bool? isWidow,
    bool? isWorkingStudent,
    bool? hasSpouse,
    double? spouseEstimatedIncome,
    bool? isElderlySpouse,
    DisabilityCategory? spouseDisability,
    int? generalDependentsCount,
    int? specificDependentsCount,
    int? cohabitingElderlyDependentsCount,
    int? otherElderlyDependentsCount,
    int? under16DependentsCount,
    int? specialRelativeCount,
    double? specialRelativeTotalIncome,
    int? generalDisabledDependentsCount,
    int? specialDisabledDependentsCount,
    int? cohabitingSpecialDisabledDependentsCount,
    List<String>? certificateImageIds,
    double? otherSocialInsurancePaid,
    double? idecoPaid,
    double? generalLifeInsurancePaid,
    double? oldGeneralLifeInsurancePaid,
    double? medicalCareInsurancePaid,
    double? pensionInsurancePaid,
    double? oldPensionInsurancePaid,
    double? earthquakeInsurancePaid,
    double? oldLongTermDamageInsurancePaid,
    HousingLoanCategory? housingLoanCategory,
    DateTime? housingLoanMoveInDate,
    bool clearHousingLoanMoveInDate = false,
    double? housingLoanYearEndBalance,
    double? housingLoanDeductionLimit,
    String? appliedTaxRuleVersion,
    double? afterEmploymentIncomeDeduction,
    double? basicDeduction,
    double? socialInsuranceTotalDeduction,
    double? lifeInsuranceDeduction,
    double? earthquakeInsuranceDeduction,
    double? spouseDeduction,
    double? dependentDeduction,
    double? personalAttributeDeduction,
    double? housingLoanTaxCredit,
    double? taxableIncome,
    double? calculatedAnnualTax,
    double? adjustmentAmount,
    double? alreadyReflectedAmount,
    TaxAdjustmentTargetMonth? targetMonth,
    String? approvedByUserId,
    bool clearApprovedBy = false,
    DateTime? approvedAt,
    bool clearApprovedAt = false,
    String? memo,
  }) {
    return YearEndTaxRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      isDeleted: isDeleted ?? this.isDeleted,
      employeeName: employeeName ?? this.employeeName,
      yearKey: yearKey ?? this.yearKey,
      workflowStatus: workflowStatus ?? this.workflowStatus,
      rejectionReason: clearRejectionReason
          ? null
          : (rejectionReason ?? this.rejectionReason),
      totalGrossIncome: totalGrossIncome ?? this.totalGrossIncome,
      totalSocialInsurance: totalSocialInsurance ?? this.totalSocialInsurance,
      totalWithheldTax: totalWithheldTax ?? this.totalWithheldTax,
      previousJobGrossIncome:
          previousJobGrossIncome ?? this.previousJobGrossIncome,
      previousJobSocialInsurance:
          previousJobSocialInsurance ?? this.previousJobSocialInsurance,
      previousJobWithheldTax:
          previousJobWithheldTax ?? this.previousJobWithheldTax,
      previousJobPayerName: previousJobPayerName ?? this.previousJobPayerName,
      previousJobRetirementDate: clearPreviousJobRetirementDate
          ? null
          : (previousJobRetirementDate ?? this.previousJobRetirementDate),
      otherIncomeEstimate: otherIncomeEstimate ?? this.otherIncomeEstimate,
      selfDisability: selfDisability ?? this.selfDisability,
      isSingleParent: isSingleParent ?? this.isSingleParent,
      isWidow: isWidow ?? this.isWidow,
      isWorkingStudent: isWorkingStudent ?? this.isWorkingStudent,
      hasSpouse: hasSpouse ?? this.hasSpouse,
      spouseEstimatedIncome:
          spouseEstimatedIncome ?? this.spouseEstimatedIncome,
      isElderlySpouse: isElderlySpouse ?? this.isElderlySpouse,
      spouseDisability: spouseDisability ?? this.spouseDisability,
      generalDependentsCount:
          generalDependentsCount ?? this.generalDependentsCount,
      specificDependentsCount:
          specificDependentsCount ?? this.specificDependentsCount,
      cohabitingElderlyDependentsCount:
          cohabitingElderlyDependentsCount ??
          this.cohabitingElderlyDependentsCount,
      otherElderlyDependentsCount:
          otherElderlyDependentsCount ?? this.otherElderlyDependentsCount,
      under16DependentsCount:
          under16DependentsCount ?? this.under16DependentsCount,
      specialRelativeCount: specialRelativeCount ?? this.specialRelativeCount,
      specialRelativeTotalIncome:
          specialRelativeTotalIncome ?? this.specialRelativeTotalIncome,
      generalDisabledDependentsCount:
          generalDisabledDependentsCount ?? this.generalDisabledDependentsCount,
      specialDisabledDependentsCount:
          specialDisabledDependentsCount ?? this.specialDisabledDependentsCount,
      cohabitingSpecialDisabledDependentsCount:
          cohabitingSpecialDisabledDependentsCount ??
          this.cohabitingSpecialDisabledDependentsCount,
      certificateImageIds:
          certificateImageIds ?? List<String>.from(this.certificateImageIds),
      otherSocialInsurancePaid:
          otherSocialInsurancePaid ?? this.otherSocialInsurancePaid,
      idecoPaid: idecoPaid ?? this.idecoPaid,
      generalLifeInsurancePaid:
          generalLifeInsurancePaid ?? this.generalLifeInsurancePaid,
      oldGeneralLifeInsurancePaid:
          oldGeneralLifeInsurancePaid ?? this.oldGeneralLifeInsurancePaid,
      medicalCareInsurancePaid:
          medicalCareInsurancePaid ?? this.medicalCareInsurancePaid,
      pensionInsurancePaid: pensionInsurancePaid ?? this.pensionInsurancePaid,
      oldPensionInsurancePaid:
          oldPensionInsurancePaid ?? this.oldPensionInsurancePaid,
      earthquakeInsurancePaid:
          earthquakeInsurancePaid ?? this.earthquakeInsurancePaid,
      oldLongTermDamageInsurancePaid:
          oldLongTermDamageInsurancePaid ?? this.oldLongTermDamageInsurancePaid,
      housingLoanCategory: housingLoanCategory ?? this.housingLoanCategory,
      housingLoanMoveInDate: clearHousingLoanMoveInDate
          ? null
          : (housingLoanMoveInDate ?? this.housingLoanMoveInDate),
      housingLoanYearEndBalance:
          housingLoanYearEndBalance ?? this.housingLoanYearEndBalance,
      housingLoanDeductionLimit:
          housingLoanDeductionLimit ?? this.housingLoanDeductionLimit,
      appliedTaxRuleVersion:
          appliedTaxRuleVersion ?? this.appliedTaxRuleVersion,
      afterEmploymentIncomeDeduction:
          afterEmploymentIncomeDeduction ?? this.afterEmploymentIncomeDeduction,
      basicDeduction: basicDeduction ?? this.basicDeduction,
      socialInsuranceTotalDeduction:
          socialInsuranceTotalDeduction ?? this.socialInsuranceTotalDeduction,
      lifeInsuranceDeduction:
          lifeInsuranceDeduction ?? this.lifeInsuranceDeduction,
      earthquakeInsuranceDeduction:
          earthquakeInsuranceDeduction ?? this.earthquakeInsuranceDeduction,
      spouseDeduction: spouseDeduction ?? this.spouseDeduction,
      dependentDeduction: dependentDeduction ?? this.dependentDeduction,
      personalAttributeDeduction:
          personalAttributeDeduction ?? this.personalAttributeDeduction,
      housingLoanTaxCredit: housingLoanTaxCredit ?? this.housingLoanTaxCredit,
      taxableIncome: taxableIncome ?? this.taxableIncome,
      calculatedAnnualTax: calculatedAnnualTax ?? this.calculatedAnnualTax,
      adjustmentAmount: adjustmentAmount ?? this.adjustmentAmount,
      alreadyReflectedAmount:
          alreadyReflectedAmount ?? this.alreadyReflectedAmount,
      targetMonth: targetMonth ?? this.targetMonth,
      approvedByUserId: clearApprovedBy
          ? null
          : (approvedByUserId ?? this.approvedByUserId),
      approvedAt: clearApprovedAt ? null : (approvedAt ?? this.approvedAt),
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
      'yearKey': yearKey,
      'workflowStatus': workflowStatus.code,
      'rejectionReason': rejectionReason,
      'totalGrossIncome': totalGrossIncome,
      'totalSocialInsurance': totalSocialInsurance,
      'totalWithheldTax': totalWithheldTax,
      'previousJobGrossIncome': previousJobGrossIncome,
      'previousJobSocialInsurance': previousJobSocialInsurance,
      'previousJobWithheldTax': previousJobWithheldTax,
      'previousJobPayerName': previousJobPayerName,
      'previousJobRetirementDate': previousJobRetirementDate?.toIso8601String(),
      'otherIncomeEstimate': otherIncomeEstimate,
      'selfDisability': selfDisability.code,
      'isSingleParent': isSingleParent,
      'isWidow': isWidow,
      'isWorkingStudent': isWorkingStudent,
      'hasSpouse': hasSpouse,
      'spouseEstimatedIncome': spouseEstimatedIncome,
      'isElderlySpouse': isElderlySpouse,
      'spouseDisability': spouseDisability.code,
      'generalDependentsCount': generalDependentsCount,
      'specificDependentsCount': specificDependentsCount,
      'cohabitingElderlyDependentsCount': cohabitingElderlyDependentsCount,
      'otherElderlyDependentsCount': otherElderlyDependentsCount,
      'under16DependentsCount': under16DependentsCount,
      'specialRelativeCount': specialRelativeCount,
      'specialRelativeTotalIncome': specialRelativeTotalIncome,
      'generalDisabledDependentsCount': generalDisabledDependentsCount,
      'specialDisabledDependentsCount': specialDisabledDependentsCount,
      'cohabitingSpecialDisabledDependentsCount':
          cohabitingSpecialDisabledDependentsCount,
      'certificateImageIds': certificateImageIds,
      'otherSocialInsurancePaid': otherSocialInsurancePaid,
      'idecoPaid': idecoPaid,
      'generalLifeInsurancePaid': generalLifeInsurancePaid,
      'oldGeneralLifeInsurancePaid': oldGeneralLifeInsurancePaid,
      'medicalCareInsurancePaid': medicalCareInsurancePaid,
      'pensionInsurancePaid': pensionInsurancePaid,
      'oldPensionInsurancePaid': oldPensionInsurancePaid,
      'earthquakeInsurancePaid': earthquakeInsurancePaid,
      'oldLongTermDamageInsurancePaid': oldLongTermDamageInsurancePaid,
      'housingLoanCategory': housingLoanCategory.code,
      'housingLoanMoveInDate': housingLoanMoveInDate?.toIso8601String(),
      'housingLoanYearEndBalance': housingLoanYearEndBalance,
      'housingLoanDeductionLimit': housingLoanDeductionLimit,
      'appliedTaxRuleVersion': appliedTaxRuleVersion,
      'afterEmploymentIncomeDeduction': afterEmploymentIncomeDeduction,
      'basicDeduction': basicDeduction,
      'socialInsuranceTotalDeduction': socialInsuranceTotalDeduction,
      'lifeInsuranceDeduction': lifeInsuranceDeduction,
      'earthquakeInsuranceDeduction': earthquakeInsuranceDeduction,
      'spouseDeduction': spouseDeduction,
      'dependentDeduction': dependentDeduction,
      'personalAttributeDeduction': personalAttributeDeduction,
      'housingLoanTaxCredit': housingLoanTaxCredit,
      'taxableIncome': taxableIncome,
      'calculatedAnnualTax': calculatedAnnualTax,
      'adjustmentAmount': adjustmentAmount,
      'alreadyReflectedAmount': alreadyReflectedAmount,
      'targetMonth': targetMonth.code,
      'approvedByUserId': approvedByUserId,
      'approvedAt': approvedAt?.toIso8601String(),
      'memo': memo,
    };
  }

  factory YearEndTaxRecord.fromJson(Map<String, dynamic> json) {
    return YearEndTaxRecord(
      id: json['id'] as String?,
      displayCode: json['displayCode'] as String?,
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      employeeName: json['employeeName'] as String? ?? '',
      yearKey: json['yearKey'] as String? ?? DateTime.now().year.toString(),
      workflowStatus: YearEndTaxStatus.fromCode(
        json['workflowStatus'] as String?,
      ),
      rejectionReason: json['rejectionReason'] as String?,
      totalGrossIncome: (json['totalGrossIncome'] as num?)?.toDouble() ?? 0.0,
      totalSocialInsurance:
          (json['totalSocialInsurance'] as num?)?.toDouble() ?? 0.0,
      totalWithheldTax: (json['totalWithheldTax'] as num?)?.toDouble() ?? 0.0,
      previousJobGrossIncome:
          (json['previousJobGrossIncome'] as num?)?.toDouble() ?? 0.0,
      previousJobSocialInsurance:
          (json['previousJobSocialInsurance'] as num?)?.toDouble() ?? 0.0,
      previousJobWithheldTax:
          (json['previousJobWithheldTax'] as num?)?.toDouble() ?? 0.0,
      previousJobPayerName: json['previousJobPayerName'] as String?,
      previousJobRetirementDate: json['previousJobRetirementDate'] != null
          ? DateTime.tryParse(json['previousJobRetirementDate'] as String)
          : null,
      otherIncomeEstimate:
          (json['otherIncomeEstimate'] as num?)?.toDouble() ?? 0.0,
      selfDisability: DisabilityCategory.fromCode(
        json['selfDisability'] as String?,
      ),
      isSingleParent: json['isSingleParent'] as bool? ?? false,
      isWidow: json['isWidow'] as bool? ?? false,
      isWorkingStudent: json['isWorkingStudent'] as bool? ?? false,
      hasSpouse: json['hasSpouse'] as bool? ?? false,
      spouseEstimatedIncome:
          (json['spouseEstimatedIncome'] as num?)?.toDouble() ?? 0.0,
      isElderlySpouse: json['isElderlySpouse'] as bool? ?? false,
      spouseDisability: DisabilityCategory.fromCode(
        json['spouseDisability'] as String?,
      ),
      generalDependentsCount:
          (json['generalDependentsCount'] as num?)?.toInt() ?? 0,
      specificDependentsCount:
          (json['specificDependentsCount'] as num?)?.toInt() ?? 0,
      cohabitingElderlyDependentsCount:
          (json['cohabitingElderlyDependentsCount'] as num?)?.toInt() ?? 0,
      otherElderlyDependentsCount:
          (json['otherElderlyDependentsCount'] as num?)?.toInt() ?? 0,
      under16DependentsCount:
          (json['under16DependentsCount'] as num?)?.toInt() ?? 0,
      specialRelativeCount:
          (json['specialRelativeCount'] as num?)?.toInt() ?? 0,
      specialRelativeTotalIncome:
          (json['specialRelativeTotalIncome'] as num?)?.toDouble() ?? 0.0,
      generalDisabledDependentsCount:
          (json['generalDisabledDependentsCount'] as num?)?.toInt() ?? 0,
      specialDisabledDependentsCount:
          (json['specialDisabledDependentsCount'] as num?)?.toInt() ?? 0,
      cohabitingSpecialDisabledDependentsCount:
          (json['cohabitingSpecialDisabledDependentsCount'] as num?)?.toInt() ??
          0,
      certificateImageIds:
          (json['certificateImageIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      otherSocialInsurancePaid:
          (json['otherSocialInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      idecoPaid: (json['idecoPaid'] as num?)?.toDouble() ?? 0.0,
      generalLifeInsurancePaid:
          (json['generalLifeInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      oldGeneralLifeInsurancePaid:
          (json['oldGeneralLifeInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      medicalCareInsurancePaid:
          (json['medicalCareInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      pensionInsurancePaid:
          (json['pensionInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      oldPensionInsurancePaid:
          (json['oldPensionInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      earthquakeInsurancePaid:
          (json['earthquakeInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      oldLongTermDamageInsurancePaid:
          (json['oldLongTermDamageInsurancePaid'] as num?)?.toDouble() ?? 0.0,
      housingLoanCategory: HousingLoanCategory.fromCode(
        json['housingLoanCategory'] as String?,
      ),
      housingLoanMoveInDate: json['housingLoanMoveInDate'] != null
          ? DateTime.tryParse(json['housingLoanMoveInDate'] as String)
          : null,
      housingLoanYearEndBalance:
          (json['housingLoanYearEndBalance'] as num?)?.toDouble() ?? 0.0,
      housingLoanDeductionLimit:
          (json['housingLoanDeductionLimit'] as num?)?.toDouble() ?? 0.0,
      appliedTaxRuleVersion:
          json['appliedTaxRuleVersion'] as String? ?? '2026.1',
      afterEmploymentIncomeDeduction:
          (json['afterEmploymentIncomeDeduction'] as num?)?.toDouble() ?? 0.0,
      basicDeduction: (json['basicDeduction'] as num?)?.toDouble() ?? 0.0,
      socialInsuranceTotalDeduction:
          (json['socialInsuranceTotalDeduction'] as num?)?.toDouble() ?? 0.0,
      lifeInsuranceDeduction:
          (json['lifeInsuranceDeduction'] as num?)?.toDouble() ?? 0.0,
      earthquakeInsuranceDeduction:
          (json['earthquakeInsuranceDeduction'] as num?)?.toDouble() ?? 0.0,
      spouseDeduction: (json['spouseDeduction'] as num?)?.toDouble() ?? 0.0,
      dependentDeduction:
          (json['dependentDeduction'] as num?)?.toDouble() ?? 0.0,
      personalAttributeDeduction:
          (json['personalAttributeDeduction'] as num?)?.toDouble() ?? 0.0,
      housingLoanTaxCredit:
          (json['housingLoanTaxCredit'] as num?)?.toDouble() ?? 0.0,
      taxableIncome: (json['taxableIncome'] as num?)?.toDouble() ?? 0.0,
      calculatedAnnualTax:
          (json['calculatedAnnualTax'] as num?)?.toDouble() ?? 0.0,
      adjustmentAmount: (json['adjustmentAmount'] as num?)?.toDouble() ?? 0.0,
      alreadyReflectedAmount:
          (json['alreadyReflectedAmount'] as num?)?.toDouble() ?? 0.0,
      targetMonth: TaxAdjustmentTargetMonth.fromCode(
        json['targetMonth'] as String?,
      ),
      approvedByUserId: json['approvedByUserId'] as String?,
      approvedAt: json['approvedAt'] != null
          ? DateTime.tryParse(json['approvedAt'] as String)
          : null,
      memo: json['memo'] as String?,
    );
  }
}
