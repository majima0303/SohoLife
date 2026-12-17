import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/services/ledger_synthesis_service.dart';
import 'package:soho_life/features/payroll/payroll_calculator.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/payroll/payroll_provider.dart';
import 'package:soho_life/features/payroll/payroll_repository.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_calculator_service.dart';

/// インメモリ用の擬似 PayrollRepository（ディスクI/Oなしでテスト実行）
class _InMemoryPayrollRepository implements PayrollRepository {
  ({
    PayrollSettings settings,
    Map<String, UserPayrollMaster> masters,
    List<PayrollRecord> records,
  })
  _data = (
    settings: const PayrollSettings(),
    masters: const <String, UserPayrollMaster>{},
    records: const <PayrollRecord>[],
  );

  @override
  Future<
    ({
      PayrollSettings settings,
      Map<String, UserPayrollMaster> masters,
      List<PayrollRecord> records,
    })
  >
  loadAll() async => _data;

  @override
  Future<void> saveAll(
    ({
      PayrollSettings settings,
      Map<String, UserPayrollMaster> masters,
      List<PayrollRecord> records,
    })
    data,
  ) async {
    _data = data;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// テスト用の軽量 SettingsNotifier
class _FakeSettingsNotifier extends StateNotifier<AppSettings>
    implements SettingsNotifier {
  _FakeSettingsNotifier(super.initial);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    final tempDir = Directory.systemTemp.createTempSync('soho_life_test_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          return tempDir.path;
        });
  });

  group('1. PayrollRecord 賞与モデル ＆ JSONシリアライズ検証', () {
    test('賞与レコードの初期値・手取計算・後方互換デシリアライズが正しいこと', () {
      final bonus = PayrollRecord(
        id: 'bon_001',
        displayCode: 'BON-202607-0001',
        tenantId: 'tenant_1',
        userId: 'user_admin',
        recordType: PayrollRecordType.bonus,
        bonusTitle: '夏季賞与',
        employeeName: '山田 太郎',
        dependentsCountSnapshot: 1,
        monthKey: '2026-07',
        baseSalary: 500000,
        healthInsurance: 25000,
        welfarePension: 45000,
        employmentInsurance: 3000,
        incomeTax: 35000,
        scheduledPayDate: DateTime(2026, 7, 10),
      );

      expect(bonus.isBonus, isTrue);
      expect(bonus.effectiveTitle, '夏季賞与');
      expect(bonus.grossPay, 500000);
      expect(bonus.totalSocialInsurance, 73000);
      expect(bonus.totalDeductions, 108000);
      expect(bonus.netPay, 392000);

      final restored = PayrollRecord.fromJson(bonus.toJson());
      expect(restored.isBonus, isTrue);
      expect(restored.bonusTitle, '夏季賞与');
      expect(restored.netPay, 392000);

      final legacyJson = Map<String, dynamic>.from(bonus.toJson())
        ..remove('recordType')
        ..remove('bonusTitle');
      final legacyRestored = PayrollRecord.fromJson(legacyJson);
      expect(legacyRestored.isBonus, isFalse);
      expect(legacyRestored.effectiveTitle, '2026年07月分 給与・役員報酬');
    });
  });

  group('2. PayrollCalculator 賞与源泉徴収税額の自動算出検証', () {
    test('前月給与（社保控除後）と扶養親族数から正しい税率・税額が算出されること', () {
      // 前月社保控除後給与 350,000円・扶養0人 -> 税率 8.168% (0.08168)
      final res0 = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: 500000,
        bonusSocialInsuranceTotal: 70000,
        prevMonthAfterSocialIns: 350000,
        dependentsCount: 0,
      );
      expect(res0.taxRate, closeTo(0.08168, 0.0001));
      expect(res0.taxAmount, (430000 * res0.taxRate).floorToDouble());

      // 前月社保控除後給与 350,000円・扶養2人 -> 扶養0人より低い税率になること
      final res2 = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: 500000,
        bonusSocialInsuranceTotal: 70000,
        prevMonthAfterSocialIns: 350000,
        dependentsCount: 2,
      );
      expect(res2.taxRate, lessThan(res0.taxRate));
      expect(res2.taxAmount, (430000 * res2.taxRate).floorToDouble());
    });

    test('前月給与がゼロまたは10倍超賞与の例外ケースで安全に0円フォールバックすること', () {
      // 前月給与 0円 -> 0% 扱い（負数や例外にならないこと）
      final zeroPrev = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: 300000,
        bonusSocialInsuranceTotal: 0,
        prevMonthAfterSocialIns: 0,
        dependentsCount: 0,
      );
      expect(zeroPrev.taxRate, 0.0);
      expect(zeroPrev.taxAmount, 0.0);

      // 前月給与 100,000円に対し賞与 1,500,000円（10倍超）-> 月額表特例対象のため0円安全フォールバック
      final over10x = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: 1500000,
        bonusSocialInsuranceTotal: 0,
        prevMonthAfterSocialIns: 100000,
        dependentsCount: 0,
      );
      expect(over10x.taxRate, 0.0);
      expect(over10x.taxAmount, 0.0);
    });
  });

  group('3. PayrollNotifier 賞与作成・前月給与参照・一括作成の統合検証', () {
    test('前月給与実績を参照して賞与が作成され、同一月の月次給与と共存できること', () async {
      final repo = _InMemoryPayrollRepository();
      final testSettings = AppSettings(
        tenantId: 'tenant_1',
        companyName: 'テスト株式会社',
        themeMode: AppThemeMode.light,
        activeModules: const {ModuleType.payroll, ModuleType.expense},
        lastUpdatedAt: DateTime(2026, 7, 1),
        businessMode: BusinessMode.corporate,
        activeMemberId: 'mem_admin',
        members: [
          TenantMember(
            id: 'mem_admin',
            userId: 'user_admin',
            displayName: '代表取締役 佐藤',
            employeeName: '代表取締役 佐藤',
            role: UserRole.admin,
            dependentsCount: 0,
            isActive: true,
          ),
          TenantMember(
            id: 'mem_staff',
            userId: 'user_staff',
            displayName: '従業員 鈴木',
            employeeName: '従業員 鈴木',
            role: UserRole.member,
            dependentsCount: 1,
            isActive: true,
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          payrollRepositoryProvider.overrideWithValue(repo),
          settingsProvider.overrideWith(
            (ref) => _FakeSettingsNotifier(testSettings),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(payrollProvider.notifier);
      await notifier.loadAll();

      final juneRec = await notifier.ensureRecordForMonth(
        targetUserId: 'user_admin',
        monthKey: '2026-06',
      );
      await notifier.saveRecord(
        juneRec.copyWith(
          baseSalary: 400000,
          healthInsurance: 20000,
          welfarePension: 36000,
          payrollStatus: PayrollStatus.paid,
        ),
      );

      await notifier.ensureRecordForMonth(
        targetUserId: 'user_admin',
        monthKey: '2026-07',
      );

      final createdBonuses = await notifier.createBonusRecords(
        targetUserIds: ['user_admin', 'user_staff'],
        bonusTitle: '夏季賞与',
        rawPayDate: DateTime(2026, 7, 10),
        initialGrossAmount: 500000,
      );

      expect(createdBonuses.length, 2);
      expect(createdBonuses[0].displayCode, 'BON-202607-0001');
      expect(createdBonuses[1].displayCode, 'BON-202607-0002');
      expect(createdBonuses[0].employeeName, '代表取締役 佐藤');
      expect(createdBonuses[1].employeeName, '従業員 鈴木');

      final expectedTax = PayrollCalculator.calculateBonusWithholdingIncomeTax(
        bonusGrossPay: 500000,
        bonusSocialInsuranceTotal: 0,
        prevMonthAfterSocialIns: 344000,
        dependentsCount: 0,
      ).taxAmount;
      expect(createdBonuses[0].incomeTax, expectedTax);

      final state = container.read(payrollProvider);
      final julyMonthly = state.findRecord('user_admin', '2026-07');
      final julyBonuses = state.findBonusRecords('user_admin', '2026-07');
      expect(julyMonthly, isNotNull);
      expect(julyMonthly!.isBonus, isFalse);
      expect(julyBonuses.length, 1);
      expect(julyBonuses.first.bonusTitle, '夏季賞与');

      // 連動して初期化された他Notifierの非同期load完了を待機してからdisposeする
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
  });

  group('4. 会計仕訳合成（役員賞与 / 賞与手当）＆ P/L・納税連動検証', () {
    test('役員の賞与は「役員賞与」、従業員の賞与は「賞与手当」で仕訳起票されP/L人件費へ合算されること', () {
      const ledgerService = LedgerSynthesisService();

      final officerBonus = PayrollRecord(
        id: 'bon_officer',
        displayCode: 'BON-202607-0001',
        tenantId: 'tenant_1',
        userId: 'user_admin',
        recordType: PayrollRecordType.bonus,
        bonusTitle: '夏季賞与',
        monthKey: '2026-07',
        baseSalary: 600000,
        incomeTax: 60000,
        scheduledPayDate: DateTime(2026, 7, 10),
        payrollStatus: PayrollStatus.paid,
      );

      final staffBonus = PayrollRecord(
        id: 'bon_staff',
        displayCode: 'BON-202607-0002',
        tenantId: 'tenant_1',
        userId: 'user_staff',
        recordType: PayrollRecordType.bonus,
        bonusTitle: '夏季賞与',
        monthKey: '2026-07',
        baseSalary: 300000,
        incomeTax: 15000,
        scheduledPayDate: DateTime(2026, 7, 10),
        payrollStatus: PayrollStatus.paid,
      );

      final entries = ledgerService.synthesizeEntries(
        salesRecords: const [],
        expenseRecords: const [],
        payrollRecords: [officerBonus, staffBonus],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
        officerUserIds: const {'user_admin'},
      );

      final officerGrossEntry = entries.firstWhere(
        (e) => e.id == 'bon_officer-gross',
      );
      expect(officerGrossEntry.debitAccount, '役員賞与');
      expect(officerGrossEntry.debitAmount, 600000);
      expect(officerGrossEntry.creditAccount, '普通預金');

      final staffGrossEntry = entries.firstWhere(
        (e) => e.id == 'bon_staff-gross',
      );
      expect(staffGrossEntry.debitAccount, '賞与手当');
      expect(staffGrossEntry.debitAmount, 300000);
      expect(staffGrossEntry.creditAccount, '普通預金');

      final statements = ledgerService.buildFinancialStatements(
        fiscalYear: 2026,
        opening: FiscalYearOpeningBalance(
          fiscalYear: 2026,
          bankOpeningBalance: 5000000,
        ),
        periodEntries: entries,
        isCorporate: true,
      );
      expect(statements.totalPayroll, 900000);
      expect(statements.bsLiabilities['預り金'], 75000);

      const taxCalc = TaxCalculationService();
      final withholdingSum = taxCalc.sumWithholdingTaxForRange(
        payrollRecords: [officerBonus, staffBonus],
        yearEndTaxRecords: const [],
        start: DateTime(2026, 7, 1),
        end: DateTime(2026, 12, 31),
      );
      expect(withholdingSum, 75000);
    });
  });
}
