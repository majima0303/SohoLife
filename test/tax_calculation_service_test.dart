import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_calculator_service.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';

void main() {
  const service = TaxCalculationService();

  group('TaxCalculationService 単体テスト', () {
    test('calcCorporateTax: 年800万円境界の2段階税率と地方法人税10.3%を100円未満切捨で算出する', () {
      const settings = TaxPaymentSettings(
        corporateTaxRateUnder8M: 15.0,
        corporateTaxRateOver8M: 23.2,
      );

      // 赤字・0円は 0円
      expect(
        service.calcCorporateTax(taxableIncome: 0, settings: settings),
        0.0,
      );
      expect(
        service.calcCorporateTax(taxableIncome: -100000, settings: settings),
        0.0,
      );

      // 800万円以下（500万円）:
      // 法人税 5,000,000 * 15% = 750,000円
      // 地方法人税 750,000 * 10.3% = 77,250円 -> 合計 827,250円 -> 100円未満切捨 827,200円
      expect(
        service.calcCorporateTax(taxableIncome: 5000000, settings: settings),
        827200.0,
      );

      // 800万円超（1,000万円）:
      // 800万部分: 8,000,000 * 15% = 1,200,000円
      // 200万部分: 2,000,000 * 23.2% = 464,000円 -> 法人税 1,664,000円
      // 地方法人税: 1,664,000 * 10.3% = 171,392円 -> 合計 1,835,392円 -> 100円未満切捨 1,835,300円
      expect(
        service.calcCorporateTax(taxableIncome: 10000000, settings: settings),
        1835300.0,
      );
    });

    test('calcPersonalIncomeTax: 青色控除・基礎控除後の超過累進税率と復興税2.1%を算出する', () {
      const settings = TaxPaymentSettings(personalBlueReturnDeduction: 650000);

      // 控除合計 113万円以下の場合は 0円
      expect(
        service.calcPersonalIncomeTax(
          businessProfit: 1130000,
          settings: settings,
        ),
        0.0,
      );

      // 事業利益 3,130,000円 -> 課税所得 2,000,000円（10%区分: 2,000,000 * 0.10 - 97,500 = 102,500円）
      // 復興特別所得税2.1%加算: 102,500 * 1.021 = 104,652.5円 -> 100円未満切捨 104,600円
      expect(
        service.calcPersonalIncomeTax(
          businessProfit: 3130000,
          settings: settings,
        ),
        104600.0,
      );
    });

    test('calcPersonalBusinessTax: 事業主控除290万円超過分に対して税率適用・100円未満切捨する', () {
      const settings = TaxPaymentSettings(personalBusinessTaxRate: 5.0);

      // 290万円以下は 0円
      expect(
        service.calcPersonalBusinessTax(
          businessProfit: 2900000,
          settings: settings,
        ),
        0.0,
      );

      // 400万円 -> (4,000,000 - 2,900,000) * 5% = 55,000円
      expect(
        service.calcPersonalBusinessTax(
          businessProfit: 4000000,
          settings: settings,
        ),
        55000.0,
      );
    });
    test('calcConsumptionTax: 免税 / 2割特例 / 簡易課税 / 本則課税の4区分を正しく計算する', () {
      const settings = TaxPaymentSettings(
        simplifiedConsumptionRatio: 50.0, // 第5種サービス業（みなし仕入率50%）
      );

      // 1. 免税事業者 -> 0円
      expect(
        service.calcConsumptionTax(
          taxableType: TaxableBusinessType.exempt,
          isEffectiveTaxable: false,
          receivedConsumptionTax: 1000000,
          paidConsumptionTax: 300000,
          settings: settings,
        ),
        0.0,
      );

      // 2. 2割特例 -> 預り消費税 1,000,000 * 20% = 200,000円
      expect(
        service.calcConsumptionTax(
          taxableType: TaxableBusinessType.twentyPercentSpecial,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 1000000,
          paidConsumptionTax: 300000,
          settings: settings,
        ),
        200000.0,
      );

      // 3. 簡易課税（50%） -> 1,000,000 * (1 - 0.5) = 500,000円
      expect(
        service.calcConsumptionTax(
          taxableType: TaxableBusinessType.simplified,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 1000000,
          paidConsumptionTax: 300000,
          settings: settings,
        ),
        500000.0,
      );

      // 4. 本則課税 -> 1,000,000 - 345,678 = 654,322円 -> 100円未満切捨 654,300円
      expect(
        service.calcConsumptionTax(
          taxableType: TaxableBusinessType.standard,
          isEffectiveTaxable: true,
          receivedConsumptionTax: 1000000,
          paidConsumptionTax: 345678,
          settings: settings,
        ),
        654300.0,
      );
    });
  });
}
