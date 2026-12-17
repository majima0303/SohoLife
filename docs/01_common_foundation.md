# 01. 共通基盤仕様書（データ・モデル・ヘルパー・UI・PDF・通知）

* **対象ディレクトリ**: `lib/core/models/`, `lib/core/vault/`, `lib/core/utils/`, `lib/core/theme/`, `lib/core/widgets/`, `lib/core/presentation/`, `lib/core/services/`
* **関連ファイル**: `README.md`, `00_system_overview.md`

---

## 1. 3階層データ永続化 ＆ クラウドドライブ同期・バックアップ復元仕様

### 1.1 第1階層：9領域 JSON Vault (`lib/core/vault/vault_storage.dart`)
データの肥大化や破損リスクを局所化するため、JSON永続化領域を機能単位で9つに分離する。クラウドドライブ共有フォルダ上でのファイル衝突・混線を防止するため、**すべての Vault ファイル名にテナント一意UUID（`{vaultKey}_{tenantId}.json`）を付与**して保存する。
1. `vault_settings_{tenantId}.json`: テナント共通設定（`AppSettings`）・メンバーマスタ（`TenantMember`）・モジュール有効化状態・通知ルール
2. `vault_attendance_{tenantId}.json`: 日次勤怠予実・GPS拠点マスタ・案件プリセット
3. `vault_expenses_{tenantId}.json`: 経費明細・勘定科目マスタ・監査履歴
4. `vault_fixed_costs_{tenantId}.json`: 定額固定費マスタ
5. `vault_sales_{tenantId}.json`: 見積・請求・入金消込明細・監査履歴・取引先マスタ
6. `vault_payroll_{tenantId}.json`: 給与・役員報酬明細・給与固定控除マスタ・住民税12ヶ月マスタ
7. `vault_accounting_{tenantId}.json`: 特例ダイレクト仕訳・年度別期首残高・確定済み年度ロック・ロック監査ログ
8. `vault_year_end_tax_{tenantId}.json`: 年末調整申告・計算結果明細
9. `vault_tax_payment_{tenantId}.json`: 納税スケジュール・申告確定・納付履歴

* **テナントID自動採番 ＆ レガシー移行**: 初回起動時に `tenantId` が未設定または `'default-tenant'` の場合、一意の UUID 形式ID（`tnt_xxxxxxxx-...`）を自動採番する。旧形式の固定ファイル名（`vault_settings.json` 等）や `default-tenant` ファイルが存在する場合は、初回読み込み時に `{vaultKey}_{tenantId}.json` へ自動移行する。

### 1.2 第2階層・第3階層の分離 (`ReceiptStorageRepository` / `LocalDeviceSettingsStorage`)
* **第2階層：バイナリ分離ストレージ (`ReceiptStorageRepository` / `lib/core/vault/receipt_storage_repository.dart`)**:
  * 領収書画像、控除証明書画像/PDF、自社印影PNG等のバイナリデータはJSON Vault内にBase64直書きせず、保存先ルート配下のテナント固有フォルダ（`receipt_blobs_tenant_{tenantId}/`）へ `.bin` ファイルとして分離保存し、JSON側にはID文字列のみを保持する。
* **第3階層：端末ローカル設定 (`LocalDeviceSettingsStorage` / `soho_local_device_settings.json`)**:
  * 保存先は常に**端末アプリ専用ドキュメント領域に固定**し、クラウドドライブ同期および統合JSONバックアップ・受け渡しファイルの対象外として独立保持する。
  * 格納対象：Gemini APIキー、外観明暗モード（`AppThemeMode` 5種）、拡張カラーテーマ（`SohoColorTheme` 6種）、アプリ内文字サイズ倍率（`SohoFontScale` 4段階）、表示言語、端末側GPSバックグラウンド許可・OSローカル通知許可、クラウドドライブ同期有効フラグ（`isCloudDriveActive`）、選択済みクラウドドライブフォルダパス（`cloudDriveDirectoryPath`）、接続中 `tenantId`、および端末別ファイル同期履歴（`lastImportedAt`, `lastImportedFileExportedAt`, `lastExportedAt`）。

