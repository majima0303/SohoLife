# SOHO LIFE 仕様書 01：共通基盤確定仕様書 (spec_core-v5.md)

カレンダー基準での連続運用、マルチプラットフォーム（iOS/Android/Windows/macOS）およびマルチフォームファクタ（スマホ縦横・折り畳み端末開閉・タブレット・PC大画面）完全対応、将来のクラウド移行・マルチテナント拡張を見据えたSOHO LIFEの共通基盤・統一リファレンス仕様書。

---

## 1. 3軸カラー統治 ＆ 5パターンUIテーマガバナンス

アプリ全体のデザインシステムは、航空機コックピットをイメージしたカラーパレットとApple HIG（Human Interface Guidelines）の融合により構成される。

### 1.1 3軸主要カラー統治 (Primary Governance)
* **ディープフライトネイビー (`0xFF102A43`)**: 主軸背景・基調色。プロフェッショナルな信頼感と安定性を提供。
* **フライトオレンジ (`0xFFF18F01`)**: 強調・未完了タスク警告・プライマリアクション・アクティブ要素。
* **成功グリーン (`0xFF2E7D32`)**: 正常・確定・保存完了・安全ステータス表示。

### 1.2 5パターン UI テーマ (AppThemeMode)
ユーザーは設定画面より以下の5種類のカラーテーマを選択可能。
1. **OSデフォルト (`system`)**: OSのシステムライト/ダークモード設定に完全自動追従（`MediaQuery.platformBrightnessOf(context)` 監視により回転・折り畳み開閉時も即時再描画）。
2. **ディープネイビー (`navy`)**: 標準のダークテーマ。深みのあるネイビー基調。
3. **OLEDブラック (`oled`)**: 完全漆黒背景 (`0xFF000000`)。省電力および高コントラスト環境に最適。
4. **スレートグレー (`slate`)**: シックで落ち着いたダークグレー基調 (`0xFF1E293B`)。
5. **クリーンライト (`light`)**: 高コントラスト・高視認性のライトモード (`0xFFF8FAFC`)。

### 1.3 動的テーマパレット (`AppThemePalette`)
すべての画面・UIコンポーネントは、ハードコードされた色指定を廃し、`AppThemePalette.fromMode(themeMode)` または `AppThemePalette.of(context, themeMode)` から動的に取得されるカラー（`background`, `card`, `border`, `textPrimary`, `textSecondary`）を使用して描画を行わなければならない。

### 1.4 iOS風 UI ＆ すりガラス構造 ＆ レスポンシブ適応 (Apple HIG / spec_responsive-v1.md 準拠)
* **Inset Grouped スタイル**: カード類は角丸 14pt / 16pt の浮遊カードデザインを採用し、背景色との境界を Border (1.0pt) で明瞭に分離。
* **すりガラス効果 (`BackdropFilter`)**: AppBar、モーダルボトムシート、ダイアログ背景等に Blur (`sigmaX: 10〜16, sigmaY: 10〜16`) を適用。
* **Monospace タイポグラフィ ＆ 桁あふれ防止**: 日付、数値、金額、労働時間、コード表示には等幅フォント（Monospace）を適用し、メイン数値には `FittedBox(fit: BoxFit.scaleDown)` を適用して縦ラインの整列と視認性を保証。
* **OS文字サイズ追従（クランプガード）**: `MaterialApp` の `builder` にて `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` を適用し、アクセシビリティ拡大率に追従しつつUI破綻を防止。
* **マルチフォームファクタ適応（`spec_responsive-v1.md`）**: `compact`（`< 600pt`）・`medium`（`600〜899pt`）・`expanded`（`>= 900pt`）の3段階ブレイクポイントに基づき、大画面での Master-Detail 2ペイン分割（`width >= 760pt`）、1明細の「3行 ⇔ 2行」自動変形（`maxWidth < 420pt`）、モーダルの中央ダイアログ化、およびデスクトップ操作（`Esc` キー閉じ・マウスホバー）を統一制御する。

