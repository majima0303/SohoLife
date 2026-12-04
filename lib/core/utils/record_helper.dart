import 'dart:math';

/// 🔑 全モジュール共通・レコード内部主キー (id) ＆ 管理コード (displayCode) 採番ヘルパー
///
/// `spec_core-v4.md` BaseRecord V3 規約準拠。
/// - 外部パッケージ追加なしで衝突を防止する一意ID生成
/// - 日次 (ATT-20261204-01) / 月次 (PAY-202612) / マスタ (PMST-01) の統一採番
class RecordHelper {
  RecordHelper._();

  static final Random _random = Random();

  /// BaseRecord V3 の内部主キー (id) を一意生成する
  /// 例: generateRecordId('pay') -> 'pay_1796341320123456_7f3a'
  static String generateRecordId(String modulePrefix) {
    final prefix = modulePrefix.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    final micros = DateTime.now().microsecondsSinceEpoch;
    final randHex = _random.nextInt(0xFFFF).toRadixString(16).padLeft(4, '0');
    return '${prefix}_${micros}_$randHex';
  }

  /// 日付＋連番ベースの管理コード (displayCode) を生成する
  /// 用途: 勤怠・経費・売上・特例仕訳 (例: 'ATT-20261204-01', 'SAL-20261204-01')
  static String generateDailyDisplayCode({
    required String prefix,
    required DateTime date,
    required int sequenceNumber,
  }) {
    final normalizedPrefix = _normalizePrefix(prefix);
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final seq = sequenceNumber.toString().padLeft(2, '0');
    return '$normalizedPrefix$y$m$d-$seq';
  }

  /// 年月ベース (YYYY-MM) の管理コード (displayCode) を生成する
  /// 用途: 給与明細 (例: prefix='PAY-', monthKey='2026-12' -> 'PAY-202612')
  static String generateMonthlyDisplayCode({
    required String prefix,
    required String monthKey,
  }) {
    final normalizedPrefix = _normalizePrefix(prefix);
    final ym = monthKey.replaceAll('-', '');
    return '$normalizedPrefix$ym';
  }

  /// 年ベース (YYYY) の管理コード (displayCode) を生成する
  /// 用途: 年末調整・納税 (例: prefix='YET-', year=2026 -> 'YET-2026')
  static String generateYearlyDisplayCode({
    required String prefix,
    required int year,
  }) {
    final normalizedPrefix = _normalizePrefix(prefix);
    return '$normalizedPrefix$year';
  }

  /// マスタ・設定系の連番管理コード (displayCode) を生成する
  /// 用途: ユーザー別給与マスタ等 (例: prefix='PMST-', sequenceNumber=1 -> 'PMST-01')
  static String generateMasterDisplayCode({
    required String prefix,
    required int sequenceNumber,
  }) {
    final normalizedPrefix = _normalizePrefix(prefix);
    final seq = sequenceNumber.toString().padLeft(2, '0');
    return '$normalizedPrefix$seq';
  }

  /// 既存の displayCode リストから、同じプレフィックス・日付接頭辞の次の連番を自動算出する
  static int getNextSequenceNumber({
    required Iterable<String> existingDisplayCodes,
    required String codeHead,
  }) {
    int maxSeq = 0;
    for (final code in existingDisplayCodes) {
      if (code.startsWith(codeHead)) {
        final suffix = code.substring(codeHead.length);
        final parsed = int.tryParse(suffix);
        if (parsed != null && parsed > maxSeq) {
          maxSeq = parsed;
        }
      }
    }
    return maxSeq + 1;
  }

  static String _normalizePrefix(String prefix) {
    final trimmed = prefix.trim();
    if (trimmed.isEmpty) return 'REC-';
    return trimmed.endsWith('-') ? trimmed : '$trimmed-';
  }
}
