import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/core/vault/receipt_storage_repository.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/accounting_provider.dart';
import 'package:soho_life/features/accounting/accounting_repository.dart';
import 'package:soho_life/features/expense/expense_detail_page.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/expense/expense_provider.dart';
import 'package:soho_life/features/expense/expense_repository.dart';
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
  _TestAccountingSettingsNotifier(
    VaultStorage storage, {
    List<int> closedFiscalYears = const [],
  }) : super(AccountingRepository(storage)) {
    state = AccountingSettings(closedFiscalYears: closedFiscalYears);
  }

  @override
  Future<void> load() async {}
}

class _TestExpenseNotifier extends ExpenseNotifier {
  _TestExpenseNotifier(
    VaultStorage storage,
    Ref ref,
    Map<String, ExpenseRecord> initial,
  ) : super(ExpenseRepository(storage), ref) {
    state = initial;
  }

  @override
  Future<void> loadExpenses() async {}
}

class _TestFixedCostsNotifier extends FixedCostsNotifier {
  _TestFixedCostsNotifier(VaultStorage storage)
    : super(ExpenseRepository(storage)) {
    state = const {};
  }
}

class _TestExpenseSettingsNotifier extends ExpenseSettingsNotifier {
  _TestExpenseSettingsNotifier(VaultStorage storage, Ref ref)
    : super(ExpenseRepository(storage), ref) {
    state = ExpenseSettings();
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

  Map<String, ExpenseRecord> createSampleExpenses() {
    final now = DateTime.now();
    final safeDate = DateTime(now.year, now.month, 10);
    final pendingStaffExpense = ExpenseRecord(
      id: 'exp-staff-001',
      displayCode: 'EXP-202604-001',
      tenantId: 'tenant-test',
      userId: normalMember.userId,
      date: safeDate,
      title: '東京出張 新幹線代',
      vendor: 'JR東日本',
      category: '旅費交通費',
      amount: 14520,
      taxRate: 0.10,
      taxAmount: 1320,
      isReimbursable: true,
      status: ApprovalStatus.pending,
      settlementStatus: SettlementStatus.unsettled,
      createdAt: safeDate,
      updatedAt: safeDate,
    );
    return {pendingStaffExpense.id: pendingStaffExpense};
  }

  Widget buildSubject({
    required AppSettings settings,
    required Map<String, ExpenseRecord> expenses,
    List<int> closedFiscalYears = const [],
  }) {
    final storage = _MemoryVaultStorage();
    return ProviderScope(
      overrides: [
        settingsProvider.overrideWith((ref) => _TestSettingsNotifier(settings)),
        accountingSettingsProvider.overrideWith(
          (ref) => _TestAccountingSettingsNotifier(
            storage,
            closedFiscalYears: closedFiscalYears,
          ),
        ),
        expenseProvider.overrideWith(
          (ref) => _TestExpenseNotifier(storage, ref, expenses),
        ),
        fixedCostsProvider.overrideWith(
          (ref) => _TestFixedCostsNotifier(storage),
        ),
        expenseSettingsProvider.overrideWith(
          (ref) => _TestExpenseSettingsNotifier(storage, ref),
        ),
      ],
      child: const MaterialApp(home: ExpenseDetailPage()),
    );
  }

  group('RBAC ＆ ロック制御テスト: ExpenseDetailPage', () {
    testWidgets('member ロール時は他メンバー切替ピル・承認ボタンが非表示かつUID非露出', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: normalMember.id,
      );

      await tester.pumpWidget(
        buildSubject(settings: settings, expenses: createSampleExpenses()),
      );
      await tester.pumpAndSettle();

      // 他メンバー切替ピル（対象:）は非表示
      expect(find.text('対象:'), findsNothing);
      expect(find.text('山田太郎'), findsNothing);
      // 内部UIDが画面に表示されないこと
      expect(find.textContaining('uid-secret-'), findsNothing);

      // 明細カードをタップして右ペイン詳細を開く
      expect(find.text('東京出張 新幹線代'), findsOneWidget);
      await tester.tap(find.text('東京出張 新幹線代'));
      await tester.pumpAndSettle();

      // 一般メンバーには「承認する」「差戻し」ボタンが表示されないこと
      expect(find.text('承認する'), findsNothing);
      expect(find.text('差戻し'), findsNothing);
      expect(find.textContaining('uid-secret-'), findsNothing);
    });

    testWidgets('admin ロール時は対象者切替ピルが表示され、承認待ち明細の承認ボタンが表示される', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: adminMember.id,
      );

      await tester.pumpWidget(
        buildSubject(settings: settings, expenses: createSampleExpenses()),
      );
      await tester.pumpAndSettle();

      // 対象者切替ピルが表示されること
      expect(find.text('対象:'), findsOneWidget);
      expect(find.text('山田太郎'), findsOneWidget);
      expect(find.text('鈴木一般'), findsOneWidget);
      expect(find.textContaining('uid-secret-'), findsNothing);

      // メンバー切替タップ後に承認待ち明細を選択
      await tester.tap(find.text('鈴木一般'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('東京出張 新幹線代'));
      await tester.pumpAndSettle();

      // 管理者には「承認する」「差戻し」ボタンが表示されること
      expect(find.text('承認する'), findsOneWidget);
      expect(find.text('差戻し'), findsOneWidget);
      expect(find.textContaining('uid-secret-'), findsNothing);
    });

    testWidgets('確定過年度（closedFiscalYears）該当時はロックバナーが表示される', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now();
      final currentFy = now.month >= 4 ? now.year : now.year - 1;
      final settings = createSettings(
        members: [adminMember],
        activeMemberId: adminMember.id,
      );

      await tester.pumpWidget(
        buildSubject(
          settings: settings,
          expenses: createSampleExpenses(),
          closedFiscalYears: [currentFy],
        ),
      );
      // initState 内の 500ms 遅延タイマー（定額固定費ロールイン）を消化させる
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.textContaining('年度末繰越済みの確定年度のため'), findsOneWidget);
    });
  });
}
