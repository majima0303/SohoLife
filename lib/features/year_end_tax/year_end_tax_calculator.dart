import 'dart:math' as math;

import '../../core/services/notification_service.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/tax_rounding_helper.dart';
import 'year_end_tax_model.dart';

/// 📑 年度別税制パラメータテーブル (令和7年・8年税制改正対応)
class TaxRuleTableByYear {
  final String version;
  final int year;
  final double minEmploymentIncomeDeduction;
  final double baseBasicDeduction;
  final double spouseIncomeThreshold;
  final double specialRelativeIncomeMin;
  final double specialRelativeIncomeMax;

  const TaxRuleTableByYear({
    required this.version,
    required this.year,
    required this.minEmploymentIncomeDeduction,
    required this.baseBasicDeduction,
    required this.spouseIncomeThreshold,
    required this.specialRelativeIncomeMin,
    required this.specialRelativeIncomeMax,
  });

  static TaxRuleTableByYear forYear(int year) {
    if (year >= 2025) {
      // 令和7年(2025年)・令和8年(2026年)税制改正基準
      return TaxRuleTableByYear(
        version: '$year.1',
        year: year,
        minEmploymentIncomeDeduction: 650000.0,
        baseBasicDeduction: 580000.0,
        spouseIncomeThreshold: 580000.0,
        specialRelativeIncomeMin: 580000.0,
        specialRelativeIncomeMax: 1230000.0,
      );
    }
    // 令和6年(2024年)以前基準
    return TaxRuleTableByYear(
      version: '$year.1',
      year: year,
      minEmploymentIncomeDeduction: 550000.0,
      baseBasicDeduction: 480000.0,
      spouseIncomeThreshold: 480000.0,
      specialRelativeIncomeMin: 480000.0,
      specialRelativeIncomeMax: 480000.0,
    );
  }
}

