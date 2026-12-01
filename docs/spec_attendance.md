### SOHO LIFE 仕様書 02：勤怠モジュール確定仕様書 (spec_attendance-v6.md)

* ※前提となる共通基盤規則（3軸カラー統治、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、OSローカル通知基盤）は `spec_core-v2.md` を参照のこと。

#### 📌 勤怠モジュール (features/attendance/) 【Phase 1 確定仕様】

カレンダー基準（毎月1日〜末日）の予実統合明細管理、事前一括予定登録、日次打刻・端数丸め、GPS自動出勤、売上モジュール連動型の案件別工数配分、およびRiverpodライフサイクル防護と動的テーマガバナンスを備えた完全独立モジュール。

---

##### 1. カード表示項目 (AttendanceHomeCard / CockpitModuleCard 準拠)

コックピットメイン画面に配置される勤怠ホームカードの表示および操作仕様は以下の通りである。

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスクあり（`hasPendingTask == true`）時は枠線をフライトオレンジ（`0xFFF18F01`, 1.5pt）へ変更し、アプリ起動時に最上部へ固定・自動強制展開する。
* **タイトル**: `📌 勤怠管理 // 今週の予実`
* **メイン数値**: 本日の計算純労働時間（`9.9h` 等幅 Monospace、小文字 `h` 表記）
* **アコーディオン部**:
  * 前日未退勤・工数未確定警告バナー（すりガラス `BackdropFilter` 適用、フライトオレンジ強調）
  * 今週の予定 vs 実績比較バー（Monospace）
  * 直近の日別打刻・予定リスト（Inset Grouped サブカード内）
  * 右下詳細リンク: `[ 勤怠詳細画面へ ＞ ]`（`CupertinoPageRoute` で遷移）
* **常時アクションバー（下部固定）**: `[出勤打刻]` ボタン / `[退勤打刻]` ボタン（1日1回制限・打刻状態で活性/非活性を自動制御）

---

##### 2. 予実統合レコード設計 ＆ 予定初期値・一括登録仕様

###### 2.1 同一レコードによる予実管理（1日1レコード・事前明細方式）
* **事前明細生成**: 出退勤のたびにレコードを生成するのではなく、対象月の **1日〜末日までの全日程がカレンダー枠として事前生成・表示** される。
* **上書き蓄積**: 同一日付レコード（`dateKey: "YYYY-MM-DD"`）内の「予定枠（`dayType`, `expectedHours`）」に対し、当日または事後に「実績枠（`clockIn`, `clockOut`, `allocations`）」を上書き記録する。

###### 2.2 予定工数の初期値ルール（`0.0h` 未設定状態の厳格化）
* **未設定日の扱い**: カレンダー初期枠生成時、予定工数（`expectedHours`）の初期値は **`0.0h`** とし、UI上は **`予定: 未設定`** と表示する。無条件に `8.0h` などの固定値を自動割り当てしない。
* **土日・祝日の自動判定**: 土曜日・日曜日および `holiday_jp` で判定される日本の祝日は、初期作成時に自動で「公休・休日（`legalHoliday` / `0.0h`）」をセットする。

###### 2.3 平日予定一括セット機能 (`BatchScheduleDialog`)
* **起動方法**: 勤怠詳細画面（`AttendanceDetailPage`）右上の `[ ⚡ 予定一括 ]` ボタンからすりガラス背景ダイアログを起動する。
* **指定工数適用**: 平日に対し、ダイアログ上で指定した**任意の予定工数（0.5h単位ステッパーおよびクイック選択チップ [8.0h] [7.5h] [6.0h]）**を一括セットする。
* **誤上書き保護（`CupertinoSwitch`）**: 「すでに設定済みの予定も上書きする」の初期値を **OFF** とし、先に個別設定した有休や特別予定を保護する。
* **適用プレビュー表示**: 実行前に「平日対象日数・合計時間」「土日祝日数」「上書きスキップ日数」を等幅フォントでリアルタイム表示する。
* **個別予定調整**: 一括セット後、対象日の行タップからボトムシートを開き、個別に有給休暇・半日有休・公休への変更や、予定工数の増減（0.5h単位）を上書きできる。

---

##### 3. 明細データモデル ＆ StateNotifier API契約 (attendance_model.dart / attendance_provider.dart)

