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

  /// 未完了タスク有無判定（ホーム画面リマインドバッジ・強制展開連動）
  bool hasPendingTask(WidgetRef ref) {
    final appSettings = ref.read(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) return false;
    if (!appSettings.isModuleEnabled(ModuleType.payroll)) return false;

    final payrollState = ref.read(payrollProvider);
    final now = DateTime.now();
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';

    final canEdit =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;

    if (canEdit && appSettings.isModuleEnabled(ModuleType.expense)) {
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

    final rec = payrollState.findRecord(appSettings.userId, currentMonthKey);
    if (rec == null) {
      final payDate = PayrollCalculator.calculateScheduledPayDate(
        monthKey: currentMonthKey,
        settings: payrollState.settings,
      );
      final remindDate = PayrollCalculator.calculateExpenseRemindDateTime(
        payDate,
      );
      return !now.isBefore(remindDate);
    }

    if (rec.payrollStatus != PayrollStatus.paid) {
      final remindDate = PayrollCalculator.calculateExpenseRemindDateTime(
        rec.scheduledPayDate,
      );
      if (!now.isBefore(remindDate)) return true;
    }

    return false;
  }
}
