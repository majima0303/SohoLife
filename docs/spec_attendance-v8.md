##### SOHO LIFE 仕様書 02：勤怠モジュール確定仕様書 (spec_attendance-v8.md)
*  ※前提となる共通基盤規則（3軸カラー統治、5パターンUIテーマ、3階層ストレージ・8領域Vault仕様、BaseRecord V3メタデータ拡張、共通削除アラート SohoConfirmDeleteDialog、OSローカル通知基盤、共通ヘルパー BusinessDayHelper / RecordHelper、ユーザー識別表示統制）は spec_core-v5.md に、レスポンシブ2ペイン分割および統一明細タイル規則は spec_responsive-v1.md に準拠する。
###### 📌 勤怠モジュール (features/attendance/) 【Phase 1 確定仕様】
カレンダー基準（毎月1日〜末日）の予実統合明細管理、事前一括予定登録（BusinessDayHelper.isBusinessDay による土日祝自動判定）、出勤切り上げ・退勤切り捨ての端数丸め演算、GPS自動出勤 ＆ 打刻位置スナップショット記録（`AttendanceLocationSnapshot`）、レスポンシブ2ペイン分割による「左：勤怠一覧 ＋ 右：GPS稼働マップ＆タイムラインビュー」、売上モジュール連動型の案件別工数配分、BaseRecord V3メタデータ管理（RecordHelper 採番統一・論理削除フィルター・確認アラート）、確定済み過年度ロック保護、およびRiverpodライフサイクル防護と動的テーマガバナンスを備えた完全独立モジュール。

--------------------------------------------------------------------------------

###### 1. カード表示項目 (AttendanceHomeCard / CockpitModuleCard 準拠)
コックピットメイン画面（スタート画面）に配置される勤怠ホームカードの表示および操作仕様は以下の通りである。
*   **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスクあり（hasPendingTask == true：前日以前の退勤漏れ、または月末最終営業日付近での月次未締めが存在する状態）時は枠線をフライトオレンジ（0xFFF18F01, 1.5pt）へ変更し、アプリ起動時に最上部へ固定・自動強制展開する。
*   **タイトル** : 📌 勤怠管理
*   **メイン数値** : 本日の計算純労働時間（9.9h 等幅 Monospace、小文字 h 表記、`FittedBox` 桁あふれ防止）
*   **アコーディオン部** :
    *  前日未退勤・打刻漏れ警告バナー（すりガラス BackdropFilter 適用、フライトオレンジ強調）
    *   **出退勤時刻サマリー行（横幅比率 2 : 2 : 1）** : 「出勤時刻」「退勤時刻」「休憩時間」の 3 タイルを Expanded の比率 2 : 2 : 1 で配置し、視認性とレイアウトバランスを最適化する。
    *  直近の日別打刻・予定リスト（Inset Grouped サブカード内）
    *   **進捗バーの非表示（廃止）** : 旧仕様の「今週の予定 vs 実績比較バー」は画面のシンプル化のため廃止・非表示とする。
    *  右下詳細リンク: [ 勤怠詳細画面へ ＞ ]（CupertinoPageRoute で遷移）
*   **常時アクションバー（下部固定）** :
    *   **[出勤打刻] ボタン** : 未出勤かつ未退勤状態（clockIn == null && clockOut == null）のときのみ活性化。打刻時にGPS位置情報（`clockInLocation`）を取得・記録する。
    *   **[退勤打刻] ボタン** : 出勤中状態（clockIn != null && clockOut == null）のときのみ活性化。打刻時にGPS位置情報（`clockOutLocation`）を取得・記録する。
    *   **退勤完了後の二重打刻防止ロック** : 退勤打刻が完了して clockOut != null となった後は、 **「出勤打刻」「退勤打刻」の両ボタンを非活性（ロック）状態** にし、表示を「出勤完了」「退勤完了」に切り替えて誤操作を防ぐ。
    *   **打刻調整アシストボタン (Icons.tune_rounded)** : 右端に配置し、タップにより `showSohoAdaptiveSheet` 経由で `AttendanceBottomSheet` を起動して時刻手動補完や工数調整を行う。

