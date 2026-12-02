# SOHO LIFE 仕様書 08：納税モジュール確定仕様書 (`spec_tax_payment-v4.md`)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、設定画面一元管理型OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v4.md` を参照のこと。

---

#### 🏛️ 納税モジュール (`features/tax_payment/`) 【Phase 7 確定仕様】

運営形態（1人法人 vs 個人事業主）に応じた税目・納付スケジュールの自動生成、`holiday_jp` 連動による法定納付期限の土日祝「後ろ倒し（翌営業日）」自動補正、源泉所得税納期特例（7/10・翌1/20）および中間納付・予定納税対応、システム仮算出税額（資金引当用参考値） vs 申告書確定税額（通帳完全一致用）の乖離表示、中間納付・決算未払計上・翌期納付の2段階複式簿記仕訳合成、および設定画面カスタマイズ可能な納税リマインド通知を備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態別動的適合

###### 1.1 運営形態モード別 税目・スケジュール自動制御
* **1人法人モード (`BusinessMode.corporate`)**:
  * **法人税・地方法人税**（中間納付・確定申告納付：決算月末から2ヶ月後）
  * **消費税および地方消費税**（中間納付・確定申告納付：本則課税 / 2割特例 / 簡易課税 / 免税事業者に対応）
  * **法人住民税・法人事業税**（中間納付・確定申告納付）
  * **源泉所得税**: 毎月納付（翌月10日）または **納期特例（7月10日・翌年1月20日）** 自動スケジュール
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  * **申告所得税**（予定納税 第1期7/31・第2期11/30、確定申告 翌年3月15日）
  * **消費税**（中間納付・確定申告 翌年3月31日）
  * **個人住民税**（普通徴収 4期分割：6月・8月・10月・翌1月）
  * **個人事業税**（第1期 8月・第2期 11月）

###### 1.2 法定納付期限の土日祝「後ろ倒し（翌営業日）」自動補正 (`holiday_jp` 連携)
* 国税通則法・地方税法に準拠し、各税目の法定基準日が土曜日・日曜日および日本の祝日（`holiday_jp`）に該当する場合、**自動的に直後の営業日（平日）へ後ろ倒し補正**した日付を納付期限 (`dueDate`) として算出・表示する。

