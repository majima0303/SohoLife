import 'package:flutter_test/flutter_test.dart';

import 'package:soho_life/core/utils/business_day_helper.dart';
import 'package:soho_life/core/utils/tax_rounding_helper.dart';

void main() {
  group('⚙️ 共通計算ヘルパー ＆ 業務ロジック Unit テスト', () {
    test('給与支給日：土日祝日の「直前営業日（前倒し）」自動補正の検証', () {
      // 例: 2026年10月25日 (日曜日) ➔ 直前営業日の10月23日 (金曜日) へ前倒し
      final scheduledDate = DateTime(2026, 10, 25);
      final adjustedDate = BusinessDayHelper.adjustBackward(scheduledDate);

      expect(adjustedDate.year, 2026);
      expect(adjustedDate.month, 10);
      expect(adjustedDate.day, 23); // 金曜日
    });

    test('法定納付期限：土日祝日の「翌営業日（後ろ倒し）」自動補正の検証', () {
      // 例: 2026年5月31日 (日曜日) ➔ 翌営業日の6月1日 (月曜日) へ後ろ倒し
      final dueDate = DateTime(2026, 5, 31);
      final adjustedDueDate = BusinessDayHelper.adjustForward(dueDate);

      expect(adjustedDueDate.year, 2026);
      expect(adjustedDueDate.month, 6);
      expect(adjustedDueDate.day, 1); // 月曜日
    });

    test('税額切り捨て処理 (TaxRoundingHelper.floorToUnit) の検証', () {
      // 課税給与所得 1,000円未満切り捨て
      expect(TaxRoundingHelper.floorToUnit(456789.0, 1000), 456000.0);

      // 年調年税額 100円未満切り捨て
      expect(TaxRoundingHelper.floorToUnit(123456.0, 100), 123400.0);
    });
  });
}
