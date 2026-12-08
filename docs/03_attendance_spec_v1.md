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
* **販売・売上入金管理（`05_sales_spec_v1.md` — 販売・売上入金管理モジュール仕様書 v1）へ与える影響**:
  * `taskPresets` の売上案件フラグ（`isBillable: true / false`）および日次 `allocations`（`taskPresetId`, `taskLabel`, `hours`）が、売上登録時の月間工数引用・時間単価自動算出・固定報酬の実質時間単価目安の参照元となる。
  * 対象月に退勤未打刻や工数未配分（`hasPendingTask == true`）が残る場合、売上画面側で請求漏れ注意喚起の警告対象となる。
* **会計・決算（`07_accounting_spec_v1.md` — 会計・決算モジュール仕様書 v1）から受ける影響**:
  * 会計で繰越確定済みの年度（`closedFiscalYears`）に属する日付の勤怠レコード・シフト・工数配分は編集・削除がロックされる。
* **ホーム画面・設定画面・通知基盤（`01_ui_theme_and_responsive_spec_v1.md` / `02_home_and_settings_spec_v1.md`）へ与える影響**:
  * 前日退勤忘れや工数未配分（`hasPendingTask == true`）がある場合、ホームカードの最上部ピン留め・自動展開・フライトオレンジ枠線強調を発火する。
  * OSローカル通知（ID: `1001`）と連動し、12時間超過未退勤や月次未確定時に通知を発火する。

### 1.2 連携先OFF時の縮退ルール
* **販売・売上入金管理（`05_sales_spec_v1.md` — 販売・売上入金管理モジュール仕様書 v1）が OFF の場合**:
  * 勤怠モジュール単体で問題なく稼働する。`taskPresets` の `isBillable` 設定や `allocations` 記録は維持されるが、売上画面への引用連携は行われない。
* **通知ルールが無効（OFF）の場合**:
  * 画面上の退勤忘れ警告バナーや未配分タスク表示（`hasPendingTask`）は継続し、OSローカル通知のみ抑止される。

### 1.3 非連動・凍結境界
* **売上伝票保存後の非連動**: 勤怠の `allocations` を売上伝票へ引用・反映した後に勤怠工数を修正しても、既に確定・保存済みの売上伝票金額は自動書き換えされない。
* **確定年度・過去日シフトの凍結**: `closedFiscalYears` 確定年度および過去日シフト（予定一括生成・前週コピー時の実績あり日/過去日）は自動上書きされない。

---

## 2. コア設計・カレンダー基準予実管理

* **1日1レコード・事前明細方式**:
  * 締め日の概念を持たず、対象カレンダー月（1日〜末日）の全日程を事前生成・表示する。
  * 同一日付キー（`YYYY-MM-DD`）内に「予定枠（`dayType`, `expectedHours`）」と「実績枠（`clockIn`, `clockOut`, `breakHours`, `netWorkHours`, `allocations`, `siteId`）」を統合保持する。
* **予定工数の初期値・自動判定ルール**:
  * 平日の未設定日は `expectedHours = 0.0h` とし、UI上は `予定: 未設定` と表示する（無条件に `8.0h` を自動セットしない）。
  * 土日および日本の祝日（`!BusinessDayHelper.isBusinessDay(date)`）は、初期作成時に自動で `legalHoliday`（公休・休日 / `0.0h`）をセットする。
  * 区分変更時：`paidLeave`（有休）、`specialLeave`（特休）、`legalHoliday`（公休）、`absent`（欠勤）選択時は `expectedHours = 0.0h` を自動セット、`halfPaidLeave`（半休）は `4.0h`、`work`（通常勤務）は `8.0h` を初期セットする。

---

## 3. バリデーション・ガード条件

### 3.1 打刻・時間計算ガード
* **1日1回打刻ロック**: 同一日付に対して既に `clockIn` が存在する場合、GPS自動出勤および `[出勤]` ボタンの二重着火をブロックする（修正は編集シート経由のみ許可）。
* **退勤前の整合性**: `clockIn` が未入力の状態での `clockOut` 単体登録をブロックする。
* **日跨ぎ退勤許容**: `clockOut` の時刻が `clockIn` より前の時刻（例: `09:00` 出勤 〜 `03:00` 退勤）の場合は「翌日（+1日）」として自動解釈し、`翌03:00` と表記する（24時間以上の連続勤務はエラーブロック）。
* **純労働時間下限ガード**: `(退勤 - 出勤) - breakHours < 0` となる休憩時間の入力をブロックする。

