/// 🧮 税計算の端数処理・消費税算出・管理コード採番ヘルパー（全モジュール共通）
///
/// - 国税庁の税法ルールに基づく「1円 / 100円 / 1,000円未満切り捨て」
/// - 外税・内税（税込）からの消費税額算出
/// - BaseRecord V3 準拠の displayCode（例: PAY-202612, SAL-20261204-01）生成
class TaxRoundingHelper {
  TaxRoundingHelper._();

  /// 指定された単位 [unit] 未満を切り捨てる
  /// 例: floorToUnit(123456, 1000) -> 123000.0 (課税所得の1,000円未満切捨)
  /// 例: floorToUnit(12345, 100)   -> 12300.0  (年調年税額の100円未満切捨)
  /// 例: floorToUnit(123.9, 1)     -> 123.0    (消費税・源泉税の1円未満切捨)
  static double floorToUnit(double amount, int unit) {
    if (unit <= 0) return amount;
    if (amount < 0) return 0.0;
    return (((amount + 1e-9) / unit).floor() * unit).toDouble();
  }

  /// 消費税額を算出する（1円未満切り捨て）
  /// [rate]: 0.10 (10%) / 0.08 (8%) / 0.0 (非課税・対象外)
  /// [isTaxIncluded]: true の場合は内税（税込金額から消費税を逆算）、false の場合は外税
  static double calcConsumptionTax({
    required double amount,
    required double rate,
    bool isTaxIncluded = false,
  }) {
    if (rate <= 0.0 || amount <= 0.0) return 0.0;
    if (isTaxIncluded) {
      final tax = amount * rate / (1.0 + rate);
      return floorToUnit(tax + 1e-9, 1);
    } else {
      final tax = amount * rate;
      return floorToUnit(tax + 1e-9, 1);
    }
  }

  /// 年月ベース（YYYY-MM）の管理コードを生成する
  /// 用途: 給与明細 (例: prefix='PAY', monthKey='2026-12' -> 'PAY-202612')
  static String generateMonthlyDisplayCode({
    required String prefix,
    required String monthKey,
  }) {
    final normalizedPrefix = prefix.endsWith('-') ? prefix : '$prefix-';
    final ym = monthKey.replaceAll('-', '');
    return '$normalizedPrefix$ym';
  }

  /// 日付＋連番ベースの管理コードを生成する
  /// 用途: 売上・経費・仕訳伝票 (例: prefix='SAL', date=2026/12/04, seq=1 -> 'SAL-20261204-01')
  static String generateDailyDisplayCode({
    required String prefix,
    required DateTime date,
    required int sequenceNumber,
  }) {
    final normalizedPrefix = prefix.endsWith('-') ? prefix : '$prefix-';
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final seq = sequenceNumber.toString().padLeft(2, '0');
    return '$normalizedPrefix$y$m$d-$seq';
  }
}
