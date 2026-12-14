import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/module/soho_module.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_detail_page.dart';
import 'payroll_home_card.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';
import 'payroll_settings_section.dart';

/// 👔 給与管理モジュール プラグイン定義 (`PayrollModule` - spec_payroll-v7.md 準拠)
class PayrollModule extends SohoModule {
  PayrollModule();

  @override
  ModuleType get type => ModuleType.payroll;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const PayrollHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PayrollDetailPage()),
    );
  }

  @override
  Widget buildSettingsSection(BuildContext context) {
    return const PayrollSettingsSection();
  }

  @override
  Widget buildDetailPage(BuildContext context) {
    return const PayrollDetailPage();
  }

  @override
  bool hasPendingTask(WidgetRef ref) {
    final appSettings = ref.read(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) return false;
    if (!appSettings.isModuleEnabled(ModuleType.payroll)) return false;

    final canManagePayroll =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;

    // 一般メンバーには支給日超過・期限アラートを出さない
    if (!canManagePayroll) return false;

    final payrollState = ref.read(payrollProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // 1. 承認待ちの立替経費紐づけチェック
    if (appSettings.isModuleEnabled(ModuleType.expense)) {
      final expenses = ref.read(expenseProvider);
      final hasPendingExpense = expenses.values.any(
        (e) =>
            !e.isDeleted &&
            e.linkedSalaryId != null &&
            e.linkedSalaryId!.isNotEmpty &&
            e.status == ApprovalStatus.pending,
      );
      if (hasPendingExpense) return true;
    }

    // 2. 全有効メンバー横断：支給予定日を超過した未支給（planned / reserved）明細チェック
    final activeUserIds =
        appSettings.members
            .where((m) => m.isActive)
            .map((m) => m.userId)
            .toSet()
          ..add(appSettings.userId);

    final hasOverduePayroll = payrollState.records.any((r) {
      if (r.isDeleted) return false;
      if (!activeUserIds.contains(r.userId)) return false;
      if (r.payrollStatus == PayrollStatus.paid) return false;
      final payDay = DateTime(
        r.scheduledPayDate.year,
        r.scheduledPayDate.month,
        r.scheduledPayDate.day,
      );
      return today.isAfter(payDay);
    });
    if (hasOverduePayroll) return true;

    // 3. 当月の7営業日前リマインド判定
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final rec = payrollState.findRecord(appSettings.userId, currentMonthKey);
    final payDate =
        rec?.scheduledPayDate ??
        PayrollCalculator.calculateScheduledPayDate(
          monthKey: currentMonthKey,
          settings: payrollState.settings,
        );
    if (rec == null || rec.payrollStatus != PayrollStatus.paid) {
      final remindDate = PayrollCalculator.calculateExpenseRemindDateTime(
        payDate,
      );
      if (!now.isBefore(remindDate)) return true;
    }

    return false;
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) {
    if (settings.businessMode != BusinessMode.corporate) return const [];
    return type.defaultNotificationDescriptors.where((d) {
      // 3003（支給予定日超過アラート）は管理者・経理のみ表示
      if (d.ruleId == '3003' && settings.isMember) return false;
      return true;
    }).toList();
  }
}