###### 3.1 データモデル構造 (`attendance_model.dart`)

```dart
enum TimeRoundingUnit {
  pointOne(0.1, '0.1h (6分単位)'),
  pointFive(0.5, '0.5h (30分単位)');

  const TimeRoundingUnit(this.hours, this.label);
  final double hours;
  final String label;

  factory TimeRoundingUnit.fromValue(double val) {
    if (val == 0.5) return TimeRoundingUnit.pointFive;
    return TimeRoundingUnit.pointOne;
  }
}

enum AttendanceDayType {
  work('work', '通常勤務', 8.0),
  paidLeave('paidLeave', '有給休暇', 8.0),
  halfPaidLeave('halfPaidLeave', '半日有休', 4.0),
  specialLeave('specialLeave', '特別休暇', 8.0),
  legalHoliday('legalHoliday', '公休・休日', 0.0),
  absent('absent', '欠勤', 0.0);

  const AttendanceDayType(this.code, this.label, this.defaultHours);
  final String code;
  final String label;
  final double defaultHours;
}

enum TaskSourceType {
  preset, // 設定画面の案件プリセットマスタ由来
  sales,  // 売上管理モジュールの案件データ由来
}

class TaskAllocation {
  final String taskId;             // プリセットID (TP-01等) または 売上案件ID
  final TaskSourceType sourceType; // preset / sales の識別フラグ
  final String taskName;           // 記録時点の案件名スナップショット
  final bool isBillable;           // true: 売上・課金対象 / false: 非課金・社内業務
  final double hours;              // 配分実績時間（設定の丸め単位に準拠）

  TaskAllocation({
    required this.taskId,
    required this.sourceType,
    required this.taskName,
    required this.isBillable,
    required this.hours,
  });
}

class AttendanceRecord {
  final String id;                 // 自動採番シリアル（例: ATT-20261201）
  final String dateKey;            // 日付識別キー ("YYYY-MM-DD")
  final AttendanceDayType dayType; // 勤務区分（予定・実績共通）
  final double expectedHours;      // 予定工数（初期値: 0.0h、一括/個別設定）
  final DateTime? clockIn;         // 実績：出勤日時（null許容）
  final DateTime? clockOut;        // 実績：退勤日時（null許容）
  final double breakHours;         // 実績：休憩時間（初期値: 1.0）
  final bool isOvernight;          // 実績：日跨ぎ勤務（翌日退勤）フラグ（初期値: false）
  final List<TaskAllocation> allocations; // 実績：案件別工数配分（実績のみ保持）
  final String? siteId;            // 打刻拠点ID
  final String? siteLabel;         // 打刻拠点名
  final bool isAutoClockedIn;      // GPS自動打刻フラグ
  final String? memo;              // メモ

  bool get isClockedIn => clockIn != null && clockOut == null;

  /// 端数丸め規則適用後の純労働時間（9.9h形式用）を算出
  double calculateNetWorkHours({
    TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne,
  });

  /// copyWith による時刻消去（clearClockIn / clearClockOut）対応
  AttendanceRecord copyWith({
    String? dateKey,
    AttendanceDayType? dayType,
    double? expectedHours,
    DateTime? clockIn,
    bool clearClockIn = false,
    DateTime? clockOut,
    bool clearClockOut = false,
    double? breakHours,
    bool? isOvernight,
    List<TaskAllocation>? allocations,
    String? memo,
  });
}
```

###### 3.2 StateNotifier API 契約規約 (`attendance_provider.dart`)

UIコンポーネントとデータ状態管理の不整合を完全に防止するため、Notifier クラスは以下の公開メソッドシグネチャを厳格に保持・提供しなければならない。