/// 📑 年末調整 税額計算エンジン
class YearEndTaxCalculator {
  /// レコード全体を最新税制テーブルで再計算した新しいインスタンスを返す
  static YearEndTaxRecord calculate(YearEndTaxRecord record) {
    final year = int.tryParse(record.yearKey) ?? DateTime.now().year;
    final rule = TaxRuleTableByYear.forYear(year);

    // 1. 合算給与収入と給与所得控除後の給与等の金額
    final gross = record.combinedGrossIncome;
    final empDeduction = _calcEmploymentIncomeDeduction(gross, rule);
    var afterEmp = math.max(0.0, gross - empDeduction);

    // 所得金額調整控除（給与収入850万円超かつ23歳未満扶養親族または特別障害者該当）
    final hasUnder23OrSpecialDisabled =
        record.under16DependentsCount > 0 ||
        record.specificDependentsCount > 0 ||
        record.specialRelativeCount > 0 ||
        record.selfDisability == DisabilityCategory.special ||
        record.selfDisability == DisabilityCategory.cohabitingSpecial ||
        record.spouseDisability == DisabilityCategory.special ||
        record.spouseDisability == DisabilityCategory.cohabitingSpecial ||
        record.specialDisabledDependentsCount > 0 ||
        record.cohabitingSpecialDisabledDependentsCount > 0;
    if (gross > 8500000 && hasUnder23OrSpecialDisabled) {
      final adjustment = math.min(gross, 10000000.0) - 8500000.0;
      afterEmp = math.max(0.0, afterEmp - (adjustment * 0.10).ceilToDouble());
    }

    // 合計所得金額見積額
    final totalEstimatedIncome = afterEmp + record.otherIncomeEstimate;

    // 2. 社会保険料等控除合計（本社 + 前職 + 給与外 + iDeCo）
    final socialTotal =
        record.totalSocialInsurance +
        record.previousJobSocialInsurance +
        record.otherSocialInsurancePaid +
        record.idecoPaid;

    // 3. 生命保険料控除（新・旧区分合算・全体上限12万円）
    final lifeDeduction = _calcLifeInsuranceDeduction(
      newGeneral: record.generalLifeInsurancePaid,
      oldGeneral: record.oldGeneralLifeInsurancePaid,
      medicalCare: record.medicalCareInsurancePaid,
      newPension: record.pensionInsurancePaid,
      oldPension: record.oldPensionInsurancePaid,
    );

    // 4. 地震保険料控除（地震 + 旧長期損害・全体上限5万円）
    final earthquakeDeduction = _calcEarthquakeInsuranceDeduction(
      earthquake: record.earthquakeInsurancePaid,
      oldLongTerm: record.oldLongTermDamageInsurancePaid,
    );

    // 5. 基礎控除（令和7年〜8年改正：合計所得金額に応じた段階控除対応）
    final basicDeduction = _calcBasicDeduction(totalEstimatedIncome, rule);

    // 6. 配偶者控除 / 配偶者特別控除
    final spouseDeduction = _calcSpouseDeduction(
      hasSpouse: record.hasSpouse,
      spouseIncome: record.spouseEstimatedIncome,
      isElderly: record.isElderlySpouse,
      taxpayerIncome: totalEstimatedIncome,
      rule: rule,
    );

    // 7. 扶養控除・特定親族特別控除
    final dependentDeduction = _calcDependentDeduction(record, rule);

    // 8. 本人人的控除・障害者控除（本人・配偶者・扶養親族の障害者含む）
    final personalDeduction = _calcPersonalAndDisabilityDeduction(record);
    // 9. 課税給与所得金額（1,000円未満切捨）
    final totalDeductions =
        basicDeduction +
        socialTotal +
        lifeDeduction +
        earthquakeDeduction +
        spouseDeduction +
        dependentDeduction +
        personalDeduction;

    final taxableIncome = TaxRoundingHelper.floorToUnit(
      math.max(0.0, afterEmp - totalDeductions),
      1000,
    );

    // 10. 算出所得税額 − 住宅借入金等特別控除
    final rawIncomeTax = _calcIncomeTaxByBracket(taxableIncome);
    final appliedHousingCredit = math.min(
      rawIncomeTax,
      math.max(0.0, record.housingLoanDeductionLimit),
    );
    final afterHousingTax = math.max(0.0, rawIncomeTax - appliedHousingCredit);

    // 11. 年調年税額（復興特別所得税 102.1% 乗算・100円未満切捨）
    final annualTax = TaxRoundingHelper.floorToUnit(
      afterHousingTax * 1.021,
      100,
    );

    // 12. 源泉徴収過不足額 (+還付 / -徴収)
    final adjustment = record.combinedWithheldTax - annualTax;

    return record.copyWith(
      appliedTaxRuleVersion: rule.version,
      afterEmploymentIncomeDeduction: afterEmp,
      basicDeduction: basicDeduction,
      socialInsuranceTotalDeduction: socialTotal,
      lifeInsuranceDeduction: lifeDeduction,
      earthquakeInsuranceDeduction: earthquakeDeduction,
      spouseDeduction: spouseDeduction,
      dependentDeduction: dependentDeduction,
      personalAttributeDeduction: personalDeduction,
      housingLoanTaxCredit: appliedHousingCredit,
      taxableIncome: taxableIncome,
      calculatedAnnualTax: annualTax,
      adjustmentAmount: adjustment,
    );
  }

  static double _calcEmploymentIncomeDeduction(
    double gross,
    TaxRuleTableByYear rule,
  ) {
    if (gross <= 0) return 0.0;
    if (gross <= 1900000)
      return math.min(gross, rule.minEmploymentIncomeDeduction);
    if (gross <= 3600000) {
      return TaxRoundingHelper.floorToUnit(gross / 4000, 1) * 4000 * 0.30 +
          80000;
    }
    if (gross <= 6600000) {
      return TaxRoundingHelper.floorToUnit(gross / 4000, 1) * 4000 * 0.20 +
          440000;
    }
    if (gross <= 8500000) return gross * 0.10 + 1100000;
    return 1950000.0;
  }

