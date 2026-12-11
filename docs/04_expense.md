# 04. 経費管理モジュール仕様書

* **対象ディレクトリ**: `lib/features/expense/`
* **永続化領域**: `vault_expenses`, `vault_fixed_costs`, バイナリ領域（`ReceiptStorageRepository`）, 端末ローカル設定（`LocalDeviceSettingsStorage`：Gemini APIキー）
* **運営形態制限**: なし（ただし立替フラグ・4段階精算ステータス・給与精算連携UIは法人・1人法人モード時のみ表示）
* **前提ファイル**: `README.md`, `00_system_overview.md`, `01_common_foundation.md`

---

## 1. 他機能との影響境界（連携・OFF時縮退・凍結ルール）

* **給与・役員報酬 (`06_payroll.md`) との連携（法人・1人法人モード時）**:
  * 本登録完了（`status == ApprovalStatus.approved`）かつ未精算の立替経費（`isReimbursable == true && settlementStatus == unsettled`）は、給与明細へ双方向検索・紐づけ（`payrollLinked`）して非課税実費として合算支給できる（OCR仮登録 `draft` および申請中 `pending` 明細は完全除外）。
  * 紐づけられた立替経費に未承認（`ApprovalStatus.pending`）が残る場合、給与側の振込予約（`reserved`）遷移がブロックされる。
  * 給与支払完了（`paid`）時、紐づけ済みの立替経費は一斉消込（`settlementStatus = settled`, `settlementId` 付与）される。
  * **給与OFF／個人事業主時の縮退**: 給与合算精算は発生せず、法人時は経費モジュール内の個別精算フロー（`individual`）、個人事業主時は登録即確定・事業経費処理のみで完結する。
* **会計・決算 (`07_accounting.md`) との連携**:
  * 会社直接払い経費は本登録確定時・固定費自動起票時に即時会計仕訳を起票し、個人立替経費は支払日到来時（`settled`）に `LedgerSynthesisService` へ仕訳ソースを渡す（未精算立替経費はBS「役員借入金」へマッピング、仮登録 `draft`・申請中 `pending` は除外）。
  * 会計の確定年度（`closedFiscalYears`）に属する経費は編集・削除が完全ロックされる（`SohoLockBanner` 表示）。
* **ホーム・通知連携**:
  * `hasPendingTask`（RBAC適用：`member` ロール時は自分のデータのみ判定、`admin` / `accountant` は全メンバー対象）：仮登録要確認・未読取/読み取りエラー・未精算立替経費・インボイスT番号不備・重複疑いがある場合、ホームカードをフライトオレンジ枠線で強調し自動展開する。
  * OSローカル通知（ID: `3001` 給与支払7営業日前リマインド / `3002` 個別精算支払日当日朝 `08:30` リマインド）と連動する。
* **凍結・非連動境界**:
  * 精算進行中・完了後（`scheduled` / `payrollLinked` / `settled`）の立替経費は金額・日付の編集および論理削除をロックする。
  * 定額固定費マスタから自動起票（`rollInFixedCosts`）された後の個別明細は、後日のマスタ金額変更によって自動書き換えされない。
  * 端末ローカルに保存された Gemini APIキーは、統合JSONバックアップ出力およびクラウド同期から除外する。

---

## 2. 経費登録フロー・プラットフォーム統一OCR・電帳法対応

### 2.1 2つの登録導線と本登録への統一合流
1. **手動入力 (`ExpenseQuickSheet`)**:
   * `admin` / `accountant`（および個人事業主・1人法人）：入力・保存で即座に本登録完了（`status: ApprovalStatus.approved`）となる。
   * `member` ロール（マルチユーザー法人時）：立替経費の新規/本登録時は `status: ApprovalStatus.pending`（申請中）として登録され、管理者または経理による承認（`approved`）または差戻し（`rejected`）を経て精算対象へ進む。
