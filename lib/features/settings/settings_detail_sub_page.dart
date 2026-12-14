import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import 'settings_provider.dart';

/// ⚙️ 第2階層：設定詳細サブページ（共通受け皿）
/// ※ セクション本体は Scaffold を持たない純粋なウィジェットのまま描画し、
///    将来の大画面2ペイン（Master-Detail）対応でも中身をそのまま再利用できる構造とする。
class SettingsDetailSubPage extends ConsumerWidget {
  final String title;
  final Widget child;

  const SettingsDetailSubPage({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        backgroundColor: palette.card.withValues(alpha: 0.85),
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SohoResponsiveContainer(
          maxWidth: 840.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [child, const SizedBox(height: 32)],
          ),
        ),
      ),
    );
  }
}
