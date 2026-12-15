import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/core/vault/receipt_storage_repository.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/accounting_provider.dart';
import 'package:soho_life/features/accounting/accounting_repository.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/expense/expense_provider.dart';
import 'package:soho_life/features/expense/expense_repository.dart';
import 'package:soho_life/features/payroll/payroll_detail_page.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/payroll/payroll_provider.dart';
import 'package:soho_life/features/payroll/payroll_repository.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/core/vault/local_device_settings_storage.dart';
import 'package:soho_life/core/vault/storage_directory_provider.dart';

class _MemoryVaultStorage extends VaultStorage {
  final Map<String, Map<String, dynamic>> _store = {};

  @override
  Future<Map<String, dynamic>?> readVault(String vaultKey) async =>
      _store[vaultKey];

  @override
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    _store[vaultKey] = Map<String, dynamic>.from(data);
  }
}

class _MemoryDeviceStorage extends LocalDeviceSettingsStorage {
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
  factory _TestSettingsNotifier(AppSettings initial) {
    final deviceStorage = _MemoryDeviceStorage();
    return _TestSettingsNotifier._(
      initial,
      deviceStorage,
      StorageDirectoryService(deviceStorage),
      _TestDeviceConfigNotifier(deviceStorage),
    );
  }

  _TestSettingsNotifier._(
    AppSettings initial,
    _MemoryDeviceStorage deviceStorage,
    StorageDirectoryService dirService,
    LocalDeviceConfigNotifier configNotifier,
  ) : super(
        _MemoryVaultStorage(),
        ReceiptStorageRepository(),
        dirService,
        configNotifier,
      ) {
    state = initial;
  }
}

class _TestAccountingSettingsNotifier extends AccountingSettingsNotifier {
  _TestAccountingSettingsNotifier(VaultStorage storage)
    : super(AccountingRepository(storage)) {
    state = AccountingSettings();
  }
}

class _TestExpenseNotifier extends ExpenseNotifier {
  _TestExpenseNotifier(VaultStorage storage, Ref ref)
    : super(ExpenseRepository(storage), ref) {
    state = const <String, ExpenseRecord>{};
  }
}

class _TestPayrollNotifier extends PayrollNotifier {
  _TestPayrollNotifier(VaultStorage storage, Ref ref, PayrollState initial)
    : super(PayrollRepository(storage), ref) {
    state = initial;
  }

  @override
  Future<void> loadAll() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const adminMember = TenantMember(
    id: 'mem-admin',
    userId: 'uid-secret-admin-001',
    displayName: '山田太郎',
    employeeName: '山田 太郎',
    role: UserRole.admin,
  );
  const normalMember = TenantMember(
    id: 'mem-staff',
    userId: 'uid-secret-staff-003',
    displayName: '鈴木一般',
    employeeName: '鈴木 一郎',
    role: UserRole.member,
  );

  AppSettings createSettings({
    required List<TenantMember> members,
    required String activeMemberId,
  }) {
    return AppSettings(
      companyName: 'テスト株式会社',
      tenantId: 'tenant-test',
      members: members,
      activeMemberId: activeMemberId,
      businessMode: BusinessMode.corporate,
      themeMode: AppThemeMode.navy,
      activeModules: ModuleType.values.toSet(),
      lastUpdatedAt: DateTime(2026, 4, 1),
    );
  }

  PayrollState createPayrollState() {
    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final ym = monthKey.replaceAll('-', '');
    return PayrollState(
      records: [
        PayrollRecord(
          id: 'pay-admin-1',
          displayCode: 'PAY-$ym',
          tenantId: 'tenant-test',
          userId: adminMember.userId,
          employeeName: adminMember.employeeName,
          monthKey: monthKey,
          scheduledPayDate: DateTime(now.year, now.month, 25),
          baseSalary: 500000,
          payrollStatus: PayrollStatus.planned,
        ),
        PayrollRecord(
          id: 'pay-staff-1',
          displayCode: 'PAY-$ym',
          tenantId: 'tenant-test',
          userId: normalMember.userId,
          employeeName: normalMember.employeeName,
          monthKey: monthKey,
          scheduledPayDate: DateTime(now.year, now.month, 25),
          baseSalary: 300000,
          payrollStatus: PayrollStatus.planned,
        ),
      ],
    );
  }

  Widget buildSubject({
    required AppSettings settings,
    required PayrollState payrollState,
  }) {
    final storage = _MemoryVaultStorage();
    return ProviderScope(
      overrides: [
        settingsProvider.overrideWith((ref) => _TestSettingsNotifier(settings)),
        accountingSettingsProvider.overrideWith(
          (ref) => _TestAccountingSettingsNotifier(storage),
        ),
        expenseProvider.overrideWith(
          (ref) => _TestExpenseNotifier(storage, ref),
        ),
        payrollProvider.overrideWith(
          (ref) => _TestPayrollNotifier(storage, ref, payrollState),
        ),
      ],
      child: const MaterialApp(home: PayrollDetailPage(fiscalEndMonth: 3)),
    );
  }

  group('RBAC 画面制御テスト: PayrollDetailPage', () {
    testWidgets('member ロール時は対象者切替ピル非表示・編集ロック・UID非露出', (tester) async {
      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: normalMember.id,
      );

      await tester.pumpWidget(
        buildSubject(settings: settings, payrollState: createPayrollState()),
      );
      await tester.pumpAndSettle();

      // 他メンバー切替ピルは非表示
      expect(find.text('対象:'), findsNothing);
      expect(find.text('山田太郎'), findsNothing);

      // 管理者専用アクション（編集ボタン・一括生成）は非表示
      expect(find.textContaining('編集'), findsNothing);
      expect(find.textContaining('年度分を一括生成'), findsNothing);

      // 内部UIDが画面に一切露出していないこと
      expect(find.textContaining('uid-secret-'), findsNothing);
    });

    testWidgets('admin ロールかつ2名以上時は対象者切替ピルが表示され切替可能', (tester) async {
      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: adminMember.id,
      );

      await tester.pumpWidget(
        buildSubject(settings: settings, payrollState: createPayrollState()),
      );
      await tester.pumpAndSettle();

      expect(find.text('対象:'), findsOneWidget);
      expect(find.text('山田太郎'), findsOneWidget);
      expect(find.text('鈴木一般'), findsOneWidget);
      expect(find.textContaining('uid-secret-'), findsNothing);

      await tester.tap(find.text('鈴木一般'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uid-secret-'), findsNothing);
    });
  });
}
