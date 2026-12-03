import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/module_type.dart';
import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 🧭 全モジュール共通・すりガラス AppBar (`SohoGlassAppBar`)
///
/// ホーム画面（CockpitModuleCard）と同一の `ModuleType.icon` を表示し、
/// 5パターン動的テーマ＋すりガラス効果（BackdropFilter）でヘッダデザインを統一します。
class SohoGlassAppBar extends ConsumerWidget implements PreferredSizeWidget {
  final ModuleType moduleType;
  final String? title;
  final List<Widget>? actions;

  const SohoGlassAppBar({
    super.key,
    required this.moduleType,
    this.title,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppThemePalette.fromMode(
      ref.watch(settingsProvider.select((s) => s.themeMode)),
    );

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AppBar(
          backgroundColor: palette.card.withOpacity(0.85),
          elevation: 0,
          iconTheme: IconThemeData(color: palette.textPrimary),
          titleSpacing: 4,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.flightOrange.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  moduleType.icon,
                  color: AppColors.flightOrange,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title ??
                      moduleType.title.replaceFirst(RegExp(r'^[^\s]+\s*'), ''),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    fontFamily: 'Monospace',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: actions,
        ),
      ),
    );
  }
}
