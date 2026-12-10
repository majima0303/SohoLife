import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_calculator.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_model.dart';

void main() {
  group('YearEndTaxCalculator & YearEndTaxRecord 単体テスト', () {
    test('2026年税制: 給与所得控除・基礎控除104万円・1,000円/100円未満切捨・過不足還付額を算出する', () {
      // 年収 5,000,000円 / 社保 750,000円 / 既源泉徴収税額 120,000円（控除証明書なし）
      final input = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 5000000,
        totalSocialInsurance: 750000,
        totalWithheldTax: 120000,
      );

      final result = YearEndTaxCalculator.calculate(input);

      // 給与所得控除: 5,000,000 * 20% + 440,000 = 1,440,000 -> 控除後 3,560,000円
      expect(result.appliedTaxRuleVersion, '2026.1');
      expect(result.afterEmploymentIncomeDeduction, 3560000.0);
      // 令和8年(2026年)基礎控除（合計所得489万円以下）: 1,040,000円
      expect(result.basicDeduction, 1040000.0);
      // 課税給与所得: 3,560,000 - (1,040,000 + 750,000) = 1,770,000円
      expect(result.taxableIncome, 1770000.0);
      // 年調年税額: 1,770,000 * 5% * 1.021 = 90,358.5 -> 100円未満切捨 90,300円
      expect(result.calculatedAnnualTax, 90300.0);
      // 過不足額: 120,000 - 90,300 = +29,700円（還付）
      expect(result.adjustmentAmount, 29700.0);
    });

    test('法定上限クランプ: 生命保険料12万円・地震保険料5万円・住宅ローン控除の算出税額上限を検証する', () {
      final input = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 5000000,
        totalSocialInsurance: 750000,
        totalWithheldTax: 120000,
        // 各区分上限超え支払（一般新10万・介護医療10万・個人年金新10万 -> 計12万円上限）
        generalLifeInsurancePaid: 100000,
        medicalCareInsurancePaid: 100000,
        pensionInsurancePaid: 100000,
        // 地震保険料8万円 -> 5万円上限
        earthquakeInsurancePaid: 80000,
        // 住宅ローン控除枠 200,000円（算出所得税額を上回るため算出税額でクランプ）
        housingLoanDeductionLimit: 200000,
      );

      final result = YearEndTaxCalculator.calculate(input);

      expect(result.lifeInsuranceDeduction, 120000.0);
      expect(result.earthquakeInsuranceDeduction, 50000.0);
      // 住宅ローン控除により年調年税額は 0円、既徴収12万円が全額還付
      expect(result.calculatedAnnualTax, 0.0);
      expect(result.adjustmentAmount, 120000.0);
    });
    test('850万円超の所得金額調整控除と前職合算・再年調差額（pendingReflectionDelta）を検証する', () {
      // 本社800万円 + 前職100万円 = 900万円、特定扶養親族1名あり
      final input = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 8000000,
        previousJobGrossIncome: 1000000,
        totalSocialInsurance: 1000000,
        previousJobSocialInsurance: 150000,
        totalWithheldTax: 400000,
        previousJobWithheldTax: 50000,
        specificDependentsCount: 1,
        alreadyReflectedAmount: 30000, // 既還流済 30,000円
      );

      final result = YearEndTaxCalculator.calculate(input);

      expect(result.combinedGrossIncome, 9000000.0);
      expect(result.combinedWithheldTax, 450000.0);
      // 給与所得控除195万円 + 所得金額調整控除((900万-850万)*10% = 5万円) = 200万円 -> 控除後 7,000,000円
      expect(result.afterEmploymentIncomeDeduction, 7000000.0);
      // 再年調時の未反映差額 = adjustmentAmount - alreadyReflectedAmount
      expect(result.pendingReflectionDelta, result.adjustmentAmount - 30000.0);
    });
  });
}
