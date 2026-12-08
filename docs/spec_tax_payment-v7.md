##### SOHO LIFE 仕様書 08：納税モジュール確定仕様書 (`spec_tax_payment-v7.md`)
* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、設定画面一元管理型OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー `BusinessDayHelper` / `TaxRoundingHelper` / `RecordHelper` / `CurrencyFormatter`、共通UI `CockpitModuleCard` / `SohoGlassAppBar` / `FiscalPeriodSelector` / `SohoConfirmDeleteDialog` / `SohoLockBanner`、ユーザー識別表示統制）は `spec_core-v5.md` および `spec_home-v2.md` を参照のこと。
* ※レスポンシブ・マルチフォームファクタ（Breakpoints: compact / medium / expanded、Pattern A Master-Detail 2ペイン分割 `SohoMasterDetailLayout`、適応型明細タイル `SohoAdaptiveRecordTile`、適応型モーダル `showSohoAdaptiveSheet`、`SohoStatusBadge` 統一規格、`textScaler` クランプ、`FittedBox` 桁あふれ防止、状態保持、キーボード・マウス対応）は `spec_responsive-v1.md` に準拠する。

--------------------------------------------------------------------------------

###### 🏛️ 納税モジュール (`features/tax_payment/`) 【Phase 7 確定統合仕様】
運営形態（1人法人 vs 個人事業主）に応じた**「中間納税・予定納税 ➔ 期末・確定納税」の2段階前提**の税目・納付スケジュール自動生成（初回ロード時および詳細画面遷移時の自動生成＋手動再同期）、循環参照（CircularDependencyError）を防止する税引前損益プロバイダ（`preTaxFinancialStatementsProvider`）経由の**所得金額800万円を境目とする法人2段階税率（軽減税率・本則税率）および個人超過累進税率を組み込んだシステム仮算出エンジン（資金引当用参考値・税率変更可能）** vs 申告書確定税額（通帳完全一致用）の乖離表示、中間納付・決算未払計上・翌期納付の2段階複式簿記仕訳合成、レスポンシブ Pattern A Master-Detail 2ペイン分割（`width >= 760pt`：左360pt固定一覧 ＋ 右最大720pt詳細・計算内訳・インライン編集）、コンテナ幅連動型タイル（`SohoAdaptiveRecordTile` 3行 ⇔ 2行変形）、適応型モーダル（`showSohoAdaptiveSheet`）、過年度ロック（`closedFiscalYears`）連動、および設定画面カスタマイズ可能な納税リマインド通知を備えた完全独立モジュール（※PDF帳票出力機能は非搭載）。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ・レスポンシブ準拠 ＆ 運営形態別動的適合
###### 1.1 運営形態モード別 2段階納税・定期納付スケジュール自動制御
* **1人法人モード (`BusinessMode.corporate`)**:
  * **法人税・地方法人税 (`TaxCategory.corporateTax`)**（2段階：①中間納付［前年度確定法人税額20万円超時、決算開始6ヶ月後＋2ヶ月］ / ②期末確定申告納付［決算月末から2ヶ月後］）
  * **消費税および地方消費税 (`TaxCategory.consumptionTax`)**（2段階：①中間納付［前年度確定消費税額48万円超時］ / ②期末確定申告納付［本則課税 / 2割特例 / 簡易課税 / 免税事業者に対応］）
  * **法人住民税・法人事業税 (`TaxCategory.corporateInhabitantTax`)**（2段階：①中間納付［法人税中間納付該当時］ / ②期末確定申告納付）
  * **源泉所得税 (`TaxCategory.withholdingIncomeTax` / 定期納付)**: 毎月納付（翌月10日）または **納期特例（7月10日・翌年1月20日）** 自動スケジュール（会計の源泉預り金仕訳および `vault_year_end_tax` の年調還付/徴収額と自動連動）
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  * **申告所得税 (`TaxCategory.personalIncomeTax`)**（2段階：①予定納税［前年基準額15万円以上時、第1期 7/31・第2期 11/30］ / ②確定申告［翌年3月15日］）
  * **消費税 (`TaxCategory.consumptionTax`)**（2段階：①中間納付［前年確定消費税額48万円超時、8/31］ / ②確定申告［翌年3月31日］）
  * **個人住民税 (`TaxCategory.personalInhabitantTax` / 定期納付)**: 普通徴収 4期分割（6/30・8/31・10/31・翌1/31）
  * **個人事業税 (`TaxCategory.personalBusinessTax` / 定期納付)**: 第1期 8/31・第2期 11/30