### 1.3 クラウドドライブ共有フォルダ同期 ＆ アプリ復帰時自動リロード
* **保存先ディレクトリ解決 (`StorageDirectoryService`)**:
  * `LocalDeviceSettingsStorage` でクラウドドライブ同期が有効化されている場合、第1階層（`soho_life_vaults/`）および第2階層（`receipt_blobs_tenant_{tenantId}/`）の保存先ルートをユーザーが指定したクラウド同期フォルダ（iCloud Drive / Google Drive / OneDrive 等）へ動的に切り替える。
* **テナント識別マニフェスト (`soho_tenant_manifest.json`)**:
  * クラウド同期フォルダ直下に `soho_tenant_manifest.json`（`tenantId`, `companyName`, `schemaVersion`, `updatedAt`）を配置し、2台目以降の端末が同じフォルダを選択した際に既存データ環境を自動検出・安全に紐付けできるようにする。
* **フォアグラウンド復帰時の自動リロード (`SohoLifeApp` / `WidgetsBindingObserver`)**:
  * クラウド同期有効時、別端末で更新された最新データを反映するため、アプリがバックグラウンドからフォアグラウンドへ復帰（`AppLifecycleState.resumed`）したタイミングで共通設定および全業務モジュールの Vault データを自動再読み込みする。

### 1.4 統合JSONバックアップ ＆ 端末間受け渡しファイル仕様（Stage 1.5 分離設計）
1人複数端末（Windows / Mac / iOS / Android）での安全なデータ持ち運びと、特定時点の世代保全を両立するため、統合JSONファイルの出力・復元を**「クラウド最新データ（端末間受け渡し正本）」**と**「純粋な世代バックアップ（スナップショット）」**の2系統に分離する。

* **共通出力内容（スキーマ `5.0`）**:
  * 第1階層（9領域Vault）＋ 第2階層（`ReceiptStorageRepository` 全バイナリのBase64同梱）＋ メタ情報（`schemaVersion`, `fileType`, `tenantId`, `exportedAt`, `latestDataUpdatedAt`）を1ファイルにパックして出力する（第3階層は除外）。
* **2種類のファイル役割と命名規則（テナントID必須付与）**:
  * **① クラウド最新データ（端末間受け渡し用正本 / `fileType: "sync"`）**:
    * ファイル名：`soho_life_sync_{tenantId}.json`（例：`soho_life_sync_default-tenant.json`）
    * 運用挙動：利用端末を切り替える際の受け渡し用。クラウドドライブ上の同一ファイル名へ上書き保存し、常に最新の1ファイルを維持する（レコード単位のマージではなく全領域上書き置換）。
  * **② 純粋な世代バックアップ（スナップショット保全 / `fileType: "backup"`）**:
    * ファイル名：`soho_life_backup_{tenantId}_{yyyyMMdd_HHmm}.json`（例：`soho_life_backup_default-tenant_20261216_1130.json`）
    * 運用挙動：月末締め・確定申告前・大規模入力前の退避用。日時付きの別ファイルとして新規保存し、過去の世代を上書きせず保持する。
  * ※ ファイル名に使用する `{tenantId}` はファイルシステム安全化のため英数字・ハイフン・アンダースコア以外を `_` へ置換する。
* **端末ローカル日時記録 ＆ 競合・保存忘れアナウンス（1人複数端末ガード）**:
  * **端末ごとの履歴保持（第3階層保存）**: 統合JSONファイル内に端末固有のダウンロード日時を持たせず、各端末の `LocalDeviceSettingsStorage` に以下の日時を独立記録する。
    * `lastImportedAt`：この端末で最後にリストア（取込）を実行した日時
    * `lastImportedFileExportedAt`：最後に取込したファイル自体の作成日時（`exportedAt`）
    * `lastExportedAt`：この端末から最後にクラウド最新データ（`sync`）を保存出力した日時
  * **未アップロード（保存し忘れ）検知アナウンス**: 端末内の全レコード最新 `updatedAt` が、その端末の `lastExportedAt` および `lastImportedAt` より新しい場合、設定画面「データ管理」に**「⚠️ クラウドへ未保存の変更があります（他端末へ切り替える前に保存してください）」**の警告バナーを表示する。
  * **テナント不一致 ＆ 先祖返り防止ガード**:
    1. **テナント照合**：読込ファイルの `tenantId` が現在の端末の `tenantId` と異なる場合は「別の事業・組織のデータファイルです」と警告して通常復元をブロックする（新規端末での初回移行時は明示確認の上で切替許容）。
    2. **先祖返り・他端末保存忘れ検知**：読込ファイルの `latestDataUpdatedAt`（または `exportedAt`）と端末側の最新 `updatedAt` を比較し、**端末側の方が新しい場合は「この端末のデータの方が新しいため、別端末で保存し忘れているか古いファイルを選択しています」と警告ダイアログを表示して通常上書きをブロック**する（ユーザーが明示的に「強制上書き復元」を選択した場合のみ実行可能）。

