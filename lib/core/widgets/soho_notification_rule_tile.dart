// ==========================================
// FILE: lib/core/widgets/soho_notification_rule_tile.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../constants/module_type.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🔔 共通・OSローカル通知ルール設定タイル (SohoNotificationRuleTile)
/// - 必須モジュールがすべてONの場合のみスイッチ・営業日数の操作を許可する
/// - OFF切替時は該当IDのOSスケジュール済み通知を即時キャンセルする
class SohoNotificationRuleTile extends ConsumerWidget {
  final NotificationRuleDescriptor descriptor;

  const SohoNotificationRuleTile({super.key, required this.descriptor});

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

    final rule = settings.getNotificationRule(descriptor.ruleId);
    final isModuleActive = descriptor.areRequiredModulesEnabled(
      settings.activeModules,
    );
    final isEffectiveEnabled = isModuleActive && rule.isEnabled;
    final displayTitle = rule.moduleTitle.trim().isNotEmpty
        ? rule.moduleTitle
        : descriptor.defaultTitle;
    final timeStr =
        '${rule.notifyHour.toString().padLeft(2, '0')}:${rule.notifyMinute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isEffectiveEnabled
              ? palette.primary.withValues(alpha: 0.55)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  displayTitle,
                  style: typo.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isModuleActive
                        ? palette.textPrimary
                        : palette.textSecondary,
                  ),
                ),
              ),
              CupertinoSwitch(
                value: isEffectiveEnabled,
                activeTrackColor: palette.primary,
                onChanged: isModuleActive
                    ? (val) async {
                        final updated = rule.copyWith(isEnabled: val);
                        await notifier.updateNotificationRule(updated);
                        if (!val) {
                          final numericId = int.tryParse(descriptor.ruleId);
                          if (numericId != null) {
                            await ref
                                .read(notificationServiceProvider)
                                .cancelNotification(numericId);
                          }
                        }
                      }
                    : null,
              ),
            ],
          ),
          if (!isModuleActive) ...[
            const SizedBox(height: 4),
            Text(
              descriptor.buildDisabledModuleHint(settings.activeModules),
              style: typo.caption,
            ),
          ] else if (isEffectiveEnabled) ...[
            const SizedBox(height: 6),
            if (descriptor.fixedConditionText != null)
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      descriptor.fixedConditionText!,
                      style: typo.caption,
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Text('通知開始: 基準日の', style: typo.caption),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.remove_circle_outline,
                      size: 18,
                      color: palette.primary,
                    ),
                    onPressed: rule.daysBefore > 1
                        ? () => notifier.updateNotificationRule(
                            rule.copyWith(daysBefore: rule.daysBefore - 1),
                          )
                        : null,
                  ),

                  // ==========================================
                  // FILE: lib/core/widgets/soho_notification_rule_tile.dart (2/2)
                  // ==========================================
                  Text(
                    '${rule.daysBefore}営業日前',
                    style: typo.bodySmall.copyWith(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      color: palette.primary,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.add_circle_outline,
                      size: 18,
                      color: palette.primary,
                    ),
                    onPressed: rule.daysBefore < 30
                        ? () => notifier.updateNotificationRule(
                            rule.copyWith(daysBefore: rule.daysBefore + 1),
                          )
                        : null,
                  ),
                  const Spacer(),
                  Text('時刻: $timeStr', style: typo.caption),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
