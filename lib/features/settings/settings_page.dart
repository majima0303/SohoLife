import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/constants/module_type.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import 'settings_provider.dart';

/// ⚙️ プラグイン設定画面 UI (`spec_core-v3.md` 準拠)
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final registry = ref.watch(moduleRegistryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '⚙️ 設定・環境構築',
          style: TextStyle(fontFamily: 'Monospace', fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // -------------------------------------------------------------
          // グループA：共通設定項目（事業者名・テナント/ユーザー・運営形態・UIテーマ）
          // -------------------------------------------------------------
          _buildGroupHeader('グループA：事業者・共通基盤設定'),
          Card(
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
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                          label: Text(role.label.split(' ').first, style: const TextStyle(fontSize: 11)),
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
                        ButtonSegment(value: AppThemeMode.slate, label: Text('Slate')),
                        ButtonSegment(value: AppThemeMode.light, label: Text('Light')),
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
          ),
          const SizedBox(height: 24),

          // -------------------------------------------------------------
          // グループB：機能モジュールスイッチ（初期値 ALL OFF）
          // -------------------------------------------------------------
          _buildGroupHeader('グループB：機能モジュール管理（プラグインDI）'),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              '初期値はすべてOFFです。ONにした機能だけがスタート画面および設定画面で活性化します。',
              style: TextStyle(fontSize: 12, height: 1.4),
            ),
          ),

          ...ModuleType.values.map((type) {
            final isRegistered = registry.containsKey(type);
            final isEnabled = settings.activeModules.contains(type);
            final modulePlugin = registry[type];

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isEnabled ? AppColors.flightOrange : AppColors.borderNavy,
                  width: isEnabled ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    value: isEnabled && isRegistered,
                    onChanged: isRegistered
                        ? (val) => notifier.toggleModule(type, val)
                        : null,
                    activeColor: AppColors.flightOrange,
                    title: Row(
                      children: [
                        Text(type.iconEmoji, style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 8),
                        Text(
                          type.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isRegistered ? null : Colors.grey,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!isRegistered)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.grey.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '準備中 (${type.phaseName})',
                              style: const TextStyle(fontSize: 10, fontFamily: 'Monospace'),
                            ),
                          ),
                      ],
                    ),
                    subtitle: Text(
                      type.subtitle,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),

                  // ONの時だけ動的にアコーディオン直下へ各モジュール専用設定UIを挿入
                  if (isEnabled && isRegistered && modulePlugin != null) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: modulePlugin.buildSettingsSection(context),
                    ),
                  ],
                ],
              ),
            );
          }),
          const SizedBox(height: 24),

          // -------------------------------------------------------------
          // グループC：データ統合管理 (ゴミ箱・JSONバックアップ/リストア)
          // -------------------------------------------------------------
          _buildGroupHeader('グループC：データ統合管理 (Single Source of Truth)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                            style: const TextStyle(fontFamily: 'Monospace', fontSize: 12),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.delete_sweep_rounded, size: 16, color: AppColors.warningOrange),
                            label: const Text('ゴミ箱を空にする', style: TextStyle(fontSize: 11, color: AppColors.warningOrange)),
                            onPressed: deletedCount == 0
                                ? null
                                : () async {
                                    final confirmed = await SohoConfirmDeleteDialog.show(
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
                    '9つのVault領域を1つの統合JSONファイルとして出力・復元します。',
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
                                  content: Text('バックアップデータを生成しました (${jsonStr.length} bytes)'),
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
                          icon: const Icon(Icons.delete_forever, size: 18, color: AppColors.errorRed),
                          label: const Text('全初期化', style: TextStyle(color: AppColors.errorRed)),
                          onPressed: () async {
                            final confirmed = await SohoConfirmDeleteDialog.show(
                              context,
                              title: '全データの完全初期化',
                              itemName: '全領域 ＆ アプリ共通設定',
                              message: '勤怠・経費・販売・給与・会計・年末調整・納税およびすべての設定データが完全に消去され、初期状態に戻ります。\nバックアップを取っていない場合、データの復元はできません。本当に実行しますか？',
                              confirmLabel: '全初期化する',
                              confirmColor: AppColors.errorRed,
                            );
                            if (!confirmed) return;                            await notifier.resetAllData();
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
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildGroupHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.flightOrange,
          fontWeight: FontWeight.bold,
          fontSize: 13,
          fontFamily: 'Monospace',
        ),
      ),
    );
  }
}
