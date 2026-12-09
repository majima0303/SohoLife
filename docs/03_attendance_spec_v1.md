# 03. 勤怠管理モジュール仕様書 (v1)

* **対象ディレクトリ**: `lib/features/attendance/`
* **永続化領域**: `vault_attendance`
* **運営形態制限**: なし（1人法人・個人事業主の両方で利用可能）
* **関連参照仕様書**:
  * `00_architecture_and_data_rules_v1.md`（共通基盤・データ・連携仕様書 v1）
  * `01_ui_theme_and_responsive_spec_v1.md`（UIテーマ・レスポンシブ・共通UI仕様書 v1）
  * `02_home_and_settings_spec_v1.md`（ホーム・設定画面仕様書 v1）
  * `05_sales_spec_v1.md`（販売・売上入金管理モジュール仕様書 v1）
  * `07_accounting_spec_v1.md`（会計・決算モジュール仕様書 v1）

---

## 1. 他機能との影響境界（連携影響・OFF時縮退・非連動/凍結ルール）

### 1.1 連携影響（Inbound / Outbound）
* **販売・売上入金管理（`05_sales_spec_v1.md` — 販売・売上入金管理モジュール仕様書 v1）との相互影響**:
  * 売上モジュールが **ON** の場合、実績工数配分（`allocations`）の課金対象選択肢は「売上モジュールの有効案件（`ordered` 受注済等）」＋「設定画面の非課金プリセット」から動的取得する。
  * 課金案件フラグ（`isBillable: true`）に紐づく日次 `allocations` が、売上登録時の月間工数引用・時間単価自動算出・固定報酬の実質時間単価目安の参照元となる。
  * 対象月に退勤未打刻や工数未配分（`hasPendingTask == true`）が残る場合、売上画面側で請求漏れ注意喚起の警告対象となる。
* **会計・決算（`07_accounting_spec_v1.md` — 会計・決算モジュール仕様書 v1）との相互影響**:
  * 実労働時間を労務原価・稼働率として年間元帳へ参考投影する。
  * 会計で繰越確定済みの年度（`closedFiscalYears`）に属する日付の勤怠レコード・シフト・工数配分は編集・削除がロックされる（`SohoLockBanner` 表示）。
* **ホーム画面・設定画面・通知基盤（`01_ui_theme_and_responsive_spec_v1.md` / `02_home_and_settings_spec_v1.md`）へ与える影響**:
  * 前日以前の退勤漏れや月末最終営業日付近の未締め・工数未配分（`hasPendingTask == true`）がある場合、ホームカードをフライトオレンジ枠線で強調し自動展開する。
  * OSローカル通知（ID: `1001`）と連動し、月末最終営業日の `3` 営業日前〜当日朝 `08:00` の未締めリマインド、および出勤後 `12` 時間経過時の退勤打刻漏れアラートを発火する。

### 1.2 連携先OFF時の縮退ルール
* **販売・売上入金管理（`05_sales_spec_v1.md`）が OFF の場合**:
  * 勤怠モジュール単体で問題なく稼働し、工数配分の選択肢は設定画面の「案件プリセットマスタ（`isBillable: true` 課金対象 / `false` 非課金）」のみから選択する。売上画面への引用連携は行われない。
* **会計・決算（`07_accounting_spec_v1.md`）または通知ルールが OFF の場合**:
  * 会計が OFF の場合、`closedFiscalYears` ロック判定は未確定扱いとなる。
  * 通知ルールが OFF の場合、画面上の警告バナーや未配分表示（`hasPendingTask`）は継続し、OSローカル通知のみ抑止される。

### 1.3 非連動・凍結境界
* **売上伝票保存後の非連動**: 勤怠の `allocations` を売上伝票へ引用・反映した後に勤怠工数を修正しても、既に確定・保存済みの売上伝票金額は自動書き換えされない。
* **確定年度・過去日シフトの凍結**: `closedFiscalYears` 確定年度、および予定一括生成・前週コピー実行時の「実績（`clockIn`）あり日」「基準日より過去の日付」「休暇区分（`dayType != work`）」の予定時間は自動上書きされない。

---

## 2. コア設計・カレンダー基準予実管理 ＆ 時間丸め計算

* **1日1レコード・事前明細方式**:
  * 締め日の概念を持たず、対象カレンダー月（1日〜末日）の全日程を事前生成・表示する（Riverpod `build()` 内クラッシュ防止のため `addPostFrameCallback` で補完）。
  * 同一日付キー（`YYYY-MM-DD`）内に「予定枠（`dayType`, `expectedHours`）」と「実績枠（`clockIn`, `clockOut`, `clockInLocation`, `clockOutLocation`, `breakHours`, `netWorkHours`, `allocations`）」を統合保持する。
