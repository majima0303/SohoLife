import '../../core/utils/business_day_helper.dart';
import '../../core/utils/tax_rounding_helper.dart';
import 'payroll_model.dart';

/// 📊 年度別・源泉所得税「電算機計算の特例」税制パラメータ定義
///
/// 税制改正時は計算アルゴリズムを書き換えず、[_rulesByYear] に該当年度の行を追加するだけで対応可能。
class PayrollTaxRule {
  final double salaryDeductionMin; // 給与所得控除の最低保障額 (月額換算)
  final double basicDeductionMonthly; // 基礎控除相当額 (月額換算)
  final double dependentDeductionUnit; // 扶養親族等1人あたりの控除額 (月額 31,667円)
  final List<({double maxTaxable, double rate, double deduction})> brackets;

  const PayrollTaxRule({
    required this.salaryDeductionMin,
    required this.basicDeductionMonthly,
    required this.dependentDeductionUnit,
    required this.brackets,
  });
}

/// 📊 賞与に対する源泉徴収税額の算出率表（国税庁 甲欄・復興特別所得税 2.1% 込み）
class BonusTaxRateTable {
  final int dependentsCount;

  /// (前月の社会保険料等控除後の給与金額の上限[未満], 税率)
  final List<({double maxPrevNetSalary, double rate})> tiers;

  const BonusTaxRateTable({required this.dependentsCount, required this.tiers});
}

/// 🧮 給与・賞与計算エンジン (`PayrollCalculator`)
///
/// - 対象年月 (monthKey) と支払日ルールから支給予定日を自動確定 (`BusinessDayHelper` 連携)
/// - 国税庁「月額表の甲欄を適用する給与等に対する税額の電算機計算の特例」に基づく月次源泉所得税自動算出
/// - 国税庁「賞与に対する源泉徴収税額の算出率の表（甲欄）」に基づく賞与源泉所得税自動算出
class PayrollCalculator {
  PayrollCalculator._();

  /// 年度別税制パラメータテーブル（令和8年 / 2026年分・基礎控除/給与所得控除引上げ反映）
  /// ※未登録の未来年は最新登録年度へ自動フォールバックする
  static const Map<int, PayrollTaxRule> _rulesByYear = {
    2026: PayrollTaxRule(
      salaryDeductionMin: 54167.0, // 年65万円 ÷ 12 (切り上げ)
      basicDeductionMonthly: 48334.0, // 年58万円 ÷ 12 (切り上げ)
      dependentDeductionUnit: 31667.0, // 年38万円 ÷ 12 (切り上げ)
      brackets: [
        (maxTaxable: 162500.0, rate: 0.05105, deduction: 0.0),
        (maxTaxable: 275000.0, rate: 0.10210, deduction: 8296.0),
        (maxTaxable: 579167.0, rate: 0.20420, deduction: 36374.0),
        (maxTaxable: 750000.0, rate: 0.23483, deduction: 54113.0),
        (maxTaxable: 1500000.0, rate: 0.33693, deduction: 130688.0),
        (maxTaxable: 3333333.0, rate: 0.40840, deduction: 237898.0),
        (maxTaxable: double.infinity, rate: 0.45945, deduction: 408065.0),
      ],
    ),
  };