---

## 2. BaseRecord V3 メタデータ設計規約 ＆ ユーザー識別表示統制

将来のデータベース（RDB/NoSQL/Cloud）移行およびマルチユーザー同期に備え、全モジュールのビジネスエンティティは以下の統一メタデータ項目を保持・更新しなければならない。

### 2.1 メタデータ項目構造

| 項目名        | 型               | 説明・制約                                                                                     |
| :------------ | :--------------- | :--------------------------------------------------------------------------------------------- |
| `id`          | `String`         | 全システム内で一意なUUID/自動採番シリアルID (`RecordHelper.generateRecordId`)                  |
| `displayCode` | `String`         | ユーザー可読な管理コード（例: `ATT-20261201`, `EXP-20261201-01`, `INV-20261201-01`）           |
| `tenantId`    | `String`         | 組織・テナント識別ID（標準: `'default-tenant'`）                                               |
| `userId`      | `String`         | レコード所有ユーザーID（内部識別用・UI完全非表示）                                             |
| `status`      | `ApprovalStatus` | ワークフロー承認ステータス（標準: `ApprovalStatus.approved` / 仮登録: `ApprovalStatus.draft`） |
| `createdBy`   | `String`         | 作成者ユーザーID（内部識別用）                                                                 |
| `updatedBy`   | `String`         | 最終更新者ID（内部識別用）                                                                     |
| `createdAt`   | `DateTime`       | レコードの新規作成日時                                                                         |
| `updatedAt`   | `DateTime`       | レコードの最終更新日時（更新のたびに自動更新）                                                 |
| `version`     | `int`            | リビジョン番号（楽観的ロック・同期衝突防止用、初期値: 1）                                      |
| `isDeleted`   | `bool`           | 論理削除フラグ（初期値: `false`）。物理削除せずゴミ箱保管                                      |

### 2.2 ユーザー識別子の表示統制（UID完全非表示・氏名表示統一）
* **画面・帳票上のUID非表示原則**: すべての画面UI（ヘッダー、メンバー切替ピル、監査履歴、承認者欄、設定画面）および出力帳票PDFにおいて、認証基盤の内部識別子（`userId`, `operatorUserId`, `approvedByUserId`, `createdBy`, `updatedBy` 等のUID文字列）を**ユーザーへ直接表示してはならない**。
* **表示名（氏名）への統一変換**: 人間が閲覧する箇所では、必ずユーザーマスタ（`TenantMember` / `AppSettings`）に紐づく**表示名・受給者氏名（`displayName` / `employeeName`）**へ解決・変換して描画する。

### 2.3 論理削除 (Soft Delete) ＆ 削除確認アラート運用規約
* **削除ボタン押下時の確認アラート必須化（全モジュール共通原則）**:
  * 全モジュールのUIにおいて、削除ボタン（ゴミ箱アイコン・削除アクション）が押下された際は、**いかなる場合も即座に削除を実行せず、必ずすりガラス背景（`BackdropFilter`）の確認アラートダイアログ（`SohoConfirmDeleteDialog`）を表示**してユーザーの明示的な承認（`[ 削除する ]` / `[ キャンセル ]`）を得なければならない。
  * ダイアログ内には対象レコードの識別情報（管理コード `displayCode` や件名）および削除後の挙動（ゴミ箱へ移動し設定画面から復元可能な旨、またはマスタ削除時は過去明細が保護される旨）を明記し、削除実行ボタンはフライトオレンジ（`0xFFF18F01`）または警告レッドで強調する。
* **論理削除のデータ処理**:
  * 確認ダイアログで削除が承認された場合、ストレージからの物理削除を行わず `isDeleted = true` および `updatedAt` の更新を行う。
  * 通常の検索・集計クエリおよびUI一覧表示では、`isDeleted == false` のレコードのみを抽出・カウント対象とする。
  * 設定画面のデータ管理セクション（`DataManagementSection`）にて、論理削除された全データを一括復元または完全に物理消去 (`purgeTrash`) する機能を提供する。

