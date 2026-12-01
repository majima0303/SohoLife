import 'package:flutter/material.dart';

/// 🧩 SOHO LIFE 機能モジュール Enum 定義
enum ModuleType {
  attendance,  // 📌 勤怠管理 (Phase 1)
  expense,     // 📸 経費管理 (Phase 2)
  payroll,     // 👔 給与・報酬 (Phase 3)
  sales,       // 💰 売上・入金管理 (Phase 4)
  accounting,  // 📒 会計・帳簿 (Phase 5)
  yearEndTax,  // 📑 年末調整 (Phase 6)
  taxPayment;  // 🏛️ 納税管理 (Phase 7)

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
        return '💰 売上・入金管理';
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

  bool get isImplemented {
    switch (this) {
      case ModuleType.attendance:
        return true;
      case ModuleType.expense:
        return false;
      case ModuleType.payroll:
        return false;
      case ModuleType.sales:
        return false;
      case ModuleType.accounting:
        return false;
      case ModuleType.yearEndTax:
        return false;
      case ModuleType.taxPayment:
        return false;
    }
  }
}