2. **一括取り込み・仮登録 ➔ 照合手修正 (`ReceiptBatchImportSheet`)**:
   * **全OS統一OCRエンジン (`GeminiReceiptOcrEngine`)**: 全プラットフォーム（iOS / Android / Windows / macOS）共通で **Gemini API (`gemini-2.5-flash` 構造化出力)** を採用し、画像（JPEG/PNG/WEBP/HEIC）および **PDFファイル** を直接解析する（APIキーは `LocalDeviceSettingsStorage` に保持）。
   * **OS別入力手段**: モバイル（iOS/Android）はカメラ連続撮影＋ライブラリ/ファイル複数選択、PC（Windows/macOS）はファイルダイアログ複数選択＋画面ドラッグ＆ドロップに対応。
   * **電帳法保存区分 (`ExpenseStorageType`) の自動判定**: カメラ撮影・画像ファイルは `scanner`（スキャナ保存/撮影）、PDF等の電子ファイルは `electronic`（電子取引データ）を自動判定する（編集画面での手動切替も可）。
   * **即時仮登録 (`status: ApprovalStatus.draft`)**: 一括送信時に通信完了を待たず `ReceiptStorageRepository` へバイナリ分離保存・即時採番して仮登録保存し、バックグラウンド直列キュー（`ReceiptOcrQueueNotifier`）で解析する。仮登録中は合計金額・会計仕訳・精算候補・重複検知・監査ログから完全除外する。
   * **5段階 OCRステータス (`OcrStatus`) ＆ リトライ導線**: `none`（手入力）/ `analyzing`（OCR解析中）/ `unprocessed`（オフライン・APIキー未設定による未読取待機中）/ `error`（通信失敗・金額0円・T番号不備・確定過年度日付検知）/ `completed`（仮登録・要確認）。オンライン復帰・起動時に自動再開するほか、一覧上部バナーの **[ 🔄 未読取・エラーを一括OCRリトライ ]** および編集モーダルプレビュー部の **[ 🔄 OCR再読取 ]** ボタンからいつでも再解析できる。
   * **統一合流**: ユーザーが証憑プレビュー照合UIで確認・手修正して **[ 保存（登録完了） ]** を押した瞬間に `approved`（`member` 立替時は `pending`）へ遷移する。

### 2.2 コア業務計算・固定費自動起票・重複検知・監査履歴
* **日本円（JPY）確定金額 ＆ 内税計算**: 外貨換算は行わずJPY確定税込金額を保持し、消費税額（1円未満切り捨て）は `TaxRoundingHelper.calcConsumptionTax` で算出する。
* **定額固定費のさかのぼり自動起票 (`rollInFixedCosts`)**: 固定費マスタから未起票月（年跨ぎ含む）を自動生成し、引落日が土日祝の場合は `BusinessDayHelper.adjustForward` で翌営業日へ後ろ倒し補正する（「当月末日」スイッチON時は `payDay` をクリア・非活性）。
* **事後重複検知バナー**: 本登録済（`status != draft`）かつ除外フラグ未設定（`ignoreDuplicateWarning == false`）の明細で「ユーザーID・取引年月日・税込金額・支払先（空欄除く）」が完全一致する明細が2件以上ある場合、一覧上部に警告バナーと明細警告マークを表示する（編集モーダルで「重複警告を除外」可能）。
* **電帳法検索要件・不可逆監査履歴 (`auditLogs`)**: 本登録後の訂正・承認・差戻し・論理削除・証憑差替/削除は変更前スナップショットと実際の操作者（`settingsProvider.userId` ➔ 表示名変換、UID非表示）を不可逆記録する。

---

## 3. バリデーション・ガード条件 ＆ RBAC権限制御

1. **マルチユーザー権限（RBAC）制御**:
   * `admin` / `accountant`：全メンバーの経費閲覧・編集・承認（`approved`）・差戻し（`rejected`）・一括精算消込・マスタ管理（自動採番・固定費マスタ・勘定科目追加削除）が可能（`SohoTargetUserSelectorPill` で全員／メンバー別切替可）。
   * `member`：自分自身の経費のみ閲覧・登録・編集（未承認・未精算時）が可能。設定画面では自動採番・固定費マスタ・科目追加削除は不可（個人別科目非表示と端末ローカルAPIキーのみ操作可）。
