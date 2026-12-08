# SOHO LIFE 仕様書 04：給与モジュール確定仕様書 (spec_payroll-v3.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v3.md` を参照のこと。

#### 👔 給与モジュール (features/payroll/) 【Phase 3 確定仕様】

役員報酬および従業員給与の支給計算、3ステップステータス遷移（計画→振込予約→支払完了）、支払日土日前倒し自動補正、経費モジュール連動型の個人立替金一括合算・消込、年末調整還流加算、および会計仕訳自動連携を備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ セッション権限規則

###### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未完了タスクや支払日接近をフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、ディープネイビー、OLEDブラック、スレートグレー、クリーンライト、OS追従の各テーマで視認性と配色を動的最適化する。
* **等幅フォント (Monospace) 徹底**: 総支給額、控除合計額、立替精算額、差引支給額、振込日、管理コード (`displayCode` / 例: `PAY-202612`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての給与明細レコードは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

###### 1.2 RBAC ＆ マルチユーザーアクセス
* **権限判定プロバイダ制御**: 給与確定（`paid` への遷移）および固定控除マスタ変更は `PermissionProvider` (`admin` / `accountant`) を経由して操作制限を行う。
* **自己所有レコード限定の自動書き込み**: ログイン中ユーザー自身の給与データ生成・更新のみを直接処理の対象とする。

---

##### 2. カード表示項目 (PayrollHomeCard / CockpitModuleCard 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 支払日到来かつ未支払、または未精算立替経費存在）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `👔 給与管理 // 今月の給与`
* **メイン数値**: 今月の確定差引支給額（例: `¥450,000` 等幅 Monospace）
* **アコーディオン部**:
  * 3ステップステータスバッジ（`planned` 計画 / `reserved` 振込予約 / `paid` 支払完了）
  * 内訳サマリー行: 役員報酬・基本給、社会保険料控除、源泉所得税控除、立替経費合算額、年末調整還付・徴収額
  * 右下詳細リンク: `[ 給与詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 確定・振込手続きへ ＞ ]` クイックアクション

---

##### 3. 業務要件・マスタ管理・支給計算ロジック

###### 3.1 支給・控除固定マスタ (`PayrollSettings` / `vault_settings` または `vault_payroll`)
* **基本支給項目**: 役員報酬 (`boardMemberRemuneration`)、基本給 (`baseSalary`)、各種手当。
* **固定控除マスタ**: 健康保険料、厚生年金保険料、雇用保険料、源泉所得税、住民税の固定控除額。
* **定期同額給与一括生成**: 1人法人モード時、年間の役員報酬は同額運用となるため、年度開始時に12ヶ月分の給与枠を1タップで仮生成・計画状態セットする。

###### 3.2 支払日の土日前倒し自動補正 (`holiday_jp` 連携)
* **前倒し算出ロジック**: 設定された支給日（毎月10日 / 25日 / 末日等）が土曜日・日曜日および日本の祝日 (`holiday_jp`) に該当する場合、**直前の営業日（平日）へ自動前倒し算出**して振込予定日 (`scheduledPayDate`) とする。

###### 3.3 経費モジュール連動（個人立替金一括合算・消込リレー）
* **立替合算計算**: 経費モジュールが有効化され、かつ1人法人「給与同時精算モード」の場合、該当月時点の未精算個人立替経費 (`isReimbursable == true` かつ `settlementStatus == unsettled`) を自動集計し、給与明細の `reimbursedExpenseTotal` に加算する。
* **一斉消込刻印 (`settlementId`)**: 給与が `paid`（支払完了）へ遷移した際、合算された全立替経費のステータスを `settled`（精算済）へ一括更新し、給与連携ID (`linkedSalaryId`) および一意の精算バッチID (`settlementId`) を刻印する。

###### 3.4 年末調整結果の還流加算
* 12月支給給与において、年末調整モジュールで確定した過不足額（+還付額 / -徴収額）を給与明細の `yearEndTaxAdjustment` 欄へ自動反映する。

---

##### 4. ステータス遷移 ＆ 確定ガード

###### 4.1 3ステップ状態遷移 (`PayrollStepStatus`)

| ステータスコード | 表示ラベル | 概要 ＆ 操作権限 |
| ------ | ------ | ------ |
| `planned` | 計画 | 当月給与の試算・調整可能状態。基本給・控除額の個別補正が可能。 |
| `reserved` | 振込予約 | 銀行振込手続き・予約を完了した状態。 |
| `paid` | 支払完了 | 支給確定・振込完了状態。**金額編集を完全ロック**し、経費一斉消込および会計仕訳を確定起票。 |

###### 4.2 バリデーション ＆ 下限ガード
* **差引支給額下限ガード**: `総支給額 - 控除合計 + 立替経費合算 + 年調調整額 < 0` となる確定処理（マイナス支給）をブロックし警告を表示する。
* **ロールバック (確定取消) フック**: `admin` 権限により `paid` から `planned` へ戻す場合、紐づく立替経費の消込を一括解除（`unsettled` へ復帰）し、起票済み会計仕訳を安全に相殺取消する。

---

##### 5. OS ローカル通知連携 (`PayrollNotificationHandler`)

* **未精算経費チェックリマインド (Notification ID: 3001)**: 給与支払日の **5日前の朝 08:00** に、未精算の個人立替経費が存在する場合「給与支払日が近づいています。未精算の立替経費を確認・精算してください」というローカル通知を発火する。

---

##### 6. 明細データモデル設計 (payroll_model.dart / vault_payroll)

```dart
/// 👔 給与ステータス
enum PayrollStatus {
  planned('planned', '計画'),
  reserved('reserved', '振込予約'),
  paid('paid', '支払完了');

  const PayrollStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 👔 給与明細モデル (PayrollRecord - BaseRecord V3 準拠)
class PayrollRecord implements BaseRecord {
  @override
  final String id;                  // UUID (例: PAY-202612)
  @override
  final String displayCode;         // 表示コード (例: PAY-202612)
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

  final String monthKey;            // YYYY-MM
  final double baseSalary;          // 基本給・役員報酬
  final double allowances;          // 各種手当
  final double socialInsurance;     // 社会保険料控除
  final double incomeTax;           // 源泉所得税控除
  final double residentTax;         // 住民税控除
  final double reimbursedExpenseTotal; // 合算立替経費総額
  final double yearEndTaxAdjustment;  // 年末調整過不足額 (+還付 / -徴収)
  final DateTime scheduledPayDate;  // 前倒し補正後支払日
  final PayrollStatus payrollStatus; // 3ステップステータス
  final String? settlementId;       // 経費消込バッチID
  final String? memo;               // メモ

  PayrollRecord({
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
    required this.monthKey,
    required this.baseSalary,
    this.allowances = 0.0,
    this.socialInsurance = 0.0,
    this.incomeTax = 0.0,
    this.residentTax = 0.0,
    this.reimbursedExpenseTotal = 0.0,
    this.yearEndTaxAdjustment = 0.0,
    required this.scheduledPayDate,
    this.payrollStatus = PayrollStatus.planned,
    this.settlementId,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// 額面総支給額
  double get grossPay => baseSalary + allowances;

  /// 控除合計額
  double get totalDeductions => socialInsurance + incomeTax + residentTax;

  /// 差引手取支給額 (手取り = 額面 - 控除 + 立替精算 + 年調調整)
  double get netPay => grossPay - totalDeductions + reimbursedExpenseTotal + yearEndTaxAdjustment;
}
```