  static double _calcBasicDeduction(
    double totalIncome,
    TaxRuleTableByYear rule,
  ) {
    // 2,500万円超は全年度共通で 0円
    if (totalIncome > 25000000) return 0.0;
    // 2,350万円超〜2,500万円以下は全年度共通の逓減テーブル
    if (totalIncome > 24500000) return 160000.0;
    if (totalIncome > 24000000) return 320000.0;
    if (totalIncome > 23500000) return 480000.0;

    // 2,350万円以下の年度別テーブル
    if (rule.year <= 2024) {
      return 480000.0;
    } else if (rule.year == 2025) {
      if (totalIncome <= 1320000) return 950000.0;
      if (totalIncome <= 3360000) return 880000.0;
      if (totalIncome <= 4890000) return 680000.0;
      if (totalIncome <= 6550000) return 630000.0;
      return 580000.0;
    } else if (rule.year == 2026 || rule.year == 2027) {
      if (totalIncome <= 4890000) return 1040000.0;
      if (totalIncome <= 6550000) return 670000.0;
      return 620000.0;
    } else {
      if (totalIncome <= 1320000) return 990000.0;
      return 620000.0;
    }
  }

  static double _calcLifeInsuranceDeduction({
    required double newGeneral,
    required double oldGeneral,
    required double medicalCare,
    required double newPension,
    required double oldPension,
  }) {
    double calcNew(double paid) {
      if (paid <= 0) return 0.0;
      if (paid <= 20000) return paid;
      if (paid <= 40000) return (paid * 0.5 + 10000).ceilToDouble();
      if (paid <= 80000) return (paid * 0.25 + 20000).ceilToDouble();
      return 40000.0;
    }

    double calcOld(double paid) {
      if (paid <= 0) return 0.0;
      if (paid <= 25000) return paid;
      if (paid <= 50000) return (paid * 0.5 + 12500).ceilToDouble();
      if (paid <= 100000) return (paid * 0.25 + 25000).ceilToDouble();
      return 50000.0;
    }

    double combineNewOld(double newPaid, double oldPaid) {
      final n = calcNew(newPaid);
      final o = calcOld(oldPaid);
      if (newPaid > 0 && oldPaid > 0) {
        return math.max(o, math.min(40000.0, n + o));
      }
      return n + o;
    }

    final genDed = combineNewOld(newGeneral, oldGeneral);
    final medDed = calcNew(medicalCare);
    final penDed = combineNewOld(newPension, oldPension);

    return math.min(120000.0, genDed + medDed + penDed);
  }

  static double _calcEarthquakeInsuranceDeduction({
    required double earthquake,
    required double oldLongTerm,
  }) {
    final eqDed = math.min(50000.0, math.max(0.0, earthquake));
    double oldDed = 0.0;
    if (oldLongTerm > 0) {
      oldDed = oldLongTerm <= 10000
          ? oldLongTerm
          : math.min(15000.0, (oldLongTerm * 0.5 + 5000).ceilToDouble());
    }
    return math.min(50000.0, eqDed + oldDed);
  }

  static double _calcSpouseDeduction({
    required bool hasSpouse,
    required double spouseIncome,
    required bool isElderly,
    required double taxpayerIncome,
    required TaxRuleTableByYear rule,
  }) {
    if (!hasSpouse || taxpayerIncome > 10000000) return 0.0;
    double baseAmount = 0.0;
    if (spouseIncome <= rule.spouseIncomeThreshold) {
      baseAmount = isElderly ? 480000.0 : 380000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 470000) {
      baseAmount = 380000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 520000) {
      baseAmount = 360000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 570000) {
      baseAmount = 310000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 620000) {
      baseAmount = 260000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 670000) {
      baseAmount = 210000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 720000) {
      baseAmount = 160000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 770000) {
      baseAmount = 110000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 820000) {
      baseAmount = 60000.0;
    } else if (spouseIncome <= rule.spouseIncomeThreshold + 850000) {
      baseAmount = 30000.0;
    }
    if (baseAmount <= 0) return 0.0;
    if (taxpayerIncome <= 9000000) return baseAmount;
    if (taxpayerIncome <= 9500000) return (baseAmount * 2 / 3).ceilToDouble();
    return (baseAmount * 1 / 3).ceilToDouble();
  }