2. **インボイスT番号監査**: 空欄は許容し、入力時は正規表現 `r'^T\d{13}$'` で形式検証する。
3. **確定過年度日付のOCR検知ガード**: OCR抽出日付が `closedFiscalYears` に該当する場合、デッドロック防止のためレコード日付はアップロード当日のまま保持し、`ocrStatus = error` として削除誘導・正規ロック解除手順バナーを表示する。
4. **連続入力時の科目連動リセット**: `[ 保存して次を入力 ]` 押下時は証憑参照とIDのみクリアして日付・支払先・金額・科目等を保持するが、**勘定科目（`category`）を別の科目へ切り替えた瞬間に入力引き継ぎをリセット**する。
5. **勘定科目マスタ削除ガード**: デフォルト科目は物理削除不可、ユーザー追加科目は利用実績1件以上で物理削除をロックし無効化（`isActive = false`）のみ許容する。
---

## 4. 画面・UI仕様

1. **ホームカード (`ExpenseHomeCard`)**:
   * 今月の確定経費合計額（Monospace・`draft` 除外）、仮登録・未精算・重複疑い・T番号不備バッジ、直近明細リスト、詳細画面リンク。
   * 常時アクションバー：`[ ＋ 経費登録 ]` ＋ `[ 📷 連続撮影・取込 ]`（PC時は `[ 🖼️ 証憑アップロード ]`）。
2. **詳細画面 (`ExpenseDetailPage` - パターンA 2ペイン対応)**:
   * `width >= 760pt` で `SohoMasterDetailLayout` 対応。重複検知上部ワーニングバナー、一括OCRリトライバナー、対象者切替ピル（`SohoTargetUserSelectorPill`）、複合検索（キーワード・金額範囲・ステータス）、4段階精算バッジ（`unsettled` / `scheduled` / `payrollLinked` / `settled`）、承認/差戻し・未精算立替の一括個別精算アクション、監査履歴表示（内部ID/UID非表示）。
   * **明細タイル (`SohoAdaptiveRecordTile`) ＆ インライン警告帯 (`warningMessage`)**:
     * 統一3段構成を採用し、証憑画像・PDF（`hasReceipt == true`）の有無は1行目タグではなく3行目右端のクリップアイコン（`trailingAccessory`）で表示する。
     * 確認・対応が必要な経費明細は、カード最下部の薄赤背景インライン警告帯（`warningMessage`）で以下の優先度順に自動警告する。
       1. **OCR読み取りエラー（最優先）**: `ocrErrorMessage` が存在する場合、そのエラーメッセージをそのまま表示。
       2. **インボイスT番号形式エラー**: 本登録済（`status != draft`）かつ非空欄のインボイス登録番号が `T + 13桁` 形式に一致しない場合（`!isValidInvoiceNumber`）、「インボイス登録番号（T番号）の形式を確認してください」を表示（※空欄は許容）。
       3. **会議費・接待交際費の相手先・出席者未入力**: 本登録済かつ勘定科目が「会議費」または「接待交際費」で `memo` が空欄の場合、「出席者・相手先情報がメモ欄に登録されていません」を表示。
   * 2ペイン時の選択仕様：初期未選択（右ペインブランク）とし、**同一行の再タップまたはフィルタ変更で選択解除（ブランク化）**する。
3. **クイック経費登録・照合シート (`ExpenseQuickSheet`)**:
   * `showSohoAdaptiveSheet` ワイドモーダル対応。スマホ縦は上部 `180pt` ピンチズーム対応証憑プレビュー＋下部フォーム、PC横（`width >= 760pt`）は左証憑プレビュー・右入力フォームの左右2ペイン表示。`easy_date_timeline` ＋ `[ 今日 ] [ 昨日 ] [ 先月末 ] [ 📅 カレンダー ]`、`[ 保存して次を入力 ]` 対応。
4. **設定画面セクション (`ExpenseSettingsSection`)**:
   * Gemini APIキー設定（マスク表示・接続テスト）、自動採番プレフィックス（`canManageMasters` 制御）、定額固定費マスタ管理（`canManageMasters` 制御）、勘定科目マスタ管理（使用済みロック・個人別非表示設定）、優先精算モード切替。
