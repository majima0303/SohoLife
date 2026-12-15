import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/responsive_helper.dart';
import 'core/vault/local_device_settings_storage.dart';
import 'features/expense/expense_provider.dart';
import 'features/home/home_page.dart';
import 'features/payroll/payroll_provider.dart';
import 'features/sales/sales_provider.dart';
import 'features/settings/settings_provider.dart';
import 'features/tax_payment/tax_payment_provider.dart';
import 'features/year_end_tax/year_end_tax_provider.dart';

void main() async {
  // Flutter Engine バインディングの初期化
  WidgetsFlutterBinding.ensureInitialized();

  // 🌐 日本語ロケール日付フォーマットの初期化 (LocaleDataException 防護)
  await initializeDateFormatting('ja_JP', null);

  // OSローカル通知コアサービスの初期化
  final notificationService = NotificationService();
  await notificationService.initialize();

  runApp(const ProviderScope(child: SohoLifeApp()));
}

/// ✈️ SOHO LIFE コックピットメインアプリケーション
class SohoLifeApp extends ConsumerStatefulWidget {
  const SohoLifeApp({super.key});

  @override
  ConsumerState<SohoLifeApp> createState() => _SohoLifeAppState();
}

class _SohoLifeAppState extends ConsumerState<SohoLifeApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// アプリがバックグラウンドから復帰した際、クラウドドライブ同期有効時は最新データを自動再読み込み
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadCloudVaultsOnResume();
    }
  }

  Future<void> _reloadCloudVaultsOnResume() async {
    try {
      final deviceConfig = ref.read(localDeviceConfigProvider);
      if (!deviceConfig.isCloudDriveActive) return;

      await ref.read(settingsProvider.notifier).reloadFromVault();
      await Future.wait([
        ref.read(expenseProvider.notifier).loadExpenses(),
        ref.read(salesRecordListProvider.notifier).loadRecords(),
        ref.read(salesSettingsProvider.notifier).loadSettings(),
        ref.read(payrollProvider.notifier).loadAll(),
        ref.read(taxPaymentProvider.notifier).load(),
      ]);
      ref.invalidate(yearEndTaxProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // 共通設定プロバイダーからテーマ設定を取得
    final settings = ref.watch(settingsProvider);
    // OSのシステム明暗モード変化（回転・折り畳み展開・OS設定変更）をリアルタイム監視
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final resolvedTheme = AppTheme.buildTheme(
      settings.themeMode,
      brightness: platformBrightness,
    );

    return MaterialApp(
      title: 'SOHO LIFE',
      debugShowCheckedModeBanner: false,

      // 5パターンテーマ（System, Navy, OLED, Slate, Light）の動的適用
      theme: resolvedTheme,
      darkTheme: resolvedTheme,
      themeMode: ThemeMode.system,

      // 📐 OSアクセシビリティ文字サイズのクランプガード（0.85〜1.30倍に制限してUI破綻を防止）
      builder: (BuildContext context, Widget? child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: ResponsiveHelper.clampTextScaler(context),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },

      // 🌐 多言語・端末言語地域ローカライズ設定（使用端末の設定に自動同調）
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ja', 'JP'), // 日本語 (メイン)
        Locale('en', 'US'), // 英語
      ],

      // メインコックピット画面
      home: const HomePage(),
    );
  }
}
