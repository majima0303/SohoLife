# 06. 給与・役員報酬モジュール仕様書 (v1)

* **対象ディレクトリ**: `lib/features/payroll/`
* **永続化領域**: `vault_payroll`
* **運営形態制限**: **1人法人モード（`BusinessMode.corporate`）専用**（個人事業主モード時はホーム・設定・通知から完全非表示）
* **関連参照仕様書**:
  * `00_architecture_and_data_rules_v1.md`（共通基盤・データ・連携仕様書 v1）
  * `01_ui_theme_and_responsive_spec_v1.md`（UIテーマ・レスポンシブ・共通UI仕様書 v1）
  * `02_home_and_settings_spec_v1.md`（ホーム・設定画面仕様書 v1）
  * `04_expense_spec_v1.md`（経費管理モジュール仕様書 v1）
  * `07_accounting_spec_v1.md`（会計・決算モジュール仕様書 v1）
  * `08_tax_payment_spec_v1.md`（納税管理モジュール仕様書 v1）
  * `09_year_end_tax_spec_v1.md`（年末調整モジュール仕様書 v1）

---

## 1. 他機能との影響境界（連携影響・OFF時縮退・非連動/凍結ルール）

### 1.1 連携影響（Inbound / Outbound）
* **経費管理（`04_expense_spec_v1.md` — 経費管理モジュール仕様書 v1）との相互影響**:
  * 本登録完了（`ApprovalStatus.approved`）かつ未精算の立替経費（`isReimbursable == true && settlementStatus == unsettled`）を給与明細へ双方向検索・紐づけ（`payrollLinked`）して非課税実費として合算支給できる（OCR仮登録 `draft` は除外）。
  * 紐づけ立替経費に未承認（`ApprovalStatus.pending`）が残る場合、振込予約（`reserved`）遷移をブロックする。
  * 給与支払完了（`paid`）時、紐づけ立替経費を一斉消込（`settlementStatus = settled`, `settlementId` 付与）する。
* **年末調整（`09_year_end_tax_spec_v1.md` — 年末調整モジュール仕様書 v1）との相互影響**:
  * 1〜12月の確定給与実績（支払総額・社会保険料合計・源泉徴収税額）が年末調整の自動集計元となる。
  * 年末調整で確定した過不足額（`+還付` / `-徴収`）は、12月給与または翌年1月給与へ自動還流される。
* **会計・決算（`07_accounting_spec_v1.md` — 会計・決算モジュール仕様書 v1）との相互影響**:
  * 支払完了（`paid`）明細のみを対象とし、支払予定日（`scheduledPayDate`）基準で `LedgerSynthesisService` に複式簿記仕訳（役員報酬/給与手当・役員借入金 ／ 預り金［社保・源泉・住民税・年調調整］・普通預金）を合成する。
  * 会計の確定年度（`closedFiscalYears`）に属する給与明細は全操作がロックされる（`SohoLockBanner` 表示）。
* **納税管理（`08_tax_payment_spec_v1.md`）および通知基盤（`01_ui_theme_and_responsive_spec_v1.md`）へ与える影響**:
  * 支払完了給与の源泉徴収税額が納税モジュールの源泉所得税スケジュールへ自動反映される。
  * **未精算の立替経費が存在し、かつ対象月の給与が `planned`（計画）の場合**に限り、支払予定日の `7` 営業日前〜当日朝 `08:00` に OSローカル通知（ID: `3001`）を発火する（未精算経費0件または `reserved`/`paid` 遷移で自動停止）。

### 1.2 連携先OFF時の縮退ルール
* **経費管理（`04_expense_spec_v1.md`）が OFF の場合**:
  * 立替経費の紐づけ・合算精算UIは縮退・非表示となり、給与支給・控除のみで計算・確定する。
* **年末調整（`09_year_end_tax_spec_v1.md`）が OFF の場合**:
  * 年調還流額の自動反映は行われず、通常の給与計算のみで動作する。
* **会計・決算（`07_accounting_spec_v1.md`）が OFF の場合**:
  * 給与明細・3ステップ状態遷移・明細PDF出力は単独動作し、`closedFiscalYears` ロック判定のみ未確定扱いとなる。

### 1.3 非連動・凍結境界
* **振込予約（`reserved`）および支払完了（`paid`）後の凍結**:
  * `reserved` 遷移時は支給額・控除・立替経費の追加/解除をロック（振込額確定保護）し、`paid` 遷移時は完全ロックする。
  * 当期（未繰越年度）に限り `admin` 権限で `planned` へロールバック可能であり、その際は紐づけ立替経費の消込（`settled`）も連動解除して会計仕訳から除外する。
