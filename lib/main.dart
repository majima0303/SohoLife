import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/settings/settings_provider.dart';

void main() async {
  // Flutter Engine バインディングの初期化
  WidgetsFlutterBinding.ensureInitialized();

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
      
      // 5パターンテーマ (System, Navy, OLED, Slate, Light) の動的適用
      theme: AppTheme.buildTheme(
        settings.themeMode == AppThemeMode.system
            ? AppThemeMode.light
            : settings.themeMode,
        brightness: Brightness.light,
      ),
      darkTheme: AppTheme.buildTheme(
        settings.themeMode == AppThemeMode.system
            ? AppThemeMode.navy
            : settings.themeMode,
        brightness: Brightness.dark,
      ),
      themeMode: settings.themeMode == AppThemeMode.system
          ? ThemeMode.system
          : (settings.themeMode == AppThemeMode.light
              ? ThemeMode.light
              : ThemeMode.dark),

      // メインコックピット画面
      home: const HomePage(),
    );
  }
}
