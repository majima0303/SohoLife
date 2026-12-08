# SOHO LIFE 仕様書 08：納税モジュール確定仕様書 (spec_tax_payment-v3.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、先祖返り防止バックアップ）は `spec_core-v3.md` を参照のこと。

#### 🏛️ 納税モジュール (features/tax_payment/) 【Phase 7 確定仕様】

運営形態（1人法人 vs 個人事業主）に応じた税目・納付スケジュールの自動切替、源泉所得税納期特例 (7/10・翌1/20) 対応、システム仮算出額 vs 実納付額の乖離表示、納付確定時の会計元帳・通帳ビュー自動出金反映、および納税資金引当リマインダーを備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態別動的適合

###### 1.1 運営形態モード別 税目・スケジュール自動制御
* **1人法人モード (`BusinessMode.corporate`)**:
  * 法人税・地方法人税（中間納付・確定申告納付）
  * 消費税および地方消費税（中間納付・確定申告納付）
  * 法人住民税・法人事業税
  * **源泉所得税**: 毎月納付 または **納期特例（7月10日・翌年1月20日）** 固定スケジュール
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  * 申告所得税（予定納税・確定申告 3月15日）
  * 消費税（確定申告 3月31日）
  * 個人住民税（6月・8月・10月・1月）
  * 個人事業税（8月・11月）

###### 1.2 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、次回納付期限直前（30日前〜当月）のタスクをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで納税スケジュール表や金額表示の視認性を確保する。
* **等幅フォント (Monospace) 徹底**: 納付期限日、仮算出税額、実納付額、乖離額、管理コード (`displayCode` / 例: `TAX-2026-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 納税明細レコードは `id`, `displayCode`, `tenantId`, `userId`, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

##### 2. カード表示項目 (TaxPaymentHomeCard / CockpitModuleCard 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 30日以内に納付期限到来かつ未納付 `isPaid == false`）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `🏛️ 納税管理 // 次回納付期限`
* **メイン数値**: 次回納付予定額（例: `¥150,000` 等幅 Monospace）
* **アコーディオン部**:
  * 納付カウントダウンバッジ（例: `あと12日` フライトオレンジ強調）
  * 直近納付スケジュール行: 税目名称、納付期限日、システム仮算出額、実納付額
  * 右下詳細リンク: `[ 納税管理詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 納付完了の登録 ＞ ]` クイックアクション

---

##### 3. 業務要件・システム仮算出・納付確定会計連動

###### 3.1 税額試算 ＆ 実納付額との乖離表示
* **システム仮算出エンジン**: 会計モジュール・給与モジュールから試算された概算税額を自動セットする。
* **実納付額入力 ＆ 乖離計算**: 納付登録シートにて、税務署・自治体からの確定納付書に基づく「実納付額 (`actualTaxAmount`)」を入力した際、システム仮算出額との差額（乖離額）を自動算出して画面表示する。

###### 3.2 納付完了 (`isPaid: true`) 時の会計モジュール元帳自動反映
* **出金仕訳の自動起票**: 納税シートにて「納付完了」スイッチを ON にして保存した際、システムが自動的に会計モジュール（`LedgerSynthesisService`）へ出金仕訳（借方: 各租税公課・未払法人税等 / 貸方: 預金・現金等）を1バッチとして反映する。
* **通帳ビュー連携**: 会計モジュールの通帳ビュー (`AnnualLedgerSheet`) の該当月の出金行へ納付実績金額が即座に反映され、完了後の金額修正を確定ロックする。

---

##### 4. 明細データモデル設計 (tax_payment_model.dart / vault_tax_payment)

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

/// 🏛️ 納税明細モデル (TaxPaymentRecord - BaseRecord V3 準拠)
class TaxPaymentRecord implements BaseRecord {
  @override
  final String id;                  // UUID (例: TAX-2026-01)
  @override
  final String displayCode;         // 表示コード (例: TAX-2026-01)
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

  final TaxCategory taxCategory;    // 税目区分
  final String targetPeriod;        // 対象期間 (例: "2026年度 確定" / "2026年 納期特例1期")
  final DateTime dueDate;           // 納付期限日
  final double estimatedTaxAmount;  // システム仮算出税額
  final double actualTaxAmount;     // 実納付額
  final bool isPaid;                // 納付完了フラグ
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
    required this.taxCategory,
    required this.targetPeriod,
    required this.dueDate,
    this.estimatedTaxAmount = 0.0,
    this.actualTaxAmount = 0.0,
    this.isPaid = false,
    this.paidDate,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// 乖離額 (仮算出額 vs 実納付額)
  double get varianceAmount => actualTaxAmount - estimatedTaxAmount;
}
```