--------------------------------------------------------------------------------

###### 2. 予実統合レコード設計 ＆ 予定初期値・一括登録仕様
###### 2.1 同一レコードによる予実管理（1日1レコード・事前明細方式）
*   **事前明細生成** : 出退勤のたびにレコードを生成するのではなく、対象月の  **1日〜末日までの全日程がカレンダー枠として事前生成・表示**  される。IDおよび管理コード（ATT-YYYYMMDD）は RecordHelper（generateRecordId / generateDailyDisplayCode）を用いて採番する。
*   **上書き蓄積** : 同一日付レコード（dateKey: "YYYY-MM-DD"）内の「予定枠（dayType, expectedHours）」に対し、当日または事後に「実績枠（clockIn, clockOut, clockInLocation, clockOutLocation, allocations）」を上書き記録する。
###### 2.2 予定工数の初期値・区分自動設定ルール（0.0h 自動セットの統一）
*   **未設定日の扱い** : カレンダー初期枠生成時、予定工数（expectedHours）の初期値は  **0.0h**  とし、UI上は  **予定: 未設定**  と表示する。無条件に 8.0h などの固定値を自動割り当てしない。
*   **土日・祝日の自動判定 (BusinessDayHelper.isBusinessDay)** : 土曜日・日曜日および holiday_jp で判定される日本の祝日は、!BusinessDayHelper.isBusinessDay(date) により初期作成時に自動で「公休・休日（legalHoliday / 0.0h）」をセットする。
*   **区分選択時の予定工数自動設定 (isZeroExpectedHours)** : `AttendanceBottomSheet` の「区分 ＆ 予定工数設定」において、**`paidLeave`（有給休暇）、`specialLeave`（特別休暇）、`legalHoliday`（公休・休日）、`absent`（欠勤）** のいずれかを選択した場合は、すべて予定工数（expectedHours）に **`0.0h`** を自動設定する（`halfPaidLeave`（半日有休）は `4.0h`、`work`（通常勤務）は `8.0h` を初期設定し、後からステッパー等で任意調整可能とする）。
###### 2.3 平日予定一括セット機能 (BatchScheduleDialog)
*   **起動方法** : 勤怠詳細画面（AttendanceDetailPage）右上の [ ⚡ 予定一括 ] ボタンからすりガラス背景ダイアログを起動する（確定済み過年度に該当する月では非表示・ロック）。
*   **指定工数適用** : BusinessDayHelper.isBusinessDay(date) が true となる平日に対し、ダイアログ上で指定した**任意の予定工数（0.5h単位ステッパーおよびクイック選択チップ [8.0h] [7.5h] [6.0h]）**を一括セットする。
*   **誤上書き保護（CupertinoSwitch）** : 「すでに設定済みの予定も上書きする」の初期値を  **OFF**  とし、先に個別設定した有給休暇・特別休暇（`dayType != AttendanceDayType.work` の 0.0h レコードを含む）や特別予定を上書き対象から除外して保護する。
*   **適用プレビュー表示** : 実行前に「平日対象日数・合計時間」「土日祝日数」「上書きスキップ日数（既存有休等）」を等幅フォントでリアルタイム表示する。

--------------------------------------------------------------------------------

