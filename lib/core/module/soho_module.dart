import 'package:flutter/material.dart';
import '../constants/module_type.dart';

/// 🔌 全機能モジュールが実装すべき共通プラグインインターフェース
abstract class SohoModule {
  /// モジュールの識別種別
  ModuleType get type;

  /// スタート画面（HomePage）に配置するデュアルアクション・コックピットカードUI
  Widget buildDashboardCard(BuildContext context);

  /// 詳細画面（フルスクリーンUI）へのナビゲーション実行
  void openDetailPage(BuildContext context);

  /// 設定画面（SettingsPage）のアコーディオン直下に動的挿入する専用設定ウィジェット
  Widget? buildSettingsSection(BuildContext context);
}
