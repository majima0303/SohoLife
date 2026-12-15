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
import 'package:soho_life/features/payroll/payroll_repository.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_provider.dart';

/// テスト用インメモリ端末設定ストレージ
class InMemoryLocalDeviceSettingsStorage extends LocalDeviceSettingsStorage {
  LocalDeviceConfig _config = const LocalDeviceConfig();

  Future<LocalDeviceConfig> load() async => _config;

  Future<void> save(LocalDeviceConfig config) async {
    _config = config;
  }
}

class _TestDeviceConfigNotifier extends LocalDeviceConfigNotifier {
  _TestDeviceConfigNotifier(super.storage) {
    state = const LocalDeviceConfig();
  }
}

class _SyncTestSettingsNotifier extends SettingsNotifier {
  _SyncTestSettingsNotifier(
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

/// テスト用インメモリ 9-Vault ストレージ（実機のファイルI/Oを完全バイパス）
class InMemoryVaultStorage extends VaultStorage {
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

/// テスト用インメモリ バイナリストレージ
class InMemoryReceiptStorageRepository extends ReceiptStorageRepository {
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

void main() {
  Future<ProviderContainer> createSeededContainer({
    required AppSettings initialAppSettings,
    AccountingSettings? initialAccountingSettings,
    Map<String, ExpenseRecord>? initialExpenses,
    List<PayrollRecord>? initialPayrolls,
    List<YearEndTaxRecord>? initialYearEndRecords,
  }) async {
    final vault = InMemoryVaultStorage();
    final receiptRepo = InMemoryReceiptStorageRepository();
    final deviceStorage = InMemoryLocalDeviceSettingsStorage();

    await vault.writeVaultForTenant(
      baseVaultKey: VaultStorage.vaultSettings,
      tenantId: initialAppSettings.tenantId,
      data: initialAppSettings.toJson(),
    );

    final container = ProviderContainer(
      overrides: [
        vaultStorageProvider.overrideWithValue(vault),
        receiptStorageRepositoryProvider.overrideWithValue(receiptRepo),
        localDeviceSettingsStorageProvider.overrideWithValue(deviceStorage),
        settingsProvider.overrideWith(
          (ref) => _SyncTestSettingsNotifier(
            vault,
            receiptRepo,
            deviceStorage,
            initialAppSettings,
          ),
        ),
      ],
    );

    addTearDown(container.dispose);

    // 1. 初期プロバイダの生成とマイクロタスク消化
    container.read(settingsProvider);
    container.read(accountingSettingsProvider);
    container.read(manualJournalListProvider);
    container.read(expenseProvider);
    container.read(payrollProvider);
    container.read(yearEndTaxProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    // 2. シードデータをロック設定前に各Notifier / Repository経由で投入
    if (initialExpenses != null) {
      for (final exp in initialExpenses.values) {
        await container.read(expenseProvider.notifier).saveExpense(exp);
      }
    }
    if (initialPayrolls != null) {
      await container.read(payrollRepositoryProvider).saveAll((
        settings: const PayrollSettings(),
        masters: const {},
        records: initialPayrolls,
      ));
      await container.read(payrollProvider.notifier).loadAll();
    }
    if (initialYearEndRecords != null) {
      for (final yeta in initialYearEndRecords) {
        await container.read(yearEndTaxProvider.notifier).saveDraft(yeta);
      }
    }

    // 3. 最後に確定済み過年度などの会計設定を保存
    if (initialAccountingSettings != null) {
      await container
          .read(accountingSettingsProvider.notifier)
          .save(initialAccountingSettings);
    }

    return container;
  }

  AppSettings createCorporateSettings({
    String activeMemberId = 'mem-owner',
    List<TenantMember>? members,
  }) {
    final defaultMembers =
        members ??
        [
          TenantMember(
            id: 'mem-owner',
            userId: 'owner',
            displayName: '代表取締役',
            employeeName: '山田 太郎',
            role: UserRole.admin,
          ),
        ];
    return AppSettings(
      companyName: '株式会社SOHOテスト',
      tenantId: 'tnt-test-integration',
      businessMode: BusinessMode.corporate,
      themeMode: AppThemeMode.navy,
      fiscalEndMonth: 3,
      members: defaultMembers,
      activeMemberId: activeMemberId,
      activeModules: ModuleType.values.toSet(),
      lastUpdatedAt: DateTime(2026, 4, 1),
    );
  }

  group('モジュール間連携・過年度ロック・還流結合テスト', () {
    test('過年度ロックガード：確定済み過年度に属する経費・特例仕訳・給与の追加/編集/削除が完全ブロックされること', () async {
      final closedExpense = ExpenseRecord(
        id: 'exp_2025',
        displayCode: 'EXP-20260315-01',
        status: ApprovalStatus.approved,
        date: DateTime(2026, 3, 15),
        title: '過年度会議費',
        amount: 3300.0,
        taxRate: 0.10,
        taxAmount: 300.0,
        category: '会議費',
        vendor: 'カフェ',
      );
      final closedPayroll = PayrollRecord(
        id: 'pay_2025',
        displayCode: 'PAY-202603',
        userId: 'owner',
        monthKey: '2026-03',
        scheduledPayDate: DateTime(2026, 3, 25),
        baseSalary: 500000.0,
        payrollStatus: PayrollStatus.planned,
      );

      final container = await createSeededContainer(
        initialAppSettings: createCorporateSettings(),
        initialAccountingSettings: AccountingSettings(
          closedFiscalYears: const [
            2025,
          ], // 2025年度（2025/04/01〜2026/03/31）を確定ロック
        ),
        initialExpenses: {'exp_2025': closedExpense},
        initialPayrolls: [closedPayroll],
      );

      // 1. 過年度の経費削除がブロックされること
      await container.read(expenseProvider.notifier).deleteExpense('exp_2025');
      expect(container.read(expenseProvider).containsKey('exp_2025'), isTrue);

      // 2. 過年度日付の特例仕訳追加がブロックされること
      await container
          .read(manualJournalListProvider.notifier)
          .saveEntry(
            ManualJournalEntry(
              id: 'mj_2025',
              displayCode: 'JRN-20260331-01',
              date: DateTime(2026, 3, 31),
              debitAccount: '消耗品費',
              debitAmount: 1000.0,
              creditAccount: '普通預金',
              creditAmount: 1000.0,
              description: '過年度仕訳テスト',
            ),
          );
      expect(container.read(manualJournalListProvider), isEmpty);

      // 3. 過年度給与のステータス遷移がブロックされ理由メッセージが返ること
      final blockMsg = await container
          .read(payrollProvider.notifier)
          .transitionStatus(
            recordId: 'pay_2025',
            nextStatus: PayrollStatus.reserved,
          );
      expect(blockMsg, isNotNull);
      expect(blockMsg, contains('確定年度'));
    });

    test(
      '経費⇔給与連動（1人法人）：立替経費の紐づけ合算・支払完了(paid)時の一斉消込(settled)・管理者ロールバック解除が連動すること',
      () async {
        final exp1 = ExpenseRecord(
          id: 'exp_r1',
          displayCode: 'EXP-20260510-01',
          userId: 'owner',
          status: ApprovalStatus.approved,
          date: DateTime(2026, 5, 10),
          title: '新幹線代',
          amount: 14000.0,
          taxRate: 0.10,
          taxAmount: 1272.0,
          category: '旅費交通費',
          vendor: 'JR東日本',
          isReimbursable: true,
          settlementStatus: SettlementStatus.unsettled,
        );
        final exp2 = ExpenseRecord(
          id: 'exp_r2',
          displayCode: 'EXP-20260512-02',
          userId: 'owner',
          status: ApprovalStatus.approved,
          date: DateTime(2026, 5, 12),
          title: '技術書籍代',
          amount: 3300.0,
          taxRate: 0.10,
          taxAmount: 300.0,
          category: '新聞図書費',
          vendor: '技術書店',
          isReimbursable: true,
          settlementStatus: SettlementStatus.unsettled,
        );
        final payroll202605 = PayrollRecord(
          id: 'pay_202605',
          displayCode: 'PAY-202605',
          userId: 'owner',
          monthKey: '2026-05',
          scheduledPayDate: DateTime(2026, 5, 25),
          baseSalary: 400000.0,
          healthInsurance: 20000.0,
          welfarePension: 36600.0,
          incomeTax: 10000.0,
          payrollStatus: PayrollStatus.planned,
        );

        final container = await createSeededContainer(
          initialAppSettings: createCorporateSettings(),
          initialExpenses: {'exp_r1': exp1, 'exp_r2': exp2},
          initialPayrolls: [payroll202605],
        );

        // 1. 給与月へ立替経費2件を紐づけ -> 非課税立替精算額 17,300円 が自動合算されること
        await container
            .read(payrollProvider.notifier)
            .linkExpensesToMonth(
              targetUserId: 'owner',
              monthKey: '2026-05',
              expenseIds: ['exp_r1', 'exp_r2'],
              isSingleUserCorp: true,
            );

        final linkedPayroll = container
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.id == 'pay_202605');
        expect(linkedPayroll.reimbursedExpenseTotal, 17300.0);
        expect(
          linkedPayroll.settledExpenseIds,
          containsAll(['exp_r1', 'exp_r2']),
        );

        // 2. planned -> reserved -> paid へ遷移すると、紐づけ経費が一斉消込(settled)されること
        final err1 = await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: 'pay_202605',
              nextStatus: PayrollStatus.reserved,
            );
        expect(err1, isNull);

        final err2 = await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: 'pay_202605',
              nextStatus: PayrollStatus.paid,
            );
        expect(err2, isNull);

        final expMapAfterPaid = container.read(expenseProvider);
        expect(
          expMapAfterPaid['exp_r1']!.settlementStatus,
          SettlementStatus.settled,
        );
        expect(
          expMapAfterPaid['exp_r2']!.settlementStatus,
          SettlementStatus.settled,
        );
        expect(expMapAfterPaid['exp_r1']!.settlementId, isNotNull);

        // 3. 管理者ロールバック（paid -> planned）で経費の消込も連動解除されること
        final rollbackErr = await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: 'pay_202605',
              nextStatus: PayrollStatus.planned,
            );
        expect(rollbackErr, isNull);

        final expMapAfterRollback = container.read(expenseProvider);
        expect(
          expMapAfterRollback['exp_r1']!.settlementStatus,
          SettlementStatus.payrollLinked,
        );
        expect(
          expMapAfterRollback['exp_r2']!.settlementStatus,
          SettlementStatus.payrollLinked,
        );
        expect(expMapAfterRollback['exp_r1']!.settlementId, isNull);
      },
    );

    test(
      'マルチユーザー時の安全ガード：承認待ち(pending)の立替経費が残る場合は振込予約(reserved)遷移がブロックされること',
      () async {
        final multiSettings = createCorporateSettings(
          activeMemberId: 'mem-owner',
          members: [
            TenantMember(
              id: 'mem-owner',
              userId: 'owner',
              displayName: '代表取締役',
              role: UserRole.admin,
            ),
            TenantMember(
              id: 'mem-staff-01',
              userId: 'staff_01',
              displayName: '開発メンバー',
              role: UserRole.member,
            ),
          ],
        );
        final staffExpense = ExpenseRecord(
          id: 'exp_staff_01',
          displayCode: 'EXP-20260610-01',
          userId: 'staff_01',
          status: ApprovalStatus.approved,
          date: DateTime(2026, 6, 10),
          title: '客先訪問交通費',
          amount: 1500.0,
          taxRate: 0.10,
          taxAmount: 136.0,
          category: '旅費交通費',
          vendor: 'メトロ',
          isReimbursable: true,
          settlementStatus: SettlementStatus.unsettled,
        );
        final staffPayroll = PayrollRecord(
          id: 'pay_staff_202606',
          displayCode: 'PAY-202606',
          userId: 'staff_01',
          monthKey: '2026-06',
          scheduledPayDate: DateTime(2026, 6, 25),
          baseSalary: 300000.0,
          payrollStatus: PayrollStatus.planned,
        );

        final container = await createSeededContainer(
          initialAppSettings: multiSettings,
          initialExpenses: {'exp_staff_01': staffExpense},
          initialPayrolls: [staffPayroll],
        );

        // 1. マルチユーザーモード(isSingleUserCorp: false)で紐づけすると経費が pending になること
        await container
            .read(payrollProvider.notifier)
            .linkExpensesToMonth(
              targetUserId: 'staff_01',
              monthKey: '2026-06',
              expenseIds: ['exp_staff_01'],
              isSingleUserCorp: false,
            );
        expect(
          container.read(expenseProvider)['exp_staff_01']!.status,
          ApprovalStatus.pending,
        );

        // 2. pending のまま reserved へ進めようとするとガードブロックされること
        final blocked = await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: 'pay_staff_202606',
              nextStatus: PayrollStatus.reserved,
            );
        expect(blocked, isNotNull);
        expect(blocked, contains('承認待ち'));

        // 3. 経理/管理者が給与側の一括承認(approveLinkedExpenses)を実行すると reserved 遷移が許可されること
        await container
            .read(payrollProvider.notifier)
            .approveLinkedExpenses(
              payrollRecordId: 'pay_staff_202606',
              expenseIds: ['exp_staff_01'],
            );
        final allowed = await container
            .read(payrollProvider.notifier)
            .transitionStatus(
              recordId: 'pay_staff_202606',
              nextStatus: PayrollStatus.reserved,
            );
        expect(allowed, isNull);
      },
    );

    test(
      '年末調整自動還流：12月給与が未確定(planned)なら12月給与へ還流され、既確定(paid)なら翌年1月給与へ自動繰越還流されること',
      () async {
        final currentYear = DateTime.now().year;

        // ケースA：12月給与が planned（未確定）の場合 -> 当年12月給与へ還流
        final payDecPlanned = PayrollRecord(
          id: 'pay_${currentYear}12',
          displayCode: 'PAY-${currentYear}12',
          userId: 'owner',
          monthKey: '$currentYear-12',
          scheduledPayDate: DateTime(2099, 12, 25), // 締切5営業日前より十分前となる未来日付
          baseSalary: 500000.0,
          healthInsurance: 30000.0,
          welfarePension: 45000.0,
          incomeTax: 20000.0,
          payrollStatus: PayrollStatus.planned,
        );

        final payJanNext = PayrollRecord(
          id: 'pay_${currentYear + 1}01',
          displayCode: 'PAY-${currentYear + 1}01',
          userId: 'owner',
          monthKey: '${currentYear + 1}-01',
          scheduledPayDate: DateTime(2100, 1, 25),
          baseSalary: 500000.0,
          payrollStatus: PayrollStatus.planned,
        );
        final yetaRecord = YearEndTaxRecord(
          id: 'yeta_$currentYear',
          displayCode: 'YET-$currentYear',
          userId: 'owner',
          yearKey: currentYear.toString(),
          totalGrossIncome: 6000000.0,
          totalSocialInsurance: 900000.0,
          totalWithheldTax: 240000.0,
          lifeInsuranceDeduction: 40000.0,
          workflowStatus: YearEndTaxStatus.pendingApproval,
        );

        final containerA = await createSeededContainer(
          initialAppSettings: createCorporateSettings(),
          initialPayrolls: [payDecPlanned, payJanNext],
          initialYearEndRecords: [yetaRecord],
        );

        final targetA = containerA.read(yearEndTaxProvider).activeRecord!;
        await containerA
            .read(yearEndTaxProvider.notifier)
            .approveAndReflectToPayroll(targetA, approverUserId: 'owner');

        final decAfterA = containerA
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.monthKey == '$currentYear-12');
        final janAfterA = containerA
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.monthKey == '${currentYear + 1}-01');
        final yetaAfterA = containerA.read(yearEndTaxProvider).activeRecord!;

        expect(yetaAfterA.workflowStatus, YearEndTaxStatus.completed);
        expect(
          yetaAfterA.targetMonth,
          TaxAdjustmentTargetMonth.decemberPayroll,
        );
        expect(decAfterA.yearEndTaxAdjustment, yetaAfterA.adjustmentAmount);
        expect(janAfterA.yearEndTaxAdjustment, 0.0);

        // ケースB：12月給与が既に paid（支払完了）の場合 -> 翌年1月給与へ自動繰越還流
        final payDecPaid = payDecPlanned.copyWith(
          payrollStatus: PayrollStatus.paid,
        );

        final containerB = await createSeededContainer(
          initialAppSettings: createCorporateSettings(),
          initialPayrolls: [payDecPaid, payJanNext],
          initialYearEndRecords: [yetaRecord],
        );

        final targetB = containerB.read(yearEndTaxProvider).activeRecord!;
        await containerB
            .read(yearEndTaxProvider.notifier)
            .approveAndReflectToPayroll(targetB, approverUserId: 'owner');

        final decAfterB = containerB
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.monthKey == '$currentYear-12');
        final janAfterB = containerB
            .read(payrollProvider)
            .records
            .firstWhere((r) => r.monthKey == '${currentYear + 1}-01');
        final yetaAfterB = containerB.read(yearEndTaxProvider).activeRecord!;

        expect(
          yetaAfterB.targetMonth,
          TaxAdjustmentTargetMonth.nextJanuaryPayroll,
        );
        expect(decAfterB.yearEndTaxAdjustment, 0.0);
        expect(janAfterB.yearEndTaxAdjustment, yetaAfterB.adjustmentAmount);
        expect(yetaAfterB.alreadyReflectedAmount, yetaAfterB.adjustmentAmount);
      },
    );
  });
}
