import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../settings_provider.dart';

/// 🏢 グループA-1：事業者名・氏名・RBAC権限・運営形態・決算月・UIテーマ設定セクション
class GeneralTenantSection extends ConsumerWidget {
  const GeneralTenantSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final isCorporate = settings.businessMode == BusinessMode.corporate;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '事業者名 / 会社名',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              initialValue: settings.companyName,
              style: const TextStyle(fontFamily: 'Monospace'),
              decoration: const InputDecoration(
                filled: true,
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              onChanged: (val) => notifier.updateCompanyName(val),
            ),
            const SizedBox(height: 16),

            Text(
              '受給者氏名 / 担当者名（給与明細・源泉徴収票・帳票印字用）',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              initialValue: settings.employeeName,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: '例: 山田 太郎',
                filled: true,
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              onChanged: (val) =>
                  notifier.updateEmployeeTaxProfile(employeeName: val),
            ),
            const SizedBox(height: 16),

            Text(
              '操作権限ロール (RBAC)',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
            ),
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
            Text(
              '運営形態モード',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
            ),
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

            // 事業年度 決算月設定（1人法人: 1〜12月選択 / 個人事業主: 12月固定）
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '事業年度 決算月',
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                    fontSize: 12,
                    fontFamily: 'Monospace',
                  ),
                ),
                if (isCorporate)
                  SizedBox(
                    width: 130,
                    child: DropdownButtonFormField<int>(
                      value: settings.fiscalEndMonth,
                      isDense: true,
                      decoration: const InputDecoration(
                        filled: true,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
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
                                style: const TextStyle(
                                  fontFamily: 'Monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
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
                      color: AppColors.flightOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.flightOrange.withValues(alpha: 0.4),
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

            Text(
              'カラーテーマ / ダークモード選択',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color,
                fontSize: 12,
                fontFamily: 'Monospace',
              ),
            ),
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
