import 'package:flutter/material.dart';

import '../../features/settings/settings_provider.dart';
import '../constants/module_type.dart';

/// 🔌 全機能モジュールが実装すべき共通プラグインインターフェース
abstract class SohoModule {
  /// モジュールの識別種別
  ModuleType get type;

  /// スタート画面（HomePage）に配置するデュアルアクション・コックピットカードUI
  Widget buildDashboardCard(BuildContext context);

  /// 詳細画面（フルスクリーンUI）へのナビゲーション実行
  void openDetailPage(BuildContext context);

  /// 設定画面（SettingsPage）に動的挿入する専用設定ウィジェット
  Widget? buildSettingsSection(BuildContext context);

  /// 🔔 通知・リマインド設定画面に動的挿入する通知ルール定義一覧（DI収集用）
  List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings) =>
      const [];
}
