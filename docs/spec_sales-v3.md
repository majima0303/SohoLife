# SOHO LIFE 仕様書 05：売上入金管理モジュール確定仕様書 (spec_sales-v3.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v3.md` を参照のこと。

#### 💰 売上入金管理モジュール (features/sales/) 【Phase 4 確定仕様】

売上計上（発生主義）、請求管理、入金消込（現金主義）、3ステップステータス遷移（予定→請求済→入金完了）、入金予定日土日祝後ろ倒し自動補正、勤怠モジュール工数連動（時間単価・固定報酬採算算出）、外貨 (USD) 為替スナップショット、および会計仕訳自動連携を備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ マルチユーザー書き込み原則

###### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未請求・入金遅延タスクをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで文字・カード・ダイアログの視認性を視覚保護する。
* **等幅フォント (Monospace) 徹底**: 売上金額、消費税額、為替レート、振込手数料、入金予定日、管理コード (`displayCode` / 例: `SAL-20261201-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての売上レコードは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

###### 1.2 マルチユーザー書き込みスコープ原則
* ログイン中ユーザー自身の売上明細・取引先設定のみを書き込み対象とし、同一 `tenantId` 全体の売上・着金データは会計・管理者プロバイダ経由で安全に横断参照する。

---

##### 2. カード表示項目 (SalesHomeCard / CockpitModuleCard 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 入金遅延、未請求案件、勤怠未確定工数あり）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `💰 売上入金管理 // 今月の売上`
* **メイン数値**: 今月の確定売上・着金合計額（例: `¥1,200,000` 等幅 Monospace）
* **アコーディオン部**:
  * 3ステップステータスバッジ（`planned` 予定 / `billed` 請求済 / `received` 入金完了）
  * バッジサマリー行: 未請求件数バッジ、入金超過遅延バッジ（フライトオレンジ強調）
  * 今月の売上明細リスト（最大3件・Inset Groupedサブカード内）
  * 右下詳細リンク: `[ 売上詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ ＋ 売上・請求登録 ]` クイックシート起動ボタン

---

##### 3. 業務要件・取引先マスタ・工数連動ロジック

###### 3.1 取引先マスタ ＆ 案件単価マスタ (`SalesSettings` / `vault_sales`)
* **取引先マスタ (`ClientPreset`)**: 取引先名、デフォルト支払サイト（当月末締め翌月末払い等）、振込手数料負担区分（当方負担 / 先方負担）。
* **外貨 (USD) スナップショット**: 通貨 `$ (USD)` 選択時、適用為替レート（例: `150.00`）の手入力欄を設け、確定円換算額 (`amountInBaseCurrency`) をスナップショット保存する。

###### 3.2 入金予定日の土日祝後ろ倒し自動補正 (`holiday_jp` 連携)
* **後ろ倒し算出ロジック**: 支払サイトに基づき算出された入金予定日が土曜日・日曜日および日本の祝日 (`holiday_jp`) に該当する場合、**翌営業日（平日）へ自動後ろ倒し算出**して入金予定日 (`expectedPayDate`) とする。

###### 3.3 勤怠モジュール工数連動 (売上引用 ＆ 採算算出)
* **工数引用ボタン (`[ 📊 勤怠の月間工数から引用 ]`)**: 勤怠モジュールが有効化されている場合、指定月（1日〜末日）の該当 `taskPresetId`（`isBillable == true` のみ）の実績工数をワンタップで自動集計・引用する。
* **契約形態別自動計算**:
  * **時間単価契約**: `時間単価 × 実績工数` で請求金額をワンタップ自動セット。
  * **固定報酬契約**: `売上金額 ÷ 実績工数` で「実質時間単価（採算目安）」を自動計算し参考表示。
* **未確定工数警告**: 対象月に「退勤未打刻」や「工数未配分 (`allocations` 空)」が残っている場合、売上登録画面にフライトオレンジ警告を表示し請求漏れを防ぐ。

###### 3.4 複数月契約 (月またぎ展開 ＆ 端数処理)
* 複数月契約（例: 3ヶ月 100,000円）の登録時、各カレンダー月へ按分自動展開する。割り切れない1円未満の端数は**初月（1ヶ月目）に集約**し、トータル金額の不一致を防止する。

---

##### 4. ステータス遷移 ＆ 確定ガード

###### 4.1 3ステップ状態遷移 (`SalesStepStatus`)

| ステータスコード | 表示ラベル | 概要 ＆ 操作権限 |
| ------ | ------ | ------ |
| `planned` | 予定/計上 | 案件の発生・計上予定状態。金額・振込予定日の調整が可能。 |
| `billed` | 請求済 | 請求書発行済み状態。入金待ち。 |
| `received` | 入金完了 | 口座着金・入金消込完了状態。**金額編集を完全ロック**し、会計元帳へ自動出金/入金反映。 |

###### 4.2 振込手数料 ＆ 差額自動算出
* 着金完了（`received`）時、実際の入金額と請求額の差額から「振込手数料（`transferFee`）」を自動算出・保持する。

---

##### 5. OS ローカル通知連携 (`SalesNotificationHandler`)

* **入金予定日当日の朝通知 (Notification ID: 4001)**: 入金予定日 (`expectedPayDate`) が登録された際、**当日の朝 08:00** に「本日は〇〇様の売上入金予定日です。着金をご確認ください」というローカル通知を自動予約する。

---

##### 6. 明細データモデル設計 (sales_model.dart / vault_sales)

```dart
/// 💰 売上ステータス
enum SalesStatus {
  planned('planned', '予定/計上'),
  billed('billed', '請求済'),
  received('received', '入金完了');

  const SalesStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 💰 通貨 Enum
enum CurrencyType {
  jpy('JPY', '¥ (円)'),
  usd('USD', '$ (米ドル)');

  const CurrencyType(this.code, this.symbol);
  final String code;
  final String symbol;
}

/// 💰 売上明細モデル (SalesRecord - BaseRecord V3 準拠)
class SalesRecord implements BaseRecord {
  @override
  final String id;                  // UUID (例: SAL-20261201-01)
  @override
  final String displayCode;         // 表示コード (例: SAL-20261201-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象ユーザーID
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

  final String clientId;            // 取引先ID
  final String clientName;          // 取引先名称スナップショット
  final String? taskPresetId;       // 勤怠案件プリセットID
  final String title;               // 案件名・件名
  final CurrencyType currency;      // 通貨 (JPY/USD)
  final double amount;              // 金額 (表示通貨単位)
  final double exchangeRate;        // 為替レート (USD時)
  final double amountInBaseCurrency;// 円換算確定額 (JPY)
  final String billingMonth;        // 対象請求月 (YYYY-MM)
  final DateTime expectedPayDate;   // 後ろ倒し補正後入金予定日
  final DateTime? actualPayDate;     // 実際着金日
  final double transferFee;         // 振込手数料
  final SalesStatus salesStatus;    // 3ステップステータス
  final String? memo;               // メモ

  SalesRecord({
    required this.id,
    required this.displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    required this.clientId,
    required this.clientName,
    this.taskPresetId,
    required this.title,
    this.currency = CurrencyType.jpy,
    required this.amount,
    this.exchangeRate = 1.0,
    double? amountInBaseCurrency,
    required this.billingMonth,
    required this.expectedPayDate,
    this.actualPayDate,
    this.transferFee = 0.0,
    this.salesStatus = SalesStatus.planned,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        amountInBaseCurrency = amountInBaseCurrency ?? (currency == CurrencyType.usd ? amount * exchangeRate : amount);
}
```