* **予定工数の初期値・自動判定ルール**:
  * 平日の未設定日は `expectedHours = 0.0h` とし、UI上は `予定: 未設定` と表示する（無条件に `8.0h` を自動セットしない）。
  * 土日および日本の祝日（`!BusinessDayHelper.isBusinessDay(date)`）は、初期作成時に自動で `legalHoliday`（公休・休日 / `0.0h`）をセットする。
  * 区分選択時：`paidLeave`（有休）、`specialLeave`（特休）、`legalHoliday`（公休）、`absent`（欠勤）は `expectedHours = 0.0h` を自動セット、`halfPaidLeave`（半休）は `4.0h`、`work`（通常勤務）は `8.0h` を初期セットする。
* **出勤切り上げ・退勤切り捨ての端数丸め演算 (`TimeRoundingUnit`)**:
  * 設定された丸め単位（`0.1h`＝6分単位 / `0.5h`＝30分単位）に基づき、**出勤時刻は切り上げ（Ceil）**、**退勤時刻は切り捨て（Floor）**して純労働時間 `netWorkHours = ((切り捨て退勤 - 切り上げ出勤) / 60.0) - breakHours` を算出する。
  * 時刻消去（`clearClockIn` / `clearClockOut`）により未打刻状態（`null`）へリセット保存可能。

---

## 3. バリデーション・ガード条件 ＆ GPS位置記録

* **二重打刻ロック**: 同一日付に `clockIn` が存在する場合の再出勤をブロックし、`clockOut` 完了後は「出勤打刻」「退勤打刻」の両ボタンを非活性化する（修正は編集シート経由のみ）。
* **日跨ぎ退勤・下限ガード**: `clockOut` が `clockIn` より前の時刻は翌日（+1日・`翌03:00` 表記）として解釈（24時間超はブロック）。`netWorkHours < 0` となる休憩時間はブロックする。
* **工数配分一致ガード**: `allocations` を1件以上入力した場合、`sum(hours)` と `netWorkHours` が一致（許容差 `±0.01h` 以内）しないと保存を警告・ブロックする（ワンタップ全量配分 `[ ⚡ 100% ]` 対応）。未配分（0件）保存は許容するが `hasPendingTask = true` となる。
* **GPS自動出勤・打刻位置スナップショット (`AttendanceLocationSnapshot`) ＆ 祝日ミュート**:
  * フォアグラウンド復帰時に有効な登録拠点（`isGpsEnabled == true`）の検知半径内であれば自動出勤を着火（自動退勤は行わない）。土日祝および `dayType != 'work'` 設定日は自動打刻・打刻漏れリマインドを強制ミュートする。
  * 手動・自動の出退勤打刻時、位置許可が有効であれば緯度・経度・拠点ラベル（拠点外は逆ジオコーディング住所または「外出先打刻」）をスナップショット記録する（GPS未許可・タイムアウト時はブロックせず `null` で打刻完了）。
* **マスタ削除保護**: 過去レコードで参照済みのGPS拠点・案件プリセットは物理削除を禁止し、`isActive = false` でアーカイブする。

---

## 4. 画面・UI・PDF仕様

1. **ホームカード (`AttendanceHomeCard`)**:
   * 本日の計算純労働時間（Monospace・`9.9h` 表記）、前日未退勤警告バナー、出退勤時刻サマリー行（横幅比率 `2 : 2 : 1` で出勤・退勤・休憩を配置 ※旧仕様の比較進捗バーは廃止）、直近の日別リスト、詳細画面リンク。
   * 常時アクションバー：`[出勤打刻]` / `[退勤打刻]` ボタン ＋ 右端 `[打刻調整アシスト]` ボタン（`AttendanceBottomSheet` 起動）。
2. **設定画面セクション (`AttendanceSettingsSection`)**:
   * 自動採番プレフィックス（`ATT-`）、端数丸め単位（`0.1h` / `0.5h`）、標準シフト実労働時間、GPS職場拠点管理（現在地登録・検知半径・有効スイッチ）、案件プリセット管理（`taskLabel`・`isBillable`・有効スイッチ）。
3. **クイック編集シート (`AttendanceBottomSheet`)**:
   * `showSohoAdaptiveSheet` 適用。勤務区分・予定時間クイックチップ（`[8.0h]` `[4.0h]` `[0.0h]`）、出退勤時刻（丸め後プレビュー・クリア `[×]`）・休憩スライダー、当日GPS地点確認、案件別工数配分（`[ ⚡ 100% ]` ボタン）、確認アラート付き論理削除。
4. **勤怠詳細画面 (`AttendanceDetailPage` - パターンB 2ペイン対応)**:
   * `width >= 760pt` では `SohoMasterDetailLayout` により「左ペイン（`360pt〜400pt`）：月度切替・月次KPI・日別勤怠リスト」「右ペイン：`SohoDetailPaneHeader` ＋ GPS稼働マップ ＆ タイムラインビュー（`📍 選択日フォーカス` / `🗓️ 月間全稼働マップ` ピル切替・GPS未記録日フォールバック）」に2ペイン分割。
   * 上部に `[ ⚡ 予定一括 ]` ダイアログ（`BatchScheduleDialog`：既存有休等を保護する上書き防止スイッチ付き）、勤務表PDF出力（`services/attendance_pdf_generator.dart` ➔ `SohoDocumentPreviewPage`）を配置。