### 1.5 各Vaultファイルのスキーマバージョニング ＆ 自動マイグレーション規約
将来の破壊的変更（キー名変更・データ型変更・構造分割統合など）に安全に対応するため、すべての JSON Vault ファイルに対して統一的なスキーマ世代管理を行う。

* **予約メタキー（`__schemaVersion`）の自動付与**:
  * `VaultStorage.writeVaultForTenant()` 実行時、すべての Vault JSON ルート直下に予約キー `"__schemaVersion": 1`（整数値 `VaultStorage.currentVaultSchemaVersion`）を自動的に付与・上書きして保存する。
  * 業務データキーとの衝突を防ぐため、ダブルアンダースコア（`__`）で始まるルートキーはシステム予約メタ領域とし、各リポジトリやゴミ箱走査（`purgeTrash` 等）で全キーを走査する際は `if (key.startsWith('__')) continue;` で必ずスキップする。
* **後方互換フォールバック ＆ 段階マイグレーション**:
  * `VaultStorage.readVaultForTenant()` 実行時、`__schemaVersion` が未記載（`null`）の既存ファイルは初期世代（`1`）として扱う。
  * 読み込んだ世代が `currentVaultSchemaVersion` より小さい場合（`version < current`）、対象 `vaultKey` に定義されたマイグレーション関数（`v1 -> v2 -> ...`）を順次適用し、変換後の最新JSONを自動的にファイルへ永続化してから呼び出し元へ返却する。
  * 読み込んだ世代が `currentVaultSchemaVersion` より大きい場合（`version > current`：上位バージョンのアプリで作成されたデータを下位バージョンで開いた場合）、データ破損を防ぐため該当ファイルの自動上書きをブロックし安全に保護する。

### 1.6 共通リポジトリ基底インターフェース規約 (`lib/core/vault/base_repository.dart`)
全業務モジュールの永続化層（ローカル 9-Vault および将来の Supabase クラウド同期）でメソッド命名規則と CRUD 契約を統一し、Riverpod DI 切替および保守性を担保するため、以下の3種類の標準インターフェースを実装する。

1. **`SohoRecordRepository<T>`（明細単位 CRUD 型）**
   * **対象モジュール**: 勤怠（`AttendanceRepository`）、経費（`ExpenseRepository`）、販売（`SalesRepository`）、会計仕訳（`AccountingRepository`）、年末調整（`YearEndTaxRepository`）
   * **標準メソッド**:
     * `Future<List<T>> loadAllRecords()`: 論理削除（`isDeleted == true`）を除外した有効レコード一覧を取得する。
     * `Future<void> saveRecord(T record)`: 単一レコードを追加または更新（Upsert）する。
     * `Future<void> deleteRecord(String id)`: 指定IDのレコードを論理削除（`isDeleted = true`）する。
2. **`SohoAggregateRepository<TBundle>`（複合状態一括型）**
   * **対象モジュール**: 給与（`PayrollRepository`）、納税管理（`TaxPaymentRepository`）
   * **標準メソッド**:
     * `Future<TBundle> loadAll()`: 設定・マスタ・明細リストを複合レコード型（`PayrollBundle` / `TaxPaymentBundle`）で一括取得する。
     * `Future<void> saveAll(TBundle bundle)`: 設定・マスタ・明細リストを一括永続化する。
3. **`SohoSettingsRepository<TSettings>`（モジュール設定型）**
   * **対象モジュール**: 勤怠・経費・販売・会計などモジュール固有設定を持つリポジトリ
   * **標準メソッド**:
     * `Future<TSettings> loadSettings()`: モジュール設定を読み込む（未存在時はデフォルト設定を返却）。
     * `Future<void> saveSettings(TSettings settings)`: モジュール設定を保存する。

