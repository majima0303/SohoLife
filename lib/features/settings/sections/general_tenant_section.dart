import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../settings_provider.dart';

/// 🏢 グループA-1：事業者名・セッションID・RBAC権限・運営形態・UIテーマ設定セクション
class GeneralTenantSection extends ConsumerWidget {
  const GeneralTenantSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 事業者名入力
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

            // セッション・マルチテナント情報 (テナントID / ユーザーID)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'テナントID (Tenant)',
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                          fontSize: 11,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.borderNavy),
                        ),
                        child: Text(
                          settings.tenantId,
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ユーザーID (User)',
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                          fontSize: 11,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.borderNavy),
                        ),
                        child: Text(
                          settings.userId,
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ユーザー権限ロール選択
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

            // 運営形態モード選択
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
            const SizedBox(height: 16),

            // カラーテーマ選択 (OSデフォルトを含む5択)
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
