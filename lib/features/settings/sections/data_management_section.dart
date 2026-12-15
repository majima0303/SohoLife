import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/vault/local_device_settings_storage.dart';
import '../../../core/widgets/soho_confirm_delete_dialog.dart';
import '../settings_provider.dart';

/// 📦 グループC：データ統合管理 (クラウドドライブ同期・ゴミ箱・9-Vaultバックアップ/リストア/全初期化) セクション
class DataManagementSection extends ConsumerWidget {
  const DataManagementSection({super.key});

  /// ☁️ クラウドドライブ保存先フォルダの選択 ＆ ホスト登録／既存テナント紐付けダイアログ
  Future<void> _handleSelectCloudDriveFolder(
    BuildContext context,
    SettingsNotifier notifier,
    AppSettings settings,
    AppThemePalette palette,
  ) async {
    final selectedDir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'クラウドドライブの共有フォルダを選択（iCloud / Google Drive / OneDrive 等）',
    );
    if (selectedDir == null || selectedDir.trim().isEmpty || !context.mounted) {
      return;
    }

    // 選択フォルダに既存の soho_tenant_manifest.json があるか確認
    final existingManifest = await notifier.inspectCloudDriveDirectory(
      selectedDir,
    );
    if (!context.mounted) return;

    if (existingManifest != null) {
      // 【2台目以降の端末紐付け】既存テナント検出時の確認ダイアログ
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.cloud_sync_rounded,
                color: AppColors.flightOrange,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '既存のデータ環境（テナント）を検出しました',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '選択したフォルダには、すでに別端末で作成された SOHO LIFE のデータが存在します。',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '事業者名: ${existingManifest.companyName}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'テナントID: ${existingManifest.tenantId}',
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'Monospace',
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '・「クラウドのデータに紐付ける」を選ぶと、この端末でも同じデータを共有・編集できます。\n'
                '・「この端末のデータで上書き」を選ぶと、現在の端末データでクラウド側を置き換えます。',
                style: TextStyle(
                  fontSize: 11,
                  color: palette.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, 'overwrite_host'),
              child: const Text(
                'この端末のデータで上書き',
                style: TextStyle(fontSize: 11, color: AppColors.warningOrange),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, 'link_existing'),
              child: const Text(
                'クラウドのデータに紐付ける',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );

      if (action == null || !context.mounted) return;
      await Future.delayed(Duration.zero);

      final ok = action == 'link_existing'
          ? await notifier.linkToExistingCloudDriveTenant(selectedDir)
          : await notifier.connectToCloudDriveAsHost(selectedDir);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? (action == 'link_existing'
                        ? 'クラウド上の既存データ環境へ紐付けが完了しました'
                        : 'この端末のデータでクラウド同期を開始しました')
                  : 'クラウドフォルダの紐付けに失敗しました',
            ),
            backgroundColor: ok ? AppColors.successGreen : AppColors.errorRed,
          ),
        );
      }
    } else {
      // 【1台目（ホスト登録）】新規フォルダへ現在のローカルデータ一式をコピーして同期開始
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.cloud_upload_rounded,
                color: AppColors.flightOrange,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'クラウドドライブ同期を開始しますか？',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '現在の端末に保存されている全データ（9-Vault JSON および証憑・印影画像）を以下のフォルダへコピーし、以後の保存先として利用します。',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.border),
                ),
                child: Text(
                  selectedDir,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'Monospace',
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('同期を開始する'),
            ),
          ],
        ),
      );

      if (confirmed != true || !context.mounted) return;
      final ok = await notifier.connectToCloudDriveAsHost(selectedDir);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'クラウドドライブへのデータ移行と同期設定が完了しました' : 'クラウドフォルダへの移行に失敗しました',
            ),
            backgroundColor: ok ? AppColors.successGreen : AppColors.errorRed,
          ),
        );
      }
    }
  }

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

  /// ⚠️ 全データ初期化ダイアログ（端末固有設定の同時初期化オプション付き）
  Future<({bool confirmed, bool resetDeviceSettings})> _showFactoryResetDialog(
    BuildContext context,
    AppThemePalette palette,
  ) async {
    bool resetDeviceSettings = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.errorRed,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '全データの完全初期化',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.errorRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.errorRed.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  '対象：全業務領域（9-Vault）＆ アプリ共通設定',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.errorRed,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '勤怠・経費・販売・給与・会計・年末調整・納税およびすべての事業者設定データが完全に消去され、初期状態に戻ります。\nバックアップを取っていない場合、データの復元はできません。',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  setDialogState(() {
                    resetDeviceSettings = !resetDeviceSettings;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: resetDeviceSettings
                          ? AppColors.errorRed
                          : palette.border,
                      width: resetDeviceSettings ? 1.4 : 1.0,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: resetDeviceSettings,
                          activeColor: AppColors.errorRed,
                          onChanged: (val) {
                            setDialogState(() {
                              resetDeviceSettings = val ?? false;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '端末固有の設定も同時に初期化する',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '※通常はGemini APIキーやクラウド同期フォルダ設定が端末に保持されます。1から完全にやり直す場合のみチェックを入れてください。',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: palette.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.errorRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                '全初期化する',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    return (
      confirmed: confirmed ?? false,
      resetDeviceSettings: resetDeviceSettings,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final deviceConfig = ref.watch(localDeviceConfigProvider);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isAdmin = settings.userRole == UserRole.admin;
    final isCloudActive = deviceConfig.isCloudDriveActive;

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
                  '🔒 保存先変更・ゴミ箱完全消去・リストア・全初期化は「管理者 (Admin)」権限のみ実行できます。',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.warningOrange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],

            // =================================================================
            // ☁️ 1人複数端末対応：クラウドドライブ保存先フォルダ設定
            // =================================================================
            Row(
              children: [
                Icon(
                  isCloudActive
                      ? Icons.cloud_done_rounded
                      : Icons.folder_special_rounded,
                  size: 18,
                  color: isCloudActive
                      ? AppColors.successGreen
                      : AppColors.flightOrange,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '☁️ データ保存先 ＆ クラウドドライブ同期',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isCloudActive
                                ? AppColors.successGreen
                                : palette.textSecondary)
                            .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          (isCloudActive
                                  ? AppColors.successGreen
                                  : palette.textSecondary)
                              .withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    isCloudActive ? 'クラウド同期中' : '端末ローカル保存',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isCloudActive
                          ? AppColors.successGreen
                          : palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'iCloud Drive・Google Drive・OneDrive 等の同期フォルダを指定すると、PCとスマホなど複数端末で同じデータを共有できます（APIキーは端末ごとに個別保持されます）。',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCloudActive
                        ? '同期フォルダ: ${deviceConfig.cloudDriveDirectoryPath}'
                        : '保存先: 端末アプリ専用ドキュメント領域（デフォルト）',
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 11,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'テナントID: ${settings.tenantId}',
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 10,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.flightOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: Text(
                      isCloudActive ? '同期フォルダを変更' : 'クラウドフォルダを選択して同期',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: !isAdmin
                        ? null
                        : () => _handleSelectCloudDriveFolder(
                            context,
                            notifier,
                            settings,
                            palette,
                          ),
                  ),
                ),
                if (isCloudActive) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link_off_rounded, size: 16),
                    label: const Text(
                      'ローカルへ戻す',
                      style: TextStyle(fontSize: 11),
                    ),
                    onPressed: !isAdmin
                        ? null
                        : () async {
                            final confirmed =
                                await SohoConfirmDeleteDialog.show(
                                  context,
                                  title: 'クラウド同期の解除（ローカル保存へ復帰）',
                                  itemName:
                                      deviceConfig.cloudDriveDirectoryPath,
                                  message: 'クラウド上のデータは削除せずそのまま残し、最新のデータを端末ローカル領域へコピーした上で同期を解除します。よろしいですか？',
                                  confirmLabel: 'ローカルへ戻す',
                                  confirmColor: AppColors.warningOrange,
                                );
                            if (!confirmed) return;
                            await notifier.disconnectCloudDriveToLocal(
                              copyCloudDataToLocal: true,
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('端末ローカル保存モードへ切り替えました'),
                                  backgroundColor: AppColors.successGreen,
                                ),
                              );
                            }
                          },
                  ),
                ],
              ],
            ),
            Divider(height: 28, color: palette.border),
            // =================================================================
            // 🗑️ 論理削除済みデータ (ゴミ箱) の管理
            // =================================================================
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
            FutureBuilder(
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
                            final result = await _showFactoryResetDialog(
                              context,
                              palette,
                            );
                            if (!result.confirmed) return;

                            await notifier.resetAllData();
                            if (result.resetDeviceSettings) {
                              await ref
                                  .read(localDeviceConfigProvider.notifier)
                                  .resetAll();
                            }

                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    result.resetDeviceSettings
                                        ? '業務データ・事業者設定および端末固有設定をすべて初期化しました'
                                        : '業務データと事業者設定を初期化しました（端末固有設定は保持されています）',
                                  ),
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
