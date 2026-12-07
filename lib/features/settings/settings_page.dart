import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/theme/app_colors.dart';
import 'sections/data_management_section.dart';
import 'sections/general_tenant_section.dart';
import 'sections/issuer_seal_section.dart';
import 'sections/notification_settings_section.dart';
import 'settings_provider.dart';

/// ⚙️ プラグイン設定画面 UI (`spec_core-v5.md` 準拠)
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  /// ホーム画面のコックピットカードと完全に同一のアイコンを返却
  IconData _getModuleIcon(ModuleType type) {
    switch (type) {
      case ModuleType.attendance:
        return Icons.access_time_filled_rounded;
      case ModuleType.expense:
        return Icons.receipt_long_rounded;
      case ModuleType.sales:
        return Icons.payments_rounded;
      case ModuleType.payroll:
        return Icons.account_balance_wallet_rounded;
      case ModuleType.accounting:
        return Icons.account_balance_rounded;
      case ModuleType.yearEndTax:
        return Icons.fact_check_outlined;
      case ModuleType.taxPayment:
        return Icons.request_quote_rounded;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final registry = ref.watch(moduleRegistryProvider);
    final isSoleProprietor =
        settings.businessMode == BusinessMode.soleProprietor;

    const List<Widget> groupASections = [
      GeneralTenantSection(),
      SizedBox(height: 12),
      IssuerSealSection(),
      SizedBox(height: 12),
      NotificationSettingsSection(),
    ];

    // 個人事業主モード時は「給与・役員報酬」「年末調整」を完全非表示
    final visibleModules = ModuleType.values.where((type) {
      if (isSoleProprietor &&
          (type == ModuleType.payroll || type == ModuleType.yearEndTax)) {
        return false;
      }
      return true;
    }).toList();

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
          _buildGroupHeader('グループA：事業者・共通基盤設定'),
          ...groupASections,
          const SizedBox(height: 24),

          _buildGroupHeader('グループB：機能モジュール管理（プラグインDI）'),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              '初期値はすべてOFFです。ONにした機能だけがスタート画面および設定画面で活性化します。',
              style: TextStyle(fontSize: 12, height: 1.4),
            ),
          ),

          ...visibleModules.map((type) {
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
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.flightOrange.withValues(
                              alpha: isRegistered ? 0.2 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            _getModuleIcon(type),
                            color: isRegistered
                                ? AppColors.flightOrange
                                : Colors.grey,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            type.title,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isRegistered ? null : Colors.grey,
                            ),
                            overflow: TextOverflow.ellipsis,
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
                              color: Colors.grey.withValues(alpha: 0.3),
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
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        type.subtitle,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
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
