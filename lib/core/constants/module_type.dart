import 'package:flutter/material.dart';

/// 🔔 モジュール別OSローカル通知ルール定義メタデータ
/// - 通知ID・初期値・必須モジュール条件の正本を ModuleType に集約し、ID衝突を防止する
class NotificationRuleDescriptor {
  final String ruleId;
  final String defaultTitle;
  final int defaultDaysBefore;
  final int defaultNotifyHour;
  final int defaultNotifyMinute;

  /// 有効化・操作可能にするためにONが必須となるモジュール一覧
  final List<ModuleType> requiredModules;

  /// 営業日前指定の代わりに固定時刻条件を表示する場合のテキスト
  final String? fixedConditionText;

  const NotificationRuleDescriptor({
    required this.ruleId,
    required this.defaultTitle,
    required this.defaultDaysBefore,
    this.defaultNotifyHour = 8,
    this.defaultNotifyMinute = 0,
    required this.requiredModules,
    this.fixedConditionText,
  });

  /// 必須モジュールがすべて有効化（ON）されているか判定
  bool areRequiredModulesEnabled(Set<ModuleType> activeModules) {
    return requiredModules.every(activeModules.contains);
  }

  /// 必須モジュールOFF時の補足ヒント文を自動生成
  String buildDisabledModuleHint(Set<ModuleType> activeModules) {
    final missingTitles = requiredModules
        .where((m) => !activeModules.contains(m))
        .map((m) => '「${m.title}」')
        .toList();
    if (missingTitles.isEmpty) {
      return '※対象モジュールがOFFのため切り替えできません';
    }
    return '※${missingTitles.join('・')}モジュールがOFFのため切り替えできません';
  }
}

/// 🧩 SOHO LIFE 機能モジュール Enum 定義
enum ModuleType {
  attendance, // 📌 勤怠管理 (Phase 1)
  expense, // 📸 経費管理 (Phase 2)
  payroll, // 👔 給与・報酬 (Phase 3)
  sales, // 💰 売上・入金管理 (Phase 4)
  accounting, // 📒 会計・帳簿 (Phase 5)
  yearEndTax, // 📑 年末調整 (Phase 6)
  taxPayment; // 🏛️ 納税管理 (Phase 7)

  String get id {
    switch (this) {
      case ModuleType.attendance:
        return 'attendance';
      case ModuleType.expense:
        return 'expense';
      case ModuleType.payroll:
        return 'payroll';
      case ModuleType.sales:
        return 'sales';
      case ModuleType.accounting:
        return 'accounting';
      case ModuleType.yearEndTax:
        return 'yearEndTax';
      case ModuleType.taxPayment:
        return 'taxPayment';
    }
  }

  String get title {
    switch (this) {
      case ModuleType.attendance:
        return '📌 勤怠管理';
      case ModuleType.expense:
        return '📸 経費管理';
      case ModuleType.payroll:
        return '👔 給与・報酬';
      case ModuleType.sales:
        return '💰 販売・売上管理';
      case ModuleType.accounting:
        return '📒 会計・帳簿';
      case ModuleType.yearEndTax:
        return '📑 年末調整';
      case ModuleType.taxPayment:
        return '🏛️ 納税管理';
    }
  }

  String get subtitle {
    switch (this) {
      case ModuleType.attendance:
        return '打刻・予実・GPS・工数配分';
      case ModuleType.expense:
        return '領収書・インボイス・定額固定費';
      case ModuleType.payroll:
        return '役員報酬・控除・立替金消込';
      case ModuleType.sales:
        return '請求・着金・外貨・工数自動連携';
      case ModuleType.accounting:
        return 'リアルタイム元帳・PL/BS・決算';
      case ModuleType.yearEndTax:
        return '暦年集計・控除申告・還流';
      case ModuleType.taxPayment:
        return '納期特例・税目スケジュール・還流';
    }
  }

  /// Material Icon
  IconData get icon {
    switch (this) {
      case ModuleType.attendance:
        return Icons.access_time_filled_rounded;
      case ModuleType.expense:
        return Icons.receipt_long_rounded;
      case ModuleType.payroll:
        return Icons.account_balance_wallet_rounded;
      case ModuleType.sales:
        return Icons.monetization_on_rounded;
      case ModuleType.accounting:
        return Icons.menu_book_rounded;
      case ModuleType.yearEndTax:
        return Icons.assignment_rounded;
      case ModuleType.taxPayment:
        return Icons.account_balance_rounded;
    }
  }

  /// 絵文字アイコン (Text ウィジェット用)
  String get iconEmoji {
    switch (this) {
      case ModuleType.attendance:
        return '📌';
      case ModuleType.expense:
        return '📸';
      case ModuleType.payroll:
        return '👔';
      case ModuleType.sales:
        return '💰';
      case ModuleType.accounting:
        return '📒';
      case ModuleType.yearEndTax:
        return '📑';
      case ModuleType.taxPayment:
        return '🏛️';
    }
  }

  String get phaseName {
    switch (this) {
      case ModuleType.attendance:
        return 'Phase 1';
      case ModuleType.expense:
        return 'Phase 2';
      case ModuleType.payroll:
        return 'Phase 3';
      case ModuleType.sales:
        return 'Phase 4';
      case ModuleType.accounting:
        return 'Phase 5';
      case ModuleType.yearEndTax:
        return 'Phase 6';
      case ModuleType.taxPayment:
        return 'Phase 7';
    }
  }

  bool get isImplemented => true;

  /// 🔔 各機能モジュールに紐づくOSローカル通知ルール定義一覧（正本）
  List<NotificationRuleDescriptor> get defaultNotificationDescriptors {
    switch (this) {
      case ModuleType.attendance:
        return const [
          NotificationRuleDescriptor(
            ruleId: '1001',
            defaultTitle: '勤怠管理（月次締め・打刻漏れ）',
            defaultDaysBefore: 3,
            requiredModules: [ModuleType.attendance],
          ),
        ];
      case ModuleType.sales:
        return const [
          NotificationRuleDescriptor(
            ruleId: '200000',
            defaultTitle: '販売管理（入金期日リマインド）',
            defaultDaysBefore: 3,
            requiredModules: [ModuleType.sales],
          ),
        ];
      case ModuleType.payroll:
        return const [
          NotificationRuleDescriptor(
            ruleId: '3001',
            defaultTitle: '給与・立替経費精算期限',
            defaultDaysBefore: 7,
            requiredModules: [ModuleType.payroll, ModuleType.expense],
          ),
          NotificationRuleDescriptor(
            ruleId: '3003',
            defaultTitle: '給与支給予定日超過アラート（未支給時のみ）',
            defaultDaysBefore: 0,
            defaultNotifyHour: 9,
            defaultNotifyMinute: 0,
            requiredModules: [ModuleType.payroll],
            fixedConditionText: '通知条件: 支給予定日の翌朝 09:00（未支給時のみ・管理者/経理限定）',
          ),
        ];
      case ModuleType.yearEndTax:
        return const [
          NotificationRuleDescriptor(
            ruleId: '4001',
            defaultTitle: '年末調整（控除申告・提出期限）',
            defaultDaysBefore: 7,
            requiredModules: [ModuleType.yearEndTax],
          ),
        ];
      case ModuleType.taxPayment:
        return const [
          NotificationRuleDescriptor(
            ruleId: '5001',
            defaultTitle: '納税管理（国税・地方税納付期限）',
            defaultDaysBefore: 10,
            requiredModules: [ModuleType.taxPayment],
          ),
        ];
      case ModuleType.expense:
      case ModuleType.accounting:
        return const [];
    }
  }
}
