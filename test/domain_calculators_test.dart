import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/payroll/payroll_calculator.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
// import 'package:soho_life/features/sales/sales_calculator.dart';
import 'package:soho_life/features/sales/sales_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_calculator_service.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_calculator.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_model.dart';

void main() {
  group('SalesCalculator 販売・インボイス消費税・源泉徴収テスト', () {
    test('外税・内税および税率別（10%標準・8%軽減・0%対象外）の小計と消費税が正しく算出されること', () {
      final items = [
        SalesItem(
          id: 'i1',
          itemName: 'システム開発',
          quantity: 1,
          unitPrice: 100000,
          taxCategory: SalesTaxCategory.standard10,
        ),
        SalesItem(
          id: 'i2',
          itemName: '会議用飲料（軽減8%）',
          quantity: 1,
          unitPrice: 10000,
          taxCategory: SalesTaxCategory.reduced8,
        ),
        SalesItem(
          id: 'i3',
          itemName: '立替実費（非課税）',
          quantity: 1,
          unitPrice: 5000,
          taxCategory: SalesTaxCategory.exempt0,
        ),
      ];

      // 1. 外税モード
      final subEx = SalesCalculator.calculateSubtotalAmount(
        items,
        TaxCalculationMode.taxExcluded,
      );
      final taxEx = SalesCalculator.calculateTaxAmount(
        items,
        TaxCalculationMode.taxExcluded,
      );
      expect(subEx, 115000.0);
      expect(taxEx, 10800.0);

      // 2. 内税モード（税込110,000円 -> 税抜100,000円, 税10,000円）
      final taxIncItems = [
        SalesItem(
          id: 'i_inc',
          itemName: 'コンサルティング',
          quantity: 1,
          unitPrice: 110000,
          taxCategory: SalesTaxCategory.standard10,
        ),
      ];
      expect(
        SalesCalculator.calculateSubtotalAmount(
          taxIncItems,
          TaxCalculationMode.taxIncluded,
        ),
        100000.0,
      );
      expect(
        SalesCalculator.calculateTaxAmount(
          taxIncItems,
          TaxCalculationMode.taxIncluded,
        ),
        10000.0,
      );
    });

    test('源泉徴収税の2段階税率（100万円以下10.21% / 100万円超20.42%）と税込基準が正確に計算されること', () {
      // 1. 100万円以下：税抜100,000円 -> floor(100,000 * 0.1021) = 10,210円
      final under1M = [
        SalesItem(
          id: 'w1',
          itemName: '原稿執筆料',
          quantity: 1,
          unitPrice: 100000,
          isWithholdingTarget: true,
        ),
      ];
      expect(
        SalesCalculator.calculateWithholdingTax(
          under1M,
          TaxCalculationMode.taxExcluded,
        ),
        10210.0,
      );

      // 2. 100万円超：税抜1,200,000円 -> (200,000 * 0.2042) + 102,100 = 142,940円
      final over1M = [
        SalesItem(
          id: 'w2',
          itemName: 'デザイン設計一式',
          quantity: 1,
          unitPrice: 1200000,
          isWithholdingTarget: true,
        ),
      ];
      expect(
        SalesCalculator.calculateWithholdingTax(
          over1M,
          TaxCalculationMode.taxExcluded,
        ),
        142940.0,
      );

      // 3. 内税入力・税込金額ベース源泉徴収（110,000円 -> floor(110,000 * 0.1021) = 11,231円）
      final incBase = [
        SalesItem(
          id: 'w3',
          itemName: '講演料（税込契約）',
          quantity: 1,
          unitPrice: 110000,
          isWithholdingTarget: true,
        ),
      ];
      expect(
        SalesCalculator.calculateWithholdingTax(
          incBase,
          TaxCalculationMode.taxIncluded,
          isTaxIncludedBase: true,
        ),
        11231.0,
      );
    });
  });

  group('PayrollCalculator 給与・源泉所得税・支払日補正テスト', () {
    test('支給予定日の土日前倒し補正と月末31日指定の自動クランプが機能すること', () {
      // 2026年4月25日は土曜日のため、前営業日の4月24日（金）へ前倒し補正
      final settings25 = PayrollSettings(
        payMonthType: PayrollPayMonthType.currentMonth,
        payDay: 25,
        autoShiftWeekend: true,
      );
      final payDateApr = PayrollCalculator.calculateScheduledPayDate(
        monthKey: '2026-04',
        settings: settings25,
      );
      expect(payDateApr, DateTime(2026, 4, 24));

      // 翌月末払い（payDay: 31, autoShiftWeekend: false）-> 2026年1月分は2026年2月28日
      final settingsEnd = PayrollSettings(
        payMonthType: PayrollPayMonthType.nextMonth,
        payDay: 31,
        autoShiftWeekend: false,
      );
      final payDateJan = PayrollCalculator.calculateScheduledPayDate(
        monthKey: '2026-01',
        settings: settingsEnd,
      );
      expect(payDateJan, DateTime(2026, 2, 28));
    });

    test('令和8年(2026年)税制基準の電算機計算特例により源泉所得税が正しく算出されること', () {
      // 総支給 200,000円 - 社保 30,000円 = 170,000円
      // 給与所得控除(30%+6,667切り上げ=57,667) - 基礎控除(48,334) = 課税所得 63,999円
      // 63,999 * 5.105% = 3,267.14... -> 10円未満四捨五入で 3,270円
      final taxNoDep = PayrollCalculator.calculateWithholdingIncomeTax(
        monthKey: '2026-06',
        grossPay: 200000.0,
        socialInsuranceTotal: 30000.0,
        dependentsCount: 0,
      );
      expect(taxNoDep, 3270.0);

      // // 扶養親族2名（31,667 * 2 = 63,334円控除）追加時は課税所得0円以下となり源泉税 0円
      // final taxWithDep = PayrollCalculator.calculateWithholdingIncomeTax(
      //   monthKey: '2026-06',
      //   grossPay: 200000.0,
      //   socialInsuranceTotal: 30000.0,
      //   dependentsCount: 2,
      // );
      // expect(taxWithDep, 0.0);
      // 扶養親族2名（31,667 * 2 = 63,334円控除）追加時は課税所得 665円 -> 33.94円 -> 10円未満四捨五入で 30円
      final taxWithDep2 = PayrollCalculator.calculateWithholdingIncomeTax(
        monthKey: '2026-06',
        grossPay: 200000.0,
        socialInsuranceTotal: 30000.0,
        dependentsCount: 2,
      );
      expect(taxWithDep2, 30.0);

      // 扶養親族3名で課税所得 0円以下となり源泉税 0円
      final taxWithDep3 = PayrollCalculator.calculateWithholdingIncomeTax(
        monthKey: '2026-06',
        grossPay: 200000.0,
        socialInsuranceTotal: 30000.0,
        dependentsCount: 3,
      );
      expect(taxWithDep3, 0.0);
    });
  });

  group('YearEndTaxCalculator 年末調整・税制改正パラメータテスト', () {
    test('2026年税制改正（基礎控除104万円・配偶者・一般扶養）による年調年税額と還付額が正しく算出されること', () {
      final record = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 6000000.0,
        totalSocialInsurance: 900000.0,
        totalWithheldTax: 200000.0,
        hasSpouse: true,
        spouseEstimatedIncome: 0.0,
        generalDependentsCount: 1,
      );

      final res = YearEndTaxCalculator.calculate(record);

      expect(res.appliedTaxRuleVersion, '2026.1');
      expect(res.afterEmploymentIncomeDeduction, 4360000.0);
      expect(res.basicDeduction, 1040000.0);
      expect(res.spouseDeduction, 380000.0);
      expect(res.dependentDeduction, 380000.0);
      expect(res.taxableIncome, 1660000.0);
      expect(res.calculatedAnnualTax, 84700.0);
      expect(res.adjustmentAmount, 115300.0);
    });

    test('生命保険料(上限12万)・地震保険料(上限5万)・住宅ローン控除(算出所得税上限)のキャップが機能すること', () {
      final record = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 5000000.0,
        totalSocialInsurance: 700000.0,
        totalWithheldTax: 100000.0,
        generalLifeInsurancePaid: 100000.0, // 新一般上限 40,000円
        medicalCareInsurancePaid: 100000.0, // 介護医療上限 40,000円
        pensionInsurancePaid: 100000.0, // 新個人年金上限 40,000円 -> 合計 120,000円上限
        earthquakeInsurancePaid: 80000.0, // 上限 50,000円
        housingLoanDeductionLimit: 250000.0, // 算出所得税額を上回る控除枠
      );

      final res = YearEndTaxCalculator.calculate(record);

      expect(res.lifeInsuranceDeduction, 120000.0);
      expect(res.earthquakeInsuranceDeduction, 50000.0);
      // 住宅ローン控除により年調年税額が0円になり、既源泉徴収税額 100,000円が全額還付されること
      expect(res.calculatedAnnualTax, 0.0);
      expect(res.housingLoanTaxCredit, greaterThan(0.0));
      expect(res.adjustmentAmount, 100000.0);
    });

    test('850万円超の所得金額調整控除と19〜22歳特定親族特別控除が正しく適用されること', () {
      final record = YearEndTaxRecord(
        yearKey: '2026',
        totalGrossIncome: 10000000.0, // 1,000万円 -> 給与所得控除195万 + 所得金額調整控除15万
        totalSocialInsurance: 1200000.0,
        totalWithheldTax: 600000.0,
        under16DependentsCount: 1, // 23歳未満扶養親族あり（所得金額調整控除の対象要件）
        specialRelativeCount: 1, // 特定親族（19〜22歳）1名
        specialRelativeTotalIncome: 800000.0, // 合計所得85万円以下 -> 満額63万円控除
      );

      final res = YearEndTaxCalculator.calculate(record);

      // 10,000,000 - 1,950,000 - 150,000 = 7,900,000円
      expect(res.afterEmploymentIncomeDeduction, 7900000.0);
      expect(res.dependentDeduction, 630000.0);
    });
  });

  group('TaxCalculationService 法人・個人税額試算 ＆ 納付スケジュールテスト', () {
    const taxService = TaxCalculationService();

    test('法人モード：年800万円境界2段階税率による法人税・地方法人税・住民税・事業税が正しく試算されること', () {
      final settings = TaxPaymentSettings(); // 800万以下15.0% / 800万超23.2% / 住民税割7.0% / 均等割70,000円

      // 課税所得 1,000万円
      // 法人税: 800万*15% + 200万*23.2% = 1,664,000円, 地方法人税: 171,392円 -> 100円未満切捨 1,835,300円
      expect(
        taxService.calcCorporateTax(
          taxableIncome: 10000000.0,
          settings: settings,
        ),
        1835300.0,
      );

      // 住民税法人税割(116,480) + 事業税(140,000+212,000+140,000=492,000) + 特別事業税(182,040) = 790,520 -> 790,500 + 均等割70,000 = 860,500円
      expect(
        taxService.calcCorporateInhabitantAndEnterpriseTax(
          taxableIncome: 10000000.0,
          settings: settings,
        ),
        860500.0,
      );

      // 赤字（課税所得 0円以下）時は法人税0円、住民税は均等割70,000円のみ
      expect(
        taxService.calcCorporateTax(
          taxableIncome: -500000.0,
          settings: settings,
        ),
        0.0,
      );
      expect(
        taxService.calcCorporateInhabitantAndEnterpriseTax(
          taxableIncome: -500000.0,
          settings: settings,
        ),
        70000.0,
      );
    });

    test('消費税4区分（免税・2割特例・簡易課税・本則課税）が正しく切り替わること', () {
      final settings = TaxPaymentSettings(simplifiedConsumptionRatio: 50.0);

      // 1. 免税事業者 -> 0円
      expect(
        taxService.calcConsumptionTax(
          taxableType: TaxableBusinessType.exempt,
          isEffectiveTaxable: false,
          receivedConsumptionTax: 500000.0,
          paidConsumptionTax: 100000.0,
          settings: settings,
        ),
        0.0,
      );

      // 2. 2割特例 -> 仮受500,000 * 20% = 100,000円
      expect(
        taxService.calcConsumptionTax(
          taxableType: TaxableBusinessType.twentyPercentSpecial,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 500000.0,
          paidConsumptionTax: 100000.0,
          settings: settings,
        ),
        100000.0,
      );

      // 3. 簡易課税（みなし仕入率50%） -> 500,000 * (1 - 0.5) = 250,000円
      expect(
        taxService.calcConsumptionTax(
          taxableType: TaxableBusinessType.simplified,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 500000.0,
          paidConsumptionTax: 100000.0,
          settings: settings,
        ),
        250000.0,
      );

      // 4. 本則課税 -> 500,000 - 123,456 = 376,544 -> 100円未満切捨 376,500円
      expect(
        taxService.calcConsumptionTax(
          taxableType: TaxableBusinessType.standard,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 500000.0,
          paidConsumptionTax: 123456.0,
          settings: settings,
        ),
        376500.0,
      );
    });

    test('個人事業主モード：青色申告特別控除後の申告所得税と個人事業税（290万円控除）が正しく試算されること', () {
      final settings = TaxPaymentSettings(
        personalBlueReturnDeduction: 650000.0,
        personalBusinessTaxRate: 5.0,
      );

      // 事業所得 5,000,000円
      // 所得税課税標準: 5,000,000 - 650,000 - 480,000 = 3,870,000円
      // (3,870,000 * 20% - 427,500) * 1.021 = 353,776.5 -> 353,700円
      expect(
        taxService.calcPersonalIncomeTax(
          businessProfit: 5000000.0,
          settings: settings,
        ),
        353700.0,
      );

      // 個人事業税: (5,000,000 - 2,900,000) * 5% = 105,000円
      expect(
        taxService.calcPersonalBusinessTax(
          businessProfit: 5000000.0,
          settings: settings,
        ),
        105000.0,
      );
    });

    test('法人モードの年間スケジュール生成で前年確定税額に基づく中間納付判定が正しく行われること', () {
      final settings = TaxPaymentSettings(
        isSpecialWithholdingProvision: true, // 源泉所得税は上期・下期納期特例
      );

      // 前年（2025年度）の法人税確定額が 400,000円（閾値20万円超 -> 中間納付あり）
      final prevCorpFinal = TaxPaymentRecord(
        id: 'prev_corp',
        displayCode: 'TAX-2025-02',
        targetFiscalYear: 2025,
        taxCategory: TaxCategory.corporateTax,
        paymentType: TaxPaymentType.finalReturn,
        isApplicable: true,
        targetPeriod: '2025年度 期末確定申告',
        dueDate: DateTime(2026, 5, 31),
        annualConfirmedTax: 400000.0,
        actualTaxAmount: 400000.0,
        isTaxConfirmed: true,
      );

      final statements = FinancialStatements(
        totalSales: 10000000.0,
        totalExpenses: 4000000.0,
        totalPayroll: 2000000.0,
        nonOperatingNet: 0.0,
        corporateTaxes: 0.0,
        netIncome: 4000000.0,
        plExpenseBreakdown: const {},
        bsAssets: const {'普通預金': 5000000.0},
        bsLiabilities: const {'仮受消費税': 1000000.0},
        bsEquity: const {'当期純利益': 4000000.0},
        totalAssets: 5000000.0,
        totalLiabilitiesAndEquity: 5000000.0,
        nextYearOpeningBalance: const FiscalYearOpeningBalance(
          fiscalYear: 2027,
        ),
      );

      final schedules = taxService.generateOrSyncSchedulesForYear(
        fiscalYear: 2026,
        isCorporate: true,
        fiscalEndMonth: 3,
        settings: settings,
        existingRecords: [prevCorpFinal],
        statements: statements,
        taxableType: TaxableBusinessType.twentyPercentSpecial,
        isEffectiveTaxable: true,
        payrollRecords: const [],
      );

      // 法人税(中間・期末)2件 + 住民税事業税(中間・期末)2件 + 消費税(中間・期末)2件 + 源泉納期特例(上期・下期)2件 = 計8件
      expect(schedules.length, 8);

      final corpInterim = schedules.firstWhere(
        (r) =>
            r.taxCategory == TaxCategory.corporateTax &&
            r.paymentType == TaxPaymentType.interim,
      );
      expect(corpInterim.isApplicable, isTrue);
      expect(corpInterim.estimatedTaxAmount, 200000.0);
    });
  });
}
