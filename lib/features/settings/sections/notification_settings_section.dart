import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/theme/app_colors.dart';
import '../settings_provider.dart';

/// 🔔 グループA-3：機能別OSローカル通知ルール設定セクション (`spec_core-v5.md` 第7.2項準拠)
class NotificationSettingsSection extends ConsumerStatefulWidget {
  const NotificationSettingsSection({super.key});

  @override
  ConsumerState<NotificationSettingsSection> createState() =>
      _NotificationSettingsSectionState();
}

class _NotificationSettingsSectionState
    extends ConsumerState<NotificationSettingsSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isCorporate = settings.businessMode == BusinessMode.corporate;

    // 運営形態 ＆ RBACロールに応じた表示通知ルールの絞り込み
    final List<String> targetRuleIds;
    if (settings.isMember) {
      targetRuleIds = isCorporate
          ? const ['1001', '3001', '4001']
          : const ['1001'];
    } else {
      targetRuleIds = isCorporate
          ? const ['1001', '200000', '3001', '3003', '4001', '5001']
          : const ['1001', '200000', '5001'];
    }

    final enabledCount = targetRuleIds
        .where((id) => settings.getNotificationRule(id).isEnabled)
        .length;

    return Card(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: _isExpanded ? AppColors.flightOrange : palette.border,
          width: _isExpanded ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: AppColors.flightOrange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'OSローカル通知・リマインド設定',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '$enabledCount / ${targetRuleIds.length} 有効',
                      style: const TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.flightOrange,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded) ...[
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '※未完了イベントが存在する場合のみ、基準日の指定営業日前に通知を発火します（完了時は自動キャンセル）。',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...targetRuleIds.map((ruleId) {
                    final rule = settings.getNotificationRule(ruleId);
                    final timeStr =
                        '${rule.notifyHour.toString().padLeft(2, '0')}:${rule.notifyMinute.toString().padLeft(2, '0')}';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: rule.isEnabled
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
                                  rule.moduleTitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              CupertinoSwitch(
                                value: rule.isEnabled,
                                activeTrackColor: AppColors.flightOrange,
                                onChanged: (val) async {
                                  final updated = rule.copyWith(isEnabled: val);
                                  await notifier.updateNotificationRule(
                                    updated,
                                  );
                                  if (!val) {
                                    final numericId = int.tryParse(ruleId);
                                    if (numericId != null) {
                                      await ref
                                          .read(notificationServiceProvider)
                                          .cancelNotification(numericId);
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                          if (rule.isEnabled) ...[
                            const SizedBox(height: 6),
                            if (ruleId == '3003')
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
                                      '通知条件: 支給予定日の翌朝 09:00（未支給時のみ・管理者/経理限定）',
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
                                            rule.copyWith(
                                              daysBefore: rule.daysBefore - 1,
                                            ),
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
                                            rule.copyWith(
                                              daysBefore: rule.daysBefore + 1,
                                            ),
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
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