---

## 2. 共通基底モデル (`BaseRecord` V3) ＆ 列挙型・統制ルール

### 2.1 共通インターフェース ＆ Enum定義 (`lib/core/models/base_record.dart`)

```dart
/// 運営形態モード
enum BusinessMode {
  corporate('corporate', '法人・1人法人'),
  soleProprietor('soleProprietor', '個人事業主');

  const BusinessMode(this.code, this.label);
  final String code;
  final String label;
}

/// 共通承認ステータス（全業務レコード共通）
enum ApprovalStatus {
  draft('draft', '下書き・仮登録'),
  pending('pending', '申請中・承認待ち'),
  approved('approved', '承認済・確定'),
  rejected('rejected', '差戻し');

  const ApprovalStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 共通ユーザーロール（RBAC権限管理用）
enum UserRole {
  admin('admin', '管理者'),
  accountant('accountant', '経理・税理士'),
  member('member', '一般メンバー');

  const UserRole(this.code, this.label);
  final String code;
  final String label;
}

/// モジュール種別定義（表示・設定の固定順序）
enum ModuleType {
  attendance,   // 勤怠管理
  expense,      // 経費管理
  sales,        // 販売・売上管理
  payroll,      // 給与・役員報酬（※法人・1人法人専用）
  accounting,   // 会計・決算
  yearEndTax,   // 年末調整（※法人・1人法人専用）
  taxPayment,   // 納税管理
}

/// 全業務レコード・マスタ共通基底インターフェース (BaseRecord V3)
abstract class BaseRecord {
  String get id;              // 内部一意UUID (RecordHelper.generateRecordId)
  String get displayCode;     // 人間可読管理コード (例: ATT-0001, YET-2026)
  String get tenantId;        // テナント（法人/事業主）識別ID
  String get userId;          // 対象ユーザーID (※UI・帳票上は完全非表示)
  ApprovalStatus get status;  // 承認・確定ステータス
  String get createdBy;       // 作成者ユーザーID
  String get updatedBy;       // 最終更新者ユーザーID
  DateTime get createdAt;     // 作成日時 (ISO8601)
  DateTime get updatedAt;     // 最終更新日時 (ISO8601 / 同期・先祖返り判定基準)
  int get version;            // 楽観的ロック用リビジョン番号 (更新ごとに +1)
  bool get isDeleted;         // 論理削除フラグ (true = ゴミ箱移動済)
}
```
### 2.2 ユーザー識別子（UID）非表示統制 ＆ 削除保護・監査ログ原則
1. **UID完全非表示・表示名変換**: 認証UIDや内部ID（`userId`, `createdBy`, `updatedBy`, `approvedByUserId`, `operatorUserId`, `owner` 等）は画面UI・メンバー切替ピル・監査履歴・帳票PDFへ一切出力しない。必ずユーザーマスタの `displayName` / `employeeName` へ変換し（未解決時は `'管理者'` 等へフォールバック）、監査ログや法定帳票には保存時点の氏名スナップショットを凍結保持する。
2. **管理コード（`displayCode`）統一**: ユーザー向け画面の検索・コピーには `displayCode`（`ATT-0001` 等）のみを使用し、UUID（`id`）は内部結合専用とする。
3. **論理削除と参照マスタ保護**: 業務レコードは `isDeleted = true` の論理削除（設定画面ゴミ箱から復元または `purgeTrash` 完全消去可）。過去レコードから参照済みのマスタ（GPS拠点、案件プリセット、使用済み勘定科目等）は物理削除を禁止し、`isActive = false` で無効化する。
4. **不可逆監査ログ（Append-Only）**: 売上・経費の電帳法改訂履歴（`auditLogs`）および会計ロック履歴（`FiscalLockAuditLog`）は追記専用とし、編集・削除・ゴミ箱消去を禁止する。
5. **日時・通貨統制**: 業務日付はタイムゾーンずれ防止のためローカル日付（`DateTime(year, month, day)`）を基準とし、初期通貨は円貨（`JPY` / 記号 `'¥'`、整数演算）で統一する。

---

