import 'package:flutter/material.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import 'sales_detail_page.dart';
import 'sales_home_card.dart';
import 'sales_settings_section.dart';
import '../settings/settings_provider.dart';

/// 💰 販売・売上管理モジュール プラグイン登録クラス (SalesModule)
class SalesModule implements SohoModule {
  const SalesModule();

  @override
  ModuleType get type => ModuleType.sales;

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
    return const SalesHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SalesDetailPage()),
    );
  }

  @override
  Widget buildSettingsSection(BuildContext context) {
    return const SalesSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) {
    if (settings.isMember) return const [];
    return type.defaultNotificationDescriptors;
  }
}
