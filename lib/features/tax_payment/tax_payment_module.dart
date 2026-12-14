import 'package:flutter/cupertino.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_detail_page.dart';
import 'tax_payment_home_card.dart';
import 'tax_payment_settings_section.dart';

/// 🏛️ 納税管理プラグインモジュール (`ModuleType.taxPayment`)
class TaxPaymentModule implements SohoModule {
  const TaxPaymentModule();

  @override
  ModuleType get type => ModuleType.taxPayment;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const TaxPaymentHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.of(context)
        .push(CupertinoPageRoute(builder: (_) => const TaxPaymentDetailPage()));
  }

  @override
  Widget? buildSettingsSection(BuildContext context) {
    return const TaxPaymentSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) {
    if (settings.isMember) return const [];
    return type.defaultNotificationDescriptors;
  }
}