---
## 3. 3層ストレージ構造 ＆ 9領域 Vault 仕様
ローカルファーストの強固な永続化を実現するため、データストレージは3つの概念階層および9つの独立Vault領域へ分割管理される。

### 3.1 3層ストレージ階層構造 ＆ 帳票発行者情報・決算月の一元管理
1. **組織 / テナント階層**: `tenantId`（標準: `'default-tenant'`）。アプリ全体および全帳票（見積書・適格請求書・源泉徴収票・源泉徴収簿・決算書類等）の**単一の真実（Single Source of Truth）**として、事業者名/屋号（`companyName`）、運営形態（`businessMode`）、**事業年度決算月（`fiscalEndMonth` / `effectiveFiscalEndMonth`：法人1〜12月選択・個人事業主12月固定）**、郵便番号（`postalCode`）、所在地（`address`）、電話番号（`phoneNumber`）、適格請求書発行事業者登録番号（`invoiceNumber`: `T+13桁`）、振込先口座情報（`bankAccountInfo`）、および印影画像参照ID（`companySealId`）を `AppSettings`（`vault_settings`）に一元保持する。各業務モジュールは独自に重複設定を持たず、共通設定から参照・スナップショット生成を行う。
2. **ユーザー / 権限階層**: `userId`（標準: `'owner'`）、`userRole`（`admin` 管理者 / `accountant` 経理 / `member` メンバー）、表示名・受給者氏名（`displayName` / `employeeName`）、税法上の扶養親族等の数（`dependentsCount`）。
3. **端末ローカル階層**: 各端末内のローカルストレージ（Hive / `SharedPreferences`）上に独立Vaultとして保存。

### 3.2 9領域 Vault パーティショニング ＆ 分離バイナリストレージ (`ReceiptStorageRepository`)
データモデルの肥大化を防ぎ、モジュールごとの独立性と高速アクセスを保証するため、以下の9つのVault識別キーで完全分離保持する。

1. `vault_settings`: アプリ全体共通設定・帳票発行者情報・決算月・自社印影参照ID（`AppSettings`）・メンバーマスタ・有効化モジュール一覧・機能別通知ルール設定（`NotificationRuleConfig`）
2. `vault_attendance`: 勤怠明細・シフト予定・打刻拠点・GPS位置スナップショット・案件プリセット
3. `vault_expenses`: 経費明細（OCR仮登録・重複警告除外フラグ含む）・領収書画像参照・監査履歴
4. `vault_fixed_costs`: 定額固定費マスタ・自動起票設定
5. `vault_sales`: 売上明細・取引先スナップショット・入金履歴・監査履歴（`auditLogs`）
6. `vault_payroll`: 給与明細・役員報酬・ユーザー別控除・住民税12ヶ月マスタ
7. `vault_accounting`: 年間仕訳元帳設定・主要BS期首残高・特例ダイレクト仕訳・繰越ロック年度リスト・監査ログ
8. `vault_year_end_tax`: 年末調整データ・控除入力・税制ルールバージョン
9. `vault_tax_payment`: 確定申告・納税スケジュール・納付履歴

* **バイナリ分離ストレージ (`ReceiptStorageRepository` / `core/vault/receipt_storage_repository.dart`)**:
  * 経費領収書画像（連続撮影レシート含む）、自社印影透過PNG画像（`companySealId`）、および帳票出力用のアセット日本語フォント（`assets/fonts/NotoSansJP-Regular.ttf` / `Bold.ttf`）はVaultのJSON本体を肥大化させないよう、テナント単位の分離ファイルシステム（`soho_vault_binaries/<tenantId>/<blobId>`、Web/メモリ環境フォールバック対応）で管理する。
  * 統合バックアップ実行時は `ReceiptStorageRepository` 内の実体バイナリを自動的にBase64テキスト変換して同梱し、リストア時に復元・再紐づけする。