  static double _calcDependentDeduction(
    YearEndTaxRecord record,
    TaxRuleTableByYear rule,
  ) {
    double total = 0.0;
    total += record.generalDependentsCount * 380000.0;
    total += record.specificDependentsCount * 630000.0;
    total += record.cohabitingElderlyDependentsCount * 580000.0;
    total += record.otherElderlyDependentsCount * 480000.0;

    // 特定親族特別控除（令和7年〜：19〜22歳で合計所得が58万超〜123万円以下）
    if (record.specialRelativeCount > 0 && rule.year >= 2025) {
      final avgIncome =
          record.specialRelativeTotalIncome / record.specialRelativeCount;
      double perPerson = 0.0;
      if (avgIncome <= 850000) {
        perPerson = 630000.0;
      } else if (avgIncome <= 900000) {
        perPerson = 610000.0;
      } else if (avgIncome <= 950000) {
        perPerson = 510000.0;
      } else if (avgIncome <= 1000000) {
        perPerson = 410000.0;
      } else if (avgIncome <= 1050000) {
        perPerson = 310000.0;
      } else if (avgIncome <= 1100000) {
        perPerson = 210000.0;
      } else if (avgIncome <= 1150000) {
        perPerson = 110000.0;
      } else if (avgIncome <= 1200000) {
        perPerson = 60000.0;
      } else if (avgIncome <= 1230000) {
        perPerson = 30000.0;
      }
      total += perPerson * record.specialRelativeCount;
    }
    return total;
  }

  static double _calcPersonalAndDisabilityDeduction(YearEndTaxRecord record) {
    double total = record.selfDisability.deductionAmount;
    if (record.hasSpouse) total += record.spouseDisability.deductionAmount;
    total += record.generalDisabledDependentsCount * 270000.0;
    total += record.specialDisabledDependentsCount * 400000.0;
    total += record.cohabitingSpecialDisabledDependentsCount * 750000.0;
    if (record.isSingleParent) {
      total += 350000.0;
    } else if (record.isWidow) {
      total += 270000.0;
    }
    if (record.isWorkingStudent) total += 270000.0;
    return total;
  }

  static double _calcIncomeTaxByBracket(double taxable) {
    if (taxable <= 0) return 0.0;
    if (taxable <= 1949000) return taxable * 0.05;
    if (taxable <= 3299000) return taxable * 0.10 - 97500;
    if (taxable <= 6949000) return taxable * 0.20 - 427500;
    if (taxable <= 8999000) return taxable * 0.23 - 636000;
    if (taxable <= 17999000) return taxable * 0.33 - 1536000;
    if (taxable <= 39999000) return taxable * 0.40 - 2796000;
    return taxable * 0.45 - 4796000;
  }
}

/// 📑 年末調整 OSローカル通知ハンドラ (Notification ID: 4001 / 4002)
class YearEndTaxNotificationHandler {
  static const int reminderNotificationId = 4001;
  static const int approvalRequestNotificationId = 4002;

  static Future<void> syncNotifications({
    required NotificationService notificationService,
    required YearEndTaxRecord record,
    required DateTime decemberPayDate,
    int remindDaysBefore = 7,
  }) async {
    final cutoffDate = BusinessDayHelper.subtractBusinessDays(
      decemberPayDate,
      5,
    );
    if (record.isCompleted) {
      await notificationService.cancelNotification(reminderNotificationId);
      await notificationService.cancelNotification(
        approvalRequestNotificationId,
      );
      return;
    }

    if (record.workflowStatus == YearEndTaxStatus.pendingApproval) {
      await notificationService.cancelNotification(reminderNotificationId);
      await notificationService.scheduleNotification(
        id: approvalRequestNotificationId,
        title: '【年末調整：承認待ち】',
        body: '年末調整の控除入力が完了しました。添付された控除証明書を確認し、承認・給与反映を実行してください。',
        scheduledDate: DateTime.now().add(const Duration(seconds: 5)),
      );
    } else {
      await notificationService.cancelNotification(
        approvalRequestNotificationId,
      );
      final targetDay = BusinessDayHelper.subtractBusinessDays(
        cutoffDate,
        remindDaysBefore,
      );
      final scheduledAt = DateTime(
        targetDay.year,
        targetDay.month,
        targetDay.day,
        8,
        0,
      );
      await notificationService.scheduleNotification(
        id: reminderNotificationId,
        title: '【年末調整のお知らせ】',
        body: '控除証明書を準備し、年末調整の入力・提出を行ってください（12月給与へ反映するには支払日の5営業日前が最終締め切りです）。',
        scheduledDate: scheduledAt,
      );
    }
  }
}