###### 1.3 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、リマインド期間到来かつ未納付のタスクをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで納税スケジュール表や金額表示の視認性を確保する。
* **等幅フォント (Monospace) 徹底**: 納付期限日、システム仮算出額、確定・実納付額、乖離額、管理コード (`displayCode` / 例: `TAX-2026-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 納税明細レコードは `id`, `displayCode`, `tenantId`, `userId`, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

##### 2. カード表示項目 (`TaxPaymentHomeCard` / `CockpitModuleCard` 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 通知設定日数以内に納付期限到来かつ未納付 `isPaid == false`）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `🏛️ 納税管理 // 次回納付期限`
* **メイン数値**: 次回納付予定額（確定税額入力済みの場合は `actualTaxAmount`、未確定時は参考値 `estimatedTaxAmount` を等幅 Monospace 表示）
* **アコーディオン部**:
  * 納付カウントダウンバッジ（例: `あと12日` フライトオレンジ強調）
  * 直近納付スケジュール行: 税目名称、納付期限日（後ろ倒し補正済）、システム仮算出額（参考値）、確定・実納付額
  * 右下詳細リンク: `[ 納税管理詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 申告確定額の入力・納付登録 ＞ ]` クイックアクション

---

##### 3. 業務要件・参考値試算・申告書確定・2段階仕訳合成ロジック

###### 3.1 システム仮算出額（参考値） vs 申告書確定税額（通帳一致方針）
* **システム仮算出エンジン（資金引当用の参考値）**:
  * **源泉所得税**: 給与モジュール（`vault_payroll`）の対象期間内の源泉所得税控除累計 ＋ 年末調整還付・徴収差額を自動集計（参考値として自動セット）。
  * **消費税**: 会計モジュールの仮受消費税・仮払消費税から、設定された課税区分（本則課税 / 2割特例 / 簡易課税 / 免税）に応じた概算額を自動試算（参考値）。
  * **法人税・所得税等**: 会計モジュールの当期累計損益から概算税率で納税資金引当用の参考値を試算。
* **申告書確定額の登録による通帳完全一致方針**:
  * システム仮算出額はあくまで**納税資金確保のための参考値**とし、最終的には確定申告書・納税通知書・納付書で確定した税額をユーザーが **`actualTaxAmount`（確定・実納付税額）** として登録することで、1円単位の誤差もなく実際の通帳引き落とし額と完全一致させる（仮算出額との差額は `varianceAmount` 乖離額として画面表示）。

###### 3.2 決算未払計上 ＆ 納付完了時の複式簿記仕訳合成 (`LedgerSynthesisService` 連携)
1. **法人税・地方法人税・法人住民税・法人事業税（1人法人・2段階仕訳）**:
   * **① 中間納付完了時（`paymentType == interim` かつ `isPaid == true`、`paidDate` 基準）**:
     `借方：仮払法人税等 100,000 ／ 貸方：普通預金 100,000`
   * **② 決算確定時（`isTaxConfirmed == true`、決算期末日 `fiscalClosingDate` 基準）**:
     年税額（例: 300,000円）から同年度の中間納付額（100,000円）を差し引いた確定残額（200,000円）を未払計上する。
     `借方：法人税、住民税及び事業税 300,000 ／ 貸方：仮払法人税等 100,000 ・ 未払法人税等 200,000`
   * **③ 確定申告・翌期納付完了時（`paymentType == finalReturn` かつ `isPaid == true`、`paidDate` 基準）**:
     `借方：未払法人税等 200,000 ／ 貸方：普通預金 200,000`
2. **その他の税目の納付完了時（`isPaid == true`、`paidDate` 基準）**:
   * **源泉所得税の納付**: `借方：預り金（源泉所得税） ／ 貸方：普通預金`
   * **消費税の納付**: 中間納付は `仮払消費税`、確定納付は決算時 `未払消費税等` 消込（または税込経理時 `租税公課`）で自動合成。
   * **個人事業主の所得税・個人住民税の納付**: 事業経費にならないため `借方：事業主貸 ／ 貸方：普通預金` で自動合成（個人事業税のみ `借方：租税公課 ／ 貸方：普通預金`）。
* **過年度ロック (`closedFiscalYears`) 連動**: 仕訳発生日（決算日または `paidDate`）が繰越確定済みの年度に属する場合は、金額修正・納付取り消しを完全ブロックする。

---

##### 4. 設定画面一元管理型 OS ローカル通知連携 (`NotificationRuleConfig`)

* **機能別リマインド設定の柔軟カスタマイズ**:
  * 通知タイミングは固定値とせず、設定画面の「通知・リマインド設定」セクション（`NotificationRuleConfig`）から機能ごとにユーザーが自由に変更可能とする。
  * **納税リマインド通知 (Notification ID: `5001`)**:
    * 初期設定: 納付期限（後ろ倒し補正後）の **「14日前（カレンダー日）」** および **「3営業日前（`holiday_jp` 除く）」** の朝 08:00 に発火（設定画面から日数・営業日基準・ON/OFFを自由に変更可能）。
    * 対象税目が `isPaid == true`（納付完了）となった時点で予約通知を自動キャンセルする。
---

##### 5. 明細データモデル設計 (`tax_payment_model.dart` / `vault_tax_payment`)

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

/// 🏛️ 納付区分 Enum (中間・予定 vs 確定・本納付)
enum TaxPaymentType {
  interim('interim', '中間納付・予定納税'),
  finalReturn('finalReturn', '確定申告・本納付'),
  periodic('periodic', '定期納付（源泉税・住民税等）');

  const TaxPaymentType(this.code, this.label);
  final String code;
  final String label;
}

/// 🏛️ 納税明細モデル (TaxPaymentRecord - BaseRecord V3 準拠)
class TaxPaymentRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID
  @override
  final String displayCode;         // 管理コード (例: TAX-2026-01)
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

  final int targetFiscalYear;       // 対象会計年度 (例: 2026)
  final TaxCategory taxCategory;    // 税目区分
  final TaxPaymentType paymentType; // 納付区分 (interim / finalReturn / periodic)
  final String targetPeriod;        // 対象期間ラベル (例: "2026年3月期 確定" / "2026年 納期特例1期")
  final DateTime dueDate;           // 法定納付期限日 (土日祝後ろ倒し補正済)
  final DateTime? fiscalClosingDate;// 決算期末日 (決算未払計上仕訳の発生日基準)

  // 税額・中間控除・確定額
  final double estimatedTaxAmount;  // システム仮算出税額 (資金引当用の参考値)
  final double annualConfirmedTax;  // 申告書確定 年税額総額 (例: 300,000)
  final double interimDeductedTax;  // 控除済み中間納付額 (例: 100,000)
  final double actualTaxAmount;     // 確定・実納付税額 (例: 200,000 / 通帳一致用)
  final bool isTaxConfirmed;        // 申告書確定フラグ (true時に決算未払計上仕訳を合成)

  // 納付実行ステータス
  final bool isPaid;                // 納付完了フラグ (true時に預金出金仕訳を合成)
  final DateTime? paidDate;         // 実際納付日
  final String? memo;               // メモ

  TaxPaymentRecord({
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
    required this.targetFiscalYear,
    required this.taxCategory,
    this.paymentType = TaxPaymentType.periodic,
    required this.targetPeriod,
    required this.dueDate,
    this.fiscalClosingDate,
    this.estimatedTaxAmount = 0.0,
    this.annualConfirmedTax = 0.0,
    this.interimDeductedTax = 0.0,
    this.actualTaxAmount = 0.0,
    this.isTaxConfirmed = false,
    this.isPaid = false,
    this.paidDate,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// 乖離額 (参考値 vs 確定・実納付額)
  double get varianceAmount => actualTaxAmount - estimatedTaxAmount;
}
```