---

## 4. 統合 JSON バックアップ ＆ リストア（先祖返り防止ロジック）

### 4.1 Single Source of Truth エクスポート
* 全9Vault領域および分離バイナリ（領収書画像・印影画像）を単一の構造化JSONマップ（`Map<String, dynamic>`）として一括エクスポートし、ファイル保存または共有可能。
* エクスポートデータにはエクスポート実行日時（`exportedAt`）およびスキーマバージョン（`schemaVersion: "5.0"`）が刻印される。

### 4.2 リストア時の先祖返り (Degradation) 防止ガード
* リストア実行時、バックアップデータ内の `lastUpdatedAt` と端末内の現行 `lastUpdatedAt` を事前に比較検証する。
* バックアップデータのタイムスタンプが古い場合、誤適用によるデータの先祖返りを検知し、ユーザーへ警告確認ダイアログ（「古いバックアップを適用しようとしています。現行データは上書きされます。」）を表示して誤操作を防ぐ。

---

## 5. 全モジュール共通コアユーティリティ ＆ 共通UI部品 (`core/utils/`, `core/widgets/`)

重複実装による計算差異・UI不統一を防ぐため、全モジュールは以下の共通部品を必ず利用する。

### 5.1 コアユーティリティ (`core/utils/`)
* **`BusinessDayHelper` (`business_day_helper.dart`)**:
  * `isBusinessDay(DateTime)`: 土日および `holiday_jp` による日本の祝日判定。
  * `adjustForward(DateTime)`: 土日祝に該当する場合、翌営業日へ**後ろ倒し補正**（売上入金予定日・固定費引落日・納税期限）。
  * `adjustBackward(DateTime)`: 土日祝に該当する場合、直前営業日へ**前倒し補正**（給与支払基準日）。
  * `subtractBusinessDays(DateTime, int)`: N営業日前の逆算（立替経費7営業日前通知・年調5営業日前締切）。
  * `lastBusinessDayOfMonth(int year, int month)`: 月末最終営業日の算出。
  * `isClosedFiscalYear(...)`: 会計確定年度（`closedFiscalYears`）による過年度ロック判定。
* **`TaxRoundingHelper` (`tax_rounding_helper.dart`)**:
  * `floorToUnit(double amount, int unit)`: 税法基準の切り捨て処理（1円 / 100円 / 1,000円未満切捨）。
  * `calcConsumptionTax({amount, rate, isTaxIncluded})`: 外税・内税からの消費税額算出（1円未満切捨）。
* **`RecordHelper` (`record_helper.dart`)**:
  * `generateRecordId(modulePrefix)`: 衝突防止の一意内部主キー（`id`）生成。
  * `generateDailyDisplayCode` / `generateMonthlyDisplayCode` / `generateYearlyDisplayCode` / `generateMasterDisplayCode` / `getNextSequenceNumber`: BaseRecord V3 準拠の連番管理コード採番。
* **`ResponsiveHelper` (`responsive_helper.dart` / `spec_responsive-v1.md` 準拠)**:
  * `SohoBreakpoint`（`compact` `< 600pt` / `medium` `600〜899pt` / `expanded` `>= 900pt`）判定および画面幅に応じた適応レイアウト制御。

### 5.2 共通UIコンポーネント ＆ レスポンシブ・帳票プレビュー基盤 (`core/widgets/`)
* **`SohoDocumentPreviewPage` (`soho_document_preview_page.dart`)**:
  * 販売管理（見積書・適格請求書・監査履歴過去版再現）、給与（給与明細）、年末調整（源泉徴収票・源泉徴収簿）、会計（PL・BS・仕訳元帳）の全帳票PDFで統一使用する共通プレビュー・印刷・PDF保存・共有画面。
* **`FiscalPeriodSelector` (`fiscal_period_selector.dart`)**:
  * 事業年度セレクター（`effectiveFiscalEndMonth` 連動）＋12ヶ月均等フィット期間指定バー（単月・連続範囲・全月リセット対応／販売・会計共通）。
