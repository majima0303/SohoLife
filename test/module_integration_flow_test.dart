import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/core/vault/local_device_settings_storage.dart';
import 'package:soho_life/core/vault/receipt_storage_repository.dart';
import 'package:soho_life/core/vault/storage_directory_provider.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/accounting_provider.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/expense/expense_provider.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/payroll/payroll_provider.dart';
import 'package:soho_life/features/sales/sales_model.dart';
import 'package:soho_life/features/sales/sales_provider.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_provider.dart';

/// テスト用インメモリ 9-Vault ストレージ（実機のファイルI/Oを完全バイパス）
class _InMemoryVaultStorage extends VaultStorage {
  final Map<String, Map<String, dynamic>> _store = {};

  @override
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    final data = _store[vaultKey];
    if (data == null) return null;
    return Map<String, dynamic>.from(data);
  }

  @override
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    _store[vaultKey] = Map<String, dynamic>.from(data);
  }

  @override
  Future<void> deleteVault(String vaultKey) async {
    _store.remove(vaultKey);
  }

  @override
  Future<Map<String, dynamic>?> readVaultForTenant({
    required String baseVaultKey,
    required String tenantId,
  }) => readVault('${baseVaultKey}_$tenantId');

  @override
  Future<void> writeVaultForTenant({
    required String baseVaultKey,
    required String tenantId,
    required Map<String, dynamic> data,
  }) => writeVault('${baseVaultKey}_$tenantId', data);

  @override
  Future<void> deleteVaultForTenant({
    required String baseVaultKey,
    required String tenantId,
  }) => deleteVault('${baseVaultKey}_$tenantId');

  @override
  Future<void> clearAllVaults({String? tenantId}) async {
    _store.clear();
  }
}

/// テスト用インメモリ証憑ストレージ
class _InMemoryReceiptStorage extends ReceiptStorageRepository {
  final Map<String, Uint8List> _blobs = {};

  @override
  Future<String> saveBinary({
    required String tenantId,
    required String blobId,
    required Uint8List bytes,
  }) async {
    _blobs['$tenantId/$blobId'] = bytes;
    return blobId;
  }

  @override
  Future<Uint8List?> loadBinary({
    required String tenantId,
    required String? blobId,
  }) async {
    if (blobId == null) return null;
    return _blobs['$tenantId/$blobId'];
  }

  @override
  Future<void> clearAllBlobs(String tenantId) async {
    _blobs.removeWhere((k, _) => k.startsWith('$tenantId/'));
  }
}

class _InMemoryDeviceStorage extends LocalDeviceSettingsStorage {
  LocalDeviceConfig _config = const LocalDeviceConfig();

  @override
  Future<LocalDeviceConfig> load() async => _config;

  @override
  Future<void> save(LocalDeviceConfig config) async {
    _config = config;
  }
}

class _TestDeviceConfigNotifier extends LocalDeviceConfigNotifier {
  _TestDeviceConfigNotifier(super.storage) {
    state = const LocalDeviceConfig();
  }
}

class _TestSettingsNotifier extends SettingsNotifier {
  _TestSettingsNotifier(
    VaultStorage vault,
    ReceiptStorageRepository receiptRepo,
    LocalDeviceSettingsStorage deviceStorage,
    AppSettings initial,
  ) : super(
        vault,
        receiptRepo,
        StorageDirectoryService(deviceStorage),
        _TestDeviceConfigNotifier(deviceStorage),
      ) {
    state = initial;
  }
}

AppSettings _buildCorporateAppSettings() {
  return AppSettings(
    companyName: '株式会社レイブリック統合テスト',
    tenantId: 'tnt-e2e-flow',
    businessMode: BusinessMode.corporate,
    themeMode: AppThemeMode.navy,
    fiscalEndMonth: 3, // 3月決算（2026年度 = 2026/04/01 〜 2027/03/31）
    members: [
      TenantMember(
        id: 'mem-owner',
        userId: 'owner',
        displayName: '代表取締役',
        employeeName: '佐藤 健一',
        role: UserRole.admin,
      ),
    ],
    activeMemberId: 'mem-owner',
    activeModules: ModuleType.values.toSet(),
    lastUpdatedAt: DateTime(2026, 4, 1),
  );
}