| Notifier クラス | メソッド名 ＆ パラメータ定義 | 役割 ＆ 挙動仕様 |
| ------ | ------ | ------ |
| **`AttendanceNotifier`** | `ensureMonthRecordsExist(DateTime month)` | 指定月の1日〜末日までの未存在日付に対し、土日祝を `legalHoliday(0.0h)`、平日を `work(0.0h)` で事前生成する。 |
| **`AttendanceNotifier`** | `batchApplySchedule({required DateTime targetMonth, required double weekdayHours, required bool overwriteExisting})` | 指定月の平日に対し予定工数を一括反映する。`overwriteExisting == false` 時は既存の設定済み予定を保護する。 |
| **`AttendanceNotifier`** | `clockIn({DateTime? customTime})` / `clockOut({DateTime? customTime})` | 出勤・退勤の打刻を記録する。出勤再打刻時は退勤時刻を自動リセットする。 |
| **`AttendanceNotifier`** | `updateRecord(AttendanceRecord record)` | 指定日の勤怠レコードを上書き保存する。 |
| **`AttendanceNotifier`** | `deleteRecord(String dateKey)` | 指定日の勤怠レコードをストレージから削除する。 |
| **`AttendanceSettingsNotifier`** | `updateAutoPrefix(String prefix)` | 自動採番キープレフィックスを更新・保存する。 |
| **`AttendanceSettingsNotifier`** | `updateRoundingUnit(TimeRoundingUnit unit)` | 端数丸め単位（0.1h / 0.5h）を更新・保存する。 |
| **`AttendanceSettingsNotifier`** | `updateDefaultShiftHours(double hours)` | 標準シフト実労働時間を更新・保存する。 |
| **`AttendanceSettingsNotifier`** | `updateGpsLocation(GpsPreset? location)` | GPS自動打刻の職場拠点を更新・保存する。 |
| **`AttendanceSettingsNotifier`** | `addTaskPreset(TaskPreset preset)` | 工数配分案件プリセットマスタに新規追加する。 |
| **`AttendanceSettingsNotifier`** | `updateTaskPreset(TaskPreset preset)` | 工数配分案件プリセットマスタを更新する。 |
| **`AttendanceSettingsNotifier`** | `deleteTaskPreset(String presetId)` | 案件プリセットマスタから削除する（互換エイリアス `removeTaskPreset` 含む）。 |

---

##### 4. 打刻・端数丸め・勤務区分ロジック

###### 4.1 端数丸め・純労働時間計算規則
* **出勤時刻 (`clockIn`)**: 設定された丸め単位（0.1h = 6分 / 0.5h = 30分）の次の単位へ **切り上げ（Ceil）**。（例: 0.5h 単位時 08:30:01 ➔ 09:00）
* **退勤時刻 (`clockOut`)**: 設定された丸め単位の前の単位へ **切り捨て（Floor）**。（例: 0.5h 単位時 18:25 ➔ 18:00）
* **実労働時間計算式**: `netWorkHours = ((切り捨て退勤時刻 - 切り上げ出勤時刻) in minutes / 60.0) - breakHours` （※日跨ぎ `isOvernight == true` の場合は翌日時刻として差分計算し、UI上は `翌03:00` と表記）
* **時刻消去（クリア）**: `copyWith(clearClockIn: true)` および `copyWith(clearClockOut: true)` により、`null`（未打刻状態）での保存に対応。出退勤表示部の横にあるクリアボタン `[×]` から直ちに未打刻リセットが可能。

###### 4.2 勤務区分と自動出勤・リマインドミュート
* `paidLeave`（有給休暇）、`halfPaidLeave`（半日有休）、`specialLeave`（特別休暇）、`legalHoliday`（公休・休日）、`absent`（欠勤）が選択された日、および土日祝（`holiday_jp`）は、GPS自動出勤打刻および打刻漏れリマインド通知を自動ミュートする。

---

##### 5. 実績入力における案件別工数配分（売上モジュール連動仕様）

実績確定時（退勤時・日次編集時）に入力する案件別工数配分（`allocations`）は、 **売上管理モジュールの有効化状態（SettingsPage の機能トグル）に応じて選択肢ソースを動的に切り替える**。

| 売上モジュールの状態 | 工数配分の選択肢ソース | データ連携・挙動ルール |
| ------ | ------ | ------ |
| **OFF（未有効化）** | **設定画面の「案件プリセットマスタ」のみ** | 設定画面に登録されたプリセット（`isBillable: true` 課金対象 ／ `false` 非課金）から選択し、実績工数を配分する。 |
| **ON（有効化済）** | **「売上モジュールの有効案件」＋「設定画面の非課金プリセット」** | ・ **課金（売上）案件**: 売上モジュールに登録された有効案件（取引先・案件名）を自動取得して選択肢に表示する。<br>・ **非課金タスク**: 社内業務・打合せ・社内教育など売上に紐づかない業務は、設定画面の「非課金プリセット（`isBillable: false`）」を引き続き選択肢に表示する。<br>・選択された売上案件IDと実績工数を紐づけて保存し、案件別の稼働工数集計・時間単価売上算出に連動させる。 |