  /// 賞与に対する源泉徴収税額の算出率テーブル（令和8年 / 2026年分 甲欄・扶養親族0〜7人以上）
  static const List<BonusTaxRateTable> _bonusRateTables2026 = [
    BonusTaxRateTable(
      dependentsCount: 0,
      tiers: [
        (maxPrevNetSalary: 102000.0, rate: 0.0),
        (maxPrevNetSalary: 256000.0, rate: 0.02042),
        (maxPrevNetSalary: 286000.0, rate: 0.04084),
        (maxPrevNetSalary: 325000.0, rate: 0.06126),
        (maxPrevNetSalary: 363000.0, rate: 0.08168),
        (maxPrevNetSalary: 408000.0, rate: 0.10210),
        (maxPrevNetSalary: 538000.0, rate: 0.12252),
        (maxPrevNetSalary: 579000.0, rate: 0.14294),
        (maxPrevNetSalary: 626000.0, rate: 0.16336),
        (maxPrevNetSalary: 682000.0, rate: 0.18378),
        (maxPrevNetSalary: 753000.0, rate: 0.20420),
        (maxPrevNetSalary: 883000.0, rate: 0.22462),
        (maxPrevNetSalary: 951000.0, rate: 0.24504),
        (maxPrevNetSalary: 1030000.0, rate: 0.26546),
        (maxPrevNetSalary: 1126000.0, rate: 0.28588),
        (maxPrevNetSalary: 1244000.0, rate: 0.30630),
        (maxPrevNetSalary: 1419000.0, rate: 0.32672),
        (maxPrevNetSalary: 1561000.0, rate: 0.34714),
        (maxPrevNetSalary: 1711000.0, rate: 0.36756),
        (maxPrevNetSalary: 1894000.0, rate: 0.38798),
        (maxPrevNetSalary: 2292000.0, rate: 0.40840),
        (maxPrevNetSalary: 2800000.0, rate: 0.42882),
        (maxPrevNetSalary: double.infinity, rate: 0.45945),
      ],
    ),
    BonusTaxRateTable(
      dependentsCount: 1,
      tiers: [
        (maxPrevNetSalary: 135000.0, rate: 0.0),
        (maxPrevNetSalary: 291000.0, rate: 0.02042),
        (maxPrevNetSalary: 325000.0, rate: 0.04084),
        (maxPrevNetSalary: 363000.0, rate: 0.06126),
        (maxPrevNetSalary: 407000.0, rate: 0.08168),
        (maxPrevNetSalary: 538000.0, rate: 0.10210),
        (maxPrevNetSalary: 579000.0, rate: 0.12252),
        (maxPrevNetSalary: 626000.0, rate: 0.14294),
        (maxPrevNetSalary: 682000.0, rate: 0.16336),
        (maxPrevNetSalary: 753000.0, rate: 0.18378),
        (maxPrevNetSalary: 883000.0, rate: 0.20420),
        (maxPrevNetSalary: 951000.0, rate: 0.22462),
        (maxPrevNetSalary: 1030000.0, rate: 0.24504),
        (maxPrevNetSalary: 1126000.0, rate: 0.26546),
        (maxPrevNetSalary: 1244000.0, rate: 0.28588),
        (maxPrevNetSalary: 1419000.0, rate: 0.30630),
        (maxPrevNetSalary: 1561000.0, rate: 0.32672),
        (maxPrevNetSalary: 1711000.0, rate: 0.34714),
        (maxPrevNetSalary: 1894000.0, rate: 0.36756),
        (maxPrevNetSalary: 2292000.0, rate: 0.38798),
        (maxPrevNetSalary: 2800000.0, rate: 0.40840),
        (maxPrevNetSalary: 3400000.0, rate: 0.42882),
        (maxPrevNetSalary: double.infinity, rate: 0.45945),
      ],
    ),
    BonusTaxRateTable(
      dependentsCount: 2,
      tiers: [
        (maxPrevNetSalary: 171000.0, rate: 0.0),
        (maxPrevNetSalary: 325000.0, rate: 0.02042),
        (maxPrevNetSalary: 363000.0, rate: 0.04084),
        (maxPrevNetSalary: 407000.0, rate: 0.06126),
        (maxPrevNetSalary: 538000.0, rate: 0.08168),
        (maxPrevNetSalary: 579000.0, rate: 0.10210),
        (maxPrevNetSalary: 626000.0, rate: 0.12252),
        (maxPrevNetSalary: 682000.0, rate: 0.14294),
        (maxPrevNetSalary: 753000.0, rate: 0.16336),
        (maxPrevNetSalary: 883000.0, rate: 0.18378),
        (maxPrevNetSalary: 951000.0, rate: 0.20420),
        (maxPrevNetSalary: 1030000.0, rate: 0.22462),
        (maxPrevNetSalary: 1126000.0, rate: 0.24504),
        (maxPrevNetSalary: 1244000.0, rate: 0.26546),
        (maxPrevNetSalary: 1419000.0, rate: 0.28588),
        (maxPrevNetSalary: 1561000.0, rate: 0.30630),
        (maxPrevNetSalary: 1711000.0, rate: 0.32672),
        (maxPrevNetSalary: 1894000.0, rate: 0.34714),
        (maxPrevNetSalary: 2292000.0, rate: 0.36756),
        (maxPrevNetSalary: 2800000.0, rate: 0.38798),
        (maxPrevNetSalary: 3400000.0, rate: 0.40840),
        (maxPrevNetSalary: 4000000.0, rate: 0.42882),
        (maxPrevNetSalary: double.infinity, rate: 0.45945),
      ],
    ),
    BonusTaxRateTable(
      dependentsCount: 3,
      tiers: [
        (maxPrevNetSalary: 207000.0, rate: 0.0),
        (maxPrevNetSalary: 363000.0, rate: 0.02042),
        (maxPrevNetSalary: 407000.0, rate: 0.04084),
        (maxPrevNetSalary: 538000.0, rate: 0.06126),
        (maxPrevNetSalary: 579000.0, rate: 0.08168),
        (maxPrevNetSalary: 626000.0, rate: 0.10210),
        (maxPrevNetSalary: 682000.0, rate: 0.12252),
        (maxPrevNetSalary: 753000.0, rate: 0.14294),
        (maxPrevNetSalary: 883000.0, rate: 0.16336),
        (maxPrevNetSalary: 951000.0, rate: 0.18378),
        (maxPrevNetSalary: 1030000.0, rate: 0.20420),
        (maxPrevNetSalary: 1126000.0, rate: 0.22462),
        (maxPrevNetSalary: 1244000.0, rate: 0.24504),
        (maxPrevNetSalary: 1419000.0, rate: 0.26546),
        (maxPrevNetSalary: 1561000.0, rate: 0.28588),
        (maxPrevNetSalary: 1711000.0, rate: 0.30630),
        (maxPrevNetSalary: 1894000.0, rate: 0.32672),
        (maxPrevNetSalary: 2292000.0, rate: 0.34714),
        (maxPrevNetSalary: 2800000.0, rate: 0.36756),
        (maxPrevNetSalary: 3400000.0, rate: 0.38798),
        (maxPrevNetSalary: 4000000.0, rate: 0.40840),
        (maxPrevNetSalary: 4600000.0, rate: 0.42882),
        (maxPrevNetSalary: double.infinity, rate: 0.45945),
      ],
    ),
  ];