###### 3. 時間計算・端数丸め・勤務区分・GPS位置記録ロジック
###### 3.1 出勤切り上げ ＆ 退勤切り捨ての端数丸め規則
*   **出勤時刻 (clockIn)** : 設定された丸め単位（0.1h = 6分 / 0.5h = 30分）の次の単位へ  **切り上げ（Ceil）**  する。（例: 0.5h単位設定時、08:22打刻 ➔ 08:30切り上げ）
*   **退勤時刻 (clockOut)** : 設定された丸め単位の前の単位へ  **切り捨て（Floor）**  する。（例: 0.5h単位設定時、18:16打刻 ➔ 18:00切り捨て）
*   **計算純労働時間公式** : netWorkHours = ((切り捨て退勤時刻 - 切り上げ出勤時刻) in minutes / 60.0) - breakHours  *(例: 出勤 08:22 ➔ 08:30, 退勤 18:16 ➔ 18:00, 休憩 1.0h の場合: 9.5h - 1.0h = 8.5h)*
*   **日跨ぎ勤務 (isOvernight)** : 深夜0時を跨ぐ勤務は出勤日のレコードに紐付け、UI上は 翌03:00 と表示して差分時間を試算する。
*   **時刻消去対応** : copyWith(clearClockIn: true) および copyWith(clearClockOut: true) により、出退勤時刻（および対応するGPS位置スナップショット）を null（未打刻状態）へリセット保存可能とする。
###### 3.2 勤務区分と自動出勤・リマインドミュート
*  paidLeave（有給休暇）、halfPaidLeave（半日有休）、specialLeave（特別休暇）、legalHoliday（公休・休日）、absent（欠勤）が選択された日、および !BusinessDayHelper.isBusinessDay(date)（土日祝）は、GPS自動出勤打刻および打刻漏れリマインド通知を自動ミュートする。
###### 3.3 打刻時GPS位置スナップショット記録 (`AttendanceLocationSnapshot`)
*  出勤打刻（`clockIn`）および退勤打刻（`clockOut`）の実行時、端末のGPS位置許可が有効な場合は現在地の緯度・経度を取得し、登録済み職場拠点（`GpsPreset`）の半径内であれば拠点名（`locationLabel`）を、拠点外であれば逆ジオコーディング住所または「外出先打刻」をスナップショット記録する（GPS未許可・取得タイムアウト時は打刻処理をブロックせず `null` のまま正常打刻を完了する）。

--------------------------------------------------------------------------------

###### 4. 実績入力における案件別工数配分（売上モジュール連動仕様）
実績確定時（退勤時・日次編集時）に入力する案件別工数配分（allocations）は、 **売上管理モジュールの有効化状態に応じて選択肢ソースを動的に切り替える** 。

| 売上モジュールの状態 | 工数配分の選択肢ソース                                           | データ連携・挙動ルール                                                                                                             |
| -------------------- | ---------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| **OFF（未有効化）**  | **設定画面の「案件プリセットマスタ」のみ**                       | 設定画面に登録されたプリセット（isBillable: true 課金対象 ／ false 非課金）から選択し、実績工数を配分する。                        |
| **ON（有効化済）**   | **「売上モジュールの有効案件」＋「設定画面の非課金プリセット」** | 課金案件は売上モジュールの取引先・案件データを動的取得し、非課金タスク（社内業務・打合せ）は設定画面の非課金プリセットを表示する。 |

*   **整合性バリデーション** : 実績工数配分の合計時間が純労働時間（netWorkHours）と一致しない場合はフライトオレンジ警告バナーを表示する。ワンタップで残実労働時間を100%割り当てる [ ⚡ 100% ]（[ ⚡ 全時間この項目に配分 ]）補助ボタンを配置する。

--------------------------------------------------------------------------------

