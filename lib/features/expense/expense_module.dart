import 'package:flutter/material.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import '../settings/settings_provider.dart';
import 'expense_detail_page.dart';
import 'expense_home_card.dart';
import 'expense_settings_section.dart';

/// 📸 経費モジュール プラグイン登録クラス (ExpenseModule)
///
/// `spec_core-v3.md` および `spec_expense-v3.md` 確定仕様に100%準拠。
/// `SohoModule` 共通インターフェースを実装し、DIレジストリ（`moduleRegistryProvider`）へ登録。
class ExpenseModule implements SohoModule {
  const ExpenseModule();

  @override
  ModuleType get type => ModuleType.expense;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const ExpenseHomeCard();
  }

  @override
  String get id => type.id;

  @override
  String get title => type.title;

  @override
  String get subtitle => type.subtitle;

  @override
  IconData get icon => type.icon;

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ExpenseDetailPage()),
    );
  }

  @override
  Widget buildSettingsSection(BuildContext context) {
    return const ExpenseSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) =>
      const [];
}