Future<ProviderContainer> _createIntegrationContainer({
  AppSettings? appSettings,
  AccountingSettings? accountingSettings,
}) async {
  final vault = _InMemoryVaultStorage();
  final receiptRepo = _InMemoryReceiptStorage();
  final deviceStorage = _InMemoryDeviceStorage();
  final effectiveAppSettings = appSettings ?? _buildCorporateAppSettings();

  await vault.writeVaultForTenant(
    baseVaultKey: VaultStorage.vaultSettings,
    tenantId: effectiveAppSettings.tenantId,
    data: effectiveAppSettings.toJson(),
  );

  final container = ProviderContainer(
    overrides: [
      vaultStorageProvider.overrideWithValue(vault),
      receiptStorageRepositoryProvider.overrideWithValue(receiptRepo),
      localDeviceSettingsStorageProvider.overrideWithValue(deviceStorage),
      settingsProvider.overrideWith(
        (ref) => _TestSettingsNotifier(
          vault,
          receiptRepo,
          deviceStorage,
          effectiveAppSettings,
        ),
      ),
    ],
  );

  container.read(selectedAccountingFiscalYearProvider.notifier).state = 2026;
  container.read(selectedTaxFiscalYearProvider.notifier).state = 2026;

  // 各プロバイダを初期化して非同期ロード完了を待機
  container.read(settingsProvider);
  container.read(accountingSettingsProvider);
  container.read(manualJournalListProvider);
  container.read(expenseProvider);
  container.read(payrollProvider);
  await Future<void>.delayed(const Duration(milliseconds: 20));

  await container.read(salesRecordListProvider.notifier).loadRecords();
  await container.read(expenseProvider.notifier).loadExpenses();
  await container.read(payrollProvider.notifier).loadAll();

  if (accountingSettings != null) {
    await container
        .read(accountingSettingsProvider.notifier)
        .save(accountingSettings);
  }

  return container;
}