###### 5. 明細データモデル ＆ StateNotifier API契約
###### 5.1 データモデル構造 (attendance_model.dart / vault_attendance)
```dart
enum TimeRoundingUnit {
  pointOne(0.1, '0.1h (6分単位)'),
  pointFive(0.5, '0.5h (30分単位)');

  const TimeRoundingUnit(this.value, this.label);
  final double value;
  final String label;

  factory TimeRoundingUnit.fromValue(double val) {
    if (val == 0.5) return TimeRoundingUnit.pointFive;
    return TimeRoundingUnit.pointOne;
  }
}

enum AttendanceDayType {
  work('work', '通常勤務', 8.0),
  paidLeave('paidLeave', '有給休暇', 0.0),
  halfPaidLeave('halfPaidLeave', '半日有休', 4.0),
  specialLeave('specialLeave', '特別休暇', 0.0),
  legalHoliday('legalHoliday', '公休・休日', 0.0),
  absent('absent', '欠勤', 0.0);

  const AttendanceDayType(this.code, this.label, this.defaultHours);
  final String code;
  final String label;
  final double defaultHours;

  /// 予定工数を自動的に 0.0h とする終日休暇・休日・欠勤区分か
  bool get isZeroExpectedHours =>
      this == AttendanceDayType.paidLeave ||
      this == AttendanceDayType.specialLeave ||
      this == AttendanceDayType.legalHoliday ||
      this == AttendanceDayType.absent;
}

enum TaskSourceType { preset, sales }

class TaskAllocation {
  final String taskPresetId;
  final TaskSourceType sourceType;
  final String taskName;
  final bool isBillable;
  final double hours;

  TaskAllocation({
    required this.taskPresetId,
    this.sourceType = TaskSourceType.preset,
    this.taskName = '',
    this.isBillable = true,
    required this.hours,
  });
}

/// 📍 打刻地点スナップショット（AttendanceLocationSnapshot）
class AttendanceLocationSnapshot {
  final double latitude;            // 緯度
  final double longitude;           // 経度
  final String? locationLabel;      // 拠点名（一致した GpsPreset.name、または逆ジオコーディング住所）
  final DateTime capturedAt;        // 取得日時

  const AttendanceLocationSnapshot({
    required this.latitude,
    required this.longitude,
    this.locationLabel,
    required this.capturedAt,
  });
}

class AttendanceRecord implements BaseRecord {
  @override
  final String id;                 // UUID シリアル (RecordHelper.generateRecordId)
  @override
  final String displayCode;        // 管理ID (例: ATT-20261201 / RecordHelper.generateDailyDisplayCode)
  @override
  final String tenantId;           // 組織ID
  @override
  final String userId;             // 所有ユーザーID (UI完全非表示・内部識別用)
  @override
  final ApprovalStatus status;     // 承認ステータス
  @override
  final String createdBy;          // 作成者ID
  @override
  final String updatedBy;          // 最終更新者ID
  @override
  final DateTime createdAt;        // 作成日時
  @override
  final DateTime updatedAt;        // 最終更新日時
  @override
  final int version;               // リビジョン番号 (BaseRecord V3)
  @override
  final bool isDeleted;            // 論理削除フラグ (BaseRecord V3)

  final String dateKey;            // 日付識別キー ("YYYY-MM-DD")
  final AttendanceDayType dayType; // 勤務区分
  final double expectedHours;      // 予定工数
  final DateTime? clockIn;         // 実績：出勤日時
  final DateTime? clockOut;        // 実績：退勤日時
  final AttendanceLocationSnapshot? clockInLocation;  // 出勤打刻時のGPS位置スナップショット
  final AttendanceLocationSnapshot? clockOutLocation; // 退勤打刻時のGPS位置スナップショット
  final double breakHours;         // 実績：休憩時間
  final bool isOvernight;          // 日跨ぎフラグ
  final List<TaskAllocation> allocations; // 案件別工数配分
  final String? memo;              // メモ

  bool get isClockedIn => clockIn != null && clockOut == null;

  /// 出勤切り上げ・退勤切り捨て適用済みの計算純労働時間を算出
  double calculateNetWorkHours({
    TimeRoundingUnit roundingUnit = TimeRoundingUnit.pointOne,
  });
}
```
###### 5.2 StateNotifier API 契約規約 (attendance_provider.dart)

