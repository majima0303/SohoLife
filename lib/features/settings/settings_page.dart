import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import 'sections/data_management_section.dart';
import 'sections/general_tenant_section.dart';
import 'sections/issuer_seal_section.dart';
import 'sections/notification_settings_section.dart';
import 'settings_provider.dart';

/// ⚙️ プラグイン設定画面 UI (`spec_core-v5.md` / `spec_responsive-v1.md` 準拠)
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
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isSoleProprietor =
        settings.businessMode == BusinessMode.soleProprietor;

    // 個人事業主モード ＆ RBACロールに応じた表示モジュール絞り込み
    final visibleModules = ModuleType.values.where((type) {
      if (!settings.canAccessModule(type)) return false;
      if (isSoleProprietor &&
          (type == ModuleType.payroll || type == ModuleType.yearEndTax)) {
        return false;
      }
      return true;
    }).toList();

    final children = List<Widget>.empty(growable: true);
    children.add(_buildGroupHeader('グループA：事業者・共通基盤設定'));
    children.add(const GeneralTenantSection());
    if (settings.canEditTenantAndSeal) {
      children.add(const SizedBox(height: 12));
      children.add(const IssuerSealSection());
    }
    children.add(const SizedBox(height: 12));
    children.add(const NotificationSettingsSection());
    children.add(const SizedBox(height: 24));

    children.add(_buildGroupHeader('グループB：機能モジュール管理（プラグインDI）'));
    children.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
        child: Text(
          settings.isMember
              ? '一般メンバー権限では「勤怠・経費・給与・年末調整」の個人設定のみ利用可能です（機能のON/OFFは管理者が設定します）。'
              : '初期値はすべてOFFです。ONにした機能だけがスタート画面および設定画面で活性化します。',
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: palette.textSecondary,
          ),
        ),
      ),
    );

    for (final type in visibleModules) {
      final isRegistered = registry.containsKey(type);
      final isEnabled = settings.activeModules.contains(type);
      final modulePlugin = registry[type];
      final settingsSection =
          (isEnabled && isRegistered && modulePlugin != null)
          ? modulePlugin.buildSettingsSection(context)
          : null;

      final cardChildren = List<Widget>.empty(growable: true);
      cardChildren.add(
        SwitchListTile(
          value: isEnabled && isRegistered,
          onChanged: (isRegistered && !settings.isMember)
              ? (val) => notifier.toggleModule(type, val)
              : null,
          activeThumbColor: Colors.white,
          activeTrackColor: AppColors.flightOrange,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.flightOrange.withValues(
                    alpha: isRegistered ? 0.18 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _getModuleIcon(type),
                  color: isRegistered
                      ? AppColors.flightOrange
                      : palette.textSecondary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  type.title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isRegistered
                        ? palette.textPrimary
                        : palette.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!isRegistered) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.textSecondary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: palette.border, width: 0.8),
                  ),
                  child: Text(
                    '準備中 (${type.phaseName})',
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'Monospace',
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              type.subtitle,
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ),
        ),
      );
      if (settingsSection != null) {
        cardChildren.add(Divider(height: 1, color: palette.border));
        cardChildren.add(
          Padding(padding: const EdgeInsets.all(12), child: settingsSection),
        );
      }

      children.add(
        Card(
          color: palette.card,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: (isEnabled && isRegistered)
                  ? AppColors.flightOrange
                  : palette.border,
              width: (isEnabled && isRegistered) ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cardChildren,
          ),
        ),
      );
    }

    if (!settings.isMember) {
      children.add(const SizedBox(height: 24));
      children.add(_buildGroupHeader('グループC：データ統合管理 (Single Source of Truth)'));
      children.add(const DataManagementSection());
    }
    children.add(const SizedBox(height: 32));

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text(
          '⚙️ 設定・環境構築',
          style: TextStyle(
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: palette.card.withValues(alpha: 0.85),
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SohoResponsiveContainer(
          maxWidth: 840.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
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
