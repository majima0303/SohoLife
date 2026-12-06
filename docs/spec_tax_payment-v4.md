### SOHO LIFE 仕様書 08：納税モジュール確定仕様書 (`spec_tax_payment-v4.md`)
* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、8領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、設定画面一元管理型OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v5.md` を参照のこと。

---

###### 🏛️ 納税モジュール (`features/tax_payment/`) 【Phase 7 確定仕様】
運営形態（1人法人 vs 個人事業主）に応じた**「中間納税・予定納税 ➔ 期末・確定納税」の2段階前提**の税目・納付スケジュール自動生成、前年度確定税額に基づく中間納税の自動判定・算出（対象外時は「該当なし」選択によるグレーアウト表示）、**所得金額800万円を境目とする法人2段階税率（軽減税率・本則税率）および個人超過累進税率を組み込んだシステム仮算出エンジン（資金引当用参考値・税率変更可能）** vs 申告書確定税額（通帳完全一致用）の乖離表示、中間納付・決算未払計上・翌期納付の2段階複式簿記仕訳合成、および設定画面カスタマイズ可能な納税リマインド通知を備えた完全独立モジュール（※PDF帳票出力機能は非搭載）。

---

###### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態別動的適合
###### 1.1 運営形態モード別 2段階納税・定期納付スケジュール自動制御
* **1人法人モード (`BusinessMode.corporate`)**:
  * **法人税・地方法人税**（2段階：①中間納付［前年度確定法人税額20万円超時、決算開始6ヶ月後＋2ヶ月］ / ②期末確定申告納付［決算月末から2ヶ月後］）
  * **消費税および地方消費税**（2段階：①中間納付［前年度確定消費税額48万円超時］ / ②期末確定申告納付［本則課税 / 2割特例 / 簡易課税 / 免税事業者に対応］）
  * **法人住民税・法人事業税**（2段階：①中間納付［法人税中間納付該当時］ / ②期末確定申告納付）
  * **源泉所得税（定期納付）**: 毎月納付（翌月10日）または **納期特例（7月10日・翌年1月20日）** 自動スケジュール（会計の源泉預り金仕訳および `vault_year_end_tax` の年調還付/徴収額と自動連動）
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  * **申告所得税**（2段階：①予定納税［前年基準額15万円以上時、第1期 7/31・第2期 11/30］ / ②確定申告［翌年3月15日］）
  * **消費税**（2段階：①中間納付［前年確定消費税額48万円超時、8/31］ / ②確定申告［翌年3月31日］）
  * **個人住民税（定期納付）**: 普通徴収 4期分割（6月・8月・10月・翌1月）
  * **個人事業税（定期納付）**: 第1期 8月・第2期 11月

###### 1.2 法定納付期限の土日祝「後ろ倒し（翌営業日）」自動補正 (`BusinessDayHelper` 連携)
* 国税通則法・地方税法に準拠し、各税目の法定基準日が土曜日・日曜日および日本の祝日に該当する場合、**自動的に直後の営業日（平日）へ後ろ倒し補正**した日付を納付期限 (`dueDate`) として算出・表示する。

###### 1.3 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、リマインド期間到来かつ有効・未納付のタスクをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで納税スケジュール表・グレーアウト状態・金額表示の視認性を確保する。
* **等幅フォント (Monospace) 徹底**: 納付期限日、システム仮算出額、確定・実納付額、乖離額、管理コード (`displayCode` / 例: `TAX-2026-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 納税明細レコードは `id`, `displayCode`, `tenantId`, `userId`, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

###### 2. カード表示項目 (`TaxPaymentHomeCard` / `CockpitModuleCard` 準拠)
* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 通知設定日数以内に納付期限到来かつ有効 `isApplicable == true` かつ未納付 `isPaid == false`）時は枠線をフライトオレンジ (`0xFFF18F01, 1.5pt`) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `🏛️ 納税管理 // 次回納付期限`
* **メイン数値**: 次回納付予定額（確定税額入力済みの場合は `actualTaxAmount`、未確定時は参考値 `estimatedTaxAmount` を等幅 Monospace 表示）
* **アコーディオン部**:
  * 納付カウントダウンバッジ（例: `あと12日` フライトオレンジ強調）
  * 直近納付スケジュール行: 税目名称、区分（中間／期末／定期）、納付期限日（後ろ倒し補正済）、システム仮算出額（参考値）、確定・実納付額
  * 右下詳細リンク: `[ 納税管理詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 申告確定額の入力・納付登録 ＞ ]` クイックアクション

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
会計モジュールの当期累計課税所得見込（`taxableIncome = max(0, PL税引前利益)`）から納税資金引当用の参考値を試算する。基本税率は法定標準値をプリセットし、設定画面（`TaxPaymentSettingsSection`）から変更可能とする。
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
     * 課税事業所得 ＝ `max(0, PL事業利益 - 青色申告特別控除[初期値 650,000円] - 基礎控除)`
     * 超過累進税率（5%〜45%・速算控除適用）× `1.021`（復興特別所得税2.1%込）を `TaxRoundingHelper.floorToUnit(..., 100)` で試算（または任意の概算税率プリセット指定可）。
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
* **納税リマインド通知 (Notification ID: `5001`)**:
  * 初期設定: 納付期限（後ろ倒し補正後）の **`10` 営業日前（`BusinessDayHelper` 基準）** から納付期限当日まで毎日朝 `08:00` に発火（設定画面から営業日数・時刻・ON/OFFを自由に変更可能）。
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

  const TaxPaymentSettings({
    this.autoPrefix = 'TAX-',
    this.isSpecialWithholdingProvision = true,
    this.autoReflectToAccounting = true,
    this.reminderBusinessDaysBefore = 10,
    this.corporateTaxRateUnder8M = 15.0,
    this.corporateTaxRateOver8M = 23.2,
    this.corporateInhabitantTaxRate = 7.0,
    this.corporateEqualizationTax = 70000.0,
    this.personalBlueReturnDeduction = 650000.0,
    this.simplifiedConsumptionRatio = 50.0,
  });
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
    this.isApplicable = true,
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