| Notifier クラス                | メソッド名 ＆ パラメータ定義                                                                                       | 役割 ＆ 挙動仕様                                                                            |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| **AttendanceNotifier**         | ensureMonthRecordsExist(DateTime month)                                                                            | 指定月の1日〜末日までの未存在日付に対しカレンダー枠を事前生成する。                         |
| **AttendanceNotifier**         | batchApplySchedule({required DateTime targetMonth, required double weekdayHours, required bool overwriteExisting}) | 指定月の平日（BusinessDayHelper.isBusinessDay）に対し予定工数を一括反映する。               |
| **AttendanceNotifier**         | clockIn({DateTime? customTime, AttendanceLocationSnapshot? location})                                              | 出勤打刻とGPS位置スナップショットを記録し、メタデータ（updatedAt, version）を更新保存する。 |
| **AttendanceNotifier**         | clockOut({DateTime? customTime, AttendanceLocationSnapshot? location})                                             | 退勤打刻とGPS位置スナップショットを記録し、メタデータを更新保存する。                       |
| **AttendanceNotifier**         | updateRecord(AttendanceRecord record)                                                                              | 勤怠レコードを更新保存する。                                                                |
| **AttendanceNotifier**         | deleteRecord(String dateKey)                                                                                       | SohoConfirmDeleteDialog 承認後、レコードの isDeleted を true に変更（論理削除）する。       |
| **AttendanceSettingsNotifier** | updateRoundingUnit(TimeRoundingUnit unit)                                                                          | 端数丸め単位（0.1h / 0.5h）を更新保存する。                                                 |
| **AttendanceSettingsNotifier** | updateGpsLocation(GpsPreset? location)                                                                             | GPS自動打刻の職場拠点を更新保存する。                                                       |
| **AttendanceSettingsNotifier** | addTaskPreset(TaskPreset preset)                                                                                   | RecordHelper で採番し、案件プリセットマスタに新規追加する。                                 |

--------------------------------------------------------------------------------

###### 6. UIコンポーネント構成 ＆ レスポンシブ2ペイン・描画ライフサイクル防護規則
###### 6.1 描画ライフサイクル防護規則 (Riverpod Safe Lifecycle Rule)
Flutter/Riverpod において build() 内での同期的状態変更によるクラッシュを防ぐため、初期化時のカレンダー自動補完は必ず  **WidgetsBinding.instance.addPostFrameCallback((_) { ... })**  経由で実行する。
###### 6.2 勤怠詳細画面 (AttendanceDetailPage / `spec_responsive-v1.md` 準拠)
*   **画面幅に応じた適応レイアウト (`width >= 760pt` で 2ペイン分割)**:
    *   **モバイル・狭幅 (`width < 760pt`)**: 1カラム縦スクロールで「月度切替・月次KPIサマリー ＋ 日別明細リスト」を表示。日付行タップで `showSohoAdaptiveSheet` 経由の `AttendanceBottomSheet` を起動する。
    *   **タブレット・PC大画面 (`width >= 760pt`)**:
        *   **左ペイン（幅 `360pt〜400pt`）**: 月度切替・月次KPIサマリー・日別明細リスト（選択中の日付行はフライトオレンジ `1.5pt` 枠線で強調）。
        *   **右ペイン（残り全幅：GPS稼働マップ ＆ タイムラインビュー）**: 記録されたGPS位置スナップショット（`clockInLocation` / `clockOutLocation`）をもとに「いつ・どこで・何時〜何時まで勤務したか」を地図とすりガラスフライトログカードで可視化。上部ピルで **「📍 選択日フォーカスモード」**（出退勤ピン・勤務時間・案件別工数・打刻編集フォーム）と **「🗓️ 月間全稼働マップモード」**（全稼働日ピン一覧・拠点別集計・ピンクリックで左ペイン連動）を切替可能（GPS未記録日は `📍 拠点未記録（手動打刻）` としてタイムラインと編集フォームを表示）。
