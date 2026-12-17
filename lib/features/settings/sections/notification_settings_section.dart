import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/module_type.dart';
import '../../../core/module/module_registry_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/soho_notification_rule_tile.dart';
import '../settings_provider.dart';

/// 🔔 グループA-3：OSローカル通知・リマインド設定セクション（プラグインDI収集方式）
/// - 各機能モジュール（SohoModule）から動的に通知ルール定義を収集して描画する
/// - 分母 = DI展開された通知カード総数、分子 = 有効（ONかつ必須モジュール有効）数
class NotificationSettingsSection extends ConsumerStatefulWidget {
  const NotificationSettingsSection({super.key});

  @override
  ConsumerState<NotificationSettingsSection> createState() =>
      _NotificationSettingsSectionState();
}

class _NotificationSettingsSectionState
    extends ConsumerState<NotificationSettingsSection> {
  bool _isExpanded = true;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final registry = ref.watch(moduleRegistryProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );

    // 1. ModuleType定義順でDIレジストリから現在表示すべき通知ルールを収集
    final deployedDescriptors = <NotificationRuleDescriptor>[];
    for (final type in ModuleType.values) {
      final module = registry[type];
      if (module != null) {
        deployedDescriptors.addAll(module.getNotificationRules(settings));
      }
    }

    // 2. 展開された総数を分母、実効ON（必須モジュール有効 ＆ 通知スイッチON）を分子として算出
    final totalCount = deployedDescriptors.length;
    final enabledCount = deployedDescriptors.where((desc) {
      final isModuleActive = desc.areRequiredModulesEnabled(
        settings.activeModules,
      );
      final isRuleOn = settings.getNotificationRule(desc.ruleId).isEnabled;
      return isModuleActive && isRuleOn;
    }).length;

    return Card(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: _isExpanded ? palette.primary : palette.border,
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
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: palette.primary,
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
                      color: palette.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '$enabledCount / $totalCount 有効',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: palette.primary,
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
                    '※未完了イベントが存在する場合のみ、基準日の指定営業日前に通知を発火します（完了時は自動キャンセル）。有効化されている機能モジュールのみ設定変更できます。',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (deployedDescriptors.isEmpty)
                    Text(
                      '現在表示可能な通知ルールはありません。',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    )
                  else
                    ...deployedDescriptors.map(
                      (desc) => SohoNotificationRuleTile(descriptor: desc),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
