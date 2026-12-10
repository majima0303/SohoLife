import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/utils/tax_rounding_helper.dart';

void main() {
  group('TaxRoundingHelper 単体テスト', () {
    test('floorToUnit: 1円・100円・1,000円未満切り捨てと境界値（0・負数）を処理する', () {
      // 1円未満切り捨て（消費税・源泉税）
      expect(TaxRoundingHelper.floorToUnit(123.99, 1), 123.0);
      expect(TaxRoundingHelper.floorToUnit(123.0, 1), 123.0);

      // 100円未満切り捨て（年調年税額・申告税額）
      expect(TaxRoundingHelper.floorToUnit(12399, 100), 12300.0);
      expect(TaxRoundingHelper.floorToUnit(12300, 100), 12300.0);

      // 1,000円未満切り捨て（課税給与所得・課税事業所得）
      expect(TaxRoundingHelper.floorToUnit(123999, 1000), 123000.0);
      expect(TaxRoundingHelper.floorToUnit(999, 1000), 0.0);

      // 0・負数ガード
      expect(TaxRoundingHelper.floorToUnit(0, 100), 0.0);
      expect(TaxRoundingHelper.floorToUnit(-500, 100), 0.0);
    });

    test('calcConsumptionTax: 外税（10% / 8% / 非課税）の消費税額を1円未満切り捨てで算出する', () {
      // 10% 外税: 1,000円 -> 100円 / 999円 -> 99.9 -> 99円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1000,
          rate: 0.10,
          isTaxIncluded: false,
        ),
        100.0,
      );
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 999,
          rate: 0.10,
          isTaxIncluded: false,
        ),
        99.0,
      );

      // 8% 軽減税率外税: 1,000円 -> 80円 / 124円 -> 9.92 -> 9円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 124,
          rate: 0.08,
          isTaxIncluded: false,
        ),
        9.0,
      );

      // 非課税・0円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 10000,
          rate: 0.0,
          isTaxIncluded: false,
        ),
        0.0,
      );
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 0,
          rate: 0.10,
          isTaxIncluded: false,
        ),
        0.0,
      );
    });

    test('calcConsumptionTax: 内税（税込金額から消費税を逆算・1円未満切り捨て）', () {
      // 税込 1,100円 (10%) -> 1,100 * 0.10 / 1.10 = 100円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1100,
          rate: 0.10,
          isTaxIncluded: true,
        ),
        100.0,
      );
      // 税込 1,000円 (10%) -> 1000 / 11 = 90.909... -> 90円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1000,
          rate: 0.10,
          isTaxIncluded: true,
        ),
        90.0,
      );
      // 税込 1,080円 (8%) -> 1080 * 0.08 / 1.08 = 80円
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1080,
          rate: 0.08,
          isTaxIncluded: true,
        ),
        80.0,
      );
    });

    test('generateMonthlyDisplayCode: 年月ベース管理コード（PAY-YYYYMM）を生成する', () {
      expect(
        TaxRoundingHelper.generateMonthlyDisplayCode(
          prefix: 'PAY',
          monthKey: '2026-12',
        ),
        'PAY-202612',
      );
      expect(
        TaxRoundingHelper.generateMonthlyDisplayCode(
          prefix: 'PAY-',
          monthKey: '2026-04',
        ),
        'PAY-202604',
      );
    });
  });
}