  /// 指定された年 (year) に適用する税制パラメータを取得する
  static PayrollTaxRule getRuleForYear(int year) {
    if (_rulesByYear.containsKey(year)) {
      return _rulesByYear[year]!;
    }
    final latestYear = _rulesByYear.keys.reduce((a, b) => a > b ? a : b);
    return _rulesByYear[latestYear]!;
  }

  /// 対象年月 (YYYY-MM) と給与設定から支給予定日 (scheduledPayDate) を確定算出する
  static DateTime calculateScheduledPayDate({
    required String monthKey,
    required PayrollSettings settings,
  }) {
    final parts = monthKey.split('-');
    final baseYear = int.tryParse(parts[0]) ?? DateTime.now().year;
    final baseMonth =
        (parts.length > 1 ? int.tryParse(parts[1]) : null) ??
        DateTime.now().month;

    // 当月払い or 翌月払い
    final targetDateBase =
        settings.payMonthType == PayrollPayMonthType.nextMonth
        ? DateTime(baseYear, baseMonth + 1, 1)
        : DateTime(baseYear, baseMonth, 1);

    final lastDayOfTargetMonth = DateTime(
      targetDateBase.year,
      targetDateBase.month + 1,
      0,
    ).day;
    final resolvedDay = settings.payDay >= 31
        ? lastDayOfTargetMonth
        : settings.payDay.clamp(1, lastDayOfTargetMonth);

    final rawPayDate = DateTime(
      targetDateBase.year,
      targetDateBase.month,
      resolvedDay,
    );

    if (settings.autoShiftWeekend) {
      return BusinessDayHelper.adjustBackward(rawPayDate);
    }
    return rawPayDate;
  }

