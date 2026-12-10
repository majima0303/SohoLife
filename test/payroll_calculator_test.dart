import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/payroll/payroll_calculator.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';

void main() {
  group('PayrollCalculator & PayrollRecord 単体テスト', () {
    test('calculateScheduledPayDate: 土日祝の前倒し補正・末日払い・補正OFFを正しく計算する', () {
      // 2026-04-25(土) -> 直前営業日の 2026-04-24(金) へ前倒し
      expect(
        PayrollCalculator.calculateScheduledPayDate(
          monthKey: '2026-04',
          settings: const PayrollSettings(payDay: 25, autoShiftWeekend: true),
        ),
        DateTime(2026, 4, 24),
      );

      // 前倒し補正OFFの場合は土曜日のまま
      expect(
        PayrollCalculator.calculateScheduledPayDate(
          monthKey: '2026-04',
          settings: const PayrollSettings(payDay: 25, autoShiftWeekend: false),
        ),
        DateTime(2026, 4, 25),
      );

      // 末日払い (payDay = 31): 2026-05-31(日) -> 2026-05-29(金)
      expect(
        PayrollCalculator.calculateScheduledPayDate(
          monthKey: '2026-05',
          settings: const PayrollSettings(payDay: 31, autoShiftWeekend: true),
        ),
        DateTime(2026, 5, 29),
      );
    });

    test('calculateWithholdingIncomeTax: 電算機計算の特例（扶養0人/2人・非課税境界）を算出する', () {
      // 総支給 300,000円 / 社保 45,000円 / 扶養 0人 -> 6,300円
      expect(
        PayrollCalculator.calculateWithholdingIncomeTax(
          monthKey: '2026-04',
          grossPay: 300000,
          socialInsuranceTotal: 45000,
          dependentsCount: 0,
        ),
        6300.0,
      );

      // 総支給 300,000円 / 社保 45,000円 / 扶養 2人 -> 3,070円
      expect(
        PayrollCalculator.calculateWithholdingIncomeTax(
          monthKey: '2026-04',
          grossPay: 300000,
          socialInsuranceTotal: 45000,
          dependentsCount: 2,
        ),
        3070.0,
      );

      // 控除後所得が基礎控除等以下の場合は 0円
      expect(
        PayrollCalculator.calculateWithholdingIncomeTax(
          monthKey: '2026-04',
          grossPay: 100000,
          socialInsuranceTotal: 15000,
          dependentsCount: 0,
        ),
        0.0,
      );
    });

    test('calculateExpenseRemindDateTime: 支給予定日の7営業日前朝08:00を算出する', () {
      // 2026-05-07(木) の7営業日前 -> GW連休(5/2〜5/6)・昭和の日(4/29)・前週末(4/25〜4/26)を除外した 2026-04-22(水) 08:00
      expect(
        PayrollCalculator.calculateExpenseRemindDateTime(DateTime(2026, 5, 7)),
        DateTime(2026, 4, 22, 8, 0),
      );
    });

    test('PayrollRecord 集計プロパティ: 総支給・控除合計・非課税立替・年調過不足から手取額を算出する', () {
      final record = PayrollRecord(
        id: 'pay-2026-12',
        displayCode: 'PAY-202612',
        monthKey: '2026-12',
        baseSalary: 300000,
        overtimePay: 20000,
        allowances: 10000,
        healthInsurance: 15000,
        welfarePension: 27000,
        employmentInsurance: 2000,
        incomeTax: 7000,
        residentTax: 12000,
        reimbursedExpenseTotal: 15000, // 非課税立替加算
        yearEndTaxAdjustment: 8000, // 年末調整還付加算
        scheduledPayDate: DateTime(2026, 12, 25),
      );

      expect(record.grossPay, 330000.0);
      expect(record.totalSocialInsurance, 44000.0);
      expect(record.totalDeductions, 63000.0);
      // 330,000 - 63,000 + 15,000 + 8,000 = 290,000円
      expect(record.netPay, 290000.0);
    });
  });
}
