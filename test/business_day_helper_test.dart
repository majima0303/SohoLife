import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/utils/business_day_helper.dart';

void main() {
  group('BusinessDayHelper 単体テスト', () {
    test('isBusinessDay: 平日・土日・日本の国民の祝日を正しく判定する', () {
      // 2026-04-01 (水) 平日 -> 営業日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 4, 1)), isTrue);
      // 2026-04-04 (土) / 2026-04-05 (日) -> 非営業日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 4, 4)), isFalse);
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 4, 5)), isFalse);
      // 2026-01-01 (元日) / 2026-05-03 (憲法記念日) / 2026-05-06 (振替休日) -> 非営業日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 1, 1)), isFalse);
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 3)), isFalse);
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 6)), isFalse);
      // 2026-05-07 (木) GW明け平日 -> 営業日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 7)), isTrue);
    });

    test('adjustForward: 土日祝の場合は翌営業日へ後ろ倒し補正する（入金・引落・納税期限）', () {
      // 平日そのまま
      expect(
        BusinessDayHelper.adjustForward(DateTime(2026, 4, 1)),
        DateTime(2026, 4, 1),
      );
      // 2026-05-02(土) -> GW連休(5/3憲法, 5/4みどり, 5/5こどもの日, 5/6振替休日)を越えて 5/7(木)
      expect(
        BusinessDayHelper.adjustForward(DateTime(2026, 5, 2)),
        DateTime(2026, 5, 7),
      );
      // 2026-05-31(日) 月末日曜 -> 翌月 2026-06-01(月)
      expect(
        BusinessDayHelper.adjustForward(DateTime(2026, 5, 31)),
        DateTime(2026, 6, 1),
      );
    });

    test('adjustBackward: 土日祝の場合は直前営業日へ前倒し補正する（給与支給予定日）', () {
      // 平日そのまま
      expect(
        BusinessDayHelper.adjustBackward(DateTime(2026, 4, 24)),
        DateTime(2026, 4, 24),
      );
      // 2026-04-25(土) -> 直前金曜 2026-04-24(金)
      expect(
        BusinessDayHelper.adjustBackward(DateTime(2026, 4, 25)),
        DateTime(2026, 4, 24),
      );
      // 2026-05-05(火・祝) -> GW連休前の 2026-05-01(金)
      expect(
        BusinessDayHelper.adjustBackward(DateTime(2026, 5, 5)),
        DateTime(2026, 5, 1),
      );
    });

    test(
      'subtractBusinessDays / lastBusinessDayOfMonth: N営業日前と月末最終営業日を算出する',
      () {
        // 2026-05-07(木) の 1営業日前 -> GW連休を飛ばして 2026-05-01(金)
        expect(
          BusinessDayHelper.subtractBusinessDays(DateTime(2026, 5, 7), 1),
          DateTime(2026, 5, 1),
        );
        // 0営業日前は日付正規化のみ
        expect(
          BusinessDayHelper.subtractBusinessDays(
            DateTime(2026, 4, 10, 15, 30),
            0,
          ),
          DateTime(2026, 4, 10),
        );
        // 2026年5月の月末最終営業日（5/31が日曜のため 5/29(金)）
        expect(
          BusinessDayHelper.lastBusinessDayOfMonth(2026, 5),
          DateTime(2026, 5, 29),
        );
      },
    );

    test('isClosedFiscalYear: 決算月と確定年度リストから過年度ロックを正しく判定する', () {
      const closedYears = <int>[2024, 2025];

      // 3月決算（fiscalEndMonth = 3）の場合：
      // 2026-03-31 -> 2025年度（ロック対象） / 2026-04-01 -> 2026年度（解除）
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2026, 3, 31),
          fiscalEndMonth: 3,
          closedFiscalYears: closedYears,
        ),
        isTrue,
      );
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2026, 4, 1),
          fiscalEndMonth: 3,
          closedFiscalYears: closedYears,
        ),
        isFalse,
      );

      // 12月決算（fiscalEndMonth = 12）の場合：
      // 2025-12-31 -> 2025年度 / 2026-01-01 -> 2026年度
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2025, 12, 31),
          fiscalEndMonth: 12,
          closedFiscalYears: closedYears,
        ),
        isTrue,
      );
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2026, 1, 1),
          fiscalEndMonth: 12,
          closedFiscalYears: closedYears,
        ),
        isFalse,
      );
    });
  });
}
