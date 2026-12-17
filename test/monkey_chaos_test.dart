import 'dart:math';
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
import 'package:soho_life/features/home/home_page.dart';
import 'package:soho_life/features/settings/settings_provider.dart';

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

  Widget buildMonkeyApp() {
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

  group('🐒 モンキーカオスUIストレステスト', () {
    testWidgets('ランダムタップ・スクロール・画面幅リサイズを40ステップ連続実行してもクラッシュしないこと', (
      WidgetTester tester,
    ) async {
      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = errors.add;

      final rng = Random(20261217);
      final viewports = <Size>[
        const Size(390, 844), // スマホ縦
        const Size(768, 1024), // タブレット縦
        const Size(1280, 800), // デスクトップ2ペイン
      ];

      tester.view.physicalSize = viewports.first;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildMonkeyApp());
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
      await _pumpFrames(tester, 3);

      for (int step = 0; step < 40; step++) {
        final action = rng.nextInt(4);

        if (action == 0) {
          // 画面サイズを動的に切り替え（レスポンシブ境界ストレステスト）
          tester.view.physicalSize = viewports[rng.nextInt(viewports.length)];
          await _pumpFrames(tester, 2);
        } else if (action == 1) {
          // 表示中のボタン・タイルをランダムタップ（外部リンクや危険操作を除外）
          final tappables = find.byWidgetPredicate(
            (w) =>
                w is InkWell ||
                w is IconButton ||
                w is ElevatedButton ||
                w is TextButton,
          );
          final count = tappables.evaluate().length;
          if (count > 0) {
            final target = tappables.at(rng.nextInt(count));
            final rect = tester.getRect(target);
            if (rect.width > 0 &&
                rect.height > 0 &&
                rect.left >= 0 &&
                rect.top >= 0 &&
                rect.right <= tester.view.physicalSize.width &&
                rect.bottom <= tester.view.physicalSize.height) {
              await tester.tap(target, warnIfMissed: false);
              await _pumpFrames(tester, 2);
            }
          }
        } else if (action == 2) {
          // ランダム方向へのスクロール操作
          final scrollables = find.byType(Scrollable);
          final count = scrollables.evaluate().length;
          if (count > 0) {
            final target = scrollables.at(rng.nextInt(count));
            final dy = rng.nextBool() ? -180.0 : 180.0;
            await tester.drag(target, Offset(0, dy), warnIfMissed: false);
            await _pumpFrames(tester, 2);
          }
        } else {
          // モーダルや子ルートが開いていれば戻る
          final navFinder = find.byType(Navigator);
          if (navFinder.evaluate().isNotEmpty) {
            final nav = Navigator.of(tester.element(navFinder.last));
            if (nav.canPop()) {
              nav.pop();
              await _pumpFrames(tester, 2);
            }
          }
        }
      }

      // ツリーを明示的に破棄して全タイマーを dispose
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpFrames(tester, 2);

      // expect() の前に必ず FlutterError.onError を元に戻す
      FlutterError.onError = oldHandler;

      expect(
        errors,
        isEmpty,
        reason:
            'モンキーテスト中に描画・操作エラーが発生しました:\n${errors.map((e) => e.exceptionAsString()).join('\n')}',
      );
    });
  });
}
