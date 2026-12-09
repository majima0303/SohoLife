# 04. 経費管理モジュール仕様書 (v1)

* **対象ディレクトリ**: `lib/features/expense/`
* **永続化領域**: `vault_expenses`, `vault_fixed_costs`, 証憑バイナリ領域（`ReceiptStorageRepository`）, 端末ローカル設定（`LocalDeviceSettingsStorage`：Gemini APIキー）
* **運営形態制限**: なし（ただし立替フラグ・4段階精算ステータス・給与精算連携UIは1人法人モード時のみ表示）
* **関連参照仕様書**:
  * `00_architecture_and_data_rules_v1.md`（共通基盤・データ・連携仕様書 v1）
  * `01_ui_theme_and_responsive_spec_v1.md`（UIテーマ・レスポンシブ・共通UI仕様書 v1）
  * `02_home_and_settings_spec_v1.md`（ホーム・設定画面仕様書 v1）
  * `06_payroll_spec_v1.md`（給与・役員報酬モジュール仕様書 v1）
  * `07_accounting_spec_v1.md`（会計・決算モジュール仕様書 v1）

---

## 1. 他機能との影響境界（連携影響・OFF時縮退・非連動/凍結ルール）

### 1.1 連携影響（Inbound / Outbound）
* **給与・役員報酬（`06_payroll_spec_v1.md` — 給与・役員報酬モジュール仕様書 v1）との相互影響**:
  * 1人法人モードかつ本登録完了（`status == ApprovalStatus.approved`）の未精算立替経費（`isReimbursable == true && settlementStatus == unsettled`）は、給与明細へ紐づけて（`payrollLinked`）合算支給できる（※OCR仮登録 `draft` 明細は除外）。
  * 紐づけられた立替経費に未承認（`ApprovalStatus.pending`）が残る場合、給与側の振込予約（`reserved`）遷移がブロックされる。
  * 給与支払完了（`paid`）時、紐づけ済みの立替経費は一斉消込（`settlementStatus = settled`, `settlementId` 付与）される。
* **会計・決算（`07_accounting_spec_v1.md` — 会計・決算モジュール仕様書 v1）との相互影響**:
  * 会社直接払い経費は本登録確定時・固定費自動起票時に即時会計仕訳を起票し、個人立替経費は支払日到来時（`settled`）に `LedgerSynthesisService` へ仕訳ソースを渡す（未精算立替経費はBS「役員借入金」へマッピング、仮登録 `draft` は除外）。
  * 会計の確定年度（`closedFiscalYears`）に属する経費は編集・削除がロックされる（`SohoLockBanner` 表示）。
* **ホーム画面・設定画面・通知基盤（`01_ui_theme_and_responsive_spec_v1.md` / `02_home_and_settings_spec_v1.md`）へ与える影響**:
  * 仮登録要確認・未読取/読み取りエラー・未精算立替経費・インボイスT番号不備・重複疑いがある場合（`hasPendingTask == true`）、ホームカードをフライトオレンジ枠線で強調し自動展開する。
  * 通知ルール（ID: `3001` 給与支払7営業日前リマインド / `3002` 個別精算支払日当日朝 `08:30` リマインド）と連動する。

### 1.2 連携先OFF時の縮退ルール
* **給与・役員報酬（`06_payroll_spec_v1.md`）が OFF（または個人事業主モード）の場合**:
  * 給与合算精算は発生せず、1人法人時は経費モジュール内の個別精算フロー（`individual`）、個人事業主時は登録即確定・事業経費処理のみで完結する。
* **会計・決算（`07_accounting_spec_v1.md`）が OFF の場合**:
  * 経費登録・OCR取込・証憑保管・精算管理は単独動作し、`closedFiscalYears` ロック判定のみ未確定扱いとなる。

### 1.3 非連動・凍結境界
* **精算進行中・完了後（`scheduled` / `payrollLinked` / `settled`）の凍結**: `unsettled` 以外のステータスへ遷移した立替経費は、金額・日付の編集および論理削除をロックする。
* **定額固定費ロールイン後の非連動**: 固定費マスタ（`vault_fixed_costs`）からさかのぼり自動起票（`rollInFixedCosts`）された後の個別経費明細は、後日のマスタ金額変更によって自動書き換えされない。
* **バックアップからのAPIキー除外**: 端末ローカルに保存された Gemini APIキーは、セキュリティ保護のため統合JSONバックアップ出力には含めない。

---

## 2. 経費登録フロー・プラットフォーム統一OCR・電帳法対応