## 3. 共通ビジネスロジックヘルパー仕様 (`lib/core/utils/`)

### 3.1 `BusinessDayHelper`（営業日・祝日・年度判定）
* `bool isBusinessDay(DateTime date)`: 土日および日本の国民の祝日・振替休日・国民の休日に該当しない場合 `true`。
* `DateTime adjustBackward(DateTime date)`: 非営業日の場合、直前の営業日へ**前倒し補正**（給与支払予定日）。
* `DateTime adjustForward(DateTime date)`: 非営業日の場合、直後の営業日へ**後ろ倒し補正**（請求入金予定日、固定費引落日、納税法定納付期限）。
* `DateTime addBusinessDays(DateTime baseDate, int days)` / `subtractBusinessDays(DateTime baseDate, int days)`: 営業日ベースで N 営業日後・前を算出（通知開始日、年調12月還流締切［支払日の5営業日前］）。
* `bool isClosedFiscalYear(DateTime targetDate, int fiscalEndMonth, List<int> closedFiscalYears)`: 対象日が属する事業年度が会計側で繰越確定ロック済みか判定。

### 3.2 `TaxRoundingHelper`（税額・端数切り捨て統制）
* `int calcConsumptionTax({required double amount, required double taxRate, required bool isTaxIncluded})`: 税率区分合算額から消費税額を算出し**1円未満切り捨て**（`floor`）。
* `double floorToUnit(double value, int unit)`: 指定単位未満を切り捨て（課税給与所得の `1,000円` 未満切り捨て、年調年税額・各種税額の `100円` 未満切り捨て）。

### 3.3 `RecordHelper`（採番・検索正規化）
* `String generateRecordId()`: 一意のUUIDv4を生成。
* `String generateSequenceDisplayCode(String prefix, int sequenceNumber)`: プレフィックス＋ゼロ埋め連番コード生成（例: `ATT-0001`, `EXP-0012`）。
* `String generateYearlyDisplayCode(String prefix, int year)`: 年度単位コード生成（例: `YET-2026`）。
* `String normalizeForSearch(String input)`: 全角英数字→半角、大文字→小文字、前後空白トリムによる検索表記ゆれ吸収。

---

## 4. デザインシステム・レスポンシブ・共通UI部品 (`lib/core/theme/`, `lib/core/widgets/`)

### 4.1 拡張カラーテーマ体系 ＆ タイポグラフィ基準 (`app_colors.dart` / `app_typography.dart` / `app_theme.dart`)
* **全画面共通意味トークン (`AppThemePalette`)**:
  * 各画面での色直書き（`AppColors.flightOrange` 等のハードコード）を禁止し、必ず `AppThemePalette.of(context, settings.themeMode, colorTheme: settings.colorTheme)` から解決される意味トークン（`primary`, `onPrimary`, `primaryContainer`, `secondary`, `background`, `card`, `cardElevated`, `border`, `borderSelected`, `textPrimary`, `textSecondary`, `textMuted`, `success`, `info`, `warning`, `critical`, `chartStart`, `chartEnd`, `chartTrack`）を使用する。
* **明暗モード（5種）× 拡張カラーテーマ（6種＋自動列挙）**:
  * **外観明暗モード (`AppThemeMode`)**: `system`（システム連動）、`navy`（ディープネイビー）、`oled`（OLEDブラック）、`slate`（スレートグレー）、`light`（クリーンライト）の5種。
  * **拡張カラーテーマ (`SohoColorTheme` enum)**: `classic`（スタンダード／フライトオレンジ）、`raybrig`（レイブリックブルー）、`nuGundam`（νガンダム）、`hiNuGundam`（Hi-νガンダム）、`unicorn`（ユニコーンモード）、`sazabi`（サザビーレッド）の6種。`SohoColorTheme.values` を動的に列挙して設定画面・プレビュー画面へ自動反映する拡張設計とする。
* **ライト／ダーク別・高コントラストセマンティック安全色**:
  * ダークモード背景上で視認性が低下しないよう、明暗に応じてステータス安全色を自動シフトする。
  * **正常・確定 (`success`)**: ライト `#2E7D32` ／ ダーク `#4ADE80`
  * **情報 (`info`)**: ライト `#0284C7` ／ ダーク `#38BDF8`
  * **警告・レベル1 (`warning`)**: ライト `#F18F01` ／ ダーク `#FBBF24`
  * **異常・超過・レベル2 (`critical`)**: ライト `#DC2626` ／ ダーク `#FF8A80`