###### 1.2 レスポンシブ・マルチフォームファクタ適応規約 (`spec_responsive-v1.md` 統合)
* **Pattern A：Master-Detail 2ペイン分割 (`SohoMasterDetailLayout`)**:
  * **`width >= 760pt`（タブレット横・デスクトップ・広幅環境）**:
    * **左ペイン（幅 `360pt` 固定）**: 事業年度セレクター（`FiscalPeriodSelector`）、年間サマリーチップ（見込合計・完納済・未納残高）、検索・フィルタ、および税目別スケジュールカード一覧を描画。
    * **右ペイン（残り幅・最大 `720pt`）**: 選択された税目カードの詳細情報、800万円2段階税率試算内訳、申告確定税額入力フォーム、納付状態変更・普通預金出金連携トグル、およびインライン編集アクションを表示。選択中のカードはフライトオレンジ枠線（`1.5pt`）で強調表示する。
  * **`width < 760pt`（スマホ縦・折り畳み閉・半画面分割）**: 従来の1画面リスト表示とし、税目カードタップで適応型モーダル（`showSohoAdaptiveSheet`）を起動する。
* **1明細タイル（`SohoAdaptiveRecordTile`）の「3行 ⇔ 2行」自動変形ルール**:
  * **狭幅描画（`maxWidth < 420pt`：折り畳み閉・分割画面・2ペイン左列など）➔ 3行表示**:
    * **1行目（ヘッダー）**: 左＝法定期限日（`期限: 2026/11/30` Monospace）＋ `[中間納付]` 補助タグ ／ 右＝統一ステータスバッジ `SohoStatusBadge`（`仮試算中` / `税額確定済` / `納付完了`）
    * **2行目（ボディ）**: 税目名称 ＋ 対象期間（`14pt` 中太、例: `法人税・地方法人税（2026年度 中間納付）`）
    * **3行目（フッター）**: 左＝管理コード（`TAX-2026-01` Monospace）＋ 営業日カウントダウン（`あと5営業日`） ／ 右＝**実効納付税額（`17pt` 太字 Monospace、`FittedBox` 桁あふれ防止）**
  * **標準〜広幅描画（`maxWidth >= 420pt`：スマホ通常縦・PC1カラム時）➔ 2行表示**:
    * **1行目（ヘッダー）**: 左＝税目名称 ＋ 対象期間 ／ 右＝**実効納付税額（`18pt` 太字 Monospace）**
    * **2行目（フッター）**: 左＝法定期限日・管理コード・カウントダウン ＋ 補助タグ ／ 右＝統一ステータスバッジ
  * **任意フッタースロット（`bottomWidget`）**: 「該当なし（`isApplicable = false`）」切り替えスイッチをカード最下部に配置可能。
* **適応型モーダル (`showSohoAdaptiveSheet`) の外枠変形**:
  * `width < 600pt` では画面下端すりガラスボトムシート（高さ最大 `90%`）、`width >= 600pt` では画面中央すりガラスダイアログ（`maxWidth: 520pt`）として描画。
