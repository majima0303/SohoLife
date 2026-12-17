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
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/payroll/payroll_provider.dart';
import 'package:soho_life/features/payroll/payroll_repository.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_detail_page.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_model.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_provider.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_repository.dart';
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

class _TestPayrollNotifier extends PayrollNotifier {
  _TestPayrollNotifier(VaultStorage storage, Ref ref)
    : super(PayrollRepository(storage), ref) {
    state = const PayrollState(records: []);
  }
}

class _FakeYearEndTaxState extends YearEndTaxState {
  final YearEndTaxRecord forcedRecord;

  const _FakeYearEndTaxState({
    required super.selectedYear,
    required super.selectedUserId,
    required super.records,
    required this.forcedRecord,
  });

  @override
  YearEndTaxRecord? get activeRecord => forcedRecord;

  @override
  YearEndTaxState copyWith({
    int? selectedYear,
    String? selectedUserId,
    List<YearEndTaxRecord>? records,
    bool? isLoading,
    String? errorMessage,
  }) {
    return _FakeYearEndTaxState(
      selectedYear: selectedYear ?? this.selectedYear,
      selectedUserId: selectedUserId ?? this.selectedUserId,
      records: records ?? this.records,
      forcedRecord: forcedRecord,
    );
  }
}

class _TestYearEndTaxNotifier extends YearEndTaxNotifier {
  _TestYearEndTaxNotifier(
    VaultStorage storage,
    Ref ref,
    YearEndTaxState initial,
  ) : super(YearEndTaxRepository(storage), ref) {
    state = initial;
  }

  @override
  Future<void> _syncCurrentYearWithPayroll() async {}

  @override
  void selectUser(String userId) {
    if (userId.isEmpty) return;
    state = state.copyWith(selectedUserId: userId);
  }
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

  YearEndTaxState createTaxState(String targetUserId) {
    final rec = YearEndTaxRecord(
      id: 'yet-2026-$targetUserId',
      tenantId: 'tenant-test',
      userId: targetUserId,
      employeeName: 'テスト対象者',
      yearKey: '2026',
      targetMonth: TaxAdjustmentTargetMonth.decemberPayroll,
      totalGrossIncome: 5000000,
      totalWithheldTax: 150000,
      workflowStatus: YearEndTaxStatus.draft,
    );
    return _FakeYearEndTaxState(
      selectedYear: 2026,
      selectedUserId: targetUserId,
      records: [rec],
      forcedRecord: rec,
    );
  }

  Widget buildSubject({
    required AppSettings settings,
    required YearEndTaxState taxState,
  }) {
    final storage = _MemoryVaultStorage();
    return ProviderScope(
      overrides: [
        settingsProvider.overrideWith((ref) => _TestSettingsNotifier(settings)),
        accountingSettingsProvider.overrideWith(
          (ref) => _TestAccountingSettingsNotifier(storage),
        ),
        payrollProvider.overrideWith(
          (ref) => _TestPayrollNotifier(storage, ref),
        ),
        yearEndTaxProvider.overrideWith(
          (ref) => _TestYearEndTaxNotifier(storage, ref, taxState),
        ),
      ],
      child: const MaterialApp(home: YearEndTaxDetailPage()),
    );
  }

  group('RBAC 画面制御テスト: YearEndTaxDetailPage', () {
    testWidgets('member ロール時は他メンバー切替ピルが非表示かつUID非露出', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: normalMember.id,
      );
      final taxState = createTaxState(normalMember.userId);

      await tester.pumpWidget(
        buildSubject(settings: settings, taxState: taxState),
      );
      await tester.pumpAndSettle();

      // 他メンバー切替ピルは非表示
      expect(find.text('対象:'), findsNothing);
      expect(find.text('山田太郎'), findsNothing);
      // 内部UIDが一切画面に露出していないこと
      expect(find.textContaining('uid-secret-'), findsNothing);
    });

    testWidgets('admin ロールかつ2名以上時は対象者切替ピルが表示され切替可能', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: adminMember.id,
      );
      final taxState = createTaxState(adminMember.userId);

      await tester.pumpWidget(
        buildSubject(settings: settings, taxState: taxState),
      );
      await tester.pumpAndSettle();

      // 対象者切替ピル（SohoTargetUserSelectorPill）が表示されること
      expect(find.text('対象:'), findsOneWidget);
      expect(find.text('山田太郎'), findsOneWidget);
      expect(find.text('鈴木一般'), findsOneWidget);
      expect(find.textContaining('uid-secret-'), findsNothing);

      // メンバー切替タップが動作すること
      await tester.tap(find.text('鈴木一般'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uid-secret-'), findsNothing);
    });
  });
}