### 2.1 2つの登録導線と本登録への統一合流
1. **手動入力 (`ExpenseQuickSheet`)**: 入力・保存で即座に本登録完了（`status: ApprovalStatus.approved`）となり、電帳法監査ログ（`AuditActionType.create`）を開始する。
2. **一括取り込み・仮登録 ➔ 照合手修正 (`ReceiptBatchImportSheet`)**:
   * **全OS統一OCRエンジン (`GeminiReceiptOcrEngine`)**: 全プラットフォーム（iOS / Android / Windows / macOS）共通で **Gemini API (`gemini-2.5-flash` 構造化出力)** を採用し、画像（JPEG/PNG/WEBP/HEIC）および **PDFファイル** を直接解析する（APIキーは `LocalDeviceSettingsStorage` に保持）。
   * **OS別入力手段**: モバイルはカメラ連続撮影＋ライブラリ/ファイル複数選択、PCはファイルダイアログ複数選択＋画面ドラッグ＆ドロップに対応。
   * **電帳法保存区分 (`ExpenseStorageType`) の自動判定**: カメラ撮影・画像ファイルは `scanner`（スキャナ保存/撮影）、PDF等の電子ファイルは `electronic`（電子取引データ）を自動判定する（編集画面での手動切替も可）。
   * **即時仮登録 (`status: ApprovalStatus.draft`)**: 一括送信時に通信完了を待たず `ReceiptStorageRepository` へ分離保存・即時採番して仮登録保存し、バックグラウンド直列キュー（`ReceiptOcrQueueNotifier`）で解析する。仮登録中は合計金額・会計仕訳・精算候補・重複検知・監査ログから完全除外する。
   * **5段階 OCRステータス (`OcrStatus`) ＆ リトライ導線**:
     * `none`（手入力）/ `analyzing`（OCR解析中）/ `unprocessed`（オフライン・APIキー未設定による未読取待機中）/ `error`（通信失敗・金額0円・T番号不備・確定過年度日付検知）/ `completed`（仮登録・要確認）。
     * オンライン復帰・起動時に自動再開するほか、一覧上部バナーの **[ 🔄 未読取・エラーを一括OCRリトライ ]** および編集モーダルプレビュー部の **[ 🔄 OCR再読取 ]** ボタンからいつでも再解析できる。
   * **統一合流**: ユーザーが証憑プレビュー照合UIで確認・手修正して **[ 保存（登録完了） ]** を押した瞬間に `status = ApprovalStatus.approved` へ遷移し、手動入力と同一の精算・仕訳フローへ合流する。

### 2.2 コア業務計算・固定費自動起票・重複検知
* **日本円（JPY）確定金額 ＆ 内税計算**: 外貨換算は行わずJPY確定税込金額を保持し、消費税額（1円未満切り捨て）は `TaxRoundingHelper.calcConsumptionTax` で算出する。
* **定額固定費のさかのぼり自動起票 (`rollInFixedCosts`)**: ログイン中ユーザー自身の固定費マスタから未起票月（年跨ぎ含む）を自動生成し、引落日が土日祝の場合は `BusinessDayHelper.adjustForward` で翌営業日へ後ろ倒し補正する（「当月末日」スイッチON時は `payDay` をクリア・非活性）。
* **事後重複検知バナー**: 本登録済（`status != draft`）かつ除外フラグ未設定（`ignoreDuplicateWarning == false`）の明細で「取引年月日・税込金額・支払先（空欄除く）」が完全一致する明細が2件以上ある場合、一覧上部に警告バナーと明細警告マークを表示する（編集モーダルで「重複警告を除外」可能）。
* **電帳法検索要件・不可逆監査履歴 (`auditLogs`)**: 本登録後の訂正・論理削除・証憑差替/削除は変更前スナップショットと操作者表示名（UID非表示）を不可逆記録する。

---

## 3. バリデーション・ガード条件

* **インボイスT番号監査**: 空欄は許容し、入力時は正規表現 `r'^T\d{13}$'` で形式検証する。
* **確定過年度日付のOCR検知ガード**: OCR抽出日付が `closedFiscalYears` に該当する場合、デッドロック防止のためレコード日付はアップロード当日のまま保持し、`ocrStatus = error` として削除誘導・正規ロック解除手順バナーを表示する。
* **連続入力時の科目連動リセット**: `[ 保存して次を入力 ]` 押下時は証憑参照とIDのみクリアして日付・支払先・金額・科目等を保持するが、**勘定科目（`category`）を別の科目へ切り替えた瞬間に入力引き継ぎをリセット**する。
* **勘定科目マスタ削除ガード**: デフォルト科目は物理削除不可、ユーザー追加科目は利用実績1件以上で物理削除をロックし無効化（`isActive = false`）のみ許容する。

---

## 4. 画面・UI仕様

1. **ホームカード (`ExpenseHomeCard`)**:
   * 今月の確定経費合計額（Monospace・`draft` 除外）、仮登録・未精算・重複疑い・T番号不備バッジ、直近明細リスト、詳細画面リンク。
   * 常時アクションバー：`[ ＋ 経費登録 ]` ＋ `[ 📷 連続撮影・取込 ]`（PC時は `[ 🖼️ 証憑アップロード ]`）。
2. **詳細画面 (`ExpenseDetailPage` - パターンA 2ペイン対応)**:
   * `width >= 760pt` で `SohoMasterDetailLayout` 対応。重複検知上部ワーニングバナー、一括OCRリトライバナー、複合検索（キーワード・金額範囲・ステータス）、4段階精算バッジ（`unsettled` / `scheduled` / `payrollLinked` / `settled`）、未精算立替の一括個別精算アクション、監査履歴表示。
3. **クイック経費登録・照合シート (`ExpenseQuickSheet`)**:
   * `showSohoAdaptiveSheet` ワイドモーダル対応。スマホ縦は上部 `180pt` ピンチズーム対応証憑プレビュー＋下部フォーム、PC横（`width >= 760pt`）は左証憑プレビュー・右入力フォームの左右2ペイン表示。`easy_date_timeline` ＋ `[ 今日 ] [ 昨日 ] [ 先月末 ] [ 📅 カレンダー ]`、`[ 保存して次を入力 ]` 対応。
4. **設定画面セクション (`ExpenseSettingsSection`)**:
   * Gemini APIキー設定（マスク表示・接続テスト）、自動採番プレフィックス、定額固定費マスタ管理、勘定科目マスタ管理（使用済みロック・個人別非表示設定）、優先精算モード切替。
