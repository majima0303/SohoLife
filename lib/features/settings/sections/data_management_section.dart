import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/soho_confirm_delete_dialog.dart';
import '../settings_provider.dart';

/// 📦 グループC：データ統合管理 (ゴミ箱・9-Vaultバックアップ/全初期化) セクション (`spec_core-v5.md` 準拠)
class DataManagementSection extends ConsumerWidget {
  const DataManagementSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final isAdmin = settings.userRole == UserRole.admin;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isAdmin) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warningOrange.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.warningOrange.withValues(alpha: 0.5),
                  ),
                ),
                child: const Text(
                  '🔒 ゴミ箱の完全消去および全初期化は「管理者 (Admin)」権限のみ実行できます。',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.warningOrange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
            const Text(
              '🗑️ 論理削除済みデータ (ゴミ箱) の管理',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 4),
            const Text(
              '削除操作されたレコードは論理削除マークが付き安全に保持されています。完全消去する場合はゴミ箱を空にしてください。',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            FutureBuilder<int>(
              future: notifier.countLogicalDeletedRecords(),
              builder: (context, snapshot) {
                final deletedCount = snapshot.data ?? 0;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '保管中の削除レコード: $deletedCount 件',
                      style: const TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 12,
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(
                        Icons.delete_sweep_rounded,
                        size: 16,
                        color: AppColors.warningOrange,
                      ),
                      label: const Text(
                        'ゴミ箱を空にする',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.warningOrange,
                        ),
                      ),
                      onPressed: (!isAdmin || deletedCount == 0)
                          ? null
                          : () async {
                              final confirmed =
                                  await SohoConfirmDeleteDialog.show(
                                    context,
                                    title: 'ゴミ箱を空にする',
                                    itemName: '保管中の削除レコード：$deletedCount 件',
                                    message: 'ゴミ箱内の論理削除データを完全に物理消去します。\nこの操作は取り消すことができません。よろしいですか？',
                                    confirmLabel: '完全消去する',
                                    confirmColor: AppColors.warningOrange,
                                  );
                              if (!confirmed) return;
                              await notifier.purgeTrash();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('ゴミ箱を空にし、論理削除データを完全消去しました'),
                                    backgroundColor: AppColors.successGreen,
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 24),
            const Text(
              '📦 統合データバックアップ ＆ 復元 (9-Vault)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 4),
            const Text(
              '9つのVault領域および印影・証憑バイナリを1つの統合JSONとして出力します。',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('バックアップ'),
                    onPressed: () async {
                      final jsonStr = await notifier.exportBackupData();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'バックアップデータを生成しました (${jsonStr.length} bytes)',
                            ),
                            backgroundColor: AppColors.successGreen,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(
                      Icons.delete_forever,
                      size: 18,
                      color: AppColors.errorRed,
                    ),
                    label: const Text(
                      '全初期化',
                      style: TextStyle(color: AppColors.errorRed),
                    ),
                    onPressed: !isAdmin
                        ? null
                        : () async {
                            final confirmed =
                                await SohoConfirmDeleteDialog.show(
                                  context,
                                  title: '全データの完全初期化',
                                  itemName: '全領域 ＆ アプリ共通設定',
                                  message: '勤怠・経費・販売・給与・会計・年末調整・納税およびすべての設定データが完全に消去され、初期状態に戻ります。\nバックアップを取っていない場合、データの復元はできません。本当に実行しますか？',
                                  confirmLabel: '全初期化する',
                                  confirmColor: AppColors.errorRed,
                                );
                            if (!confirmed) return;
                            await notifier.resetAllData();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('すべてのデータと設定を初期化しました'),
                                  backgroundColor: AppColors.errorRed,
                                ),
                              );
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
