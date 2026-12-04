import 'package:holiday_jp/holiday_jp.dart' as holiday_jp;

import '../widgets/fiscal_period_selector.dart';

/// 📅 営業日・祝日補正 ＆ 過年度ロック判定ヘルパー（全モジュール共通）
///
/// - 売上・固定費・納税の「後ろ倒し補正（翌営業日）」
/// - 給与支払日の「前倒し補正（直前営業日）」
/// - 給与7営業日前通知・年調5営業日前締切の「N営業日前逆算」
/// - 会計確定年度（closedFiscalYears）による過年度編集ロック判定
class BusinessDayHelper {
  BusinessDayHelper._();

  /// 指定日が営業日（平日かつ日本の祝日でない）かどうかを判定する
  static bool isBusinessDay(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    if (normalized.weekday == DateTime.saturday ||
        normalized.weekday == DateTime.sunday) {
      return false;
    }
    return !holiday_jp.isHoliday(normalized);
  }

  /// 土日祝に該当する場合、直後の営業日（翌営業日）へ「後ろ倒し」補正する
  /// 用途: 売上入金予定日、固定費引落日、納税の法定納付期限
  static DateTime adjustForward(DateTime date) {
    var current = DateTime(date.year, date.month, date.day);
    while (!isBusinessDay(current)) {
      current = current.add(const Duration(days: 1));
    }
    return current;
  }

  /// 土日祝に該当する場合、直前の営業日（前営業日）へ「前倒し」補正する
  /// 用途: 給与の支給予定日
  static DateTime adjustBackward(DateTime date) {
    var current = DateTime(date.year, date.month, date.day);
    while (!isBusinessDay(current)) {
      current = current.subtract(const Duration(days: 1));
    }
    return current;
  }

  /// 指定日から土日祝を除いて [businessDays] 営業日前の日付を逆算する
  /// 用途: 給与支払日の7営業日前リマインド、年末調整の5営業日前締切
  static DateTime subtractBusinessDays(DateTime date, int businessDays) {
    var current = DateTime(date.year, date.month, date.day);
    var remaining = businessDays;
    while (remaining > 0) {
      current = current.subtract(const Duration(days: 1));
      if (isBusinessDay(current)) {
        remaining--;
      }
    }
    return current;
  }

  /// 指定年月の「月末最終営業日」を算出する
  /// 用途: 勤怠の月次締めリマインド
  static DateTime lastBusinessDayOfMonth(int year, int month) {
    final lastCalendarDay = DateTime(year, month + 1, 0);
    return adjustBackward(lastCalendarDay);
  }

  /// 指定日が会計モジュールで年度末繰越確定済み（closedFiscalYears）に属するか判定する
  /// 用途: 全モジュール共通の過年度編集・削除ロックガード
  static bool isClosedFiscalYear({
    required DateTime targetDate,
    required int fiscalEndMonth,
    required List<int> closedFiscalYears,
  }) {
    if (closedFiscalYears.isEmpty) return false;
    final targetFiscalYear = FiscalYearHelper.getCurrentFiscalYear(
      now: targetDate,
      fiscalEndMonth: fiscalEndMonth,
    );
    return closedFiscalYears.contains(targetFiscalYear);
  }
}
