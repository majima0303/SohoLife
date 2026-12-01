import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/settings/settings_provider.dart';

void main() async {
  // 1. Flutter Engine バインディングの初期化
  WidgetsFlutterBinding.ensureInitialized();

  // 2. OSローカル通知コアサービスの初期化
  final notificationService = NotificationService();
  await notificationService.initialize();

  // 3. Riverpod ProviderScope でアプリ全体をラップ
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
    // 4. 共通設定プロバイダーからテーマ設定を取得
    final settings = ref.watch(settingsProvider);

    ThemeMode flutterThemeMode;
    ThemeData themeData;
    ThemeData darkThemeData;

    switch (settings.themeMode) {
      case AppThemeMode.system:
        flutterThemeMode = ThemeMode.system;
        themeData = AppTheme.buildTheme(AppThemeMode.light, brightness: Brightness.light);
        darkThemeData = AppTheme.buildTheme(AppThemeMode.navy, brightness: Brightness.dark);
        break;
      case AppThemeMode.light:
        flutterThemeMode = ThemeMode.light;
        themeData = AppTheme.buildTheme(AppThemeMode.light, brightness: Brightness.light);
        darkThemeData = AppTheme.buildTheme(AppThemeMode.light, brightness: Brightness.light);
        break;
      case AppThemeMode.navy:
      case AppThemeMode.oled:
      case AppThemeMode.slate:
        flutterThemeMode = ThemeMode.dark;
        themeData = AppTheme.buildTheme(settings.themeMode, brightness: Brightness.dark);
        darkThemeData = AppTheme.buildTheme(settings.themeMode, brightness: Brightness.dark);
        break;
    }

    return MaterialApp(
      title: 'SOHO LIFE',
      debugShowCheckedModeBanner: false,
      theme: themeData,
      darkTheme: darkThemeData,
      themeMode: flutterThemeMode,
      home: const HomePage(),
    );
  }
}
