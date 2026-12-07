import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/Expense/Expense_module.dart';
import '../../features/Payroll/payroll_module.dart';
import '../../features/accounting/accounting_module.dart';
import '../../features/attendance/attendance_module.dart';
import '../../features/sales/sales_module.dart';
import '../../features/tax_payment/tax_payment_module.dart';
import '../../features/year_end_tax/year_end_tax_module.dart';
import '../constants/module_type.dart';
import 'soho_module.dart';

/// 🔌 プラグインモジュール レジストリ Notifier
///
/// アプリ起動時に実装済みモジュール (AttendanceModule 等) を初期レジストリとして登録。
class ModuleRegistryNotifier
    extends StateNotifier<Map<ModuleType, SohoModule>> {
  ModuleRegistryNotifier()
    : super({
        ModuleType.attendance: const AttendanceModule(),
        ModuleType.expense: const ExpenseModule(),
        ModuleType.payroll: PayrollModule(),
        ModuleType.sales: const SalesModule(),
        ModuleType.accounting: const AccountingModule(),
        ModuleType.yearEndTax: YearEndTaxModule(),
        ModuleType.taxPayment: const TaxPaymentModule(),
      });

  /// モジュールの動的登録
  void registerModule(SohoModule module) {
    state = {...state, module.type: module};
  }

  /// モジュールの解除
  void unregisterModule(ModuleType type) {
    final newState = Map<ModuleType, SohoModule>.from(state);
    newState.remove(type);
    state = newState;
  }
}

/// モジュールレジストリ Riverpod プロバイダ
final moduleRegistryProvider =
    StateNotifierProvider<ModuleRegistryNotifier, Map<ModuleType, SohoModule>>((
      ref,
    ) {
      return ModuleRegistryNotifier();
    });
