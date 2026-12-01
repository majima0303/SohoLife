import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/settings/settings_provider.dart';

void main() async {
  // Flutter Engine バインディングの初期化
  WidgetsFlutterBinding.ensureInitialized();

  // 🌐 日本語ロケール日付フォーマットの初期化 (LocaleDataException 防護)
  await initializeDateFormatting('ja_JP', null);

  // OSローカル通知コアサービスの初期化
  final notificationService = NotificationService();
  await notificationService.initialize();

  runApp(
    const ProviderScope(
      child: SohoLifeApp(),
    ),
  );
}

/// ✈️ SOHO LIFE コックピットメインアプリケーション
class SohoLifeApp extends ConsumerWidget {
  const SohoLifeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 共通設定プロバイダーからテーマ設定を取得
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: 'SOHO LIFE',
      debugShowCheckedModeBanner: false,
      
      // 4パターンテーマ（Navy, OLED, Slate, Light）の動的適用
      theme: AppTheme.buildTheme(settings.themeMode),
      darkTheme: AppTheme.buildTheme(settings.themeMode),
      themeMode: ThemeMode.system,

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
