import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/models/base_record.dart';
import 'package:soho_life/core/utils/business_day_helper.dart';
import 'package:soho_life/core/utils/record_helper.dart';
import 'package:soho_life/core/utils/tax_rounding_helper.dart';
import 'package:soho_life/core/widgets/fiscal_period_selector.dart';
import 'package:soho_life/features/attendance/attendance_model.dart';

void main() {
  group('BusinessDayHelper ＆ FiscalYearHelper 営業日・祝日・過年度ロックテスト', () {
    test('平日・土日・日本の祝日および振替休日が正確に判定されること', () {
      // 2026年5月1日（金）：通常平日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 1)), isTrue);
      // 2026年5月2日（土）：土曜日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 2)), isFalse);
      // 2026年5月3日（日）：憲法記念日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 3)), isFalse);
      // 2026年5月4日（月）：みどりの日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 4)), isFalse);
      // 2026年5月5日（火）：こどもの日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 5)), isFalse);
      // 2026年5月6日（水）：振替休日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 6)), isFalse);
      // 2026年5月7日（木）：連休明け平日
      expect(BusinessDayHelper.isBusinessDay(DateTime(2026, 5, 7)), isTrue);
    });

    test('後ろ倒し補正(adjustForward)と前倒し補正(adjustBackward)が連休を跨いで正しく動作すること', () {
      // 後ろ倒し：2026年5月3日（日・GW初日）-> 連休明けの5月7日（木）
      expect(
        BusinessDayHelper.adjustForward(DateTime(2026, 5, 3)),
        DateTime(2026, 5, 7),
      );

      // 前倒し：2026年5月6日（水・振替休日）-> 連休前の5月1日（金）
      expect(
        BusinessDayHelper.adjustBackward(DateTime(2026, 5, 6)),
        DateTime(2026, 5, 1),
      );

      // すでに営業日の場合は日付が変わらないこと
      expect(
        BusinessDayHelper.adjustForward(DateTime(2026, 5, 7)),
        DateTime(2026, 5, 7),
      );
      expect(
        BusinessDayHelper.adjustBackward(DateTime(2026, 5, 7)),
        DateTime(2026, 5, 7),
      );
    });

    test('N営業日前逆算(subtractBusinessDays)と月末最終営業日(lastBusinessDayOfMonth)が正確に算出されること', () {
      // 2026年5月8日（金）の2営業日前 -> 5月7日(1日前) -> GW(5/2〜5/6)スキップ -> 5月1日(2日前)
      expect(
        BusinessDayHelper.subtractBusinessDays(DateTime(2026, 5, 8), 2),
        DateTime(2026, 5, 1),
      );

      // 2026年5月31日（日）の月末最終営業日 -> 2026年5月29日（金）
      expect(
        BusinessDayHelper.lastBusinessDayOfMonth(2026, 5),
        DateTime(2026, 5, 29),
      );

      // 2026年10月31日（土）の月末最終営業日 -> 2026年10月30日（金）
      expect(
        BusinessDayHelper.lastBusinessDayOfMonth(2026, 10),
        DateTime(2026, 10, 30),
      );
    });

    test('決算月(3月/12月)に応じた会計年度判定と確定済み過年度ロック判定が正しく機能すること', () {
      // 3月決算：2026年4月1日 -> 2026年度、2027年3月31日 -> 2026年度
      expect(
        FiscalYearHelper.getCurrentFiscalYear(
          now: DateTime(2026, 4, 1),
          fiscalEndMonth: 3,
        ),
        2026,
      );
      expect(
        FiscalYearHelper.getCurrentFiscalYear(
          now: DateTime(2027, 3, 31),
          fiscalEndMonth: 3,
        ),
        2026,
      );

      // 12月決算（個人事業主）：2026年1月1日〜2026年12月31日はすべて 2026年度
      expect(
        FiscalYearHelper.getCurrentFiscalYear(
          now: DateTime(2026, 1, 15),
          fiscalEndMonth: 12,
        ),
        2026,
      );

      // 過年度ロック判定：2025年度（3月決算）が確定済みのとき、2026年3月31日はロック、2026年4月1日はロック対象外
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2026, 3, 31),
          fiscalEndMonth: 3,
          closedFiscalYears: const [2024, 2025],
        ),
        isTrue,
      );
      expect(
        BusinessDayHelper.isClosedFiscalYear(
          targetDate: DateTime(2026, 4, 1),
          fiscalEndMonth: 3,
          closedFiscalYears: const [2024, 2025],
        ),
        isFalse,
      );
    });
  });

  group('RecordHelper ＆ TaxRoundingHelper コアユーティリティテスト', () {
    test('一意ID生成および日次・月次・年次・マスタ管理コードの自動連番採番が正しく動作すること', () {
      final id1 = RecordHelper.generateRecordId('EXP-');
      final id2 = RecordHelper.generateRecordId('EXP-');
      expect(id1.startsWith('exp_'), isTrue);
      expect(id1, isNot(equals(id2)));

      // 日次コード採番（ハイフン有無の正規化含む）
      expect(
        RecordHelper.generateDailyDisplayCode(
          prefix: 'ATT',
          date: DateTime(2026, 4, 5),
          sequenceNumber: 3,
        ),
        'ATT-20260405-03',
      );

      // 月次・年次・マスタコード
      expect(
        RecordHelper.generateMonthlyDisplayCode(
          prefix: 'PAY-',
          monthKey: '2026-12',
        ),
        'PAY-202612',
      );
      expect(
        RecordHelper.generateYearlyDisplayCode(prefix: 'YET-', year: 2026),
        'YET-2026',
      );
      expect(
        RecordHelper.generateMasterDisplayCode(
          prefix: 'FIX-',
          sequenceNumber: 12,
        ),
        'FIX-12',
      );

      // 既存コード群からの次連番算出
      final existing = [
        'EXP-20260405-01',
        'EXP-20260405-04',
        'EXP-20260406-09',
      ];
      expect(
        RecordHelper.getNextSequenceNumber(
          existingDisplayCodes: existing,
          codeHead: 'EXP-20260405-',
        ),
        5,
      );
      expect(
        RecordHelper.getNextSequenceNumber(
          existingDisplayCodes: existing,
          codeHead: 'EXP-20260407-',
        ),
        1,
      );
    });

    test('TaxRoundingHelper の外税・内税計算と指定単位切り捨てが誤差なく動作すること', () {
      // 外税10%（1円未満切捨）
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1999.0,
          rate: 0.10,
          isTaxIncluded: false,
        ),
        199.0,
      );

      // 内税10%（浮動小数点誤差 110,000 -> 10,000円 / 55,000 -> 5,000円）
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 110000.0,
          rate: 0.10,
          isTaxIncluded: true,
        ),
        10000.0,
      );
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 55000.0,
          rate: 0.10,
          isTaxIncluded: true,
        ),
        5000.0,
      );

      // 軽減8%内税（1,080円 -> 80円）
      expect(
        TaxRoundingHelper.calcConsumptionTax(
          amount: 1080.0,
          rate: 0.08,
          isTaxIncluded: true,
        ),
        80.0,
      );

      // 1,000円未満切捨 / 100円未満切捨
      expect(TaxRoundingHelper.floorToUnit(1660999.0, 1000), 1660000.0);
      expect(TaxRoundingHelper.floorToUnit(84799.0, 100), 84700.0);
    });
  });
  group('AttendanceRecord 勤怠丸め演算・純労働時間・日跨ぎテスト', () {
    test('0.1h(6分単位)と0.5h(30分単位)の出勤切り上げ・退勤切り捨てが仕様通り動作すること', () {
      // 出勤 08:52 / 退勤 18:14
      final clockIn = DateTime(2026, 5, 11, 8, 52);
      final clockOut = DateTime(2026, 5, 11, 18, 14);

      // 1. 0.1h（6分）単位：出勤 08:54 切り上げ / 退勤 18:12 切り捨て -> 9時間18分(9.3h) - 休憩1.0h = 8.3h
      expect(
        AttendanceRecord.roundClockIn(clockIn, TimeRoundingUnit.pointOne),
        DateTime(2026, 5, 11, 8, 54),
      );
      expect(
        AttendanceRecord.roundClockOut(clockOut, TimeRoundingUnit.pointOne),
        DateTime(2026, 5, 11, 18, 12),
      );
      expect(
        AttendanceRecord.calculateHours(
          clockIn: clockIn,
          clockOut: clockOut,
          breakHours: 1.0,
          roundingUnit: TimeRoundingUnit.pointOne,
        ),
        8.3,
      );

      // 2. 0.5h（30分）単位：出勤 09:00 切り上げ / 退勤 18:00 切り捨て -> 9.0h - 休憩1.0h = 8.0h
      expect(
        AttendanceRecord.roundClockIn(clockIn, TimeRoundingUnit.pointFive),
        DateTime(2026, 5, 11, 9, 0),
      );
      expect(
        AttendanceRecord.roundClockOut(clockOut, TimeRoundingUnit.pointFive),
        DateTime(2026, 5, 11, 18, 0),
      );
      expect(
        AttendanceRecord.calculateHours(
          clockIn: clockIn,
          clockOut: clockOut,
          breakHours: 1.0,
          roundingUnit: TimeRoundingUnit.pointFive,
        ),
        8.0,
      );
    });

    test('ちょうど丸め境界時刻の場合は余分な切り上げ・切り捨てが行われないこと', () {
      final exactIn = DateTime(2026, 5, 11, 9, 0, 0);
      final exactOut = DateTime(2026, 5, 11, 18, 0, 0);

      expect(
        AttendanceRecord.roundClockIn(exactIn, TimeRoundingUnit.pointFive),
        exactIn,
      );
      expect(
        AttendanceRecord.roundClockOut(exactOut, TimeRoundingUnit.pointFive),
        exactOut,
      );
      expect(
        AttendanceRecord.calculateHours(
          clockIn: exactIn,
          clockOut: exactOut,
          breakHours: 1.0,
          roundingUnit: TimeRoundingUnit.pointFive,
        ),
        8.0,
      );
    });

    test('日跨ぎ退勤(isOvernight: true)と休憩超過時の0.0h下限ガードが正しく機能すること', () {
      // 22:00 出勤 -> 翌 03:00 退勤（isOvernight: true、同日DateTime入力でも翌日補正）
      final nightIn = DateTime(2026, 5, 11, 22, 0);
      final nightOutSameDayObj = DateTime(2026, 5, 11, 3, 0);

      expect(
        AttendanceRecord.calculateHours(
          clockIn: nightIn,
          clockOut: nightOutSameDayObj,
          breakHours: 1.0,
          isOvernight: true,
          roundingUnit: TimeRoundingUnit.pointOne,
        ),
        4.0,
      );

      // 休憩時間が実拘束時間を上回る場合は負数にならず 0.0h となること
      expect(
        AttendanceRecord.calculateHours(
          clockIn: DateTime(2026, 5, 11, 10, 0),
          clockOut: DateTime(2026, 5, 11, 10, 30),
          breakHours: 1.0,
          roundingUnit: TimeRoundingUnit.pointOne,
        ),
        0.0,
      );
    });

    test('AttendanceRecord の JSONシリアライズ往復変換と copyWith バージョン更新が保たれること', () {
      final original = AttendanceRecord(
        id: 'att_01',
        displayCode: 'ATT-20260512-01',
        dateKey: '2026-05-12',
        dayType: AttendanceDayType.work,
        clockIn: DateTime(2026, 5, 12, 9, 0),
        clockOut: DateTime(2026, 5, 12, 18, 0),
        breakHours: 1.0,
        expectedHours: 8.0,
        isAutoClockedIn: true,
        siteId: 'site_hq',
        siteLabel: '本社オフィス',
        allocations: [
          TaskAllocation(
            taskPresetId: 'prj_01',
            taskName: '基幹システム開発',
            hours: 8.0,
            isBillable: true,
          ),
        ],
        memo: '結合テスト完了',
      );

      final restored = AttendanceRecord.fromJson(original.toJson());
      expect(restored.id, original.id);
      expect(restored.displayCode, original.displayCode);
      expect(restored.netWorkHours, 8.0);
      expect(restored.isAutoClockedIn, isTrue);
      expect(restored.siteLabel, '本社オフィス');
      expect(restored.allocations.length, 1);
      expect(restored.allocations.first.isBillable, isTrue);
      expect(restored.memo, '結合テスト完了');

      final updated = restored.copyWith(clearClockOut: true);
      expect(updated.version, 2);
      expect(updated.isClockedIn, isTrue);
      expect(updated.clockOut, isNull);
    });
  });
}