* **2段階アラート統一配色ルール（全画面・全共通部品共通）**:
  * **レベル1（要対応・期限接近 / `isCriticalAlert: false`）**: 薄警告背景（`palette.warning` ライト12〜14% / ダーク20〜24%透過）＋ `palette.warning` 枠線・アイコン ＋ **`palette.textPrimary`（通常の濃い文字色）**。
  * **レベル2（超過・危険・エラー / `isCriticalAlert: true`）**: 薄異常背景（`palette.critical` ライト12〜14% / ダーク20〜24%透過）＋ `palette.critical` 枠線・アイコン ＋ **`palette.critical`（高コントラスト赤太字）**。
* **タイポグラフィ ＆ 文字サイズスケーリング (`SohoTypography` / `SohoFontScale`)**:
  * アプリ内文字サイズ倍率（`SohoFontScale`: `compact` 0.90x / `standard` 1.00x / `large` 1.12x / `extraLarge` 1.25x）を提供し、すべての文字サイズに倍率を適用しつつ**最小フォントサイズ `11.5pt` を下限保証**して視認性を確保する。
  * 階層の統一：`heroAmount`（21pt基準・金額/稼働時間強調）、`titleLarge`（18pt基準）、`titleMedium`（15.5pt基準）、`bodyMedium`（14pt基準）、`bodySmall`（12.5pt基準）、`caption`（11.5pt下限保証・管理コード/補足）、`badge`（11.5pt下限保証）。

### 4.2 ブレイクポイント ＆ レイアウト適応パターン (`responsive_helper.dart` / `soho_responsive_widgets.dart`)
* **画面サイズ・向き判定の共通化絶対ルール（数値直書き禁止）**:
  * 各機能画面（`lib/features/*`）に `MediaQuery.sizeOf(context).width < 600` や `>= 760` のような**ピクセル数値（マジックナンバー）を直接記述することを禁止**する。
  * レイアウト分岐は必ず共通ウィジェット（`SohoMasterDetailLayout` / `showSohoAdaptiveSheet` 等）に閉じ込め、画面側で判定が必要な場合も必ず `ResponsiveHelper` の役割メソッドのみを使用する。
  * スマホの縦・横向き判定も個別フラグではなく画面幅基準に統一する（スマホ縦・狭幅表示は `isCompact == true`、スマホ横・タブレット・PCは `isCompact == false`）。
* **ブレイクポイント ＆ 役割メソッド (`ResponsiveHelper`)**:
  * `SohoBreakpoint`: `compact`（`< 600pt`）、`medium`（`600pt <= width < 900pt`）、`expanded`（`>= 900pt`）。
  * `ResponsiveHelper.isCompact(context)`（`< 600pt`）: スマホ縦・狭幅判定（ホーム画面カルーセル化、下端ボトムシート化）。
  * `ResponsiveHelper.isWideSheet(context)`（`>= 720pt`）: ワイドモーダル内の左右2カラム化判定（`wideSheetMinWidth`）。
  * `ResponsiveHelper.isTwoPane(context)`（`>= 760pt`）: 詳細画面の Master-Detail 2ペイン分割判定（`twoPaneMinWidth`）。
  * `ResponsiveHelper.isExpanded(context)`（`>= 900pt`）: 大画面マルチカラムグリッド判定（`expandedMinWidth`）。
* **パターンA：Master-Detail 2ペイン (`SohoMasterDetailLayout` / 適用：経費・販売・給与・会計・納税)**:
  * `ResponsiveHelper.isTwoPane(context)`（`>= 760pt`）: 左ペイン（固定幅 `360pt〜420pt`：期間・検索・一覧、選択カードはオレンジ `1.5pt` 枠線）＋ 右ペイン（残り幅・上寄せ `Alignment.topCenter`・最大幅 `720pt〜760pt`：`SohoDetailPaneHeader` ＋ 詳細内容）。初期未選択（右ペインブランク）とし、**同一行の再タップまたは年度・フィルタ変更で選択解除（ブランク化）**する。
  * `!ResponsiveHelper.isTwoPane(context)`（`< 760pt`）: 1カラム縦スクロール、行タップで `showSohoAdaptiveSheet` 起動。
