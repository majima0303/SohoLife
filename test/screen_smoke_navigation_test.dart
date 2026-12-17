import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soho_life/core/constants/module_type.dart';
import 'package:soho_life/core/theme/app_colors.dart';
import 'package:soho_life/core/theme/app_theme.dart';
import 'package:soho_life/core/vault/local_device_settings_storage.dart';
import 'package:soho_life/core/vault/receipt_storage_repository.dart';
import 'package:soho_life/core/vault/storage_directory_provider.dart';
import 'package:soho_life/core/vault/vault_storage.dart';
import 'package:soho_life/features/accounting/accounting_detail_page.dart';
import 'package:soho_life/features/attendance/attendance_detail_page.dart';
import 'package:soho_life/features/expense/expense_detail_page.dart';
import 'package:soho_life/features/home/home_page.dart';
import 'package:soho_life/features/payroll/payroll_detail_page.dart';
import 'package:soho_life/features/sales/sales_detail_page.dart';
import 'package:soho_life/features/settings/settings_page.dart';
import 'package:soho_life/features/settings/settings_provider.dart';
import 'package:soho_life/features/settings/tenant_member_model.dart';
import 'package:soho_life/features/settings/theme_catalog_preview_page.dart';
import 'package:soho_life/features/tax_payment/tax_payment_detail_page.dart';
import 'package:soho_life/features/year_end_tax/year_end_tax_detail_page.dart';

class _InMemoryVaultStorage extends VaultStorage {
  final Map<String, Map<String, dynamic>> _store = {};

  @override
  Future<Map<String, dynamic>?> readVault(String vaultKey) async {
    final data = _store[vaultKey];
    return data == null ? null : Map<String, dynamic>.from(data);
  }

  @override
  Future<void> writeVault(String vaultKey, Map<String, dynamic> data) async {
    _store[vaultKey] = Map<String, dynamic>.from(data);
  }

  @override
  Future<void> deleteVault(String vaultKey) async => _store.remove(vaultKey);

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
  Future<void> clearAllVaults({String? tenantId}) async => _store.clear();
}

class _InMemoryReceiptStorage extends ReceiptStorageRepository {
  @override
  Future<String> saveBinary({
    required String tenantId,
    required String blobId,
    required Uint8List bytes,
  }) async => blobId;

  @override
  Future<Uint8List?> loadBinary({
    required String tenantId,
    required String? blobId,
  }) async => null;

