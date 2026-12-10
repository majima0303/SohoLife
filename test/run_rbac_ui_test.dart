import 'package:flutter_test/flutter_test.dart';

import 'rbac_expense_control_test.dart' as rbac_expense;
import 'rbac_payroll_control_test.dart' as rbac_payroll;
import 'rbac_screen_control_test.dart' as rbac_screen;
import 'rbac_year_end_tax_control_test.dart' as rbac_year_end_tax;

void main() {
  group('=== Phase 2 (RBAC): 画面権限制御一括テスト ===', () {
    rbac_screen.main();
    rbac_year_end_tax.main();
    rbac_payroll.main();
    rbac_expense.main();
  });
}