* **パターンB：勤怠2ペイン (`SohoMasterDetailLayout` / 適用：勤怠詳細)**: `ResponsiveHelper.isTwoPane(context)` で左ペイン（月次KPI・日別リスト）＋ 右ペイン（`SohoDetailPaneHeader` ＋ GPS稼働マップ＆タイムライン）。
* **パターンC：中央コンテナ制限 (`SohoResponsiveContainer` / 適用：年末調整詳細・設定画面・通帳ビュー)**: 大画面時も `maxWidth: 840pt`（年調2ペイン時は `maxWidth: 1200pt`）で中央配置。
* **パターンD：ホーム画面コックピット適応 (`HomePage` / 適用：モジュールカード群)**: `ResponsiveHelper.isCompact(context)`（`< 600pt`：スマホ縦）は水平カードカルーセル（`CockpitModuleCarousel`）、`!ResponsiveHelper.isCompact(context)`（`>= 600pt`：スマホ横・タブレット・PC）はメイソンリー風2カラムグリッドへ自動切替する。

##### 4.3 共通UIコンポーネント規格
*   **SohoDetailPaneHeader（右ペイン共通3段ヘッダー）** : 1段目 SohoStatusBadge＋属性タグ（Wrap）、2段目 タイトル（20pt 太字）＋ displayCode（タップコピー可・UID非表示）、3段目 左寄せ Wrap 操作ボタン群（主操作オレンジ塗り ➔ 副操作・PDF枠線 ➔ 削除赤枠）。
*   **SohoAdaptiveRecordTile（明細タイル自動変形）** : 描画幅 maxWidth < 420pt で3行表示、maxWidth >= 420pt で2行表示へ自動変形（最下部に任意 bottomWidget スロット配置可）。
*   **SohoStatusBadge / SohoTagBadge** : メインバッジは **高さ 22pt 固定・最小横幅 68pt 固定** 、補助タグは高さ 20pt 固定。
*   **SohoTargetUserSelectorPill（対象者切替ピル）** : マルチユーザー時（admin / accountant かつ有効メンバー2名以上）のみ表示し、UIDではなく displayName / employeeName で対象者を切り替える（1人法人・個人事業主・member ロール時は非表示）。
*   **SohoNotificationRuleTile（共通通知ルール設定タイル / lib/core/widgets/soho_notification_rule_tile.dart）** :
    *   NotificationRuleDescriptor を受け取り、通知ルール1件分のUI（タイトル・ON/OFFスイッチ・営業日前増減ボタン・通知時刻または固定時刻条件）を共通描画する。
    *   必須モジュール条件（requiredModules）がすべて有効（activeModules に含まれる）の場合のみ操作可能とし、1つでも OFF のモジュールがある場合はスイッチを非活性化した上で未有効化モジュール名のヒント文を自動表示する。
    *   通知スイッチを OFF に切り替えた際は、対象通知IDのOSスケジュール済み通知を即座にキャンセル（NotificationService.cancelNotification）する。
*   **showSohoAdaptiveSheet（適応型モーダル）** : width < 600pt は下端ボトムシート（最大高さ 90%）、width >= 600pt は中央ダイアログ（標準 maxWidth: 520pt、ワイド時 maxWidth: 860pt かつ width >= 720pt で左右2カラム化）。
*   **期間セレクター ＆ ロックバナー** : FiscalPeriodSelector、SohoSingleMonthBar、SohoLockBanner（確定年度ロック警告）。
*   **カード内 `ListTile` の実装規約**: 背景色・枠線を持つカード行に `ListTile` を配置する際は、背景色付き `Container` の直下に置かず **`Material(color: ..., shape: RoundedRectangleBorder(...), clipBehavior: Clip.antiAlias)`** を親に使用し、リップルエフェクトの視認性とフレームワーク準拠を保証する。
*   **2ペイン狭幅・文字拡大時のテキスト省略規約**: 横並び（`Row`）内に可変長タイトルや期間見出しを配置する際は、必ず `Expanded` または `Flexible` と `overflow: TextOverflow.ellipsis` を指定し、2ペイン左ペイン（`360pt〜420pt`）および `SohoFontScale.extraLarge`（1.25x）設定時もオーバーフローを発生させない。

