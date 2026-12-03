import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/constants/module_type.dart';
import 'settings_provider.dart';
import 'sections/general_tenant_section.dart';
import 'sections/issuer_seal_section.dart';
import 'sections/data_management_section.dart';

/// ⚙️ プラグイン設定画面 UI (`spec_core-v4.md` 準拠)
/// グループA・Cの各設定ブロックは `sections/` 配下の独立ウィジェットとして合成し、
/// 今後の共通設定追加時も本体の肥大化を防ぐ「器」として機能します。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final registry = ref.watch(moduleRegistryProvider);

    // グループA：共通基盤設定セクションリスト（新規追加時はここへ1行足すだけ）
    const List<Widget> groupASections = [
      GeneralTenantSection(),
      SizedBox(height: 12),
      IssuerSealSection(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '⚙️ 設定・環境構築',
          style: TextStyle(
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // -------------------------------------------------------------
          // グループA：事業者・共通基盤設定
          // -------------------------------------------------------------
          _buildGroupHeader('グループA：事業者・共通基盤設定'),
          ...groupASections,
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
                  color: isEnabled
                      ? AppColors.flightOrange
                      : AppColors.borderNavy,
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
                        Text(
                          type.iconEmoji,
                          style: const TextStyle(fontSize: 18),
                        ),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.grey.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '準備中 (${type.phaseName})',
                              style: const TextStyle(
                                fontSize: 10,
                                fontFamily: 'Monospace',
                              ),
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
          const DataManagementSection(),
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
