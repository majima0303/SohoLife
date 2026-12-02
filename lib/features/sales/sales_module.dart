import 'package:flutter/material.dart';
import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import 'sales_detail_page.dart';
import 'sales_home_card.dart';
import 'sales_settings_section.dart';

/// 💰 販売・売上入金管理モジュール プラグイン登録クラス (SalesModule)
///
/// `spec_core-v4.md` および `spec_sales-v4.md` 確定仕様に100%準拠。
/// `SohoModule` 共通インターフェースを実装し、DIレジストリ（`moduleRegistryProvider`）へ登録。
class SalesModule implements SohoModule {
  const SalesModule();

  @override
  ModuleType get type => ModuleType.sales;
  @override
  Widget buildDashboardCard(BuildContext context) {
    return const SalesHomeCard();
  }
  
  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SalesDetailPage(),
      ),
    );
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
  Widget buildHomeCard(BuildContext context) {
    return const SalesHomeCard();
  }

  @override
  Widget buildSettingsSection(BuildContext context) {
    return const SalesSettingsSection();
  }
}