*   **月度切替・月次サマリー (KPI)** : カレンダー月切替、月間予定合計・実績合計・予実差異・出勤日数・有休取得日数を Monospace フォント（`FittedBox` 桁あふれ防止）で表示。 **論理削除データ (isDeleted == true) は自動除外** 。会計モジュールで確定済みの過年度（`BusinessDayHelper.isClosedFiscalYear`）を選択した場合は `SohoLockBanner` を表示し、一括予定セット・編集・削除をロックする。マルチユーザー時は対象者切替ピルにUIDではなく表示名（氏名）のみを表示。
*   **日別明細リスト (`SohoAdaptiveRecordTile` 準拠)** : コンテナ幅に応じて「3行（`maxWidth < 420pt`） ⇔ 2行（`maxWidth >= 420pt`）」へ自動変形し、管理コード（`ATT-YYYYMMDD`）、統一ステータスバッジ（`SohoStatusBadge`）、出勤切り上げ・退勤切り捨て適用後の時刻 ＆ 純労働時間を表示。
###### 6.3 入力・打刻モーダル (AttendanceBottomSheet / `showSohoAdaptiveSheet` 準拠)
*   **適応型すりガラスモーダル構造**（`< 600pt` は下端ボトムシート、`>= 600pt` は中央ダイアログ `maxWidth: 520pt`）：
    1. 勤務区分 ＆ 予定工数調整（有給休暇・特別休暇・公休・欠勤選択時は `0.0h` を自動設定 ＋ ステッパー ＋ クイックチップ [8.0h] [4.0h] [0.0h]）
    2. 実績打刻（切り上げ/切り捨て適用後時刻プレビュー表示）＋ 時刻クリア [×] ＋ 休憩スライダー ＋ 当日GPS打刻地点ミニ確認
    3. 案件別工数配分（[ ⚡ 100% ] 一括配分ボタン付き）
    4. ゴミ箱アイコンによる確認アラート（SohoConfirmDeleteDialog）経由の論理削除実行アクション（確定済み過年度時は `SohoLockBanner` を表示し全操作ロック）
###### 6.4 設定画面セクション (AttendanceSettingsSection)
*   自動採番キープレフィックス（`ATT-`）、時間計算・端数丸め単位設定（`0.1h` / `0.5h`）、標準シフト実労働時間、案件プリセットマスタ管理（削除時は確認アラート表示）、GPS職場拠点検知設定。

--------------------------------------------------------------------------------

###### 7. 5パターン ＋ OSシステム連動 テーマガバナンス
勤怠モジュールのすべてのUIコンポーネントは  **AppThemePalette.fromMode(appThemeMode)**  から動的カラーパレットを取得して描画する。
*   **対応テーマ** :
    *  ディープネイビー (Navy / 標準)
    *  漆黒 OLED Black (OLED)
    *  シック Slate Gray (Slate)
    *  クリーン Light Mode (Light)
    *  OSシステム追従 (System)

--------------------------------------------------------------------------------

###### 8. 機能間連携 ＆ OSローカル通知仕様
###### 8.1 機能間連携
*  ➔  **販売・売上モジュール** : 課金案件の実績工数を提供し、稼働工数集計・時間単価売上計算・採算分析へ連動。
*  ➔  **会計モジュール** : 実労働時間を労務原価・稼働率として年間元帳へ参考投影。
###### 8.2 OSローカル通知仕様 (AttendanceNotificationHandler)
*   **月末締め・打刻漏れリマインド通知 (Notification ID: 1001 / spec_core-v5.md 第7章準拠)** :
    *   **月末締めリマインド** : 対象年月の月末最終営業日（BusinessDayHelper.lastBusinessDayOfMonth）を基準とし、設定画面のルール（初期値：3 営業日前）から基準日まで毎日 08:00 に未締め・打刻漏れがある場合に発火（月次締め確定または対象ゼロで自動停止）。
    *   **退勤打刻漏れ即時チェック** : 出勤打刻後、未退勤のまま12時間が経過した時点でも打刻漏れアラートを発火（【打刻漏れのお知らせ】昨日の退勤打刻が記録されていません。詳細画面から時間を補完してください。）し、退勤打刻または時刻クリア実行時に予約通知を即時取り消し。
