// ==========================================
// FILE: lib/core/theme/soho_theme_extension.dart
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import 'app_colors.dart';
import 'app_typography.dart';

/// 🎨 解決済みテーマ・タイポグラフィ・設定の統合レコード型
typedef SohoResolvedTheme = ({
  AppSettings settings,
  AppThemePalette palette,
  SohoTypography typo,
});

/// 🧩 WidgetRef 拡張：ConsumerWidget / ConsumerState 内でテーマを1行で解決
extension SohoThemeRefExtension on WidgetRef {
  /// build() 内で監視 (watch) しながら解決
  SohoResolvedTheme watchSohoTheme(BuildContext context) {
    final settings = watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    return (settings: settings, palette: palette, typo: typo);
  }

  /// イベントハンドラ内で現在値 (read) を1行で解決
  SohoResolvedTheme readSohoTheme(BuildContext context) {
    final settings = read(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    return (settings: settings, palette: palette, typo: typo);
  }
}

/// 🧩 BuildContext 拡張：WidgetRef が無いトップレベル関数・ダイアログ用
extension SohoThemeContextExtension on BuildContext {
  SohoResolvedTheme readSohoThemeFromContext() {
    final container = ProviderScope.containerOf(this, listen: false);
    final settings = container.read(settingsProvider);
    final palette = AppThemePalette.of(
      this,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);
    return (settings: settings, palette: palette, typo: typo);
  }
}