* **過去データの保護原則**: 途中から売上機能をONに切り替えしても、それ以前にプリセットID（TP-01等）で記録された過去の勤怠実績データは `taskName` スナップショットと `sourceType` によりそのまま保持・表示される。
* **整合性バリデーション**: 実績工数配分の合計時間が純労働時間（`netWorkHours`）と一致しない場合はフライトオレンジ警告バナーを表示して保存をブロックする。ワンタップで残実労働時間を100%割り当てる `[ ⚡ 全時間この項目に配分 ]`（`[ ⚡ 100% ]`）補助ボタンを配置する。

---

##### 6. UIコンポーネント構成 ＆ 描画ライフサイクル防護規則 (features/attendance/presentation/)

###### 6.1 描画ライフサイクル防護規則 (Riverpod Safe Lifecycle Rule)
Flutter/Riverpod において、`build()` メソッド内での同期的状態変更（`ref.read(...).ensureMonthRecordsExist(...)` など）は例外 `Tried to modify a provider while the widget tree was building` を引き起こす。
これを防ぐため、初期化および月選択変更時のカレンダー枠自動補完は、必ず **`WidgetsBinding.instance.addPostFrameCallback((_) { ... })`** 経由でフレーム描画完了後に安全にスケジュール予約しなければならない。

###### 6.2 勤怠詳細画面 (`AttendanceDetailPage`)
* **ナビゲーションバー**: すりガラスブラー（`BackdropFilter`）、右スワイプ戻り（`CupertinoPageRoute`）、右上に `[ ⚡ 予定一括 ]` ボタン配置。
* **月度切替・月次サマリー (KPI)**: カレンダー月（1日〜末日）スライド切替、Inset Groupedカード内に月間予定合計・実績合計・予実差異（`+`/`-`h）・出勤日数・有休取得日数を等幅（Monospace）表示。
* **日別予実統合リスト**: Inset Groupedカード内に1日〜末日の全日程を一覧表示。各行に勤務区分バッジ（有休・半休・公休等）、予定工数（未設定時は `予定: 未設定`）、実績打刻時刻・純労働時間、案件別実績工数内訳を表示。

###### 6.3 入力・打刻モーダル (`AttendanceBottomSheet`)
* **モーダル構造**: 角丸16pt、すりガラスブラー（`BackdropFilter`）、内部を3つのInset Groupedカード（①勤務区分・予定工数、②実績打刻・休憩、③案件別実績工数配分）に分割配置。
* **勤務区分・予定工数調整**: `AttendanceDayType` 選択チップ、0.5h 単位ステッパー（-0.5h / +0.5h）＋クイック選択チップ（[8.0h] / [4.0h] / [0.0h]）。
* **実績出退勤時刻設定**: 出勤・退勤時刻タップで `CupertinoDatePicker` 起動 ＋ 時刻クリアボタン `[×]`。未退勤は `--:--` (勤務中)、日跨ぎは `翌03:00` 表記。
* **日跨ぎスイッチ ＆ 休憩時間スライダー**: `CupertinoSwitch` による翌日退勤切替、`CupertinoSlider`（0〜3h、0.25h刻み）による休憩時間調整。
* **計算純労働時間リアルタイム表示**: 丸め処理後の試算値を等幅フォントで即時表示。
* **案件別工数配分リスト**: 売上モジュールON/OFFに応じた選択肢リストに対し、丸め単位刻みの `+` / `-` ボタンおよび `[ ⚡ 全時間この項目に配分 ]` ボタンで工数を割り当て。

###### 6.4 予定一括セットダイアログ (`BatchScheduleDialog`)
* **モーダル構造**: 角丸16pt、すりガラスブラー（`BackdropFilter`）、Inset Groupedカード構成。
* **平日予定工数指定**: 0.5h 単位ステッパーおよびクイック選択チップ（[8.0h] / [7.5h] / [6.0h]）。
* **自動判定・上書き制御**: 土日祝（`holiday_jp`）自動公休セット、既存予定上書き `CupertinoSwitch`（初期値OFF）。
* **適用プレビュー**: 適用対象日数・合計時間・スキップ日数のリアルタイム試算表示。

