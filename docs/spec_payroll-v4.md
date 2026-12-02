# SOHO LIFE 仕様書 04：給与モジュール確定仕様書 (`spec_payroll-v4.md`)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v4.md` を参照のこと。

---

#### 👔 給与モジュール (`features/payroll/`) 【Phase 3 確定仕様】

1人法人モード専用の役員報酬・従業員給与の支給計算、ユーザー別固定控除・住民税12ヶ月分事前マスタ、対象年月選択による支払日自動算出（`holiday_jp` 土日祝前倒し補正）、3ステップステータス遷移（計画→振込予約→支払完了）、ユーザー選択式の立替経費合算・一斉消込（将来承認ルート用 `targetPayrollMonth` 拡張枠組み付き）、支払日7営業日前ローカル通知、給与支払明細書PDF動的生成、および過年度ロックを備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態・権限規則

###### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未支払タスク・7営業日前リマインド・支給額下限警告をフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで視認性と配色を動的最適化する。
* **等幅フォント (Monospace) 徹底**: 総支給額、各種社会保険料・税額控除、立替経費精算額、年末調整還流額、差引支給額、振込予定日、管理コード (`displayCode` / 例: `PAY-202612`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての給与明細レコードおよびユーザー別給与マスタは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

###### 1.2 運営形態モード別の振る舞い（個人事業主モード時は完全非表示）
* **1人法人モード (`BusinessMode.corporate`)**: 役員報酬・従業員給与の計算、社会保険料控除、立替経費の給与合算精算、年末調整還流がすべて有効。
* **個人事業主モード (`BusinessMode.soleProprietor`)**: 事業主自身に給与の概念が存在しないため、設定画面のモジュールトグル状態に関わらず、**スタート画面（ホームカード）および設定画面から給与モジュールを自動的に完全非表示**とする（過去の入力データがある場合は `vault_payroll` に安全に保持され、1人法人モードへ戻すと再表示される）。

###### 1.3 マルチユーザー前提と将来拡張スコープ
* **現行フェーズ（1人法人・小規模運用）**: 給与明細の作成・確定（`paid`）は給与担当者権限（`admin` / `accountant`）が行い、立替経費の登録および給与合算対象の選択は各ユーザー（オーナー）が行う運用とする。
* **将来拡張（経費申請・承認フロー対応）**: 将来的に経費精算に「申請 ➔ 承認ルート」を導入する際は、経費申請時点で「対象となる給与支払月（`targetPayrollMonth`: 例 `2026-12`）」を指定し、承認済みとなった経費が該当月の給与明細へ自動キューイングされる運用へ拡張する。

---

##### 2. カード表示項目 (`PayrollHomeCard` / `CockpitModuleCard` 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 支払予定日到来かつ未支払 `payrollStatus != paid`、または支払7営業日前以内で未精算立替経費が存在）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `👔 給与管理 // 今月の給与`
* **メイン数値**: 今月の差引手取支給額（例: `¥450,000` 等幅 Monospace）
* **アコーディオン部**:
  * 3ステップステータスバッジ（`planned` 計画 / `reserved` 振込予約 / `paid` 支払完了）
  * 内訳サマリー行: 役員報酬・基本給、社会保険料合計、源泉所得税・住民税、立替経費合算額、年末調整還付・徴収額
  * 右下詳細リンク: `[ 給与詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ ＋ 給与明細作成 / 確定手続き ＞ ]` クイックアクション

---

##### 3. 業務要件・ユーザー別控除マスタ・支給計算ロジック

###### 3.1 ユーザー別給与・控除事前マスタ (`UserPayrollMaster` / `vault_payroll`)
ユーザー（`targetUserId`）ごとに以下の基本支給額・控除額を事前登録し、毎月の給与明細作成時に自動引用する。
* **基本支給項目**: 役員報酬 (`baseSalary`)、各種手当 (`allowances`)。
* **社会保険料（個別項目登録）**:
  * 健康保険料 (`healthInsurance`)
  * 介護保険料 (`nursingCareInsurance`)
  * 厚生年金保険料 (`welfarePension`)
  * 雇用保険料 (`employmentInsurance`)
* **住民税 12ヶ月分事前登録 (`residentTaxByMonth`)**:
  * 毎年6月改定（6月〜翌年5月）の住民税特別徴収税額通知書に対応し、**1月〜12月の各月ごとの住民税額（`Map<int, double>`）を12ヶ月分まとめて事前登録**できる（6月のみ端数で金額が異なるケースに完全対応）。
* **源泉所得税 (`defaultIncomeTax`)**: 役員報酬の定期同額源泉徴収税額を事前登録。
* **年間12ヶ月分一括生成 ＆ 未来月反映ガード**:
  * 年度開始時に12ヶ月分の給与枠（`planned`）を一括生成可能。
  * マスタや当月明細を変更した際は「当月のみ更新」または「未来の未支払（`planned` / `reserved`）明細へ一括反映」を選択する確認ダイアログを表示し、すでに `paid`（支払完了）となっている月は保護ロックする。

###### 3.2 年月選択による支給日自動確定 ＆ 土日祝前倒し補正 (`holiday_jp` 連携)
* **年月選択完結UI**: 給与作成・編集モーダルでは**「対象年月（`monthKey`: `YYYY-MM`）」を選択するだけ**で、設定画面の支払日ルール（例: 当月25日払い / 翌月10日払い / 末日払い）から支給予定日 (`scheduledPayDate`) が自動算出される（個別のカレンダーピッカー操作不要）。
* **土日祝前倒し補正**: 算出された支給日が土曜日・日曜日および日本の祝日（`holiday_jp`）に該当する場合、**直前の営業日（平日）へ自動前倒し算出**して確定する。

###### 3.3 経費モジュール連動（ユーザー選択式合算 ＆ 一斉消込）
* **ユーザー選択式合算UI**: 1人法人モードかつ経費モジュール ON の場合、給与明細の編集・確定画面に「起動時点で未精算（`isReimbursable == true && !isSettled`）となっている立替経費リスト」を表示する。ユーザーはチェックボックスで**今回の給与で精算する経費を個別に選択（または一括選択）**でき、選択された経費の合計額が `reimbursedExpenseTotal` に自動加算される。
* **一斉消込刻印 (`settlementId`)**: 給与が `paid`（支払完了）へ遷移した瞬間、選択・合算された全立替経費のステータスを `settled`（精算済）へ一括更新し、給与ID（`linkedSalaryId`）および一意の精算バッチID（`settlementId`）を刻印してロックする。

###### 3.4 年末調整結果の還流加算
* 12月支給給与において、年末調整モジュールで確定した過不足額（+還付額 / -徴収額）を `yearEndTaxAdjustment` 欄へ自動反映する。

---

##### 4. ステータス遷移・確定ロック・帳票PDF出力

###### 4.1 3ステップ状態遷移 (`PayrollStatus`)

| ステータスコード | 表示ラベル | 概要 ＆ ロック権限 |
| :--- | :--- | :--- |
| **`planned`** | 計画 | 試算・調整可能状態。支給額・控除額・合算する立替経費の選択が可能。 |
| **`reserved`** | 振込予約 | 銀行振込手続き・予約を完了した状態。 |
| **`paid`** | 支払完了 | 支給確定・振込完了状態。**給与明細の金額・立替経費の編集を完全ロック**し、経費一斉消込および会計仕訳を確定起票。 |

###### 4.2 バリデーション・過年度ロック・ロールバック制御
* **差引支給額下限ガード**: `総支給額 - 控除合計 + 立替経費合算 + 年調調整額 < 0` となるマイナス支給での確定をブロックし警告を表示する。
* **過年度ロック (`closedFiscalYears`) 連動**: 会計モジュールで年度末繰越が完了した確定年度（`closedFiscalYears`）に属する給与明細は、いかなる編集・ステータス変更・確定解除も完全にブロックする。
* **当期内の確定解除（ロールバック）フック**: 当期（未繰越年度）に限り、`admin` 権限により `paid` から `planned` へ戻すことが可能。実行時は紐づく立替経費の消込を一括解除（`unsettled` へ復帰）し、会計仕訳から除外する。

###### 4.3 給与支払明細書PDF出力 (`PayrollDocumentGenerator`)
* アセット同梱の日本語フォント（`Noto Sans JP` Regular / Bold）を使用し、確定済（または試算中）の給与明細からA4サイズの**「給与支払明細書」PDF**を動的生成・プレビュー・共有可能とする。
* 記載項目：支給対象年月、支払日、所属・氏名、勤怠サマリー、支給内訳（役員報酬・各種手当・総支給額）、控除内訳（健康保険・介護保険・厚生年金・雇用保険・源泉所得税・住民税・控除合計）、立替経費精算額、年末調整還付/徴収額、差引手取支給額。
---

##### 5. OS ローカル通知連携 (`PayrollNotificationHandler`)

* **支払日7営業日前の未精算経費リマインド (Notification ID: `3001`)**:
  * **発火タイミング**: 設定された給与支払予定日（土日前倒し補正後）から、土日および日本の祝日（`holiday_jp`）を除いて逆算した **「7営業日前の朝 08:00」**（銀行振込予約締め切り［支払5営業日前目安］に余裕を持って精算対象を確定させるため）。
  * **発火条件**: 1人法人モードかつ給与モジュール・経費モジュールが有効で、起動・判定時点で未精算の個人立替経費が存在する場合に発火する（対象経費が0件の場合は自動キャンセル）。
  * **通知文言**:
    * **タイトル**: `【未精算経費のお知らせ】`
    * **本文**: `給与支払日の7営業日前です。未精算の経費明細が存在します。振込予約の締め切り前に給与合算の対象を選択してください。`

---

##### 6. 明細データモデル設計 (`payroll_model.dart` / `vault_payroll`)

```dart
/// 👔 給与3ステータス
enum PayrollStatus {
  planned('planned', '計画'),
  reserved('reserved', '振込予約'),
  paid('paid', '支払完了');

  const PayrollStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 👔 ユーザー別給与・固定控除事前マスタ (UserPayrollMaster - BaseRecord V3 準拠)
class UserPayrollMaster implements BaseRecord {
  @override
  final String id;                  // マスタUUID
  @override
  final String displayCode;         // 管理コード (例: PMST-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 登録操作ユーザーID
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

  final String targetUserId;        // 対象社員・役員ユーザーID (1人法人時は 'owner')
  final String employeeName;        // 氏名 (給与支払明細書PDF印字用)
  final double defaultBaseSalary;   // 標準役員報酬・基本給
  final double defaultAllowances;   // 標準各種手当
  final double healthInsurance;     // 健康保険料
  final double nursingCareInsurance;// 介護保険料
  final double welfarePension;      // 厚生年金保険料
  final double employmentInsurance; // 雇用保険料
  final double defaultIncomeTax;    // 標準源泉所得税
  final Map<int, double> residentTaxByMonth; // 月別住民税 (1〜12月分事前登録用)

  UserPayrollMaster({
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
    required this.targetUserId,
    required this.employeeName,
    this.defaultBaseSalary = 0.0,
    this.defaultAllowances = 0.0,
    this.healthInsurance = 0.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 0.0,
    this.employmentInsurance = 0.0,
    this.defaultIncomeTax = 0.0,
    Map<int, double>? residentTaxByMonth,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        residentTaxByMonth = residentTaxByMonth ?? {
          for (int m = 1; m <= 12; m++) m: 0.0,
        };

  /// 社会保険料合計
  double get totalSocialInsurance =>
      healthInsurance + nursingCareInsurance + welfarePension + employmentInsurance;
}
/// 👔 給与明細モデル (PayrollRecord - BaseRecord V3 準拠)
class PayrollRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID
  @override
  final String displayCode;         // 管理コード (例: PAY-202612)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象社員・役員ユーザーID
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

  final String employeeName;        // 支給対象者氏名スナップショット
  final String monthKey;            // 支給対象年月 (YYYY-MM)
  final double baseSalary;          // 基本給・役員報酬
  final double allowances;          // 各種手当

  // 控除詳細項目
  final double healthInsurance;     // 健康保険料
  final double nursingCareInsurance;// 介護保険料
  final double welfarePension;      // 厚生年金保険料
  final double employmentInsurance; // 雇用保険料
  final double incomeTax;           // 源泉所得税控除
  final double residentTax;         // 住民税控除 (12ヶ月マスタより自動取得)
  final double otherDeductions;     // その他控除

  // 経費精算・年調連動
  final List<String> settledExpenseIds; // ユーザー選択により合算精算した経費IDリスト
  final double reimbursedExpenseTotal;  // 合算立替経費総額
  final double yearEndTaxAdjustment;    // 年末調整過不足額 (+還付 / -徴収)

  // 日付・ステータス
  final DateTime scheduledPayDate;  // 年月より自動算出＆土日前倒し補正後支払日
  final PayrollStatus payrollStatus;// 3ステップステータス (planned / reserved / paid)
  final String? settlementId;       // 経費一斉消込バッチID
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
    this.employeeName = '',
    required this.monthKey,
    required this.baseSalary,
    this.allowances = 0.0,
    this.healthInsurance = 0.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 0.0,
    this.employmentInsurance = 0.0,
    this.incomeTax = 0.0,
    this.residentTax = 0.0,
    this.otherDeductions = 0.0,
    List<String>? settledExpenseIds,
    this.reimbursedExpenseTotal = 0.0,
    this.yearEndTaxAdjustment = 0.0,
    required this.scheduledPayDate,
    this.payrollStatus = PayrollStatus.planned,
    this.settlementId,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        settledExpenseIds = settledExpenseIds ?? [];

  /// 額面総支給額
  double get grossPay => baseSalary + allowances;

  /// 社会保険料合計 (年末調整の社会保険料控除集計へ自動連携)
  double get socialInsuranceTotal =>
      healthInsurance + nursingCareInsurance + welfarePension + employmentInsurance;

  /// 控除合計額
  double get totalDeductions =>
      socialInsuranceTotal + incomeTax + residentTax + otherDeductions;

  /// 差引手取支給額 (手取り = 額面 - 控除 + 立替精算 + 年調調整)
  double get netPay =>
      grossPay - totalDeductions + reimbursedExpenseTotal + yearEndTaxAdjustment;
}
```