* **`SohoSingleMonthBar` (`soho_common_widgets.dart`)**:
  * 事業年度セレクター＋12ヶ月均等フィット単月切替バー（`Row` + `Expanded` により画面幅変更時も12ヶ月すべてが画面内に収まって連動伸縮。狭幅 `width < 360pt` 時は月数字のみ短縮表示）。
* **`SohoResponsiveContainer` / `SohoMasterDetailLayout` / `showSohoAdaptiveSheet` / `SohoAdaptiveRecordTile` / `SohoStatusBadge` (`soho_responsive_widgets.dart` / `spec_responsive-v1.md` 準拠)**:
  * 大画面での Master-Detail 2ペイン分割（`width >= 760pt`）、最大幅制限中央コンテナ（`maxWidth: 840pt`〜`1080pt`）、モーダル適応変形（ボトムシート ⇔ 中央ダイアログ）、1明細の「3行 ⇔ 2行」自動変形タイル（`maxWidth < 420pt` 閾値）、および統一寸法ステータスバッジ（高さ `22pt`・最小横幅 `68pt`）。
* **`SohoConfirmDeleteDialog` / `SohoGlassBottomSheet` / `SohoGroupedCard` / `SohoSectionHeader` / `SohoKeyValueRow` / `SohoLockBanner` (`soho_common_widgets.dart`)**:
  * iOS HIG 準拠のすりガラス削除確認ダイアログ、すりガラスモーダル、Inset Grouped カード、等幅金額行、ロック警告バナー。

---
## 6. プラグイン DI アーキテクチャ (`SohoModule`) ＆ 機能間連携マトリクス
アプリの機能をモジュール単位で自由に着脱可能なプラグインアーキテクチャを採用する。

### 6.1 モジュール独立性 ＆ 運営形態連動制御
* 各機能モジュール（勤怠、経費、売上、給与、会計、年末調整、納税）は `SohoModule` インターフェースを実装した独立プラグインとして定義される。
* 初期状態ではすべての機能モジュールスイッチは **OFF**（非活性）。
* 設定画面（`SettingsPage`）の「グループB：機能モジュール管理」にてスイッチを ON にした機能のみが、スタート画面（`HomePage`）および設定画面へ動的に組み込まれる。
* **運営形態モード連動フィルタ**: 個人事業主モード（`BusinessMode.soleProprietor`）選択時は、トグル設定に関わらず**給与モジュールおよび年末調整モジュールをスタート画面・設定画面から自動的に完全非表示**とする（1人法人モードへ切り替えると即座に再表示される）。

### 6.2 DI レジストリ (`moduleRegistryProvider`)
* `ModuleRegistry` プロバイダを通じて、有効化されたモジュールのUIカード（`buildCockpitCard`）および設定セクション（`buildSettingsSection`）が自動レンダリングされる。

### 6.3 共通基盤設定画面 (`SettingsPage`) のプラグイン的セクション分割
設定画面の肥大化を防ぎ保守性を高めるため、グループA（事業者・共通基盤設定）の各設定ブロックを `features/settings/sections/` 配下の独立ウィジェットへ分割配置し、`SettingsPage` はアコーディオンメニューの統括と描画のみを担う。大画面時は `SohoResponsiveContainer`（`maxWidth: 840pt`）で中央配置し、横間延びを防止する。
1. `GeneralTenantSection` (`sections/general_tenant_section.dart`): 基本情報（事業者/法人名、運営形態切替、事業年度決算月［法人1〜12月選択・個人12月固定］）、テーマカラー（5パターン）、通貨記号、メンバー表示名・権限管理（※通帳ビュー `AnnualLedgerSheet` への遷移導線は会計・決算機能側へ移管）。
2. `IssuerSealSection` (`sections/issuer_seal_section.dart`): 帳票発行者情報（インボイス登録番号 `T+13桁`、郵便番号、所在地、電話番号、振込先口座情報）および自社印影透過PNG登録・プレビュー・削除（`ReceiptStorageRepository` 連携）。
3. `NotificationSettingsSection` (`sections/notification_settings_section.dart`): 機能別OSリマインド通知ルール（`NotificationRuleConfig`）の一元管理。
4. `DataManagementSection` (`sections/data_management_section.dart`): JSONバックアップ出力・復元、論理削除ゴミ箱管理、データ初期化。