--------------------------------------------------------------------------------

#### 5. PDF帳票生成 ＆ OSローカル通知基盤
##### 5.1 PDF生成基盤 (SohoDocumentPreviewPage / pdf / printing)
*   全帳票（見積書・適格請求書・月次勤務表・給与支払明細書・源泉徴収票・決算報告書・仕訳帳）は **A4固定（canChangePageFormat: false）・オフライン生成・プレビュー必須** とする。
*   アセット同梱日本語フォント（Noto Sans JP）および共通設定の自社情報・自社印影（companySealId 未登録時は枠ごと非表示）を使用し、認証UIDは一切印字しない。

##### 5.2 OSローカル通知基盤 ＆ プラグインDIアーキテクチャ
*   **定義の正本集約 (lib/core/constants/module_type.dart)** :
    *   各機能モジュールの通知ID・既定タイトル・既定営業日前・通知時刻・必須モジュール条件（requiredModules）・固定条件テキストを **NotificationRuleDescriptor** として ModuleType.defaultNotificationDescriptors に集約管理し、通知IDの重複衝突を構造的に防止する。
*   **プラグインDI収集インターフェース (lib/core/module/soho_module.dart)** :
    *   SohoModule に `List<NotificationRuleDescriptor> getNotificationRules(AppSettings settings)` を定義し、各機能モジュールが自身の運営形態（法人/個人）および RBAC ロール条件に応じて表示すべき通知ルール定義のみを返却する（通知を持たないモジュールは空リストを返却）。
*   **発火・ノイズゼロ制御 (NotificationService / NotificationRuleConfig)** :
    *   完全オフライン動作。設定ルール（ON/OFF、基準日の何営業日前から開始するか、通知時刻 初期値 08:00）に基づき、 **未完了対象がある場合のみ開始日〜基準日まで毎日通知** し、完了・非該当・必須モジュールOFF時は即座に予約通知をキャンセルする。OS通知OFF時もホーム画面上の強調表示（hasPendingTask）は常時稼働する。

| 通知ID         | 対象モジュール    | 必須モジュール条件 | トリガー基準日・条件                                            | 開始初期値            | 自動停止条件                                                        |
| -------------- | ----------------- | ------------------ | --------------------------------------------------------------- | --------------------- | ------------------------------------------------------------------- |
| **1001**       | 勤怠管理          | attendance         | 月末最終営業日（未締め・打刻漏れ時）／ 出勤後12時間経過未退勤時 | 3 営業日前 ／ 12h経過 | 月次締め確定・退勤完了・時刻クリア時                                |
| **200000〜**   | 販売・売上        | sales              | 入金予定日（expectedPayDate・土日祝後ろ倒し補正後）             | 3 営業日前            | 入金完了（received）または取消（cancelled）時                       |
| **3001**       | 給与（経費連動）  | payroll, expense   | 給与支払予定日（土日祝前倒し補正後）※未精算立替経費あり時       | 7 営業日前            | 未精算経費0件、または給与 reserved/paid 遷移時                      |
| **3002**       | 経費管理          | expense            | 個別精算支払日（settlementDate）当日朝 08:30                    | 当日                  | 精算完了（settled）遷移時                                           |
| **3003**       | 給与（管理/経理） | payroll            | 支給予定日超過かつ未支給（planned/reserved）時（RBAC限定）      | 支給予定日翌朝 09:00  | 対象全員の給与が支払完了（paid）に遷移した時                        |
| **4001**       | 年末調整（本人）  | yearEndTax         | 12月給与還流締切日（12月給与支払日の5営業日前）                 | 7 営業日前            | 年調ステータスが completed になった時                               |
| **4002**       | 年末調整（担当）  | yearEndTax         | 提出実行（pendingApproval）イベント発生時                       | 即時（0日）           | 承認完了（completed）または差戻し（rejected）時                     |
| **5001〜5023** | 納税管理          | taxPayment         | 法定納付期限日（dueDate・土日祝後ろ倒し補正後）                 | 10 営業日前           | 納付完了（isPaid == true）または該当なし（isApplicable == false）時 |