* **アクセシビリティ・文字桁あふれガード ＆ 状態保持**:
  * `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` によりOSの文字サイズ拡大に追従しつつUI破綻をガードする。
  * 金額・数値（Monospace）は `FittedBox(fit: BoxFit.scaleDown)` を適用し、桁あふれを防止する。
  * 画面回転や折り畳み展開時も入力中の確定税額値・メモ・選択税目状態を保持する。デスクトップ操作時は `Esc` キーで安全にダイアログを閉じ、マウスホバーフィードバックを適用する。

###### 1.3 法定納付期限の土日祝「後ろ倒し（翌営業日）」自動補正 (`BusinessDayHelper.adjustForward`)
* 国税通則法・地方税法に準拠し、各税目の法定基準日が土曜日・日曜日および日本の祝日に該当する場合、**`BusinessDayHelper.adjustForward` により直後の営業日（平日）へ後ろ倒し補正**した日付を納付期限 (`dueDate`) として算出・表示する。

###### 1.4 共通基盤規則・循環参照防止アーキテクチャ・過年度ロックへの同調
* **循環参照（CircularDependencyError）防止アーキテクチャ**:
  * 会計モジュールの統合仕訳元帳（`fiscalYearLedgerEntriesProvider`）は `taxPaymentProvider` の納付・確定仕訳を参照するため、納税モジュールの仮試算エンジン（`TaxPaymentNotifier.syncYearSchedules`）が `fiscalYearFinancialStatementsProvider` を直接参照するとRiverpodの循環依存が発生する。
  * これを構造的に排除するため、会計モジュール側に納税仕訳を含まない純粋な税引前損益・仮受/仮払消費税プロバイダ（`preTaxFinancialStatementsProvider`）を独立定義し、一方向依存（DAG）で仮試算を行う。
* **初期表示・画面遷移時の自動スケジュール生成**:
  * `TaxPaymentNotifier.load()` 完了時および `TaxPaymentDetailPage.initState`（`addPostFrameCallback`）時に `syncYearSchedules(fiscalYear)` を自動実行し、対象年度の全税目スケジュールを自動生成する（未生成状態の場合は中央に `[ YYYY年度のスケジュールを自動生成 ]` ボタンも表示）。
