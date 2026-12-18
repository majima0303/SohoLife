// ==========================================
// FILE: lib/features/home/home_page.dart (1/5)
// ==========================================
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/module/soho_module.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/vault/cloud_sync_status_provider.dart';
import '../../core/vault/deployment_mode_provider.dart';
import '../../core/widgets/cockpit_module_carousel.dart';
import '../../core/widgets/simulated_user_switcher_pill.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../attendance/attendance_provider.dart';
import '../expense/expense_provider.dart';
import '../payroll/payroll_module.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_page.dart';
import '../settings/settings_provider.dart';
import '../tax_payment/tax_payment_provider.dart';
import '../year_end_tax/year_end_tax_provider.dart';
import 'widgets/pending_tasks_accordion.dart';

/// 🛩️ SOHO LIFE メインコックピット画面 UI
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final GlobalKey<CockpitModuleCarouselState> _carouselKey =
      GlobalKey<CockpitModuleCarouselState>();

  int _calcRemainingBusinessDays(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    if (!due.isAfter(today)) return 0;

    int count = 0;
    var cursor = today.add(const Duration(days: 1));
    while (!cursor.isAfter(due)) {
      if (BusinessDayHelper.isBusinessDay(cursor)) {
        count++;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return count;
  }

  List<PendingTaskAlert> _collectPendingAlerts({
    required WidgetRef ref,
    required List<ModuleType> activeTypes,
    required Map<ModuleType, SohoModule> registry,
    required bool isCorporate,
  }) {
    final alerts = List<PendingTaskAlert>.empty(growable: true);

    for (final type in activeTypes) {
      final module = registry[type];
      if (module == null) continue;

      switch (type) {
        case ModuleType.attendance:
          final hasOvernight = ref
              .watch(attendanceProvider.notifier)
              .hasOvernightClockOutWarning();
          if (hasOvernight) {
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message: '前日以前の退勤打刻漏れが検知されています',
              ),
            );
          }
          break;
        case ModuleType.expense:
          final hasPending = ref
              .watch(expenseProvider.notifier)
              .hasPendingTask(isCorporateMode: isCorporate);
          if (hasPending) {
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message: isCorporate
                    ? '未精算の立替経費または支払予定があります'
                    : '未完了の経費精算タスクがあります',
              ),
            );
          }
          break;
        // ==========================================
        // FILE: lib/features/home/home_page.dart (2/5)
        // ==========================================
        case ModuleType.sales:
          final hasSalesWarning = ref.watch(salesPendingTaskWarningProvider);
          if (hasSalesWarning) {
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message: '入金期日が迫っている、または超過した請求書があります',
              ),
            );
          }
          break;

        case ModuleType.payroll:
          if (isCorporate && PayrollModule().hasPendingTask(ref)) {
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message: '今月の給与確定・振込手続または立替経費の承認が必要です',
              ),
            );
          }
          break;

        case ModuleType.accounting:
          final accTask = ref.watch(accountingPendingTaskProvider);
          if (accTask.hasTask) {
            final msg = accTask.message ?? '';
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message: msg.isNotEmpty ? msg : '未仕訳・未確認の会計仕訳データがあります',
              ),
            );
          }
          break;

        case ModuleType.yearEndTax:
          if (isCorporate) {
            final yearEndState = ref.watch(yearEndTaxProvider);
            final rec = yearEndState.activeRecord;
            if (rec != null && !rec.isCompleted) {
              alerts.add(
                PendingTaskAlert(
                  moduleType: type,
                  module: module,
                  message: '${yearEndState.selectedYear}年分の年末調整申告・確定処理が未完了です',
                ),
              );
            }
          }
          break;

        case ModuleType.taxPayment:
          final taxTask = ref.watch(taxPaymentPendingTaskProvider);
          final next = taxTask.nextRecord;
          if (taxTask.hasTask && next != null) {
            final remainingBizDays = _calcRemainingBusinessDays(next.dueDate);
            final deadlineText = remainingBizDays == 0
                ? '本日が納付期限です'
                : '納付期限まであと$remainingBizDays営業日です';
            alerts.add(
              PendingTaskAlert(
                moduleType: type,
                module: module,
                message:
                    '${next.taxCategory.label}（${next.targetPeriod}）の$deadlineText',
              ),
            );
          }
          break;
      }
    }

    return alerts;
  }

  List<Widget> _buildBodyChildren({
    required BuildContext context,
    required AppThemePalette palette,
    required List<PendingTaskAlert> pendingAlerts,
    required List<SohoModule> activeModules,
    required bool isCompact,
  }) {
    final children = List<Widget>.empty(growable: true);
    final pendingTypes = pendingAlerts.map((a) => a.moduleType).toSet();

    if (pendingAlerts.isNotEmpty) {
      children.add(
        PendingTasksAccordion(
          palette: palette,
          alerts: pendingAlerts,
          initiallyExpanded: false,
          onAlertTap: isCompact
              ? (alert) =>
                    _carouselKey.currentState?.jumpToModule(alert.moduleType)
              : null,
        ),
      );
      children.add(const SizedBox(height: 6));
    }

    if (isCompact) {
      children.add(
        CockpitModuleCarousel(
          key: _carouselKey,
          palette: palette,
          activeModules: activeModules,
          pendingModuleTypes: pendingTypes,
        ),
      );
    } else {
      children.add(_buildMasonryTwoColumns(context, activeModules));
    }

    return children;
  }

  // ==========================================
  // FILE: lib/features/home/home_page.dart (3/5)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(moduleRegistryProvider);
    final (:palette, :typo, :settings) = ref.watchSohoTheme(context);
    final isCorporate = settings.businessMode == BusinessMode.corporate;
    final isCompact = ResponsiveHelper.isCompact(context);
    final deployment = ref.watch(deploymentStateProvider);

    final activeTypes = ModuleType.values.where((type) {
      if (!settings.activeModules.contains(type)) return false;
      if (!settings.canAccessModule(type)) return false;
      if (!isCorporate &&
          (type == ModuleType.payroll || type == ModuleType.yearEndTax)) {
        return false;
      }
      return registry.containsKey(type);
    }).toList();

    final activeModules = activeTypes.map((t) => registry[t]!).toList();
    final pendingAlerts = _collectPendingAlerts(
      ref: ref,
      activeTypes: activeTypes,
      registry: registry,
      isCorporate: isCorporate,
    );

    final companyLabel = settings.companyName.isEmpty
        ? (isCorporate ? '1人法人' : '個人事業主')
        : settings.companyName;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        titleSpacing: isCompact ? 6 : 12,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.rotate(
                        angle: 1.5708, // 90度回転（右向き）
                        child: Icon(
                          Icons.flight_rounded,
                          color: palette.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'SOHO LIFE',
                        style: typo.titleLarge.copyWith(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: palette.primary.withValues(alpha: 0.65),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        companyLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typo.caption.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (isCompact)
              Text(
                companyLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: typo.caption.copyWith(
                  color: palette.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
        backgroundColor: palette.card.withValues(alpha: 0.85),
        elevation: 0,
        actions: [
          if (deployment.showCloudDriveSyncUi) const _CloudSyncUnsavedBadge(),
          if (deployment.showCloudDbSyncIndicator)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 6 : 8,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: palette.success.withValues(
                  alpha: palette.isLight ? 0.14 : 0.22,
                ),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: palette.success.withValues(alpha: 0.6),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_done_rounded,
                    size: 13,
                    color: palette.success,
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 4),
                    Text(
                      'DB同期',
                      style: typo.caption.copyWith(
                        color: palette.success,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (deployment.isMultiUserMode) const SimulatedUserSwitcherPill(),
          IconButton(
            padding: isCompact ? const EdgeInsets.all(4) : null,
            constraints: isCompact
                ? const BoxConstraints(minWidth: 32, minHeight: 32)
                : null,
            icon: Icon(
              Icons.settings_rounded,
              color: palette.primary,
              size: 20,
            ),
            tooltip: '設定画面を開く',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsPage()),
              );
            },
          ),
          SizedBox(width: isCompact ? 2 : 8),
        ],
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      // ==========================================
      // FILE: lib/features/home/home_page.dart (4/5)
      // ==========================================
      body: activeModules.isEmpty
          ? _buildEmptyState(context, palette, typo)
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: SohoResponsiveContainer(
                maxWidth: 1080.0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _buildBodyChildren(
                    context: context,
                    palette: palette,
                    pendingAlerts: pendingAlerts,
                    activeModules: activeModules,
                    isCompact: isCompact,
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildMasonryTwoColumns(
    BuildContext context,
    List<SohoModule> activeModules,
  ) {
    final leftColumnWidgets = List<Widget>.empty(growable: true);
    final rightColumnWidgets = List<Widget>.empty(growable: true);

    for (var i = 0; i < activeModules.length; i++) {
      final card = activeModules[i].buildDashboardCard(context);
      if (i.isEven) {
        leftColumnWidgets.add(card);
      } else {
        rightColumnWidgets.add(card);
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: leftColumnWidgets,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rightColumnWidgets,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    return SohoResponsiveContainer(
      maxWidth: 640.0,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: palette.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.border, width: 1.5),
                ),
                child: Icon(
                  Icons.extension_off_rounded,
                  size: 56,
                  color: palette.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text('アクティブな機能がありません', style: typo.titleLarge),
              const SizedBox(height: 8),
              Text(
                'SOHO LIFEは必要な機能のみを選択して使用するコックピット型システムです。右上ギアアイコンの設定画面から利用したい機能をONにしてください。',
                textAlign: TextAlign.center,
                style: typo.bodySmall.copyWith(height: 1.5),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SettingsPage(),
                    ),
                  );
                },
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: Text(
                  '設定画面で機能を有効化',
                  style: typo.bodyMedium.copyWith(
                    color: palette.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// FILE: lib/features/home/home_page.dart (5/5)
// ==========================================
class _CloudSyncUnsavedBadge extends ConsumerWidget {
  const _CloudSyncUnsavedBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasUnsynced = ref.watch(hasUnsyncedCloudChangesProvider);
    if (!hasUnsynced) return const SizedBox.shrink();

    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );

    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: palette.isLight ? 0.14 : 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.warning, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_upload_rounded, size: 13, color: palette.warning),
          const SizedBox(width: 3),
          Text(
            '未保存',
            style: typo.caption.copyWith(
              color: palette.warning,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