###### 6.5 設定画面セクション (`AttendanceSettingsSection` - `vault_attendance`)
* **自動採番キープレフィックス**: テキスト入力（`autoPrefix`: 初期値 `ATT-`）。
* **時間計算・丸め単位設定**: 0.1h (6分単位) vs 0.5h (30分単位) の `SegmentedButton<TimeRoundingUnit>` 選択切替（初期値: 0.1h）。
* **基本週間シフト時間**: 平日標準時間スライダー（初期値 `8.0h`） / 土日祝 `0.0h`（`holiday_jp` 自動判定）。
* **GPS職場拠点管理**: 現在地ワンクリック登録ボタン（`GpsPreset`: 拠点名, 緯度, 経度, 検知半径 50m / 100m / 200m, GPS有効スイッチ）。
* **案件プリセットマスタ**: 案件名リスト追加・編集・削除（`TaskPreset`: `id`, `name`, `isBillable` 売上対象／非課金区分）。

---

##### 7. 4パターン ＋ OSシステム連動 テーマガバナンス

アプリ全体のカラーテーマ統一規則に従い、勤怠モジュールのすべてのUIコンポーネントは **`AppThemePalette.of(context, themeMode)`** から動的カラーパレットを取得して描画を行わなければならない。

```dart
/// UIテーマモード Enum (spec_core-v2.md 100% 準拠)
enum AppThemeMode {
  navy('ディープネイビー', '0xFF102A43'),
  oled('OLEDブラック', '0xFF000000'),
  slate('スレートグレー', '0xFF1E293B'),
  light('クリーンライト', '0xFFF8FAFC');
}

/// 動的パレットホルダー
class AppThemePalette {
  final Color background;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  /// BuildContext および AppThemeMode から動的にパレットを取得（OSシステム自動追従対応）
  static AppThemePalette of(BuildContext context, AppThemeMode mode) {
    final isOsLight = MediaQuery.platformBrightnessOf(context) == Brightness.light;
    if (mode == AppThemeMode.light) {
      return AppThemePalette.fromMode(AppThemeMode.light);
    } else if (mode == AppThemeMode.navy) {
      return AppThemePalette.fromMode(AppThemeMode.navy);
    } else if (mode == AppThemeMode.oled) {
      return AppThemePalette.fromMode(AppThemeMode.oled);
    } else if (mode == AppThemeMode.slate) {
      return AppThemePalette.fromMode(AppThemeMode.slate);
    } else {
      return isOsLight
          ? AppThemePalette.fromMode(AppThemeMode.light)
          : AppThemePalette.fromMode(AppThemeMode.navy);
    }
  }
}
```

* **反転原則**: 背景 (`palette.background`)、カード (`palette.card`)、枠線 (`palette.border`)、文字 (`palette.textPrimary` / `palette.textSecondary`) を使用し、ライトモード（クリーンライト）およびダークモード（OLED/Slate/Navy）の双方で白浮きや可読性低下を起こさずに完全反転させる。

---

##### 8. 機能間連携 ＆ OSローカル通知仕様

###### 8.1 機能間連携
* ➔ **売上入金管理モジュール**: `isBillable == true` の月間実績工数を売上登録へ提供。時間単価契約時の売上金額算出（単価×工数）および未確定工数（未退勤・工数未配分）の警告連携。
* ➔ **会計モジュール**: 実労働時間データを労務原価・稼働率として年間元帳へ投影。

###### 8.2 OSローカル通知仕様 (`AttendanceNotificationHandler`)
* **退勤打刻漏れ通知 (`Notification ID: 1001`)**:
  * **発火タイミング**: 出勤打刻後、未退勤のまま12時間が経過した時点（休日・有休等のミュート対象日を除く）。
  * **予約・キャンセル挙動**: 出勤打刻（`clockIn()`）時に12時間後をターゲットとした通知を自動スケジュール予約。退勤打刻（`clockOut()`）または時刻クリア実行時に予約通知を即時キャンセル。
  * **通知文言**:
    * **タイトル**: 【打刻漏れのお知らせ】
    * **本文**: 昨日の退勤打刻が記録されていません。詳細画面から時間を補完してください。