void main() {
  group('🔗 4大業務モジュール横断エンドツーエンド結合テスト', () {
    test('シナリオ①：売上(請求確定・源泉/手数料差引入金消込) ➔ 会計(複式簿記仕訳合成 ＆ P/L・B/S貸借完全一致)', () async {
      final container = await _createIntegrationContainer(
        accountingSettings: AccountingSettings(
          taxAccountingMethod: TaxAccountingMethod.taxExcluded, // 税抜経理
          openingBalancesByYear: {
            2026: const FiscalYearOpeningBalance(
              fiscalYear: 2026,
              bankOpeningBalance: 1000000.0, // 期首普通預金 100万円
              capitalStock: 1000000.0, // 資本金 100万円
            ),
          },
        ),
      );
      addTearDown(container.dispose);

      // 1. 売上伝票を請求確定（税抜 500,000円 + 消費税10% 50,000円 = 税込 550,000円 / 源泉徴収 51,050円）
      final lineItems = [
        SalesItem(
          id: 'item_1',
          itemName: 'システム設計支援',
          quantity: 1,
          unitPrice: 500000.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      ];
      final sub = SalesCalculator.calculateSubtotalAmount(
        lineItems,
        TaxCalculationMode.taxExcluded,
      );
      final tax = SalesCalculator.calculateTaxAmount(
        lineItems,
        TaxCalculationMode.taxExcluded,
      );
      final wht = SalesCalculator.calculateWithholdingTax(
        lineItems,
        TaxCalculationMode.taxExcluded,
      );

      final salesRec = SalesRecord(
        id: 'sal_2026_001',
        displayCode: 'INV-202605-01',
        tenantId: 'tnt-e2e-flow',
        clientId: 'cli_001',
        billingMonth: '2026-05',
        title: '基幹システム設計コンサルティング',
        clientSnapshot: ClientSnapshot(
          clientId: 'cli_001',
          clientName: 'テスト商事株式会社',
          honorific: '御中',
        ),
        invoiceDate: DateTime(2026, 5, 10),
        expectedPayDate: DateTime(2026, 6, 30),
        salesStatus: SalesStatus.billed,
        taxMode: TaxCalculationMode.taxExcluded,
        subtotalAmount: sub,
        taxAmount: tax,
        withholdingTaxAmount: wht,
        totalClaimAmount: sub + tax - wht,
        items: lineItems,
      );

      await container
          .read(salesRecordListProvider.notifier)
          .saveRecord(salesRec);

      // 2. 着金消込を実行（源泉徴収税 51,050円 + 振込手数料 440円 + 実質入金額 498,510円 = 550,000円全額消込）
      final paidSales = salesRec.copyWith(
        salesStatus: SalesStatus.received,
        actualPayDate: DateTime(2026, 6, 30),
        actualReceivedAmount: 498510.0,
        transferFee: 440.0,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_hist_1',
            paidDate: DateTime(2026, 6, 30),
            receivedAmount: 498510.0,
            withholdingTaxAmount: 51050.0,
            transferFee: 440.0,
          ),
        ],
      );
      await container
          .read(salesRecordListProvider.notifier)
          .saveRecord(paidSales);

      // 3. 会計モジュールの財務諸表を検証
      final statements = container.read(fiscalYearFinancialStatementsProvider);

      expect(statements.isBalanced, isTrue, reason: '貸借対照表の借方・貸方が完全一致すること');
      expect(statements.totalSales, 500000.0); // 税抜売上高
      expect(statements.bsAssets['普通預金'], 1498510.0); // 100万 + 498,510円
      expect(statements.bsAssets['仮払税金'], 51050.0); // 源泉徴収税
      expect(statements.bsAssets.containsKey('売掛金'), isFalse); // 売掛金残高ゼロ
      expect(statements.bsLiabilities['仮受消費税'], 50000.0);
    });

    test(
      'シナリオ②：個人立替経費登録 ➔ 給与合算紐づけ ➔ 給与支払完了(paid) ➔ 会計(役員借入金消込 ＆ 経費計上)',
      () async {
        final container = await _createIntegrationContainer(
          accountingSettings: AccountingSettings(
            taxAccountingMethod: TaxAccountingMethod.taxExcluded,
            openingBalancesByYear: {
              2026: const FiscalYearOpeningBalance(
                fiscalYear: 2026,
                bankOpeningBalance: 2000000.0,
                capitalStock: 2000000.0,
              ),
            },
          ),
        );
        addTearDown(container.dispose);

        // 1. 個人立替経費（税込 22,000円 / 税抜 20,000円 + 仮払消費税 2,000円）を本登録
        final exp = ExpenseRecord(
          id: 'exp_flow_01',
          displayCode: 'EXP-20260715-01',
          tenantId: 'tnt-e2e-flow',
          userId: 'owner',
          status: ApprovalStatus.approved,
          date: DateTime(2026, 7, 15),
          title: 'クラウド検証サーバー利用料',
          amount: 22000.0,
          taxRate: 0.10,
          taxAmount: 2000.0,
          category: '通信費',
          vendor: 'AWS Japan',
          isReimbursable: true,
          settlementStatus: SettlementStatus.unsettled,
        );
        await container.read(expenseProvider.notifier).saveExpense(exp);

        // 立替発生時点では役員借入金が 22,000円 計上されていること
        var statements = container.read(fiscalYearFinancialStatementsProvider);
        expect(statements.bsLiabilities['役員借入金'], 22000.0);

        // 2. 2026年7月給与を作成（新規作成のため id: '' を指定）し、立替経費を紐づけ
        final payrollJuly = PayrollRecord(
          id: '',
          displayCode: 'PAY-202607',
          tenantId: 'tnt-e2e-flow',
          userId: 'owner',
          monthKey: '2026-07',
          scheduledPayDate: DateTime(2026, 7, 24),
          baseSalary: 300000.0,
          healthInsurance: 15000.0,
          welfarePension: 27000.0,
          incomeTax: 8000.0,
          payrollStatus: PayrollStatus.planned,
        );
        await container.read(payrollProvider.notifier).saveRecord(payrollJuly);

        await container
            .read(payrollProvider.notifier)
            .linkExpensesToMonth(
              targetUserId: 'owner',
              monthKey: '2026-07',
              expenseIds: ['exp_flow_01'],
              isSingleUserCorp: true,
            );

        final savedPayrollId = container
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.monthKey == '2026-07')
            .id;

        // 3. 給与ステータスを planned -> reserved -> paid へ確定
        await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: savedPayrollId,
              nextStatus: PayrollStatus.reserved,
            );
        await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: savedPayrollId,
              nextStatus: PayrollStatus.paid,
            );

        // 4. 経費が settled(精算済) になり、会計の役員借入金残高が 0円 に消込まれ貸借一致すること
        final updatedExp = container.read(expenseProvider)['exp_flow_01']!;
        expect(updatedExp.settlementStatus, SettlementStatus.settled);
        expect(updatedExp.linkedSalaryId, savedPayrollId);

        statements = container.read(fiscalYearFinancialStatementsProvider);
        expect(statements.isBalanced, isTrue);
        expect(statements.bsLiabilities.containsKey('役員借入金'), isFalse);
        expect(statements.totalPayroll, greaterThanOrEqualTo(300000.0));
        expect(statements.totalExpenses, 20000.0); // 税抜通信費
        expect(statements.bsAssets['仮払消費税'], 2000.0);
        expect(
          statements.bsLiabilities['預り金'],
          greaterThanOrEqualTo(50000.0),
        ); // 15,000 + 27,000 + 8,000
      },
    );

    test('シナリオ③：会計利益・消費税試算 ➔ 納税スケジュール自動生成 ➔ 税額確定・納付完了 ➔ 年度末繰越ロック', () async {
      final container = await _createIntegrationContainer(
        accountingSettings: AccountingSettings(
          taxAccountingMethod: TaxAccountingMethod.taxExcluded,
          openingBalancesByYear: {
            2026: const FiscalYearOpeningBalance(
              fiscalYear: 2026,
              bankOpeningBalance: 5000000.0,
              capitalStock: 5000000.0,
            ),
          },
        ),
      );
      addTearDown(container.dispose);

      // 1. 年間売上 8,000,000円（消費税 800,000円）を着金済で登録し利益を発生させる
      final bigItems = [
        SalesItem(
          id: 'item_big',
          itemName: 'システム開発一式',
          quantity: 1,
          unitPrice: 8000000.0,
          taxCategory: SalesTaxCategory.standard10,
        ),
      ];
      final bigSub = SalesCalculator.calculateSubtotalAmount(
        bigItems,
        TaxCalculationMode.taxExcluded,
      );
      final bigTax = SalesCalculator.calculateTaxAmount(
        bigItems,
        TaxCalculationMode.taxExcluded,
      );

      final bigSales = SalesRecord(
        id: 'sal_2026_big',
        displayCode: 'INV-202610-01',
        tenantId: 'tnt-e2e-flow',
        clientId: 'cli_002',
        billingMonth: '2026-10',
        title: '年間開発業務委託',
        clientSnapshot: ClientSnapshot(
          clientId: 'cli_002',
          clientName: '大手クライアント',
        ),
        invoiceDate: DateTime(2026, 10, 31),
        actualPayDate: DateTime(2026, 11, 30),
        actualReceivedAmount: 8800000.0,
        salesStatus: SalesStatus.received,
        taxMode: TaxCalculationMode.taxExcluded,
        subtotalAmount: bigSub,
        taxAmount: bigTax,
        totalClaimAmount: bigSub + bigTax,
        items: bigItems,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_big',
            paidDate: DateTime(2026, 11, 30),
            receivedAmount: 8800000.0,
          ),
        ],
      );
      await container
          .read(salesRecordListProvider.notifier)
          .saveRecord(bigSales);

      // 2. 納税スケジュールを自動同期 -> 法人税等の試算額が > 0 で自動計算されること
      await container.read(taxPaymentProvider.notifier).syncYearSchedules(2026);
      final taxRecords = container.read(currentYearTaxRecordsProvider);
      expect(taxRecords, isNotEmpty);

      final corpTaxRec = taxRecords.firstWhere(
        (r) =>
            r.taxCategory == TaxCategory.corporateTax &&
            r.paymentType == TaxPaymentType.finalReturn,
      );
      expect(corpTaxRec.estimatedTaxAmount, greaterThan(0.0));

      // 3. 法人税の確定税額を登録し、納付完了(isPaid: true)にする
      final paidCorpTax = corpTaxRec.copyWith(
        isTaxConfirmed: true,
        annualConfirmedTax: 1200000.0,
        actualTaxAmount: 1200000.0,
        isPaid: true,
        paidDate: DateTime(2027, 5, 25),
      );
      final savedOk = await container
          .read(taxPaymentProvider.notifier)
          .saveTaxRecord(paidCorpTax);
      expect(savedOk, isTrue);

      // 4. 2026年度の決算確定・年度末繰越を実行 -> 2026年度がロックされ2027年度期首へ引き継がれること
      final statements2026 = container.read(
        fiscalYearFinancialStatementsProvider,
      );
      expect(statements2026.isBalanced, isTrue);
      expect(statements2026.corporateTaxes, 1200000.0);

      await container
          .read(accountingSettingsProvider.notifier)
          .executeFiscalYearRollover(
            fiscalYear: 2026,
            nextYearOpening: statements2026.nextYearOpeningBalance,
            operatorUserId: 'owner',
          );

      final updatedAccSettings = container.read(accountingSettingsProvider);
      expect(updatedAccSettings.isFiscalYearClosed(2026), isTrue);
      expect(
        updatedAccSettings.getOpeningBalanceForYear(2027).isAutoCarriedOver,
        isTrue,
      );
    });
  });
}
