// ==========================================
// FILE: lib/main.dart
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/responsive_helper.dart';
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

  runApp(const ProviderScope(child: SohoLifeApp()));
}

/// ✈️ SOHO LIFE コックピットメインアプリケーション
class SohoLifeApp extends ConsumerWidget {
  const SohoLifeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 共通設定プロバイダーからテーマ・カラー・文字倍率設定を取得
    final settings = ref.watch(settingsProvider);
    // OSのシステム明暗モード変化（回転・折り畳み展開・OS設定変更）をリアルタイム監視
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final resolvedTheme = AppTheme.buildTheme(
      settings.themeMode,
      brightness: platformBrightness,
      colorTheme: settings.colorTheme,
      fontScale: settings.fontScale,
    );

    return MaterialApp(
      title: 'SOHO LIFE',
      debugShowCheckedModeBanner: false,

      // 明暗モード × カラーテーマ × 文字倍率の動的適用
      theme: resolvedTheme,
      darkTheme: resolvedTheme,
      themeMode: ThemeMode.system,

      // 📐 OSアクセシビリティクランプ ＋ アプリ内文字サイズ倍率（標準 / 大きめ / 特大）の統合適用
      builder: (BuildContext context, Widget? child) {
        final mediaQuery = MediaQuery.of(context);
        final osScale = ResponsiveHelper.clampTextScaler(context).scale(1.0);
        final combinedScale = (osScale * settings.fontScale.factor).clamp(
          0.85,
          1.45,
        );
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: TextScaler.linear(combinedScale),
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