### 6.4 全7モジュール機能間連携マトリクス（Single Source of Truth）

| 連携元モジュール | 連携先モジュール     | 連携データ・自動処理ロジック                                                                                                                                                 |
| :--------------- | :------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **📌 勤怠**       | **💰 販売・売上**     | 課金案件（`isBillable == true`）の月間実績工数を提供。時間単価契約時の売上額算出 ＆ 採算分析リンク（`taskPresetId`）。                                                       |
| **📌 勤怠**       | **📒 会計・決算**     | 月間総労働時間を労務原価・稼働率として年間元帳へ参考投影。                                                                                                                   |
| **📸 経費**       | **👔 給与**           | 未精算の個人立替経費（`status == approved && isReimbursable && !isSettled`）を給与確定時に参照。給与ID刻印 ＆ 自動一括消込（OCR仮登録 `draft` は除外）。                     |
| **📸 経費**       | **📒 会計・決算**     | 会社払い確定・立替精算済（`settled`）明細を費用仕訳として動的合成（OCR仮登録 `draft` は除外）。未精算の個人立替経費はBS「役員借入金」へ自動マッピング。                      |
| **👔 給与**       | **📸 経費**           | 給与確定（支払完了）時に対象立替経費の精算ステータスを `settled` へ自動更新。                                                                                                |
| **👔 給与**       | **📒 会計・決算**     | 役員報酬・給与（費用）、預り金/法定福利費（負債）、銀行出金を年間元帳へ自動仕訳。                                                                                            |
| **👔 給与**       | **📑 年調 / 🏛️ 納税**  | 1〜12月年間支給額・社会保険料・源泉徴収税額を年末調整へ供給し、源泉所得税額を納税スケジュールへ反映。                                                                        |
| **💰 販売・売上** | **📒 会計・決算**     | 請求済（`billed`）で発生主義仕訳（売掛金/売上高）、着金履歴（`paymentHistory`）ごとに現金主義仕訳（普通預金・手数料・源泉税/売掛金）、取消赤伝・貸倒仕訳をリアルタイム合成。 |
| **📑 年末調整**   | **👔 給与 / 🏛️ 納税**  | 承認完了（`completed`）した年調過不足額（還付金・追加徴収額）を12月給与明細および翌年1月20日納期の源泉所得税（納期特例）へ自動還流。                                         |
| **🏛️ 納税**       | **📒 会計・決算**     | 申告書確定時の未払計上仕訳および納付完了（`isPaid == true`）時の預金出金仕訳をリアルタイム合成。                                                                             |
| **📒 会計・決算** | **全業務モジュール** | `closedFiscalYears`（年度末繰越確定済み年度）を共有し、過年度日付の新規起票・編集・取消・削除を全モジュール横断でロック保護。                                                |

---
## 7. OSローカル通知サービス基盤 (`NotificationService`) ＆ 画面通知連携

サーバーレス・オフラインで動作するOS標準のローカル通知サービス。全モジュールの通知は、アプリを閉じている間に期限を知らせる **「OS通知（`NotificationService`）」** と、アプリ起動時に未完了タスクを最上部へ自動ピン留め＆フライトオレンジ (`0xFFF18F01`) 枠線で強調する **「画面通知（`hasPendingTask` コックピット連動）」** の2段構えで構成される。

