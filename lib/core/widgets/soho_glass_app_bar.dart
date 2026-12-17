// ==========================================
// FILE: lib/core/widgets/soho_glass_app_bar.dart (1/1)
// ==========================================
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../constants/module_type.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🧭 全モジュール共通・すりガラス AppBar (SohoGlassAppBar)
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
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AppBar(
          backgroundColor: palette.card.withValues(alpha: 0.88),
          elevation: 0,
          iconTheme: IconThemeData(color: palette.textPrimary),
          titleSpacing: 4,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: palette.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(moduleType.icon, color: palette.primary, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title ??
                      moduleType.title.replaceFirst(RegExp(r'^[^\s]+\s*'), ''),
                  style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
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
