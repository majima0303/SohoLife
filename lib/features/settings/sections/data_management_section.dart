import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/soho_confirm_delete_dialog.dart';
import '../settings_provider.dart';

/// 📦 グループC：データ統合管理 (ゴミ箱・9-Vaultバックアップ/リストア/全初期化) セクション
class DataManagementSection extends ConsumerWidget {
  const DataManagementSection({super.key});

  Future<void> _showRestoreDialog(
    BuildContext context,
    SettingsNotifier notifier,
    AppThemePalette palette,
  ) async {
    final jsonController = TextEditingController();
    final rawJson = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text(
          '📥 統合バックアップからリストア',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: palette.textPrimary,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '出力済みの統合JSONバックアップ内容を貼り付けて復元を実行します。',
                style: TextStyle(fontSize: 12, color: palette.textSecondary),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text(
                    'クリップボードから貼付',
                    style: TextStyle(fontSize: 11),
                  ),
                  onPressed: () async {
                    final clip = await Clipboard.getData(Clipboard.kTextPlain);
                    if (clip?.text != null) {
                      jsonController.text = clip!.text!;
                    }
                  },
                ),
              ),
              TextField(
                controller: jsonController,
                maxLines: 6,
                style: TextStyle(
                  fontFamily: 'Monospace',
                  fontSize: 11,
                  color: palette.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: '{"schemaVersion": "5.0", ...}',
                  hintStyle: TextStyle(
                    color: palette.textSecondary.withValues(alpha: 0.7),
                  ),
                  filled: true,
                  fillColor: palette.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border, width: 1.2),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border, width: 1.2),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, jsonController.text.trim()),
            child: const Text('検証して復元'),
          ),
        ],
      ),
    );
    jsonController.dispose();

    if (rawJson == null || rawJson.isEmpty || !context.mounted) return;
    // 先祖返り（Degradation）事前チェック
    final check = notifier.checkBackupDegradation(rawJson);
    if (!check.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('バックアップJSONの形式が正しくありません'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }
    if (check.isDegradation) {
      final dateLabel = check.backupDate != null
          ? DateFormat('yyyy/MM/dd HH:mm').format(check.backupDate!)
          : '不明';
      final proceed = await SohoConfirmDeleteDialog.show(
        context,
        title: '古いバックアップの復元警告（先祖返り防止）',
        itemName: 'バックアップ作成日時: $dateLabel',
        message: '選択されたバックアップは現在端末内にある最新データよりも古い日時のデータです。\n復元を実行すると最新の変更内容が上書きされます。本当に復元しますか？',
        confirmLabel: '上書きして復元する',
        confirmColor: AppColors.warningOrange,
      );
      if (!proceed || !context.mounted) return;
    }

    final ok = await notifier.importBackupData(rawJson);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? '9-Vault統合データのリストアが完了しました' : 'リストア処理に失敗しました'),
          backgroundColor: ok ? AppColors.successGreen : AppColors.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isAdmin = settings.userRole == UserRole.admin;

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
                  '🔒 ゴミ箱の完全消去・リストア・全初期化は「管理者 (Admin)」権限のみ実行できます。',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.warningOrange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
            Text(
              '🗑️ 論理削除済みデータ (ゴミ箱) の管理',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '削除操作されたレコードは論理削除マークが付き安全に保持されています。完全消去する場合はゴミ箱を空にしてください。',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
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
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontSize: 12,
                        color: palette.textPrimary,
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
            Divider(height: 24, color: palette.border),
            Text(
              '📦 統合データバックアップ ＆ 復元 (9-Vault)',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '9つのVault領域および印影・証憑バイナリを1つの統合JSONとして入出力します。',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download, size: 17),
                    label: const Text('バックアップ', style: TextStyle(fontSize: 12)),
                    onPressed: () async {
                      final jsonStr = await notifier.exportBackupData();
                      await Clipboard.setData(ClipboardData(text: jsonStr));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'バックアップJSONをクリップボードへコピーしました (${jsonStr.length} bytes)',
                            ),
                            backgroundColor: AppColors.successGreen,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.upload_rounded, size: 17),
                    label: const Text('リストア', style: TextStyle(fontSize: 12)),
                    onPressed: !isAdmin
                        ? null
                        : () => _showRestoreDialog(context, notifier, palette),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(
                      Icons.delete_forever,
                      size: 17,
                      color: AppColors.errorRed,
                    ),
                    label: const Text(
                      '全初期化',
                      style: TextStyle(color: AppColors.errorRed, fontSize: 12),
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
