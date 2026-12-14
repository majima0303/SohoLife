import 'dart:ui';

import 'package:flutter/cupertino.dart';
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
import 'settings_detail_sub_page.dart';
import 'settings_provider.dart';

/// ⚙️ 第1階層：設定トップ（ハブ・目次画面 / 2階層ナビゲーション対応）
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

  void _openSubPage(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => SettingsDetailSubPage(title: title, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final registry = ref.watch(moduleRegistryProvider);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isSoleProprietor =
        settings.businessMode == BusinessMode.soleProprietor;

    final visibleModules = ModuleType.values.where((type) {
      if (!settings.canAccessModule(type)) return false;
      if (isSoleProprietor &&
          (type == ModuleType.payroll || type == ModuleType.yearEndTax)) {
        return false;
      }
      return true;
    }).toList();

    final commonMenus = <_CommonMenuItem>[
      _CommonMenuItem(
        icon: Icons.business_rounded,
        title: '事業者・メンバー・外観',
        subtitle: '事業者名・運営形態・決算月・テーマ・メンバー権限',
        sectionBuilder: () => const GeneralTenantSection(),
      ),
      if (settings.canEditTenantAndSeal)
        _CommonMenuItem(
          icon: Icons.verified_outlined,
          title: '帳票発行者・自社印影',
          subtitle: 'インボイスT番号・所在地・振込先・自社印影登録',
          sectionBuilder: () => const IssuerSealSection(),
        ),
      _CommonMenuItem(
        icon: Icons.notifications_active_outlined,
        title: '通知・リマインド設定',
        subtitle: '勤怠・経費・給与・税務のOSローカル通知ルール',
        sectionBuilder: () => const NotificationSettingsSection(),
      ),
      if (!settings.isMember)
        _CommonMenuItem(
          icon: Icons.storage_rounded,
          title: 'データ管理・バックアップ',
          subtitle: '統合JSON出力・復元・ゴミ箱・全データ初期化',
          sectionBuilder: () => const DataManagementSection(),
        ),
    ];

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
            children: [
              _buildGroupHeader('グループA：事業者・共通基盤設定'),
              Card(
                color: palette.card,
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.border, width: 1.0),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < commonMenus.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, indent: 52, color: palette.border),
                      _buildCommonMenuTile(
                        context: context,
                        palette: palette,
                        item: commonMenus[i],
                        isFirst: i == 0,
                        isLast: i == commonMenus.length - 1,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _buildGroupHeader('グループB：機能モジュール管理（プラグインDI）'),
              Padding(
                padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
                child: Text(
                  settings.isMember
                      ? '一般メンバー権限では「勤怠・経費・給与・年末調整」の個人設定のみ利用可能です（機能のON/OFFは管理者が設定します）。'
                      : 'ONにした機能だけがホーム画面で活性化し、行タップで詳細設定を開けます。',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              for (final type in visibleModules)
                _buildModuleMenuCard(
                  context: context,
                  palette: palette,
                  type: type,
                  isRegistered: registry.containsKey(type),
                  isEnabled: settings.activeModules.contains(type),
                  canToggle: !settings.isMember,
                  modulePlugin: registry[type],
                  onToggle: (val) => notifier.toggleModule(type, val),
                ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommonMenuTile({
    required BuildContext context,
    required AppThemePalette palette,
    required _CommonMenuItem item,
    required bool isFirst,
    required bool isLast,
  }) {
    final borderRadius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(14) : Radius.zero,
      bottom: isLast ? const Radius.circular(14) : Radius.zero,
    );

    return InkWell(
      borderRadius: borderRadius,
      onTap: () => _openSubPage(
        context,
        title: item.title,
        child: item.sectionBuilder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.flightOrange.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(item.icon, color: AppColors.flightOrange, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModuleMenuCard({
    required BuildContext context,
    required AppThemePalette palette,
    required ModuleType type,
    required bool isRegistered,
    required bool isEnabled,
    required bool canToggle,
    required dynamic modulePlugin,
    required ValueChanged<bool> onToggle,
  }) {
    final isActive = isEnabled && isRegistered;
    final settingsSection = (isActive && modulePlugin != null)
        ? modulePlugin.buildSettingsSection(context) as Widget?
        : null;
    final canOpenDetail = isActive && settingsSection != null;

    return Card(
      color: palette.card,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isActive ? AppColors.flightOrange : palette.border,
          width: isActive ? 1.5 : 1.0,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(14),
                ),
                onTap: canOpenDetail
                    ? () => _openSubPage(
                        context,
                        title: '${type.title} 設定',
                        child: settingsSection,
                      )
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    type.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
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
                                      color: palette.textSecondary.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: palette.border,
                                        width: 0.8,
                                      ),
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
                            const SizedBox(height: 3),
                            Text(
                              type.subtitle,
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canOpenDetail) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.flightOrange,
                          size: 20,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            VerticalDivider(
              width: 1,
              indent: 10,
              endIndent: 10,
              color: palette.border,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Switch.adaptive(
                  value: isActive,
                  onChanged: (isRegistered && canToggle) ? onToggle : null,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AppColors.flightOrange,
                ),
              ),
            ),
          ],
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

class _CommonMenuItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() sectionBuilder;

  const _CommonMenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.sectionBuilder,
  });
}
