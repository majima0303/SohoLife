# 📌 勤怠モジュール詳細仕様書 (Ver 4.0 / 勤務区分・打刻消去統合版)

## 1. データモデル設計 (`attendance_model.dart`)

```dart
enum TimeRoundingUnit {
  pointOne(0.1, '0.1h (6分単位)'),
  pointFive(0.5, '0.5h (30分単位)');
}

enum AttendanceDayType {
  work('work', '通常勤務', 8.0),
  paidLeave('paidLeave', '有給休暇', 8.0),
  halfPaidLeave('halfPaidLeave', '半日有休', 4.0),
  specialLeave('specialLeave', '特別休暇', 8.0),
  legalHoliday('legalHoliday', '公休・休日', 0.0),
  absent('absent', '欠勤', 0.0);
}

class AttendanceRecord {
  final String dateKey;
  final AttendanceDayType dayType;
  final DateTime? clockIn;
  final DateTime? clockOut;
  final double breakHours;
  final double expectedHours;
  final bool isOvernight;
  final List<TaskAllocation> allocations;
  final String? memo;

  double calculateNetWorkHours({TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne});
}
```

## 2. 端数丸め・勤務区分ロジック
- **出勤時刻**: 選択された丸め単位（0.1h = 6分 / 0.5h = 30分）に切り上げ (Ceil)。
- **退勤時刻**: 選択された丸め単位（0.1h = 6分 / 0.5h = 30分）に切り捨て (Floor)。
- **時刻消去**: `copyWith(clearClockIn: true)` および `copyWith(clearClockOut: true)` により `null` 状態での保存に対応。
- **勤務区分**: `paidLeave`, `legalHoliday` 等が選択された場合、自動出勤リマインド通知をミュート。

## 3. UI コンポーネント構成
- `AttendanceHomeCard`: コックピットアコーディオンカード
- `AttendanceBottomSheet`: 勤務区分選択、出退勤時刻ドラムロールピッカー ＋ クリアボタン、工数配分
- `AttendanceDetailPage`: 月次サマリー (KPI) ＋ 日別明細リスト (勤務区分バッジ表示)
- `AttendanceSettingsSection`: プレフィックス、丸め単位、GPS拠点、案件マスタ
