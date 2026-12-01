import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'module_registry_provider.dart';
import 'module_type.dart';
import 'settings_provider.dart';

/// ⚙️ SOHO LIFE コックピットプラグイン設定画面 UI
/// 
/// `spec_core-v2.md` 確定仕様に100%準拠。
/// UIテーマ切替は `AppThemeMode.values` を動的に参照する完全汎用設計。
/// `app_colors.dart` / `app_theme.dart` 側のテーマ増減に自動追従します。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late TextEditingController _companyController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _companyController = TextEditingController(text: settings.companyName);
  }

  @override
  void dispose() {
    _companyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final registry = ref.watch(moduleRegistryProvider);
    final currentPlatformBrightness = MediaQuery.of(context).platformBrightness;
    final palette = AppThemePalette.fromMode(
      settings.themeMode,
      brightness: currentPlatformBrightness,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text(
          '⚙️ システム ＆ プラグイン設定',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: palette.card.withOpacity(0.85),
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          // ==========================================
          // グループ A: アプリ共通基盤設定
          // ==========================================
          _buildSectionHeader(palette, '🏢 アプリ共通設定', '事業者・テーマ・バックアップ'),
          const SizedBox(height: 10),

          // 1. 事業者名 / 会社名設定
          _buildCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '事業者名 / 会社名',
                  style: TextStyle(color: palette.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _companyController,
                  style: TextStyle(color: palette.textPrimary, fontSize: 15),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: palette.background,
                    hintText: '例: 株式会社SOHOラボ / 田中太郎事務所',
                    hintStyle: TextStyle(
                      color: palette.textSecondary.withOpacity(0.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onSubmitted: (val) {
                    ref.read(settingsProvider.notifier).updateCompanyName(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. 運営形態モード選択
          _buildCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '運営形態モード',
                  style: TextStyle(color: palette.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<BusinessMode>(
                    segments: BusinessMode.values.map((mode) {
                      return ButtonSegment<BusinessMode>(
                        value: mode,
                        label: Text(
                          mode.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      );
                    }).toList(),
                    selected: {settings.businessMode},
                    onSelectionChanged: (set) {
                      if (set.isNotEmpty) {
                        ref
                            .read(settingsProvider.notifier)
                            .updateBusinessMode(set.first);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  settings.businessMode.description,
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. UIテーマ切替（完全汎用化ダイナミックコンポーネント）
          _buildCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'カラーテーマ ＆ UIバリエーション',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${AppThemeMode.values.length}テーマ選択可',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 11,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // AppThemeMode.values を動的にマッピング描画。
                // 今後 enum AppThemeMode にテーマを追加・削除しても settings_page.dart の改修は一切不要です。
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppThemeMode.values.map((tMode) {
                    final isSelected = settings.themeMode == tMode;

                    // 16進数カラー文字列パースによるプレビューバッジ（OS設定等はアイコン描画）
                    Color? previewColor;
                    if (tMode.hexValue.startsWith('0xFF')) {
                      try {
                        previewColor = Color(int.parse(tMode.hexValue));
                      } catch (_) {}
                    }

                    return ChoiceChip(
                      avatar: previewColor != null
                          ? Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: previewColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected ? Colors.white : palette.border,
                                  width: 1.5,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.phonelink_setup_rounded,
                              size: 14,
                              color: isSelected ? Colors.white : palette.textSecondary,
                            ),
                      label: Text(tMode.label),
                      selected: isSelected,
                      selectedColor: AppColors.flightOrange,
                      backgroundColor: palette.background,
                      side: BorderSide(
                        color: isSelected ? AppColors.flightOrange : palette.border,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : palette.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          ref
                              .read(settingsProvider.notifier)
                              .updateThemeMode(tMode);
                        }
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ==========================================
          // グループ B: 機能モジュール プラグインスイッチ
          // ==========================================
          _buildSectionHeader(palette, '🔌 機能モジュールプラグイン', '必要な機能のみONに設定'),
          const SizedBox(height: 10),

          ...ModuleType.values.map((mType) {
            final isActive = settings.activeModules.contains(mType);
            final registeredModule = registry[mType];
            final customSettingsSection =
                isActive ? registeredModule?.buildSettingsSection(context) : null;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive ? AppColors.flightOrange : palette.border,
                  width: isActive ? 1.5 : 1.0,
                ),
              ),
              child: ExpansionTile(
                initiallyExpanded: isActive,
                key: ValueKey('${mType.id}_$isActive'),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (isActive ? AppColors.flightOrange : palette.border)
                        .withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    mType.icon,
                    color: isActive ? AppColors.flightOrange : palette.textSecondary,
                    size: 20,
                  ),
                ),
                title: Text(
                  mType.title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  '${mType.phaseName} // ${mType.subtitle}',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                trailing: CupertinoSwitch(
                  value: isActive,
                  activeColor: AppColors.flightOrange,
                  onChanged: (val) {
                    ref.read(settingsProvider.notifier).toggleModule(mType, val);
                  },
                ),
                children: [
                  if (isActive)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: customSettingsSection ??
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.background,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  color: AppColors.flightOrange,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${mType.title} の基本設定は有効化されています。',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ),
                ],
              ),
            );
          }).toList(),

          const SizedBox(height: 24),

          // ==========================================
          // グループ C: 9-Vault データ統合管理
          // ==========================================
          _buildSectionHeader(palette, '💾 データ統合管理 (Vault)', '統合JSON出力・復元'),
          const SizedBox(height: 10),
          _buildCard(
            palette: palette,
            child: Column(
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final json = await ref
                        .read(settingsProvider.notifier)
                        .exportBackupData();
                    if (context.mounted) {
                      _showBackupDialog(context, palette, 'エクスポート成功', json);
                    }
                  },
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('統合JSONバックアップを出力'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    _showResetConfirmDialog(context, palette, ref);
                  },
                  icon: const Icon(
                    Icons.delete_forever_rounded,
                    color: AppColors.errorRed,
                    size: 18,
                  ),
                  label: const Text(
                    '全データを初期化',
                    style: TextStyle(color: AppColors.errorRed),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.errorRed),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    AppThemePalette palette,
    String title,
    String subtitle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildCard({
    required AppThemePalette palette,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border, width: 1.0),
      ),
      child: child,
    );
  }

  void _showBackupDialog(
    BuildContext context,
    AppThemePalette palette,
    String title,
    String content,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text(title, style: TextStyle(color: palette.textPrimary)),
        content: SingleChildScrollView(
          child: SelectableText(
            content,
            style: const TextStyle(
              fontFamily: 'Monospace',
              fontSize: 11,
              color: AppColors.textMuted,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              '閉じる',
              style: TextStyle(color: AppColors.flightOrange),
            ),
          ),
        ],
      ),
    );
  }

  void _showResetConfirmDialog(
    BuildContext context,
    AppThemePalette palette,
    WidgetRef ref,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: const Text(
          '⚠️ 全データ初期化の確認',
          style: TextStyle(color: AppColors.errorRed),
        ),
        content: Text(
          '9領域すべてのローカルVaultデータおよび共通設定が消去されます。この操作は取り消せません。実行しますか？',
          style: TextStyle(color: palette.textPrimary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'キャンセル',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(settingsProvider.notifier).resetAllData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('全データを初期化しました')),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
            ),
            child: const Text('初期化実行', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
