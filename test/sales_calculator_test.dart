import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/sales/sales_model.dart';

void main() {
  group('SalesCalculator 単体テスト', () {
    test('外税モード: 税率区分（10% / 8% / 対象外）ごとの合算額に対して1円未満切り捨てする', () {
      final items = [
        // 10%対象: 999円 + 500円 = 1,499円 -> 消費税 149.9 -> 149円
        SalesItem(
          id: 'item-1',
          itemName: 'システム開発支援',
          quantity: 1,
          unit: '式',
          unitPrice: 999,
          taxCategory: SalesTaxCategory.standard10,
        ),
        SalesItem(
          id: 'item-2',
          itemName: '保守費用',
          quantity: 1,
          unit: '式',
          unitPrice: 500,
          taxCategory: SalesTaxCategory.standard10,
        ),
        // 8%軽減税率対象: 1,000円 -> 消費税 80円
        SalesItem(
          id: 'item-3',
          itemName: '会議用飲料',
          quantity: 1,
          unit: '式',
          unitPrice: 1000,
          taxCategory: SalesTaxCategory.reduced8,
        ),
        // 対象外: 2,000円 -> 消費税 0円
        SalesItem(
          id: 'item-4',
          itemName: '立替実費',
          quantity: 1,
          unit: '式',
          unitPrice: 2000,
          taxCategory: SalesTaxCategory.exempt0,
        ),
      ];

      final subtotals = SalesCalculator.calculateSubtotalsByTaxCategory(
        items,
        TaxCalculationMode.taxExcluded,
      );
      expect(subtotals[SalesTaxCategory.standard10], 1499.0);
      expect(subtotals[SalesTaxCategory.reduced8], 1000.0);
      expect(subtotals[SalesTaxCategory.exempt0], 2000.0);

      expect(
        SalesCalculator.calculateSubtotalAmount(
          items,
          TaxCalculationMode.taxExcluded,
        ),
        4499.0,
      );
      // 149円 + 80円 + 0円 = 229円
      expect(
        SalesCalculator.calculateTaxAmount(
          items,
          TaxCalculationMode.taxExcluded,
        ),
        229.0,
      );
    });

    test('内税モード: 税込単価から税抜小計と消費税を逆算する', () {
      final items = [
        // 税込 11,000円 (10%) -> 税抜 10,000円 / 消費税 1,000円
        SalesItem(
          id: 'item-in-1',
          itemName: 'コンサルティング',
          quantity: 1,
          unit: '回',
          unitPrice: 11000,
          taxCategory: SalesTaxCategory.standard10,
        ),
      ];

      expect(
        SalesCalculator.calculateSubtotalAmount(
          items,
          TaxCalculationMode.taxIncluded,
        ),
        10000.0,
      );
      expect(
        SalesCalculator.calculateTaxAmount(
          items,
          TaxCalculationMode.taxIncluded,
        ),
        1000.0,
      );
    });

    test('源泉徴収計算: 源泉対象外明細の除外と100万円超の2段階税率を正しく算出する', () {
      // ケース1: 100万円以下（原稿執筆料 800,000円のみ対象 -> 800,000 * 0.1021 = 81,680円）
      final under1MItems = [
        SalesItem(
          id: 'w-1',
          itemName: '原稿執筆料',
          quantity: 1,
          unit: '式',
          unitPrice: 800000,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
        SalesItem(
          id: 'w-3',
          itemName: '交通費実費（源泉対象外）',
          quantity: 1,
          unit: '式',
          unitPrice: 50000,
          taxCategory: SalesTaxCategory.exempt0,
          isWithholdingTarget: false,
        ),
      ];

      expect(
        SalesCalculator.calculateWithholdingTax(
          under1MItems,
          TaxCalculationMode.taxExcluded,
        ),
        81680.0,
      );

      // ケース2: 100万円超（150万円 -> (1,500,000 - 1,000,000) * 0.2042 + 102,100 = 204,200円）
      final over1MItems = [
        SalesItem(
          id: 'w-over',
          itemName: '大型デザイン制作',
          quantity: 1,
          unit: '式',
          unitPrice: 1500000,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      ];

      expect(
        SalesCalculator.calculateWithholdingTax(
          over1MItems,
          TaxCalculationMode.taxExcluded,
        ),
        204200.0,
      );
    });
  });
}