### 7.1 機能別カスタマイズ通知ルール（設定画面一元管理）
ユーザーは設定画面の「🔔 通知・リマインド設定」セクション（`NotificationSettingsSection`）から、機能ごとに以下の項目を自由に変更できる。
1. **通知の有無 (`isEnabled`: ON / OFF)**: 機能単位での通知有効・無効切替（OFF に切り替えた瞬間、該当セグメントの予約済み通知を即時キャンセル）。
2. **開始タイミング (`businessDaysBefore`: 整数入力)**: トリガとなる基準日付から**何営業日前（`holiday_jp` 除く）**に通知を開始するかを数値入力（例: `7` 営業日前、`3` 営業日前、`0` ＝基準日当日のみ）。
3. **毎日通知 ＆ 対象イベント限定発火**: 算出された「開始日（基準日の `N` 営業日前）」から「基準日付（当日）」まで**毎日指定時刻（初期値 `08:00`）に通知**を行う。ただし、**未完了の対象イベントが存在する場合に限定して発火**し、該当タスクが0件または完了ステータスへ遷移した時点で翌日以降の予約通知を即座に自動キャンセルする。

### 7.2 機能別「OS通知 ＆ 画面通知」統合一覧表

| 機能モジュール                   |           通知ID           | 通知対象イベント（限定条件）                                                         |            通知の種別            | 通知有無<br>(初期値) | トリガとなる基準日付<br>（データモデル上のフィールド）                                | 開始タイミング初期値<br>（設定画面で「○営業日前」入力） | 発火ルール ＆ 自動停止条件                                                                                         |
| :------------------------------- | :------------------------: | :----------------------------------------------------------------------------------- | :------------------------------: | :------------------: | :------------------------------------------------------------------------------------ | :-----------------------------------------------------: | :----------------------------------------------------------------------------------------------------------------- |
| **⏱️ 勤怠**                       |         **`1001`**         | 月次勤怠が未確定（未締め）の月、または12時間超過の未退勤打刻がある場合               | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **月末最終営業日**<br>（対象年月の最終平日）                                          |                    **`3` 営業日前**                     | 開始日〜基準日まで毎日通知。<br>月次締め確定または退勤完了時に自動停止。                                           |
| **📄 販売・売上**                 | **`200000`〜<br>`299999`** | ステータスが `billed`（請求済・一部入金含む）で未回収残高がある場合                  | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **入金予定日 (`expectedPayDate`)**<br>（※土日祝後ろ倒し補正後）                       |                    **`3` 営業日前**                     | 開始日〜入金予定日まで毎日通知。<br>入金完了 (`received`) または取消確定 (`cancelled`) で自動停止。                |
| **💸 経費・固定費**               |  **`3001`** / **`3002`**   | 未精算の個人立替経費が存在する場合 / 個別精算支払日到来時                            | **OS通知**<br>＋<br>**画面通知** |        **ON**        | 給与支払基準日（7営業日前） / `settlementDate` 当日                                   |                 **`7` 営業日前** / 当日                 | 未精算経費が0件または精算済（`settled`）へ遷移した時点で自動停止。                                                 |
| **👔 給与**                       |         **`3001`**         | 未精算の個人立替経費が1件以上存在し、対象月の給与が未予約・未支払（`planned`）の場合 | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **給与支払予定日 (`scheduledPayDate`)**<br>（※土日祝前倒し補正後）                    |                    **`7` 営業日前**                     | 開始日〜支払予定日まで毎日通知。<br>未精算経費が0件になるか、給与が `reserved` / `paid` に遷移した時点で自動停止。 |
| **📒 会計・決算**                 |         *（なし）*         | 期首残高未設定 ／ 実口座残高との差額発生時                                           |         **画面通知のみ**         |     **常時連動**     | `openingBalancesByYear` 未設定 ／ 残高不一致                                          |                            —                            | OS通知なし。アプリ起動時にカード最上部ピン留め＆警告バッジ表示。                                                   |
| **📑 年末調整**<br>（本人向け）   |         **`4001`**         | 該当年のステータスが `completed`（承認完了）以外の場合                               | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **12月給与還流の最終締切日 (`decemberCutoffDate`)**<br>（※12月給与支払日の5営業日前） |                    **`7` 営業日前**                     | 開始日〜締切日まで毎日通知。<br>ステータスが `completed` になった時点で自動停止。                                  |
| **📑 年末調整**<br>（担当者向け） |         **`4002`**         | 従業員が入力完了・提出（`pendingApproval`）を実行したイベント                        | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **提出実行日時**<br>（イベント即時発火）                                              |                    **即時（`0`日）**                    | 提出時に即時発火。<br>担当者が承認 (`completed`) または差し戻し (`rejected`) 実行で停止。                          |
| **🏛️ 納税**                       |         **`5001`**         | ステータスが未納付（`isPaid == false`）の税目がある場合                              | **OS通知**<br>＋<br>**画面通知** |        **ON**        | **法定納付期限日 (`dueDate`)**<br>（※土日祝後ろ倒し補正後）                           |                    **`10` 営業日前**                    | 開始日〜納付期限日まで毎日通知。<br>納付完了 (`isPaid == true`) 登録で自動停止。                                   |

