// ==========================================
// FILE: lib/features/settings/sections/appearance_section.dart
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../settings_provider.dart';
import '../theme_catalog_preview_page.dart';

/// 🎨 グループA：外観・カラーテーマ・文字サイズ設定セクション（全ロール操作可能）
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  Widget _buildColorPairDot(Color c1, Color c2) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: c1,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24, width: 0.8),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: c2,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24, width: 0.8),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. ベース外観モード（ライト / ダーク系統）
        Card(
          color: palette.card,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.brightness_6_outlined,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('ベース外観モード', style: typo.titleMedium)),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.primary,
                        side: BorderSide(color: palette.primary, width: 1.2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          CupertinoPageRoute<void>(
                            builder: (_) => const ThemeCatalogPreviewPage(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.visibility_outlined, size: 15),
                      label: Text(
                        'プレビュー確認',
                        style: typo.caption.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'ライト / ダーク系統や背景トーンを選択できます。',
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppThemeMode.values.map((mode) {
                    final isSelected = settings.themeMode == mode;
                    return ChoiceChip(
                      label: Text(
                        mode.label,
                        style: typo.bodySmall.copyWith(
                          color: isSelected
                              ? palette.onPrimary
                              : palette.textPrimary,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: palette.primary,
                      backgroundColor: palette.cardElevated,
                      side: BorderSide(
                        color: isSelected ? palette.primary : palette.border,
                      ),
                      onSelected: (_) => notifier.updateThemeMode(mode),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. カラーテーマ（SohoColorTheme.values から自動増殖）
        Card(
          color: palette.card,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.palette_outlined,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('カラーテーマ', style: typo.titleMedium)),
                    Text(
                      '${SohoColorTheme.values.length}スタイル選択可',
                      style: typo.caption.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'アプリのメインカラー（ボタン・選択状態・強調枠）を変更します。',
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SohoColorTheme.values.map((theme) {
                    final isSelected = settings.colorTheme == theme;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => notifier.updateColorTheme(theme),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? palette.primaryContainer
                              : palette.cardElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? palette.primary
                                : palette.border,
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildColorPairDot(
                              theme.previewPrimary,
                              theme.previewSecondary,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              theme.label,
                              style: typo.bodySmall.copyWith(
                                color: isSelected
                                    ? palette.textPrimary
                                    : palette.textSecondary,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. アプリ内文字サイズ倍率（3段階）
        Card(
          color: palette.card,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.format_size_rounded,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('文字サイズ倍率', style: typo.titleMedium)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '最小11.5pt保証＋アプリ全体のテキスト表示サイズを切り替えます。',
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl(
                    groupValue: settings.fontScale,
                    backgroundColor: palette.cardElevated,
                    thumbColor: palette.primary,
                    children: {
                      for (final scale in SohoFontScale.values)
                        scale: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            scale.label,
                            style: typo.bodySmall.copyWith(
                              color: settings.fontScale == scale
                                  ? palette.onPrimary
                                  : palette.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    },
                    onValueChanged: (val) {
                      if (val != null) notifier.updateFontScale(val);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
