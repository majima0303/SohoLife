import 'package:flutter/material.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_detail_page.dart';
import 'year_end_tax_home_card.dart';
import 'year_end_tax_settings_section.dart';

class YearEndTaxModule extends SohoModule {
  YearEndTaxModule();

  @override
  ModuleType get type => ModuleType.yearEndTax;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const YearEndTaxHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const YearEndTaxDetailPage()),
    );
  }

  @override
  Widget? buildSettingsSection(BuildContext context) {
    return const YearEndTaxSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) {
    if (settings.isMember) return const [];
    return type.defaultNotificationDescriptors;
  }
}
