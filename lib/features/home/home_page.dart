import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/module_registry_provider.dart';
import '../../core/module/soho_module.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/responsive_helper.dart';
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
import '../../core/widgets/simulated_user_switcher_pill.dart';

/// 🚨 画面最上部バナー表示用の未完了タスク項目モデル
class _PendingTaskAlert {
  final ModuleType moduleType;
  final SohoModule module;
  final String message;

  const _PendingTaskAlert({
    required this.moduleType,
    required this.module,
    required this.message,
  });
}

/// 🛩️ SOHO LIFE メインコックピット画面 UI
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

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

  List<_PendingTaskAlert> _collectPendingAlerts({
    required WidgetRef ref,
    required List<ModuleType> activeTypes,
    required Map<ModuleType, SohoModule> registry,
    required bool isCorporate,
  }) {
    final alerts = List<_PendingTaskAlert>.empty(growable: true);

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
              _PendingTaskAlert(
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
              _PendingTaskAlert(
                moduleType: type,
                module: module,
                message: isCorporate
                    ? '未精算の立替経費または支払予定があります'
                    : '未完了の経費精算タスクがあります',
              ),
            );
          }
          break;
        case ModuleType.sales:
          final hasSalesWarning = ref.watch(salesPendingTaskWarningProvider);
          if (hasSalesWarning) {
            alerts.add(
              _PendingTaskAlert(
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
              _PendingTaskAlert(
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
              _PendingTaskAlert(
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
                _PendingTaskAlert(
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
              _PendingTaskAlert(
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
    required List<_PendingTaskAlert> pendingAlerts,
    required List<SohoModule> activeModules,
    required bool isCompact,
  }) {
    final children = List<Widget>.empty(growable: true);

    if (pendingAlerts.isNotEmpty) {
      children.add(_buildPendingSummaryBanner(context, palette, pendingAlerts));
      children.add(const SizedBox(height: 6));
    }

    if (isCompact) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final module in activeModules)
                module.buildDashboardCard(context),
            ],
          ),
        ),
      );
    } else {
      children.add(_buildMasonryTwoColumns(context, activeModules));
    }

    return children;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final registry = ref.watch(moduleRegistryProvider);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isCorporate = settings.businessMode == BusinessMode.corporate;
    final isCompact = ResponsiveHelper.isCompact(context);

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

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              '✈️ SOHO LIFE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.flightOrange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.flightOrange, width: 0.8),
                ),
                child: Text(
                  settings.companyName.isEmpty
                      ? (isCorporate ? '1人法人' : '個人事業主')
                      : settings.companyName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        backgroundColor: palette.card.withValues(alpha: 0.85),
        elevation: 0,
        actions: [
          const SimulatedUserSwitcherPill(),
          IconButton(
            icon: const Icon(
              Icons.settings_rounded,
              color: AppColors.flightOrange,
            ),
            tooltip: '設定画面を開く',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsPage()),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: activeModules.isEmpty
          ? _buildEmptyState(context, palette)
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

  /// 📐 medium / expanded (>= 600pt) 向けメイソンリー風2カラム構成（余白完全均一版）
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

  /// ⚠️ 画面最上部：未完了タスクサマリーバナー
  Widget _buildPendingSummaryBanner(
    BuildContext context,
    AppThemePalette palette,
    List<_PendingTaskAlert> alerts,
  ) {
    final useTwoColumnGrid =
        MediaQuery.sizeOf(context).width >= 900 && alerts.length > 1;

    Widget buildAlertItem(_PendingTaskAlert alert) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => alert.module.openDetailPage(context),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: useTwoColumnGrid
              ? BoxDecoration(
                  color: palette.card.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.warningOrange.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                )
              : null,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.flightOrange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  alert.moduleType.title,
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  alert.message,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.warningOrange,
                size: 18,
              ),
            ],
          ),
        ),
      );
    }

    final alertRows = List<Widget>.empty(growable: true);

    alertRows.add(
      Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.warningOrange,
            size: 18,
          ),
          const SizedBox(width: 6),
          Text(
            '要対応タスク（${alerts.length}件）',
            style: const TextStyle(
              color: AppColors.warningOrange,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
    alertRows.add(const SizedBox(height: 10));

    if (useTwoColumnGrid) {
      for (var idx = 0; idx < alerts.length; idx += 2) {
        if (idx > 0) {
          alertRows.add(const SizedBox(height: 8));
        }
        alertRows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: buildAlertItem(alerts[idx])),
                const SizedBox(width: 10),
                Expanded(
                  child: idx + 1 < alerts.length
                      ? buildAlertItem(alerts[idx + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      for (var idx = 0; idx < alerts.length; idx++) {
        final alert = alerts[idx];
        if (idx > 0) {
          alertRows.add(
            Divider(
              height: 10,
              color: AppColors.warningOrange.withValues(alpha: 0.25),
            ),
          );
        }
        alertRows.add(buildAlertItem(alert));
      }
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          AppColors.warningOrange.withValues(alpha: 0.14),
          palette.card,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.warningOrange.withValues(alpha: 0.75),
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: alertRows,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppThemePalette palette) {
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
                child: const Icon(
                  Icons.extension_off_rounded,
                  size: 56,
                  color: AppColors.flightOrange,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'アクティブな機能がありません',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'SOHO LIFEは必要な機能のみを選択して使用するコックピット型システムです。右上ギアアイコンの設定画面から利用したい機能をONにしてください。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13,
                  height: 1.5,
                ),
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
                label: const Text('設定画面で機能を有効化'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.flightOrange,
                  foregroundColor: Colors.white,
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
