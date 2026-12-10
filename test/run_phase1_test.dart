import 'package:flutter_test/flutter_test.dart';

import 'business_day_helper_test.dart' as business_day;
import 'payroll_calculator_test.dart' as payroll_calc;
import 'sales_calculator_test.dart' as sales_calc;
import 'tax_calculation_service_test.dart' as tax_calc;
import 'tax_rounding_helper_test.dart' as tax_rounding;
import 'year_end_tax_record_test.dart' as year_end_tax;

void main() {
  group('=== Phase 1: 算出系・純粋ロジック一括テスト ===', () {
    business_day.main();
    tax_rounding.main();
    sales_calc.main();
    tax_calc.main();
    payroll_calc.main();
    year_end_tax.main();
  });
}