* **一括生成・未来月反映の非連動**:
  * `[ ⚡ 12ヶ月生成 ]` やマスタ変更時の「未来の未支払（`planned`）明細への一括反映」では、既に `reserved` / `paid` となっている月および確定済み過年度月は上書き保護ロックする。

---

## 2. 給与計算ロジック (`payroll_calculator.dart`) ＆ 権限制御

* **支給項目 ＆ 支払日土日祝前倒し補正**:
  * 基本給（役員報酬）、時間外手当（金額直接入力）、各種手当の合計を課税総支給額（`grossPay`）とする。
  * 毎月の支給予定日（`scheduledPayDate`）が土日祝に該当する場合、`BusinessDayHelper.adjustBackward` により**直前の営業日へ前倒し補正**した日付を確定する。
* **控除項目 ＆ 電算機計算の特例**:
  * 社会保険料4項目（健康保険・介護保険・厚生年金・雇用保険）＋ 住民税（特別徴収：1〜12月の12ヶ月分事前登録マスタ `residentTaxByMonth` から対象月を自動取得）。
  * 源泉所得税：**電算機計算の特例**に基づき、課税総支給額から社会保険料合計を控除した後の金額および共通設定（`UserSettings`）連動の扶養親族等数（`dependentsCount`）から自動算出する（編集シートで手動微調整も可）。
  * 立替経費精算額（`reimbursedExpenseTotal`）は非課税実費のため課税総支給額・源泉税には影響させず、差引手取支給額（`netPay`）へ加算する（`netPay < 0` での保存・確定はブロック）。
* **マルチユーザー時の閲覧・編集画面分離（RBAC）**:
  * 閲覧画面（`PayrollDetailPage`）は全ロールが閲覧可能だが、入力・確定シート（`PayrollEditSheet`）は `admin` / `accountant` 権限のみ起動可能（一般メンバー `member` には編集ボタン非表示）。
  * 対象者切替ピル（UIDではなく表示名・氏名を表示）は、`admin` / `accountant` かつ有効ユーザー2名以上の場合のみ表示し、1人法人時は非表示とする。

---

## 3. 画面・UI・PDF仕様

1. **ホームカード (`PayrollHomeCard`)**:
   * 当月の差引手取支給額（Monospace・`FittedBox`）、3ステップステータスバッジ（`planned` 計画 / `reserved` 振込予約 / `paid` 支払完了）、承認待ち経費通知バナー、内訳サマリー（`width >= 600pt` は2カラム配置）、詳細画面リンク。
   * 常時アクションバー：`[ 給与詳細・明細確認 ＞ ]` クイックアクション。
2. **給与詳細画面 (`PayrollDetailPage` - パターンA 2ペイン対応)**:
   * `SohoGlassAppBar`（`admin`/`accountant` のみ右上に `[ ⚡ 12ヶ月生成 ]` ボタン表示）＋ `SohoSingleMonthBar`（狭幅 `width < 360pt` 時月数字短縮）。
   * `width >= 760pt` では `SohoMasterDetailLayout` により「左ペイン（`420pt` 固定）：事業年度切替・年度KPI4指標・未精算立替経費一括合算バナー・12ヶ月タイムライン一覧」「右ペイン（最大 `760pt`）：`SohoDetailPaneHeader` ＋ 差引手取サマリー・支給/控除2カラム内訳・紐づけ立替経費一覧（`planned` 時は `[ ＋ 未精算経費を取り込む ]` / 解除可）・メモ」を常時表示。
   * 下部 `[ 給与支払明細書 PDF 出力 ]` ボタン（`services/payroll_pdf_generator.dart` ➔ `SohoDocumentPreviewPage`）。
3. **給与入力・確定専用シート (`PayrollEditSheet` - ワイド2カラムモーダル対応)**:
   * `showSohoAdaptiveSheet` 適用。`width >= 720pt` では `maxWidth: 860pt` の左右2カラム（左：支給入力＆電算機特例リアルタイム試算／右：控除編集＆承認待ち立替経費承認・未来月一括反映スイッチ、下部固定：3ステップ遷移バー）へ変形。
4. **設定画面セクション (`PayrollSettingsSection`)**:
   * 自動採番プレフィックス（`PAY-`）、支払日ルール設定、ユーザー別給与・固定控除事前マスタ（`UserSettings` 連動の氏名・扶養親族等数、住民税12ヶ月入力テーブル、12ヶ月一括生成ボタン）。