### 7.3 通知制御の共通ガードルール
1. **ノイズゼロ原則（対象イベント限定）**: 設定された「○営業日前〜基準日当日」の期間内であっても、未完了の対象イベントが存在しない場合は通知を発火しない。完了ステータスへ遷移した時点で翌日以降の予約通知を即座にキャンセルする。
2. **安全網としての画面通知**: ユーザーが設定画面で OS通知を `OFF` にしていても、アプリ起動時の「画面通知（最上部ピン留め・フライトオレンジ枠線強調）」は常にセーフティネットとして機能する。
3. **運営形態モード連動の自動抑止**: 個人事業主モード（`BusinessMode.soleProprietor`）時は、給与・年末調整モジュールが完全非表示となるため、`3001`・`4001`・`4002` のOS通知および画面通知の双方を自動的に完全抑止・キャンセルする。

### 7.4 通知ルール設定データモデル (`notification_rule_config.dart` / `vault_settings`)

```dart
/// 🔔 機能別リマインド通知ルール設定モデル (NotificationRuleConfig)
/// 仕様: 設定された基準日付の何営業日前から基準日まで毎日通知
///       （※対象となる未完了イベントが存在する場合のみ発火し、完了時に自動キャンセル）
class NotificationRuleConfig {
  final int notificationId;         // 1001:勤怠, 200000:販売, 3001:給与経費, 4001:年調, 5001:納税
  final String moduleKey;           // 'attendance', 'sales', 'payroll', 'expense', 'year_end_tax', 'tax_payment'
  final String title;               // 設定画面表示タイトル
  final bool isEnabled;             // 通知の有無 (ON / OFF)
  final int businessDaysBefore;     // 基準日付の何営業日前から通知を開始するか (例: 7, 3, 10 / 0=当日のみ)
  final int notifyHour;             // 通知時刻 (時: 0〜23, 初期値 8)
  final int notifyMinute;           // 通知時刻 (分: 0〜59, 初期値 0)

  const NotificationRuleConfig({
    required this.notificationId,
    required this.moduleKey,
    required this.title,
    this.isEnabled = true,
    required this.businessDaysBefore,
    this.notifyHour = 8,
    this.notifyMinute = 0,
  });

  NotificationRuleConfig copyWith({
    bool? isEnabled,
    int? businessDaysBefore,
    int? notifyHour,
    int? notifyMinute,
    }) {
        return NotificationRuleConfig(
        notificationId: notificationId,
        moduleKey: moduleKey,
        title: title,
        isEnabled: isEnabled ?? this.isEnabled,
        businessDaysBefore: businessDaysBefore ?? this.businessDaysBefore,
        notifyHour: notifyHour ?? this.notifyHour,
        notifyMinute: notifyMinute ?? this.notifyMinute,
      );
    }
  }
