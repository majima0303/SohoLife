import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/constants/module_type.dart';
import '../settings/settings_page.dart';
import '../settings/settings_provider.dart';

/// 🛩️ SOHO LIFE メインコックピット画面 UI
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final registry = ref.watch(moduleRegistryProvider);
    final palette = AppThemePalette.of(context, settings.themeMode);

    // 有効化されているモジュールリストの抽出
    final activeModules = ModuleType.values
        .where((type) => settings.activeModules.contains(type))
        .map((type) => registry[type])
        .whereType<dynamic>() // SohoModule
        .toList();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              '✈️ SOHO LIFE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.flightOrange.withOpacity(0.2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.flightOrange, width: 0.8),
              ),
              child: Text(
                settings.companyName.isEmpty
                    ? '1人法人'
                    : settings.companyName,
                style: const TextStyle(
                  color: AppColors.flightOrange,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: palette.card.withOpacity(0.85),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_rounded,
                color: AppColors.flightOrange),
            tooltip: '設定画面を開く',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const SettingsPage()),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: activeModules.isEmpty
          ? _buildEmptyState(context, palette)
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: activeModules.length,
              itemBuilder: (context, index) {
                final module = activeModules[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: module.buildDashboardCard(context),
                );
              },
            ),
    );
  }

  /// 有効化モジュールゼロ時の初期ガイド画面
  Widget _buildEmptyState(BuildContext context, AppThemePalette palette) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: palette.card,
                shape: BoxShape.circle,
                border: Border.all(color: palette.border, width: 1.5),
              ),
              child: const Icon(
                Icons.extension_off_rounded,
                size: 56,
                color: AppColors.flightOrange,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'アクティブな機能がありません',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'SOHO LIFEは必要な機能のみを選択して使用するコックピット型システムです。右上ギアアイコンの設定画面から利用したい機能をONにしてください。',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const SettingsPage()),
                );
              },
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: const Text('設定画面で機能を有効化'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