### 3.2 工数配分（`allocations`）保存ガード
* **一致ルール**: `clockOut` 確定済み（`netWorkHours > 0`）の状態で `allocations` を1件以上入力した場合、`sum(hours)` と `netWorkHours` が一致（許容差 `±0.01h` 以内）しないと保存ボタンをブロックする。
* **未配分の扱い**: `allocations` が0件（未配分）のまま保存することは許容するが、`hasPendingTask = true` 扱いとなり、ホームカード自動展開および売上連動時の警告対象となる。
* **案件プリセット連動**: `taskPresets` には売上案件フラグ（`isBillable: true / false`）を保持し、売上モジュール側では `isBillable == true` の工数のみを請求参照対象とする。

### 3.3 シフト・休暇・マスタ保護
* **過去日シフト保護**: 予定一括生成（`batch_schedule_dialog.dart`）や前週コピー実行時、既に実績（`clockIn`）が存在する日、および基準日（今日）より過去の日付の予定時間は上書きせずスキップする。
* **休暇・病欠区分（`dayType != 'work'`）**: 予定工数を保持したまま、GPS自動打刻および退勤忘れ警告をミュートする。
* **マスタ削除保護**: 過去の勤怠レコードで参照済みの `workSites`（GPS拠点）や `taskPresets`（案件プリセット）は物理削除を禁止し、`isActive = false` でアーカイブする。

---

## 4. GPS自動出勤 ＆ 祝日ミュート仕様
* **トリガー**: アプリ起動時（フォアグラウンド復帰時）に現在地を取得し、有効な登録拠点（`isGpsEnabled == true`）の検知半径（`50m` / `100m` / `200m`）内であれば自動出勤を着火する（自動退勤は行わない）。
* **祝日・休日ミュート**: 土日・日本の祝日（`holiday_jp`）および `dayType != 'work'` 設定日は自動打刻を強制ミュートする。

---

## 5. 画面・UI・PDF仕様

1. **ホームカード (`AttendanceHomeCard`)**:
   * 未対応タスク（前日退勤忘れ、工数未配分など）がある場合は最上部ピン留め・自動展開・フライトオレンジ強調。
   * 常時アクション：`[出勤]` / `[退勤]` 即時打刻ボタン、`[予定・打刻修正]` シート起動リンク。
   * 展開時：今週の予定 vs 実績比較バー（Monospace・`9.9h` 表記）、直近の日別出退勤リスト、詳細画面リンク。
2. **設定画面セクション (`AttendanceSettingsSection`)**:
   * 自動採番プレフィックス（例: `ATT-`）、基本週間シフト、GPS職場拠点管理（現在地ワンクリック登録・検知半径・有効スイッチ）、案件プリセット管理（`taskLabel`・`isBillable`・有効スイッチ）。
3. **クイック編集シート (`AttendanceBottomSheet`)**:
   * `showSohoAdaptiveSheet` 適用。対象日/週切替、予定時間クイックチップ（`[8.0h]` `[4.0h]` `[0h]`）、出退勤時刻・休憩時間、勤務区分、案件別工数配分（1タップ全量配分対応）。
4. **勤怠詳細画面 (`AttendanceDetailPage` - パターンA 2ペイン対応)**:
   * `width >= 760pt` では `SohoMasterDetailLayout` により「左ペイン：月次/週次予実サマリー・案件別工数集計・日別勤怠リスト」「右ペイン：`SohoDetailPaneHeader` ＋ 選択日の打刻詳細・GPS稼働マップ表示・工数内訳」の2ペイン分割で表示。
   * 上部に前日退勤忘れ警告バナー、月度切替バー、予定一括生成ダイアログ（`batch_schedule_dialog.dart`）、勤務表PDF出力（`services/attendance_pdf_generator.dart` ➔ `SohoDocumentPreviewPage`）を配置。