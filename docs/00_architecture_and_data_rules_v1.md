# 00. 共通基盤・データ・連携仕様書 (v1)

## 1. アーキテクチャ基本方針

### 1.1 Feature-First × Riverpod × プラグインDI
* **完全モジュール独立構造**: 業務機能は `lib/features/<feature_name>/` 配下にカプセル化し、共通基盤（`lib/core/`）のみを参照する。
* **プラグインDI (`SohoModule`)**:
  * 各機能は `SohoModule` インターフェースを実装し、`module_registry_provider.dart`（`activeModulesProvider`）に登録される。
  * 設定画面上の機能スイッチは**初期値すべて OFF** とし、ユーザーが ON にした機能のみホーム画面および設定画面のグループBに動的描画される。
  * 他モジュールのデータを参照する際は、対象モジュールが有効か（`isModuleEnabled`）を事前確認し、無効時は安全に空データ（フォールバック値）を返す。
* **時間軸の分離（締め日廃止）**:
  * 勤怠・給与の「締め日」概念を廃止し、トランザクションはカレンダー月（毎月1日〜末日）基準の連続時系列データとして管理する。
  * 会計・納税は「事業年度（決算月基準）」、年末調整は「暦年（1月〜12月固定）」を基準とする。

### 1.2 運営形態モード (`BusinessMode`) 連動ルール
* **`BusinessMode.corporate`（1人法人モード）**:
  * 事業年度決算月（`fiscalEndMonth`）を 1月〜12月 から任意選択可能。
  * 全7モジュール（勤怠・経費・販売・給与・会計・年末調整・納税）が選択・利用可能。
  * 経費の立替フラグおよび給与合算/個別精算フローが有効。
* **`BusinessMode.soleProprietor`（個人事業主モード）**:
  * 事業年度決算月は **12月（暦年）で強制固定**（設定UIもロック）。
  * **給与（`ModuleType.payroll`）および年末調整（`ModuleType.yearEndTax`）は完全非表示**（設定画面の機能トグル一覧、ホーム画面、OSローカル通知のすべてから自動除外）。
  * 経費の立替フラグ・給与精算UIは自動非表示（全件事業経費として処理）。
  * 納税スケジュールは個人事業主用税目（申告所得税・消費税・個人住民税・個人事業税）へ自動切替。
* **モード途中切替保護**: 運営形態を切り替える際は確認ダイアログを表示し、既存データは非破壊のまま保持して即座に新モードのUI・税目・決算月ルールを適用する。

---

## 2. ストレージ・データモデル・識別子規約

### 2.1 9領域分割 Vault ＆ バイナリ分離ストレージ (`lib/core/vault/`)
* **9領域 Vault (`VaultStorage`)**:
  * `vault_settings`: 共通設定・テナント情報・機能ON/OFFフラグ・通知ルール
  * `vault_attendance`: 勤怠予実・GPS拠点・案件プリセット
  * `vault_expenses`: 経費明細・監査履歴
  * `vault_fixed_costs`: 定額固定費マスタ
  * `vault_sales`: 見積・売上・入金・監査履歴・取引先マスタ
  * `vault_payroll`: 給与・賞与明細・住民税12ヶ月マスタ
  * `vault_accounting`: 会計設定・期首残高・特例ダイレクト仕訳・確定年度ロック
  * `vault_year_end_tax`: 年末調整申告・控除・還流履歴
  * `vault_tax_payment`: 納税スケジュール・確定税額・納付履歴
* **バイナリ分離ストレージ (`ReceiptStorageRepository`)**:
  * 領収書画像、年末調整控除証明書、自社印影透過PNG、アセット日本語フォント（Noto Sans JP）は JSON Vault 内に肥大化させず、バイナリ領域（ID参照）へ分離保存する。
* **端末ローカル設定 (`LocalDeviceSettingsStorage`)**:
  * テーマ設定や端末固有キャッシュ等、クラウド同期対象外のローカル設定を保持する。

### 2.2 共通基底モデル (`BaseRecord` V3 / `lib/core/models/base_record.dart`)
すべての業務レコードは以下のメタフィールドを必須保持する。

