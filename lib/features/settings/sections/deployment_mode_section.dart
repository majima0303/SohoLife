import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/soho_theme_extension.dart';
import '../../../core/vault/deployment_mode_provider.dart';
import '../../../core/vault/local_device_settings_storage.dart';

/// 🧭 グループA-0：運用スタイル・保存先設定（① / ②-1 / ②-2 / ③ 切替入口カード）
class DeploymentModeSection extends ConsumerWidget {
  const DeploymentModeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:palette, :typo, :settings) = ref.watchSohoTheme(context);
    final deployment = ref.watch(deploymentStateProvider);
    final configNotifier = ref.read(localDeviceConfigProvider.notifier);
    final canManageDeployment = !settings.isMember;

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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  Icons.cloud_sync_rounded,
                  color: palette.primary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '運用スタイル・データ保存先',
                    style: typo.titleMedium.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.primary, width: 0.8),
                  ),
                  child: Text(
                    deployment.pattern.badgeLabel,
                    style: typo.badge.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '利用人数や端末台数に合わせて保存先を切り替えられます（業務データはそのまま引き継がれます）。',
              style: typo.caption.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 12),
            ...StorageLocationMode.values.map((mode) {
              final isSelected = deployment.storageMode == mode;
              final requiresPro = mode == StorageLocationMode.cloudDb;
              final isLocked =
                  requiresPro && !deployment.subscriptionPlan.isPro;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: isSelected
                      ? palette.primary.withValues(alpha: 0.10)
                      : palette.background,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected ? palette.primary : palette.border,
                      width: isSelected ? 1.4 : 0.9,
                    ),
                  ),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: isSelected
                          ? palette.primary
                          : palette.textSecondary,
                      size: 20,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            mode.label,
                            style: typo.bodyMedium.copyWith(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (requiresPro) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (isLocked
                                          ? palette.textSecondary
                                          : palette.success)
                                      .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isLocked ? 'Pro限定' : 'Pro有効',
                              style: typo.badge.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isLocked
                                    ? palette.textSecondary
                                    : palette.success,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      mode.description,
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    onTap: !canManageDeployment
                        ? null
                        : () async {
                            if (isLocked) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'クラウドDB自動同期は Pro プランで利用可能です（下の開発用トグルで試せます）',
                                    style: typo.bodySmall.copyWith(
                                      color: palette.onPrimary,
                                    ),
                                  ),
                                  backgroundColor: palette.primary,
                                ),
                              );
                              return;
                            }
                            await configNotifier.updateStorageLocation(
                              mode: mode,
                            );
                          },
                  ),
                ),
              );
            }),
            Divider(height: 20, color: palette.border),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.build_outlined,
                            size: 14,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '【開発検証用】契約プラン状態',
                              style: typo.bodySmall.copyWith(
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: deployment.subscriptionPlan.isPro,
                  activeTrackColor: palette.primary,
                  onChanged: !canManageDeployment
                      ? null
                      : (isPro) async {
                          final nextPlan = isPro
                              ? SubscriptionPlan.pro
                              : SubscriptionPlan.free;
                          await configNotifier.updateSubscriptionPlan(nextPlan);
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
