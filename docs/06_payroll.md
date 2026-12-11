# 06. 給与・役員報酬モジュール仕様書

* **対象ディレクトリ**: `lib/features/payroll/`
* **永続化領域**: `vault_payroll`
* **運営形態制限**: **法人・1人法人モード（`BusinessMode.corporate`）専用**（個人事業主モード時はホーム・設定・通知から完全非表示・通知抑止）
* **前提ファイル**: `README.md`, `00_system_overview.md`, `01_common_foundation.md`

---

## 1. 他機能との影響境界（連携・OFF時縮退・凍結ルール）

* **経費管理 (`04_expense.md`) との連携**:
  * 本登録完了（`ApprovalStatus.approved`）かつ未精算の立替経費（`isReimbursable == true && settlementStatus == unsettled`）を給与明細へ双方向検索・紐づけ（`payrollLinked`）して非課税実費として合算支給できる（OCR仮登録 `draft` は完全除外）。
  * 紐づけ立替経費に未承認（`ApprovalStatus.pending`）が残る場合、振込予約（`reserved`）遷移をブロックする。
  * 給与支払完了（`paid`）時、紐づけ立替経費を一斉消込（`settlementStatus = settled`, `settlementId` 付与）する。
  * **経費OFF時の縮退**: 立替経費の紐づけ・合算精算UIは非表示となり、給与支給・控除のみで計算・確定する。
* **年末調整 (`09_year_end_tax.md`) との連携**:
  * 1〜12月の確定給与実績（支払総額・社会保険料合計・源泉徴収税額）が年末調整の自動集計元となる。
  * 年末調整で確定した過不足額（`+還付` / `-徴収`）は、12月給与または翌年1月給与へ自動還流される。
  * **年調OFF時の縮退**: 年調還流額の自動反映は行われず、通常の給与計算のみで動作する。
* **会計・決算 (`07_accounting.md`) との連携**:
  * 支払完了（`paid`）明細のみを対象とし、支払予定日（`scheduledPayDate`）基準で `LedgerSynthesisService` に複式簿記仕訳（役員報酬/給与手当・役員借入金 ／ 預り金［社保・源泉・住民税・年調調整］・普通預金）を合成する。
  * 会計の確定年度（`closedFiscalYears`）に属する給与明細は全操作がロックされる（`SohoLockBanner` 表示）。
* **納税管理 (`08_tax_payment.md`) ＆ 通知連携**:
  * 支払完了給与の源泉徴収税額が納税モジュールの源泉所得税スケジュールへ自動反映される。
  * **未精算の立替経費が存在し、かつ対象月の給与が `planned`（計画）の場合**に限り、支払予定日の `7` 営業日前〜当日朝 `08:00` に OSローカル通知（ID: `3001`）を発火する（未精算経費0件または `reserved`/`paid` 遷移で自動停止）。
* **非連動・凍結境界**:
  * 振込予約（`reserved`）遷移時は支給額・控除・立替経費の追加/解除をロック（振込額確定保護）し、`paid` 遷移時は完全ロックする。
  * 当期（未繰越年度）に限り `admin` 権限で `planned` へロールバック可能であり、その際は紐づけ立替経費の消込（`settled`）も連動解除して会計仕訳から除外する。
  * `[ ⚡ 12ヶ月生成 ]` やマスタ変更時の「未来の未支払（`planned`）明細への一括反映」では、既に `reserved` / `paid` となっている月および確定済み過年度月は上書き保護ロックする。

---

## 2. 給与計算ロジック (`payroll_calculator.dart`) ＆ 権限制御

### 2.1 支給項目・支払日補正・控除計算
* **課税総支給額 (`grossPay`)**: 基本給（役員報酬）、時間外手当（金額直接入力）、各種手当の合計。
* **支払日の土日祝前倒し補正**: 毎月の支給予定日（`scheduledPayDate`）が土日祝に該当する場合、`BusinessDayHelper.adjustBackward` により**直前の営業日へ前倒し補正**した日付を確定する。
* **控除項目 ＆ 住民税12ヶ月マスタ**:
  * 社会保険料4項目（健康保険・介護保険・厚生年金・雇用保険）＋ 住民税（特別徴収：特別徴収税額通知書準拠の年月別マスタ `residentTaxByYearMonth` から対象月を自動取得）。
* **源泉所得税（電算機計算の特例）**:
  * 電算機計算の特例に基づき、課税総支給額（`grossPay`）から社会保険料合計（`socialInsuranceTotal`）を控除した後の金額および共通設定（`AppSettings` / `TenantMember`）連動の扶養親族等数（`dependentsCount`）から自動算出する（編集シートでの手動微調整も可）。