```dart
enum ApprovalStatus {
  draft('draft', '下書き'),
  pending('pending', '申請中'),
  approved('approved', '承認済'),
  rejected('rejected', '差戻し');

  const ApprovalStatus(this.code, this.label);
  final String code;
  final String label;
}

abstract class BaseRecord {
  String get id;              // 内部主キー (UUID)
  String get displayCode;     // 画面表示用管理コード (例: ATT-20261201, INV-20261201-01)
  String get tenantId;        // 組織ID (初期値: 'default-tenant')
  String get userId;          // 対象ユーザーID (初期値: 'owner')
  ApprovalStatus get status;  // 承認ステータス
  String get createdBy;       // 作成者ID
  String get updatedBy;       // 最終更新者ID
  DateTime get createdAt;     // 作成日時
  DateTime get updatedAt;     // 最終更新日時 (同期・先祖返り検知用)
  int get version;            // 楽観的ロック用バージョン
  bool get isDeleted;         // 論理削除フラグ (物理削除原則禁止)
}
```

### 2.3 ユーザー識別子（UID）の表示統制
* 画面UIおよび帳票PDF上では、認証基盤UID（`userId`, `createdBy`, `updatedBy`, `operatorUserId`, `approvedByUserId` 等）を**一切表示しない**。
* 必ずユーザーマスタ（`TenantMember` / `AppSettings`）に紐づく**表示名・氏名（`displayName` / `employeeName`）**へ変換して描画する。
* 外部参照キーは「ID」と「当時の表示名スナップショット」の両方を保持し、後日の名称変更やマスタ無効化後も履歴表示が破綻しないようにする。

### 2.4 論理削除 ＆ バックアップ先祖返り防止
* **論理削除**: レコード削除時は `SohoConfirmDeleteDialog` による確認後、`isDeleted = true` に更新する。マスタ類（拠点・案件プリセット・取引先等）で過去レコードから参照済みのものは物理削除を禁止し、`isActive = false` でアーカイブする。
* **バックアップ・リストア**:
  * 全9領域 Vault を1つの統合 JSON としてエクスポート・インポート可能（出力時に「領収書画像を含める標準出力」と「テキストのみ軽量出力」を選択可）。
  * リストア時は `lastUpdatedAt` / `exportedAt` を比較し、現在端末のデータより古いバックアップを読み込もうとした場合は「先祖返り警告ダイアログ」を表示して誤上書きを防ぐ（ユーザー明示確認時のみ強制上書きを許可）。

---

## 3. 共通ユーティリティ一覧 (`lib/core/utils/`)

改修時は独自計算を書かず、必ず以下の共通ヘルパーを使用する。

| ファイル | クラス名 | 主な責務・提供メソッド |
| :--- | :--- | :--- |
| `business_day_helper.dart` | `BusinessDayHelper` | 日本の土日祝（`holiday_jp`）判定（`isBusinessDay`）、給与支払日の土日祝前倒し補正、法定納付期限・入金予定日の土日祝後ろ倒し補正、営業日減算（`subtractBusinessDays`）、確定年度ロック判定（`isDateLocked`） |
| `tax_rounding_helper.dart` | `TaxRoundingHelper` | 指定単位切り捨て（`floorToUnit`：1円/100円/1,000円単位）、内税・外税の消費税計算（`calcConsumptionTax`）、源泉徴収税額計算 |
| `record_helper.dart` | `RecordHelper` | 内部UUID生成（`generateRecordId`）、日次管理コード（`generateDailyDisplayCode`）、年次管理コード（`generateYearlyDisplayCode`）、マスタ管理コード（`generateMasterDisplayCode`） |
| `currency_formatter.dart` | `CurrencyFormatter` | 通貨記号付きカンマ区切り金額フォーマット（`¥123,456` / `+¥15,000` / `-¥5,000`） |
| `responsive_helper.dart` | `ResponsiveHelper` | 画面幅ブレイクポイント判定（`compact` / `medium` / `expanded`、2ペイン判定 `>= 760pt` 等） |