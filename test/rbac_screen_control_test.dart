import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/module/module_registry_provider.dart';
import 'package:soho_life/core/module/soho_module.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/core/vault/receipt_storage_repository.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/core/widgets/soho_target_user_selector_pill.dart';
import 'package:soho_life/features/settings/settings_page.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/core/vault/local_device_settings_storage.dart';
import 'package:soho_life/core/vault/storage_directory_provider.dart';

class _FakeModule implements SohoModule {
  @override
  final ModuleType type;
  const _FakeModule(this.type);

  @override
  Widget buildDashboardCard(BuildContext context) => const SizedBox.shrink();

  @override
  void openDetailPage(BuildContext context) {}

  @override
  Widget? buildSettingsSection(BuildContext context) =>
      Text('SECTION_${type.name}');

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) =>
      const [];
}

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

class _TestModuleRegistryNotifier extends ModuleRegistryNotifier {
  _TestModuleRegistryNotifier(Map<ModuleType, SohoModule> initial) {
    state = initial;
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
  const accountantMember = TenantMember(
    id: 'mem-acc',
    userId: 'uid-secret-acc-002',
    displayName: '佐藤経理',
    employeeName: '佐藤 花子',
    role: UserRole.accountant,
  );
  const normalMember = TenantMember(
    id: 'mem-staff',
    userId: 'uid-secret-staff-003',
    displayName: '鈴木一般',
    employeeName: '鈴木 一郎',
    role: UserRole.member,
  );

  final fakeRegistry = <ModuleType, SohoModule>{
    for (final t in ModuleType.values) t: _FakeModule(t),
  };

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

  group('RBAC 画面制御テスト: SettingsPage', () {
    testWidgets('member ロール時は印影・データ管理・販売/会計/納税が非表示かつスイッチ非活性', (tester) async {
      final settings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: normalMember.id,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            moduleRegistryProvider.overrideWith(
              (ref) => _TestModuleRegistryNotifier(fakeRegistry),
            ),
            settingsProvider.overrideWith(
              (ref) => _TestSettingsNotifier(settings),
            ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // 帳票発行者・自社印影メニューおよびデータ管理・バックアップメニューは非表示
      expect(find.text('帳票発行者・自社印影'), findsNothing);
      expect(find.text('データ管理・バックアップ'), findsNothing);

      // 許可4モジュール（勤怠・経費・給与・年末調整）のみ表示
      expect(find.text(ModuleType.attendance.title), findsOneWidget);
      expect(find.text(ModuleType.expense.title), findsOneWidget);
      expect(find.text(ModuleType.payroll.title), findsOneWidget);
      expect(find.text(ModuleType.yearEndTax.title), findsOneWidget);

      // 制限3モジュール（販売・会計・納税）は非表示
      expect(find.text(ModuleType.sales.title), findsNothing);
      expect(find.text(ModuleType.accounting.title), findsNothing);
      expect(find.text(ModuleType.taxPayment.title), findsNothing);

      // モジュールON/OFFスイッチ（Switch.adaptive）がすべて非活性（onChanged == null）
      final switches = tester.widgetList<Switch>(find.byType(Switch));
      expect(switches.isNotEmpty, isTrue);
      for (final sw in switches) {
        expect(sw.onChanged, isNull);
      }
    });

    testWidgets('accountant ロール時は全7モジュール表示・スイッチ活性だが印影設定は非表示', (tester) async {
      final settings = createSettings(
        members: [adminMember, accountantMember, normalMember],
        activeMemberId: accountantMember.id,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            moduleRegistryProvider.overrideWith(
              (ref) => _TestModuleRegistryNotifier(fakeRegistry),
            ),
            settingsProvider.overrideWith(
              (ref) => _TestSettingsNotifier(settings),
            ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // 印影設定（canEditTenantAndSeal == false）は非表示、データ管理は表示
      expect(find.text('帳票発行者・自社印影'), findsNothing);
      expect(find.text('データ管理・バックアップ'), findsOneWidget);

      // 全7モジュールが表示され、スイッチは操作可能
      for (final t in ModuleType.values) {
        expect(find.text(t.title), findsOneWidget);
      }
      final switches = tester.widgetList<Switch>(find.byType(Switch));
      expect(switches.isNotEmpty, isTrue);
      for (final sw in switches) {
        expect(sw.onChanged, isNotNull);
      }
    });

    testWidgets('admin ロール時は全設定メニューと全7モジュールが表示される', (tester) async {
      final settings = createSettings(
        members: [adminMember, accountantMember, normalMember],
        activeMemberId: adminMember.id,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            moduleRegistryProvider.overrideWith(
              (ref) => _TestModuleRegistryNotifier(fakeRegistry),
            ),
            settingsProvider.overrideWith(
              (ref) => _TestSettingsNotifier(settings),
            ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('帳票発行者・自社印影'), findsOneWidget);
      expect(find.text('データ管理・バックアップ'), findsOneWidget);
      for (final t in ModuleType.values) {
        expect(find.text(t.title), findsOneWidget);
      }
      // 内部UIDが一切画面に露出していないこと
      expect(find.textContaining('uid-secret-'), findsNothing);
    });
  });
  group('RBAC 画面制御テスト: SohoTargetUserSelectorPill', () {
    testWidgets('member ロール操作時または1名運用時は完全非表示', (tester) async {
      final memberSettings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: normalMember.id,
      );
      final palette = AppThemePalette.fromMode(AppThemeMode.navy);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              (ref) => _TestSettingsNotifier(memberSettings),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SohoTargetUserSelectorPill(
                palette: palette,
                selectedUserId: null,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('対象:'), findsNothing);
      expect(find.text('山田太郎'), findsNothing);
    });

    testWidgets('admin/accountant かつ2名以上時は displayName で切替可能（UID非表示）', (
      tester,
    ) async {
      final adminSettings = createSettings(
        members: [adminMember, normalMember],
        activeMemberId: adminMember.id,
      );
      final palette = AppThemePalette.fromMode(AppThemeMode.navy);
      String? pickedUserId = 'initial';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(
              (ref) => _TestSettingsNotifier(adminSettings),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SohoTargetUserSelectorPill(
                palette: palette,
                includeAllOption: true,
                selectedUserId: null,
                onSelected: (id) => pickedUserId = id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('対象:'), findsOneWidget);
      expect(find.text('全員'), findsOneWidget);
      expect(find.text('山田太郎'), findsOneWidget);
      expect(find.text('鈴木一般'), findsOneWidget);
      expect(find.textContaining('uid-secret-'), findsNothing);

      await tester.tap(find.text('鈴木一般'));
      await tester.pumpAndSettle();
      expect(pickedUserId, normalMember.userId);
    });
  });
}
