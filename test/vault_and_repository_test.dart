import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/core/vault/local_device_settings_storage.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/accounting_repository.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/expense/expense_repository.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/payroll/payroll_repository.dart';
import 'package:soho_life/features/sales/sales_model.dart';
import 'package:soho_life/features/sales/sales_repository.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_repository.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_repository.dart';

/// 一時ディレクトリを使った実ファイルI/O検証用 VaultStorage
class _TempDirVaultStorage extends VaultStorage {
  final Directory rootDir;
  _TempDirVaultStorage(this.rootDir);

  @override
  Future<Directory> getVaultDirectory() async {
    final vaultDir = Directory('${rootDir.path}/soho_life_vaults');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    return vaultDir;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;
  late _TempDirVaultStorage vault;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('soho_vault_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (MethodCall call) async {
          return tempDir.path;
        });
    vault = _TempDirVaultStorage(tempDir);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('VaultStorage スキーマバージョニング ＆ テナント一意ファイルテスト', () {
    test(
      'writeVaultForTenant: テナント一意ファイル名で保存され __schemaVersion が自動付与されること',
      () async {
        const tenantId = 'tnt_test_001';
        await vault.writeVaultForTenant(
          baseVaultKey: VaultStorage.vaultExpenses,
          tenantId: tenantId,
          data: {
            'records': {
              'exp_1': {'title': 'テスト経費'},
            },
          },
        );

        final expectedFile = File(
          '${tempDir.path}/soho_life_vaults/vault_expenses_tnt_test_001.json',
        );
        expect(await expectedFile.exists(), isTrue);

        final rawJson = jsonDecode(
          await expectedFile.readAsString(),
        ) as Map<String, dynamic>;
        expect(
          rawJson[VaultStorage.schemaVersionKey],
          VaultStorage.currentVaultSchemaVersion,
        );
        expect(rawJson['records']['exp_1']['title'], 'テスト経費');

        final loaded = await vault.readVaultForTenant(
          baseVaultKey: VaultStorage.vaultExpenses,
          tenantId: tenantId,
        );
        expect(loaded, isNotNull);
        expect(
          loaded![VaultStorage.schemaVersionKey],
          VaultStorage.currentVaultSchemaVersion,
        );
      },
    );

    test(
      'readVaultForTenant: __schemaVersion 未記載の旧JSONも後方互換で正常に読み込めること',
      () async {
        const tenantId = 'tnt_legacy_001';
        final vaultDir = await vault.getVaultDirectory();
        final legacyFile = File('${vaultDir.path}/vault_sales_$tenantId.json');
        await legacyFile.writeAsString(
          jsonEncode({
            'records': {
              'sal_1': {'title': 'レガシー案件'},
            },
          }),
        );

        final loaded = await vault.readVaultForTenant(
          baseVaultKey: VaultStorage.vaultSales,
          tenantId: tenantId,
        );
        expect(loaded, isNotNull);
        expect(loaded!['records']['sal_1']['title'], 'レガシー案件');
      },
    );

    test(
      '上位スキーマバージョン保護: currentVaultSchemaVersion より大きいファイルは自動上書きされないこと',
      () async {
        const tenantId = 'tnt_future_001';
        final vaultDir = await vault.getVaultDirectory();
        final futureFile = File(
          '${vaultDir.path}/vault_settings_$tenantId.json',
        );
        final futureVersion = VaultStorage.currentVaultSchemaVersion + 99;

        await futureFile.writeAsString(
          jsonEncode({
            VaultStorage.schemaVersionKey: futureVersion,
            'companyName': '上位バージョン会社',
          }),
        );

        // 上書き書き込みを試みても上位バージョンファイルが保護されること
        await vault.writeVaultForTenant(
          baseVaultKey: VaultStorage.vaultSettings,
          tenantId: tenantId,
          data: {'companyName': '下位からの上書き試行'},
        );

        final afterRaw =
            jsonDecode(await futureFile.readAsString()) as Map<String, dynamic>;
        expect(afterRaw['companyName'], '上位バージョン会社');
        expect(afterRaw[VaultStorage.schemaVersionKey], futureVersion);
      },
    );
  });

  group('LocalDeviceConfig 端末ローカル設定テスト', () {
    test('初期状態・APIキー保持・クラウドディレクトリ設定と解除が正しく動作すること', () {
      const initial = LocalDeviceConfig(
        geminiApiKey: 'AIzaSyTestKey123',
        cloudDriveDirectoryPath: 'C:/Users/Test/GoogleDrive/SOHO',
      );

      expect(initial.geminiApiKey, 'AIzaSyTestKey123');
      expect(initial.cloudDriveDirectoryPath, 'C:/Users/Test/GoogleDrive/SOHO');

      final updated = initial.copyWith(geminiApiKey: 'AIzaSyUpdatedKey456');
      expect(updated.geminiApiKey, 'AIzaSyUpdatedKey456');
      expect(updated.cloudDriveDirectoryPath, 'C:/Users/Test/GoogleDrive/SOHO');

      const disconnected = LocalDeviceConfig(geminiApiKey: 'AIzaSyTestKey123');
      expect(disconnected.isCloudDriveActive, isFalse);
      expect(disconnected.cloudDriveDirectoryPath, isEmpty);
      expect(disconnected.geminiApiKey, 'AIzaSyTestKey123');
    });
  });