  @override
  Future<void> clearAllBlobs(String tenantId) async {}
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

Future<void> _pumpFrames(WidgetTester tester, [int count = 3]) async {
  for (int i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('ja_JP', null);

    const channels = [
      'plugins.flutter.io/path_provider',
      'plugins.flutter.io/path_provider_windows',
      'plugins.flutter.io/path_provider_macos',
      'plugins.flutter.io/path_provider_linux',
      'https://dexterous.com',
      'https://baseflow.com',
      'https://baseflow.com',
      'plugins.flutter.io/shared_preferences',
      'plugins.it_https://nomads.com',
    ];

    for (final name in channels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async {
            if (call.method == 'checkPermission') return 3;
            if (call.method == 'isLocationServiceEnabled') return true;
            if (call.method == 'getAll') return <String, Object>{};
            if (call.method.startsWith('get')) return '.';
            return true;
          });
    }
  });

  Widget buildSmokeApp() {
    final vault = _InMemoryVaultStorage();
    final receiptRepo = _InMemoryReceiptStorage();
    final deviceStorage = _InMemoryDeviceStorage();

    return ProviderScope(
      overrides: [
        vaultStorageProvider.overrideWithValue(vault),
        receiptStorageRepositoryProvider.overrideWithValue(receiptRepo),
        localDeviceSettingsStorageProvider.overrideWithValue(deviceStorage),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(settingsProvider);
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.buildTheme(
              settings.themeMode,
              brightness: Brightness.light,
              colorTheme: settings.colorTheme,
              fontScale: settings.fontScale,
            ),
            darkTheme: AppTheme.buildTheme(
              settings.themeMode,
              brightness: Brightness.dark,
              colorTheme: settings.colorTheme,
              fontScale: settings.fontScale,
            ),
            themeMode: settings.themeMode == AppThemeMode.light
                ? ThemeMode.light
                : ThemeMode.dark,
            home: const HomePage(),
          );
        },
      ),
    );
  }

  group('🚦 全画面遷移・事業モード別UIスモークテスト', () {
    testWidgets('1. 個人事業主・一人法人・チーム運用モードの切替でホーム画面が正常描画されること', (
      WidgetTester tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = oldHandler);

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildSmokeApp());
      await _pumpFrames(tester, 4);

      final element = tester.element(find.byType(HomePage));
      final container = ProviderScope.containerOf(element);
      final notifier = container.read(settingsProvider.notifier);

      // (A) 個人事業主モード検証
      await notifier.updateBusinessMode(BusinessMode.soleProprietor);
      await _pumpFrames(tester);

      expect(find.byType(HomePage), findsOneWidget);
      expect(
        container.read(settingsProvider).isModuleEnabled(ModuleType.payroll),
        isFalse,
      );
      expect(
        container.read(settingsProvider).isModuleEnabled(ModuleType.yearEndTax),
        isFalse,
      );

      // (B) 一人法人モード検証（全7業務モジュール有効）
      await notifier.updateBusinessMode(BusinessMode.corporate);
      for (final m in ModuleType.values) {
        if (!container.read(settingsProvider).isModuleEnabled(m)) {
          await notifier.toggleModule(m, true);
        }
      }
      await _pumpFrames(tester);

      expect(
        container.read(settingsProvider).isModuleEnabled(ModuleType.payroll),
        isTrue,
      );
      expect(
        container.read(settingsProvider).isModuleEnabled(ModuleType.yearEndTax),
        isTrue,
      );

      // (C) チーム運用モード（複数メンバー追加＆一般メンバー切替）検証
      final currentSettings = container.read(settingsProvider);
      final staffMember = TenantMember(
        id: 'mem-staff-01',
        userId: 'staff01',
        displayName: '開発スタッフ',
        employeeName: '鈴木 花子',
        role: UserRole.member,
      );
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      notifier.state = currentSettings.copyWith(
        members: [...currentSettings.members, staffMember],
        activeMemberId: 'mem-staff-01',
      );
      await _pumpFrames(tester);

      expect(container.read(settingsProvider).isMember, isTrue);
      expect(find.byType(HomePage), findsOneWidget);

      // ツリーを明示的に破棄して全タイマーを dispose
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpFrames(tester, 2);

      // expect() の前に必ず FlutterError.onError を元に戻す
      FlutterError.onError = oldHandler;

      expect(
        errors,
        isEmpty,
        reason:
            'モード切替中に描画エラーが発生しました:\n${errors.map((e) => e.exceptionAsString()).join('\n')}',
      );
    });

    testWidgets('2. ホーム画面から全詳細画面・設定画面へ Push 遷移し Pop で正常復帰できること', (
      WidgetTester tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = errors.add;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildSmokeApp());
      await _pumpFrames(tester, 4);

      final homeCtx = tester.element(find.byType(HomePage));
      final container = ProviderScope.containerOf(homeCtx);
      final notifier = container.read(settingsProvider.notifier);

      await notifier.updateBusinessMode(BusinessMode.corporate);
      for (final m in ModuleType.values) {
        if (!container.read(settingsProvider).isModuleEnabled(m)) {
          await notifier.toggleModule(m, true);
        }
      }
      await _pumpFrames(tester);

      final routesToVerify = <MapEntry<String, Widget>>[
        const MapEntry('勤怠詳細', AttendanceDetailPage()),
        const MapEntry('経費詳細', ExpenseDetailPage()),
        const MapEntry('販売管理詳細', SalesDetailPage()),
        const MapEntry('給与計算詳細', PayrollDetailPage()),
        const MapEntry('会計・決算詳細', AccountingDetailPage()),
        const MapEntry('年末調整詳細', YearEndTaxDetailPage()),
        const MapEntry('納税管理詳細', TaxPaymentDetailPage()),
        const MapEntry('共通設定', SettingsPage()),
        const MapEntry('テーマカタログプレビュー', ThemeCatalogPreviewPage()),
      ];

      final errorLogByScreen = <String>[];
      for (final entry in routesToVerify) {
        final beforeCount = errors.length;
        final navigator = Navigator.of(tester.element(find.byType(HomePage)));
        navigator.push(MaterialPageRoute<void>(builder: (_) => entry.value));
        await _pumpFrames(tester, 3);

        expect(
          find.byWidget(entry.value),
          findsOneWidget,
          reason: '${entry.key} 画面が正常に描画されること',
        );

        if (errors.length > beforeCount) {
          for (int i = beforeCount; i < errors.length; i++) {
            final msg = errors[i].exceptionAsString().split('\n').first;
            errorLogByScreen.add('[${entry.key}] $msg');
          }
        }

        navigator.pop();
        await _pumpFrames(tester, 3);
        expect(find.byType(HomePage), findsOneWidget);
      }

      // ツリーを明示的に破棄して全タイマーを dispose
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpFrames(tester, 2);

      // expect() の前に必ず FlutterError.onError を元に戻す
      FlutterError.onError = oldHandler;

      expect(
        errorLogByScreen,
        isEmpty,
        reason: '画面別UIエラー一覧:\n${errorLogByScreen.join('\n')}',
      );
    });
  });
}