  /// 国税庁「月額表の甲欄を適用する給与等に対する税額の電算機計算の特例」による源泉所得税算出
  ///
  /// [monthKey]: 支給対象年月 (例: '2026-12') -> 年部分を自動抽出して該当年度ルールを適用
  /// [grossPay]: 課税総支給額 (基本給 + 残業手当 + 各種手当 ※非課税立替経費は含めない)
  /// [socialInsuranceTotal]: 社会保険料合計額
  /// [dependentsCount]: 税法上の扶養親族等の数 (AppSettings.dependentsCount)
  static double calculateWithholdingIncomeTax({
    required String monthKey,
    required double grossPay,
    required double socialInsuranceTotal,
    required int dependentsCount,
  }) {
    // 1. 社会保険料等控除後の給与等の金額
    final afterSocialIns = grossPay - socialInsuranceTotal;
    if (afterSocialIns <= 0.0) return 0.0;

    final year = int.tryParse(monthKey.split('-').first) ?? 2026;
    final rule = getRuleForYear(year);

    // 2. 月額の給与所得控除相当額の算出
    final double salaryDeduction;
    if (afterSocialIns <= 166667.0) {
      salaryDeduction = rule.salaryDeductionMin;
    } else if (afterSocialIns <= 300000.0) {
      salaryDeduction = (afterSocialIns * 0.30 + 6667.0).ceilToDouble();
    } else if (afterSocialIns <= 550000.0) {
      salaryDeduction = (afterSocialIns * 0.20 + 36667.0).ceilToDouble();
    } else if (afterSocialIns <= 708334.0) {
      salaryDeduction = (afterSocialIns * 0.10 + 91667.0).ceilToDouble();
    } else {
      salaryDeduction = 162500.0; // 年195万円上限 ÷ 12
    }
    // 3. 基礎控除相当額 ＋ 扶養親族等控除額
    final safeDependents = dependentsCount.clamp(0, 20);
    final personalDeductions =
        rule.basicDeductionMonthly +
        (rule.dependentDeductionUnit * safeDependents);
    // 4. 課税給与所得金額（特例算式に基づき円単位控除後）
    final taxableIncome = afterSocialIns - salaryDeduction - personalDeductions;
    if (taxableIncome <= 0.0) return 0.0;
    // 5. 速算表（復興特別所得税 2.1% 込み税率）を適用し、10円未満を四捨五入
    for (final bracket in rule.brackets) {
      if (taxableIncome <= bracket.maxTaxable) {
        final rawTax = taxableIncome * bracket.rate - bracket.deduction;
        if (rawTax <= 0.0) return 0.0;
        return TaxRoundingHelper.floorToUnit(rawTax + 5.0, 10);
      }
    }
    return 0.0;
  }

  /// 国税庁「賞与に対する源泉徴収税額の算出率の表（甲欄）」に基づく賞与源泉所得税の自動算出
  ///
  /// [bonusGrossPay]: 賞与総支給額
  /// [bonusSocialInsuranceTotal]: 賞与の社会保険料合計額
  /// [prevMonthAfterSocialIns]: 前月の社会保険料等控除後の給与金額（実績がない場合はマスタ基本給等から算出）
  /// [dependentsCount]: 税法上の扶養親族等の数
  static ({double taxAmount, double taxRate})
  calculateBonusWithholdingIncomeTax({
    required double bonusGrossPay,
    required double bonusSocialInsuranceTotal,
    required double prevMonthAfterSocialIns,
    required int dependentsCount,
  }) {
    final taxableBonus = bonusGrossPay - bonusSocialInsuranceTotal;
    if (taxableBonus <= 0.0) {
      return (taxAmount: 0.0, taxRate: 0.0);
    }
    final safeDependents = dependentsCount.clamp(0, 20);
    // 扶養4人以上は3人テーブル基準から1人あたり35,000円ずつ閾値をシフトして近似判定
    final baseTableIndex = safeDependents >= 3 ? 3 : safeDependents;
    final extraDependentsShift = safeDependents > 3
        ? (safeDependents - 3) * 35000.0
        : 0.0;
    final adjustedPrevSalary = (prevMonthAfterSocialIns - extraDependentsShift)
        .clamp(0.0, double.infinity);
    final table = _bonusRateTables2026[baseTableIndex];
    double resolvedRate = 0.45945;
    for (final tier in table.tiers) {
      if (adjustedPrevSalary < tier.maxPrevNetSalary) {
        resolvedRate = tier.rate;
        break;
      }
    }
    // 1円未満切り捨て
    final taxAmount = (taxableBonus * resolvedRate).floorToDouble();
    return (taxAmount: taxAmount, taxRate: resolvedRate);
  }

  /// 支払予定日から逆算した「7営業日前リマインド通知日時（朝 08:00）」を算出する
  static DateTime calculateExpenseRemindDateTime(DateTime scheduledPayDate) {
    final targetDay = BusinessDayHelper.subtractBusinessDays(
      scheduledPayDate,
      7,
    );
    return DateTime(targetDay.year, targetDay.month, targetDay.day, 8, 0);
  }
}