  group('共通リポジトリ標準インターフェース (BaseRepository) CRUD 契約テスト', () {
    const tenantId = 'tnt_repo_contract';

    test('ExpenseRepository: SohoRecordRepository / SohoSettingsRepository 標準CRUDが動作すること', () async {
      final repo = ExpenseRepository(vault, tenantId: tenantId);

      // 1. Settings 保存・読み込み
      final defaultSettings = ExpenseSettings();
      final updatedCategories = [...defaultSettings.categories, '接待交際費'];
      await repo.saveSettings(
        defaultSettings.copyWith(categories: updatedCategories),
      );
      final loadedSettings = await repo.loadSettings();
      expect(loadedSettings.categories, contains('接待交際費'));

      // 2. Record 保存・一覧取得・論理削除
      final rec = ExpenseRecord(
        id: 'exp_contract_1',
        displayCode: 'EXP-0001',
        status: ApprovalStatus.approved,
        date: DateTime(2026, 6, 1),
        title: 'テスト書籍',
        amount: 2200,
        taxRate: 0.10,
        taxAmount: 200,
        category: '新聞図書費',
        vendor: '書店',
      );
      await repo.saveRecord(rec);
      final list1 = await repo.loadAllRecords();
      expect(list1.length, 1);
      expect(list1.first.id, 'exp_contract_1');

      await repo.deleteRecord('exp_contract_1');
      final list2 = await repo.loadAllRecords();
      expect(list2, isEmpty);
    });

    test(
      'SalesRepository & AccountingRepository: 標準CRUDメソッドがテナント分離で動作すること',
      () async {
        final salesRepo = SalesRepository(vault, tenantId: tenantId);
        await salesRepo.saveSettings(SalesSettings());
        final loadedSalesSettings = await salesRepo.loadSettings();
        expect(loadedSalesSettings, isNotNull);

        final accRepo = AccountingRepository(vault, tenantId: tenantId);
        await accRepo.saveSettings(AccountingSettings());
        final loadedAccSettings = await accRepo.loadSettings();
        expect(loadedAccSettings, isNotNull);
      },
    );

    test('YearEndTaxRepository / PayrollRepository / TaxPaymentRepository の標準契約が動作すること', () async {
      // 1. YearEndTaxRepository (SohoRecordRepository)
      final yetaRepo = YearEndTaxRepository(vault, tenantId: tenantId);
      await yetaRepo.saveRecord(
        YearEndTaxRecord(
          id: 'yet_contract_1',
          displayCode: 'YET-2026',
          yearKey: '2026',
          totalGrossIncome: 5000000,
        ),
      );
      expect((await yetaRepo.loadAllRecords()).length, 1);
      await yetaRepo.deleteRecord('yet_contract_1');
      expect(await yetaRepo.loadAllRecords(), isEmpty);

      // 2. PayrollRepository (SohoAggregateRepository<PayrollBundle>)
      final payrollRepo = PayrollRepository(vault, tenantId: tenantId);
      await payrollRepo.saveAll((
        settings: const PayrollSettings(payDay: 20),
        masters: const {},
        records: [
          PayrollRecord(
            id: 'pay_contract_1',
            displayCode: 'PAY-202606',
            monthKey: '2026-06',
            scheduledPayDate: DateTime(2026, 6, 19),
            baseSalary: 300000,
          ),
        ],
      ));
      final loadedPayroll = await payrollRepo.loadAll();
      expect(loadedPayroll.settings.payDay, 20);
      expect(loadedPayroll.records.length, 1);

      // 3. TaxPaymentRepository (SohoAggregateRepository<TaxPaymentBundle>)
      final taxRepo = TaxPaymentRepository(vault, tenantId: tenantId);
      await taxRepo.saveAll((
        settings: const TaxPaymentSettings(isSpecialWithholdingProvision: true),
        records: [
          TaxPaymentRecord(
            id: 'tax_contract_1',
            displayCode: 'TAX-2026-01',
            targetFiscalYear: 2026,
            taxCategory: TaxCategory.corporateTax,
            paymentType: TaxPaymentType.finalReturn,
            isApplicable: true,
            targetPeriod: '2026年度',
            dueDate: DateTime(2027, 5, 31),
          ),
        ],
      ));
      final loadedTax = await taxRepo.loadAll();
      expect(loadedTax.settings.isSpecialWithholdingProvision, isTrue);
      expect(loadedTax.records.length, 1);
    });
  });
}
