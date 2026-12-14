import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import '../../features/settings/settings_provider.dart';
import 'accounting_detail_page.dart';
import 'accounting_home_card.dart';
import 'accounting_settings_section.dart';

/// 📒 会計・決算モジュール プラグイン登録クラス (AccountingModule)
class AccountingModule implements SohoModule {
  const AccountingModule();

  @override
  ModuleType get type => ModuleType.accounting;

  @override
  String get id => type.id;

  @override
  String get title => type.title;

  @override
  String get subtitle => type.subtitle;

  @override
  IconData get icon => type.icon;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const AccountingHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      CupertinoPageRoute(builder: (context) => const AccountingDetailPage()),
    );
  }

  @override
  Widget buildSettingsSection(BuildContext context) {
    return const AccountingSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) =>
      const [];
}
