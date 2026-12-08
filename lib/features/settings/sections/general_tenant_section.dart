import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../settings_provider.dart';

/// 🏢 グループA-1：事業者名・氏名・RBAC権限・運営形態・決算月・UIテーマ設定セクション
class GeneralTenantSection extends ConsumerWidget {
  const GeneralTenantSection({super.key});

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? hintText,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    ),
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: palette.textSecondary.withValues(alpha: 0.7)),
      filled: true,
      fillColor: palette.background,
      contentPadding: contentPadding,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.flightOrange, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isCorporate = settings.businessMode == BusinessMode.corporate;

    final labelStyle = TextStyle(
      color: palette.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      fontFamily: 'Monospace',
    );

    return Card(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('事業者名 / 会社名', style: labelStyle),
            const SizedBox(height: 6),
            TextFormField(
              initialValue: settings.companyName,
              style: TextStyle(
                fontFamily: 'Monospace',
                color: palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              decoration: _buildInputDecoration(palette),
              onChanged: (val) => notifier.updateCompanyName(val),
            ),
            const SizedBox(height: 16),

            Text('受給者氏名 / 担当者名（給与明細・源泉徴収票・帳票印字用）', style: labelStyle),
            const SizedBox(height: 6),
            TextFormField(
              initialValue: settings.employeeName,
              style: TextStyle(
                fontSize: 13,
                color: palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              decoration: _buildInputDecoration(palette, hintText: '例: 山田 太郎'),
              onChanged: (val) =>
                  notifier.updateEmployeeTaxProfile(employeeName: val),
            ),
            const SizedBox(height: 16),
            Text('操作権限ロール (RBAC)', style: labelStyle),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<UserRole>(
                segments: UserRole.values.map((role) {
                  return ButtonSegment<UserRole>(
                    value: role,
                    label: Text(
                      role.label.split(' ').first,
                      style: const TextStyle(fontSize: 11),
                    ),
                  );
                }).toList(),
                selected: {settings.userRole},
                onSelectionChanged: (newSelection) {
                  notifier.updateUserRole(newSelection.first);
                },
              ),
            ),
            const SizedBox(height: 16),
            Text('運営形態モード', style: labelStyle),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<BusinessMode>(
                segments: const [
                  ButtonSegment(
                    value: BusinessMode.corporate,
                    label: Text('1人法人モード', style: TextStyle(fontSize: 12)),
                  ),
                  ButtonSegment(
                    value: BusinessMode.soleProprietor,
                    label: Text('個人事業主モード', style: TextStyle(fontSize: 12)),
                  ),
                ],
                selected: {settings.businessMode},
                onSelectionChanged: (newSelection) {
                  notifier.updateBusinessMode(newSelection.first);
                },
              ),
            ),
            const SizedBox(height: 14),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('事業年度 決算月', style: labelStyle),
                if (isCorporate)
                  SizedBox(
                    width: 136,
                    child: DropdownButtonFormField<int>(
                      initialValue: settings.fiscalEndMonth,
                      isDense: true,
                      dropdownColor: palette.card,
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                      decoration: _buildInputDecoration(
                        palette,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: List.generate(12, (i) => i + 1)
                          .map(
                            (m) => DropdownMenuItem<int>(
                              value: m,
                              child: Text(
                                '$m月決算',
                                style: TextStyle(
                                  fontFamily: 'Monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) notifier.updateFiscalEndMonth(val);
                      },
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.flightOrange.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Text(
                      '12月決算（個人事業主は12月固定）',
                      style: TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            Text('カラーテーマ / ダークモード選択', style: labelStyle),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<AppThemeMode>(
                segments: const [
                  ButtonSegment(value: AppThemeMode.system, label: Text('OS')),
                  ButtonSegment(value: AppThemeMode.navy, label: Text('Navy')),
                  ButtonSegment(value: AppThemeMode.oled, label: Text('OLED')),
                  ButtonSegment(
                    value: AppThemeMode.slate,
                    label: Text('Slate'),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.light,
                    label: Text('Light'),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (newSelection) {
                  notifier.updateThemeMode(newSelection.first);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
