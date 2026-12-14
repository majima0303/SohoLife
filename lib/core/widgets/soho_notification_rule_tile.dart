import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../constants/module_type.dart';
import '../services/notification_service.dart';
import '../theme/app_colors.dart';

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
    final palette = AppThemePalette.of(context, settings.themeMode);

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
              ? AppColors.flightOrange.withValues(alpha: 0.5)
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
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isModuleActive
                        ? palette.textPrimary
                        : palette.textSecondary,
                  ),
                ),
              ),
              CupertinoSwitch(
                value: isEffectiveEnabled,
                activeTrackColor: AppColors.flightOrange,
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
              style: TextStyle(fontSize: 10.5, color: palette.textSecondary),
            ),
          ] else if (isEffectiveEnabled) ...[
            const SizedBox(height: 6),
            if (descriptor.fixedConditionText != null)
              Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: AppColors.flightOrange,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      descriptor.fixedConditionText!,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Text(
                    '通知開始: 基準日の',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      size: 18,
                      color: AppColors.flightOrange,
                    ),
                    onPressed: rule.daysBefore > 1
                        ? () => notifier.updateNotificationRule(
                            rule.copyWith(daysBefore: rule.daysBefore - 1),
                          )
                        : null,
                  ),
                  Text(
                    '${rule.daysBefore}営業日前',
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.flightOrange,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.add_circle_outline,
                      size: 18,
                      color: AppColors.flightOrange,
                    ),
                    onPressed: rule.daysBefore < 30
                        ? () => notifier.updateNotificationRule(
                            rule.copyWith(daysBefore: rule.daysBefore + 1),
                          )
                        : null,
                  ),
                  const Spacer(),
                  Text(
                    '時刻: $timeStr',
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