* **3軸カラー統治 ＆ 5パターン動的テーマガバナンス**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) および `AppThemePalette.fromMode(settings.themeMode)` に完全準拠する。
* **等幅フォント (Monospace) ＆ 金額表記統制**: 納付期限日、システム仮算出額、確定・実納付額、乖離額、管理コード (`displayCode` / 例: `TAX-2026-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約 ＆ 過年度ロック (`closedFiscalYears`)**: 納税明細レコードは `id`（`RecordHelper.generateRecordId('tax')`）, `displayCode`（`RecordHelper.generateYearlyDisplayCode`）, `tenantId`, `userId`（UI完全非表示）, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。会計モジュールで年度末繰越確定済みの年度に属するレコードは `SohoLockBanner` を表示し、税額・納付ステータス・対象切替を完全ロックする。

---

###### 2. UIコンポーネント構成 (`features/tax_payment/`)
###### 2.1 スタート画面カード (`TaxPaymentHomeCard` / `CockpitModuleCard` 準拠)
* **外観・テーマ規則**: 共通 `CockpitModuleCard` を使用し、他モジュールカードと完全に同一の横幅・角丸14pt・枠線・アコーディオン展開・`[ 詳細画面へ ＞ ]`（`onDetailTap`）導線を統一する。アイコンは角丸8ptボックス（`AppColors.flightOrange.withValues(alpha: 0.16)` 背景）で描画する。
* **未完了タスク自動強調 (`hasPendingTask == true`)**: 通知設定日数以内に納付期限到来かつ有効（`isApplicable == true`）かつ未納付（`isPaid == false`）のレコードが存在する場合、枠線をフライトオレンジ（`0xFFF18F01, 1.5pt`）で強調し、起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `納税管理 // 次回納付期限`
* **メイン数値**: 次回納付予定額（確定税額入力済みの場合は `actualTaxAmount`、未確定時は参考値 `estimatedTaxAmount`、未納付スケジュールなし時は `'納付予定なし'` を等幅 Monospace 表示・`FittedBox` スケールダウン）。
* **アコーディオン部**: 警告バナー（対象時）、直近納付スケジュール行（`width >= 600pt` 時は2カラム配置：税目名称・対象期間・営業日カウントダウンバッジ `あとX営業日` / `本日納付期限`・法定期限日・確定税額または仮試算額）、右下 `[ 詳細画面へ ＞ ]` リンク。
* **常時アクションバー（下部固定）**: `[ 申告確定・納付登録 ]`（`showTaxPaymentEditSheet` 起動）＋ `[ 年間スケジュール ]`（`TaxPaymentDetailPage` 遷移）のデュアルアクションボタン。

###### 2.2 納税・申告スケジュール詳細画面 (`TaxPaymentDetailPage` - Pattern A 適用)
* **レスポンシブ骨格 (`SohoMasterDetailLayout`)**:
  * `width >= 760pt`: 左ペイン (`360pt`) ＋ 右ペイン (最大 `720pt`) の2ペインレイアウトで描画。
  * `width < 760pt`: 1カラムリストレイアウトで描画。
* **ヘッダー・期間選択**: `SohoGlassAppBar`（右上に `[ 最新試算額と再同期 ]` アイコンボタン配置）＋ 共通 `FiscalPeriodSelector`（`showMonthRangeBar: false` で事業年度単位切替・`width < 360pt` 時年度表示調整）＋ 過年度ロック時の `SohoLockBanner`。
* **年間サマリーチップ（3列等幅）**: 「年間見込/確定合計」「納付完了済」「未納付残高」をリアルタイム集計表示。
* **税目別スケジュールカード一覧 (`SohoAdaptiveRecordTile`)**:
  * コンテナ幅 `< 420pt` で3行表示、`>= 420pt` で2行表示へ自動変形。
  * ステータスバッジ `SohoStatusBadge`（`仮試算中` / `税額確定済` / `納付完了`）、管理コード（`displayCode`）、対象切替 `CupertinoSwitch`（OFF時は半透明グレーアウト表示）、法定期限日・実納付日・税額を表示し、タップで右ペイン表示または `TaxPaymentEditSheet` を起動する。

###### 2.3 申告確定・納付登録ボトムシート (`TaxPaymentEditSheet` - showSohoAdaptiveSheet 適用)
* **適応型モーダル構造 (`showSohoAdaptiveSheet`)**:
  * `width < 600pt`: 画面下端ボトムシート（高さ最大 90%）。
  * `width >= 600pt`: 画面中央すりガラスダイアログ (`maxWidth: 520pt`)。
* **入力・連携項目**: システム仮試算額（参考）、申告書/納付書 確定税額入力欄（`finalReturn` 時は中間納付済控除額を自動差し引きして期末差引納付税額をリアルタイム表示）、`申告書・納付書で税額確定済` スイッチ、`納付完了済（普通預金出金）` スイッチ（ON時に実納付日ピッカーを展開）、メモ欄（e-Tax受付番号・納付方法等）、`[ この内容で保存・会計連携 ]` ボタン。

###### 2.4 設定画面セクション (`TaxPaymentSettingsSection`)
* `SohoResponsiveContainer(maxWidth: 840pt)` ラッパー適用。
* 共通 `SettingsPage` の「グループB：機能モジュール管理」で納税管理を ON にした際にアコーディオン展開される専用設定セクション（`margin: EdgeInsets.zero` で横幅統一）。
* **1人法人モード時**: 「源泉所得税 納期の特例（年2回納付 7/10・翌1/20 vs 毎月翌月10日）」スイッチ、「法人住民税 均等割年額（初期値 ¥70,000）」選択。
* **個人事業主モード時**: 「青色申告特別控除額（65万円 / 55万円 / 10万円 / 0円）」選択。
* **共通設定**: 「消費税 簡易課税みなし仕入率（第1種 90% 〜 第6種 40% / 初期値 第5種 50%）」選択。

---

###### 3. 業務要件・2段階中間納税・800万円2段階税率仮算出・2段階仕訳合成ロジック
###### 3.1 中間納税の自動算出 ＆ 「該当なし」グレーアウト仕様
* **前年度期末確定額からの自動判定・計算**:
  * 前年度（`targetFiscalYear - 1`）の期末確定レコード（`finalReturn`）が存在する場合、法定基準に基づき中間納税の対象有無と予定税額を自動算出する。
    * **法人税・地方法人税**: 前年度確定法人税額が `200,000円` 超の場合、`TaxRoundingHelper.floorToUnit(前年度確定額 / 2, 100)` を自動セット。
    * **法人住民税・事業税**: 法人税の中間納付発生時、`TaxRoundingHelper.floorToUnit(前年度確定額 / 2, 100)` を自動セット。
    * **消費税・地方消費税**: 前年度確定消費税額が `480,000円` 超の場合、`TaxRoundingHelper.floorToUnit(前年度確定額 / 2, 100)` を自動セット。
    * **個人申告所得税（予定納税）**: 前年確定納税額が `150,000円` 以上の場合、第1期・第2期にそれぞれ `TaxRoundingHelper.floorToUnit(前年確定額 / 3, 100)` を自動セット。
* **「該当なし」選択とグレーアウト**:
  * 初年度や前年度税額が基準以下の場合、またはユーザーが中間納税カードの **「該当なし」スイッチ (`isApplicable = false`)** を選択した場合、当該中間納税カードは**グレーアウト（無効化・編集不可）**となり、リマインド通知および未納アラート対象から除外される。
* **期末納税への自動引き継ぎ**:
  * 中間納税で `isPaid == true`（納付完了）となった `actualTaxAmount` は、同年度・同税目の期末確定申告レコード（`finalReturn`）の `interimDeductedTax` へ自動的に合算反映され、`期末実納付税額 = 年税額総額 − 控除済み中間納付額` を自動算出する。

###### 3.2 800万円2段階税率 ＆ 標準税率プリセット（変更可能）によるシステム仮算出エンジン
会計モジュールの `preTaxFinancialStatementsProvider` から取得した当期累計課税所得見込（`taxableIncome = max(0, PL税引前利益)`）から納税資金引当用の参考値を試算する。基本税率は法定標準値をプリセットし、設定画面（`TaxPaymentSettingsSection`）から変更可能とする。
* **1人法人モード (`BusinessMode.corporate`)：年800万円境界の2段階税率ロジック**:
  1. **法人税・地方法人税 (`TaxCategory.corporateTax`)**:
     * **年800万円以下部分（軽減税率）**: `min(taxableIncome, 8,000,000) × (corporateTaxRateUnder8M / 100)`（初期値 `15.0%`）
     * **年800万円超部分（本則税率）**: `max(0, taxableIncome - 8,000,000) × (corporateTaxRateOver8M / 100)`（初期値 `23.2%`）
     * **地方法人税**: 上記算出法人税額 × `10.3%`
     * **仮算出額**: `TaxRoundingHelper.floorToUnit(法人税額 + 地方法人税額, 100)`
  2. **法人住民税・法人事業税 (`TaxCategory.corporateInhabitantTax`)**:
     * **法人住民税（法人税割）**: 算出法人税額 × `corporateInhabitantTaxRate`（初期値 `7.0%`）
     * **法人住民税（均等割）**: 赤字・黒字に関わらず `corporateEqualizationTax`（初期値 `70,000円`）を常に計上
     * **法人事業税 ＆ 特別法人事業税（所得割・段階税率）**:
       * 年400万円以下部分：`min(taxableIncome, 4,000,000) × 3.5%`
       * 年400万円超〜800万円以下部分：`min(max(0, taxableIncome - 4,000,000), 4,000,000) × 5.3%`
       * 年800万円超部分：`max(0, taxableIncome - 8,000,000) × 7.0%`
       * 特別法人事業税：上記事業税額 × `37.0%`
     * **仮算出額**: `TaxRoundingHelper.floorToUnit(法人税割 + 事業税 + 特別法人事業税, 100) + 均等割`
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  1. **申告所得税 (`TaxCategory.personalIncomeTax`)**:
     * 課税事業所得 ＝ `max(0, PL事業利益 - 青色申告特別控除[初期値 650,000円] - 基礎控除[480,000円])`
     * 超過累進税率（5%〜45%・速算控除適用）× `1.021`（復興特別所得税2.1%込）を `TaxRoundingHelper.floorToUnit(..., 100)` で試算。
  2. **個人事業税 (`TaxCategory.personalBusinessTax`)**:
     * `TaxRoundingHelper.floorToUnit(max(0, PL事業利益 - 事業主控除 2,900,000円) × 5.0%, 100)`（290万円以下は `0円`）。
* **消費税 ＆ 源泉所得税（共通）**:
  * **消費税 (`TaxCategory.consumptionTax`)**: 会計設定（`AccountingSettings.taxableType`）に連動し、免税（0円）／2割特例（仮受消費税 × 20%）／簡易課税（みなし仕入率初期値 `50.0%`・変更可）／本則課税（仮受消費税 − 仮払消費税）で試算。
  * **源泉所得税 (`TaxCategory.withholdingIncomeTax`)**: 会計の源泉預り金仕訳および `vault_year_end_tax` の年調還付・追加徴収額をリアルタイム自動集計。

###### 3.3 申告書確定額の登録による通帳完全一致 ＆ 2段階複式簿記仕訳合成
* **申告書確定額の登録 (`actualTaxAmount`)**:
  * システム仮算出額はあくまで資金確保のための参考値とし、最終的には確定申告書・納税通知書で確定した税額を `actualTaxAmount` として登録することで通帳引き落とし額と1円単位で完全一致させる（乖離額は `varianceAmount` として画面表示）。
* **複式簿記仕訳合成 (`LedgerSynthesisService` 連携)**:
  1. **法人税・地方法人税・法人住民税・法人事業税（1人法人・2段階仕訳）**:
     * **① 中間納付完了時（`paymentType == interim` かつ `isApplicable == true` かつ `isPaid == true`、`paidDate` 基準）**: `借方：仮払法人税等 ／ 貸方：普通預金`
     * **② 決算確定時（`isTaxConfirmed == true`、決算期末日 `fiscalClosingDate` 基準）**: 年税額総額から同年度の中間納付額を差し引いた残額を未払計上。`借方：法人税、住民税及び事業税 ／ 貸方：仮払法人税等 ・ 未払法人税等`
     * **③ 期末確定申告・翌期納付完了時（`paymentType == finalReturn` かつ `isPaid == true`、`paidDate` 基準）**: `借方：未払法人税等 ／ 貸方：普通預金`
  2. **その他の税目の納付完了時（`isPaid == true`、`paidDate` 基準）**:
     * **源泉所得税の納付**: `借方：預り金 ／ 貸方：普通預金`
     * **消費税の納付**: 中間納付は `仮払消費税`、確定納付は決算時 `未払消費税等` 消込（または税込経理時 `租税公課`）で自動合成。
     * **個人事業主の所得税・個人住民税の納付**: `借方：事業主貸 ／ 貸方：普通預金`（個人事業税のみ `借方：租税公課 ／ 貸方：普通預金`）。
* **過年度ロック (`closedFiscalYears`) 連動**: 仕訳発生日（決算日または `paidDate`）が繰越確定済みの年度に属する場合は、金額修正・納付取り消しを完全ブロックする。

---

###### 4. 設定画面一元管理型 OS ローカル通知連携 (`NotificationRuleConfig`)
* **納税リマインド通知 (Notification ID: `5001`〜`5023`)**:
  * 初期設定: 納付期限（後ろ倒し補正後）の **`10` 営業日前（`BusinessDayHelper` 基準）** から納付期限当日まで毎日朝 `08:00` に発火（設定画面から営業日数・時刻・ON/OFFを自由に変更可能。デスクトップ環境等ローカル通知未初期化時は例外を吸収して処理を継続）。
  * 対象税目が `isApplicable == false`（該当なし）または `isPaid == true`（納付完了）の場合は通知を自動キャンセル・抑止する。

---

###### 5. 明細データモデル設計 (`tax_payment_model.dart` / `vault_tax_payment`)
```dart
/// 🏛️ 税目区分 Enum
enum TaxCategory {
  corporateTax('corporateTax', '法人税・地方法人税'),
  consumptionTax('consumptionTax', '消費税および地方消費税'),
  corporateInhabitantTax('corporateInhabitantTax', '法人住民税・事業税'),
  withholdingIncomeTax('withholdingIncomeTax', '源泉所得税 (納期特例含む)'),
  personalIncomeTax('personalIncomeTax', '申告所得税'),
  personalInhabitantTax('personalInhabitantTax', '個人住民税'),
  personalBusinessTax('personalBusinessTax', '個人事業税');

  const TaxCategory(this.code, this.label);
  final String code;
  final String label;
}

/// 🏛️ 納付区分 Enum (第1段階: 中間・予定 vs 第2段階: 期末・確定 vs 定期)
enum TaxPaymentType {
  interim('interim', '中間納付・予定納税'),
  finalReturn('finalReturn', '期末確定申告・本納付'),
  periodic('periodic', '定期納付（源泉税・住民税等）');

  const TaxPaymentType(this.code, this.label);
  final String code;
  final String label;
}

/// 🏛️ 納税設定モデル (TaxPaymentSettings - 800万円2段階税率・標準税率プリセット変更対応)
class TaxPaymentSettings {
  final String autoPrefix;
  final bool isSpecialWithholdingProvision; // 源泉所得税 納期特例 (7/10・翌1/20)
  final bool autoReflectToAccounting;
  final int reminderBusinessDaysBefore;
  // 1人法人 2段階税率・標準プリセット（初期値・変更可能）
  final double corporateTaxRateUnder8M;     // 法人税 年800万円以下 軽減税率 (初期値: 15.0%)
  final double corporateTaxRateOver8M;      // 法人税 年800万円超 本則税率 (初期値: 23.2%)
  final double corporateInhabitantTaxRate;  // 法人住民税 法人税割標準率 (初期値: 7.0%)
  final double corporateEqualizationTax;    // 法人住民税 均等割年額 (初期値: 70,000円)
  // 個人事業主・消費税プリセット（初期値・変更可能）
  final double personalBlueReturnDeduction; // 個人青色申告特別控除 (初期値: 650,000円)
  final double simplifiedConsumptionRatio;  // 簡易課税 みなし仕入率 (初期値: 50.0%)
}

/// 🏛️ 納税明細モデル (TaxPaymentRecord - BaseRecord V3 準拠)
class TaxPaymentRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID (RecordHelper.generateRecordId('tax'))
  @override
  final String displayCode;         // 管理コード (例: TAX-2026-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象ユーザーID (UI完全非表示)
  @override
  final ApprovalStatus status;      // 承認ステータス
  @override
  final String createdBy;           // 作成者ID
  @override
  final String updatedBy;           // 最終更新者ID
  @override
  final DateTime createdAt;         // 作成日時
  @override
  final DateTime updatedAt;         // 最終更新日時
  @override
  final int version;                // バージョン番号
  @override
  final bool isDeleted;             // 論理削除フラグ

  final int targetFiscalYear;       // 対象会計年度 (例: 2026)
  final TaxCategory taxCategory;    // 税目区分
  final TaxPaymentType paymentType; // 納付区分 (interim / finalReturn / periodic)
  final bool isApplicable;          // 対象有無 (false時は「該当なし」グレーアウト表示)
  final String targetPeriod;        // 対象期間ラベル (例: "2026年度 中間納付" / "2026年度 期末確定")
  final DateTime dueDate;           // 法定納付期限日 (土日祝後ろ倒し補正済)
  final DateTime? fiscalClosingDate;// 決算期末日 (決算未払計上仕訳の発生日基準)

  // 税額・中間控除・確定額
  final double estimatedTaxAmount;  // システム仮算出税額 (前年確定額または800万2段階税率試算値)
  final double annualConfirmedTax;  // 申告書確定 年税額総額
  final double interimDeductedTax;  // 控除済み中間納付額
  final double actualTaxAmount;     // 確定・実納付税額 (通帳一致用)
  final bool isTaxConfirmed;        // 申告書確定フラグ (true時に決算未払計上仕訳を合成)

  // 納付実行ステータス
  final bool isPaid;                // 納付完了フラグ (true時に預金出金仕訳を合成)
  final DateTime? paidDate;         // 実際納付日
  final String? memo;               // メモ

  /// 乖離額 (参考値 vs 確定・実納付額)
  double get varianceAmount => actualTaxAmount - estimatedTaxAmount;

  /// 有効な納付見込額（確定済なら actualTaxAmount、未確定なら estimatedTaxAmount）
  double get effectiveAmount =>
      (isTaxConfirmed || isPaid || actualTaxAmount > 0)
          ? actualTaxAmount
          : estimatedTaxAmount;
}
```

---

###### 6. UIコンポーネント構成・レスポンシブレイアウト (`features/tax_payment/`)
* **6.1 納税ホームカード (`TaxPaymentHomeCard`)**:
  * 次回納付予定額（Monospace / `FittedBox`）、直近納付スケジュール行（`width >= 600pt` 時は2カラム配置）、`[ 申告確定・納付登録 ]` ＋ `[ 年間スケジュール ]` デュアルアクションバー。
* **6.2 納税・申告スケジュール詳細画面 (`TaxPaymentDetailPage` - Pattern A 適用)**:
  * `SohoMasterDetailLayout` 骨格適用。`width >= 760pt` で「左ペイン (`360pt` 固定一覧・サマリーチップ) ＋ 右ペイン (最大 `720pt` 詳細・計算内訳・インライン編集)」の2ペイン構成へ自動拡張。
  * `SohoGlassAppBar` ＋ `FiscalPeriodSelector`（`width < 360pt` 時年度表記調整）＋ `SohoLockBanner`。
  * `SohoAdaptiveRecordTile` タイル適用（コンテナ幅 `< 420pt` で3行表示、`>= 420pt` で2行表示）。`SohoStatusBadge` 統一規格（高さ `22pt`、最小幅 `68pt`）、対象切替スイッチ。
* **6.3 申告確定・納付登録ボトムシート (`TaxPaymentEditSheet` - showSohoAdaptiveSheet 適用)**:
  * `showSohoAdaptiveSheet` 呼び出し。`width < 600pt` では下端ボトムシート、`width >= 600pt` では中央ダイアログ (`maxWidth: 520pt`) として描画。
  * 確定税額入力（中間納付受入自動差し引き）、確定・納付完了トグル、出金日ピッカー、保存・会計連携ボタン。
* **6.4 設定画面セクション (`TaxPaymentSettingsSection`)**:
  * `SohoResponsiveContainer(maxWidth: 840pt)` ラッパー適用。納期特例・均等割・青色申告控除・簡易課税みなし仕入率設定。
