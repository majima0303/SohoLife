import 'package:flutter/material.dart';

import '../../core/constants/module_type.dart';
import '../../core/module/soho_module.dart';
import 'attendance_detail_page.dart';
import 'attendance_home_card.dart';
import 'attendance_settings_section.dart';
import '../settings/settings_provider.dart';

/// 📌 勤怠モジュール プラグインDIバインディング (SohoModule 実装)
///
///  確定仕様に100%準拠。
/// - スタート画面 (HomePage) 用のコックピットカード  の供給
/// - 月次集計・明細画面  へのルーティング
/// - 設定画面 (SettingsPage) 用の勤怠設定UI  の動的注入
class AttendanceModule implements SohoModule {
  const AttendanceModule();

  @override
  ModuleType get type => ModuleType.attendance;

  @override
  Widget buildDashboardCard(BuildContext context) {
    return const AttendanceHomeCard();
  }

  @override
  void openDetailPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AttendanceDetailPage()),
    );
  }

  @override
  Widget? buildSettingsSection(BuildContext context) {
    return const AttendanceSettingsSection();
  }

  @override
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) {
    return type.defaultNotificationDescriptors;
  }
}