* **非課税立替経費合算 ＆ 差引手取支給額 (`netPay`)**:
  * 立替経費精算額（`reimbursedExpenseTotal`）は非課税実費のため課税総支給額・源泉税には影響させず、差引手取支給額（`netPay = grossPay - deductionTotal + yearEndTaxAdjustment + reimbursedExpenseTotal`）へ加算する。
  * `netPay < 0` となる状態での保存・確定はブロックする。
### 2.2 3ステップ状態遷移 ＆ マルチユーザー権限制御（RBAC）
* **3ステップ状態遷移 (`PayrollStatus`)**: `planned`（計画・編集可） ➔ `reserved`（振込予約済・金額ロック） ➔ `paid`（支払完了・会計仕訳合成＆経費一斉消込）。
* **閲覧・編集画面分離（RBAC）**:
  * 詳細画面（`PayrollDetailPage`）は全ロールが閲覧可能だが、新規作成・12ヶ月一括生成・入力・確定シート（`PayrollEditSheet`）は `admin` / `accountant` 権限のみ起動可能（一般メンバー `member` には編集ボタン非表示）。
  * 設定画面（`PayrollSettingsSection`）において、`member` ロール時は会社ルールおよび基本給・社保・住民税マスタ・12ヶ月一括生成ボタンを閲覧ロック（`SohoLockBanner` 表示・本人氏名・扶養人数のみ編集可）とする。
  * 対象者切替ピル（`SohoTargetUserSelectorPill`：UIDではなく表示名・氏名を表示）は、`admin` / `accountant` かつ有効ユーザー2名以上の場合のみ表示し、1人法人時は非表示とする。

---

## 3. 画面・UI・帳票PDF仕様

1. **ホームカード (`PayrollHomeCard`)**:
   * ログイン中ユーザー自身の当月差引手取支給額（Monospace・`FittedBox`）、3ステップステータスバッジ、承認待ち経費通知バナー（`admin`/`accountant` 時）、内訳サマリー（`width >= 600pt` は2カラム配置）、詳細画面リンク。
   * 常時アクションバー：`[ 今月の給与入力・確定 ]`（`member` 時は `[ 今月の給与明細を見る ]`）クイックアクション。
2. **給与詳細画面 (`PayrollDetailPage` - パターンA 2ペイン対応)**:
   * `SohoGlassAppBar`（`admin`/`accountant` のみ右上に `[ ⚡ 12ヶ月生成 ]` ボタン表示）＋ 年度切替バー ＋ 対象者切替ピル。
   * **年度KPI 4指標カード (`SohoSummaryMetricCard`)**: 課税総支給累計・社保/税控除計・立替経費精算累計・差引手取支給計を共通部品 `SohoSummaryMetricCard`（左上ラベル・右下 `19.0pt` 等幅太字）で統一表示する。
   * **月別給与タイムラインカード (`SohoAdaptiveRecordTile`)**: 12ヶ月各月の明細カードを共通部品 `SohoAdaptiveRecordTile`（1段目：対象月・控えめな管理コード・固定幅ステータスバッジ ／ 2段目：支給予定日・`20.0pt` 強調差引手取額・右端シェブロン ／ 3段目：課税総支給額・立替精算額補足）で統一表示する。
   * `width >= 760pt` では `SohoMasterDetailLayout`（左 `420pt` 固定：一覧 ／ 右最大 `760pt`：`SohoDetailPaneHeader` ＋ 差引手取サマリー・支給/控除2カラム内訳・紐づけ立替経費一覧［`planned` 時は `[ ＋ 未精算経費を取り込む ]` / 解除可］・メモ）に2ペイン分割。初期未選択（右ペインブランク）とし、**同一月カードの再タップまたは年度切替で選択解除（ブランク化）**する。
   * 右ペインヘッダに `[ 給与支払明細書 PDF ]` ボタン（`services/payroll_pdf_generator.dart` ➔ `SohoDocumentPreviewPage`／アセット日本語フォント＋受給者氏名スナップショット＋自社印影合成）。
3. **給与入力・確定専用シート (`PayrollEditSheet` - ワイド2カラムモーダル対応)**:
   * `showSohoAdaptiveSheet` 適用。`width >= 720pt` では `maxWidth: 860pt` の左右2カラム（左：支給入力＆電算機特例リアルタイム試算／右：控除編集＆承認待ち立替経費承認・未来月一括反映スイッチ、下部固定：3ステップ遷移バー）へ変形。
4. **設定画面セクション (`PayrollSettingsSection`)**:
   * 会社単位設定（自動採番プレフィックス `PAY-`、支給月区分、毎月支給日、土日祝前倒し補正、源泉所得税自動計算トグル）と個人単位設定（対象者切替チップ、氏名・扶養親族等数、基本給・社保マスタ、住民税特別徴収税額通知書［前年1〜5月ロック表示 ＋ 当年度6月〜翌年5月入力］、12ヶ月一括生成ボタン）。
