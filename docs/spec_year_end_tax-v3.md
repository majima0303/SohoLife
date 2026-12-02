# SOHO LIFE 仕様書 07：年末調整モジュール確定仕様書 (spec_year_end_tax-v3.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、先祖返り防止バックアップ）は `spec_core-v3.md` を参照のこと。

#### 📑 年末調整モジュール (features/year_end_tax/) 【Phase 6 確定仕様】

暦年（1月1日〜12月31日）固定集計、給与モジュール連動の収入・源泉税自動引用、法定控除上限キャップ自動適用、年調年税額算出、過不足額（還付・徴収）の12月給与および源泉所得税納付への自動還流、および二重還流防止確定ロックを備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 暦年固定原則

###### 1.1 暦年 (1月〜12月) 強制固定の原則
* **決算月独立性**: 1人法人モード時の決算月設定（例: 3月決算等）に関わらず、年末調整の集計対象期間は**常に暦年（該当年の 1月1日〜12月31日、`yearKey: "YYYY"`）で厳格に固定**する。

###### 1.2 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、年末調整手続き期間（11月〜1月）の未完了タスクをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで入力フォームや税額計算結果の視認性を保持する。
* **等幅フォント (Monospace) 徹底**: 支払総額、社会保険料控除額、源泉徴収税額、控除額、年調年税額、過不足額（例: `+¥15,000` 還付 / `-¥5,000` 徴収）はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 年末調整レコードは `id`, `displayCode`, `tenantId`, `userId`, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

##### 2. カード表示項目 (YearEndTaxHomeCard / CockpitModuleCard 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 11月〜1月で年調未確定 `isConfirmed == false`）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `📑 年末調整 // 対象年: YYYY年`
* **メイン数値**: 年調過不足（還付・徴収）予定額（例: `+¥15,000` 等幅 Monospace）
* **アコーディオン部**:
  * ステータスバッジ（`未着手` / `計算済` / `確定・還流済`）
  * 収入・税額サマリー行: 支払総額 (給与+賞与)、社会保険料控除額、源泉徴収税額、算定年税額
  * 右下詳細リンク: `[ 年末調整詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 控除入力・税額計算へ ＞ ]` クイックリンク

---

##### 3. 業務要件・法定控除上限・給与・納税還流ロジック

###### 3.1 収入 ＆ 源泉徴収税額の自動集計
* **給与モジュール連動**: 給与モジュールが有効化されている場合、該当暦年（1〜12月）の給与明細データから「支払総額 (`totalGrossIncome`)」「社会保険料控除額 (`totalSocialInsurance`)」「既源泉徴収税額 (`totalWithheldTax`)」を1タップで自動集計・引用する。給与モジュール OFF 時は手入力フォームへ自動切り替わる。

###### 3.2 法定控除上限キャップ自動適用
* **基礎控除**: 年間合計所得金額に応じた基礎控除額（最大48万円）の自動適用。
* **生命保険料控除**: 新生命保険料・旧生命保険料・介護医療保険料・個人年金保険料の支払額に対し、法定上限キャップ（最大12万円）を自動適用。
* **地震保険料控除**: 支払額に対し法定上限キャップ（最大5万円）を自動適用。
* **小規模企業共済等掛金控除 (iDeCo等)**: 全額控除を自動適用。
* **配偶者控除・扶養控除・住宅ローン控除**: 入力値に基づく各種控除額の算出。

###### 3.3 算定年税額 ＆ 過不足額（還付・徴収）算出
* `課税給与所得金額 ＝ 支払総額 − 給与所得控除`
* `算出所得税額 ＝ (課税給与所得金額 − 各種控除合計) × 税率 − 控除額`
* `年調年税額 ＝ 算出所得税額 × 102.1% (復興特別所得税含む)`
* `過不足額 (調整額) ＝ 既源泉徴収税額 − 年調年税額` （プラスの場合は還付、マイナスの場合は追加徴収）

###### 3.4 12月給与 ＆ 1月納期特例 (源泉税納付) への還流・確定ロック
* **`[ 12月給与・納税へ反映（確定ロック） ]` アクション**:
  * **給与モジュールへ還流**: 12月支給給与明細の `yearEndTaxAdjustment` へ過不足額を自動加算（手取り額増減）。
  * **納税モジュールへ還流**: 翌年1月20日納期の源泉所得税納期特例納付額に対し、過不足額を相殺反映。
* **二重還流防止ロック (`isConfirmed: true`)**: 還流完了後は該当年度の年末調整データを確定ロックし、二重加算・相殺を不整合なく完全にブロックする。

---

##### 4. 明細データモデル設計 (year_end_tax_model.dart / vault_year_end_tax)

```dart
/// 📑 年末調整明細モデル (YearEndTaxRecord - BaseRecord V3 準拠)
class YearEndTaxRecord implements BaseRecord {
  @override
  final String id;                  // UUID (例: YET-2026)
  @override
  final String displayCode;         // 表示コード (例: YET-2026)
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

  final String yearKey;             // 対象暦年 (YYYY)
  final double totalGrossIncome;    // 1〜12月支給総額 (給与+賞与)
  final double totalSocialInsurance;// 1〜12月社会保険料控除累計
  final double totalWithheldTax;    // 1〜12月既源泉徴収税額累計
  final double lifeInsuranceDeduction;   // 生命保険料控除 (上限12万自動キャップ)
  final double earthquakeInsuranceDeduction; // 地震保険料控除 (上限5万自動キャップ)
  final double idecoDeduction;      // iDeCo・小規模企業共済掛金控除
  final double spouseAndDependentDeduction; // 配偶者・扶養控除
  final double housingLoanTaxCredit;// 住宅ローン特別控除
  final double calculatedAnnualTax; // 算出年調年税額
  final double adjustmentAmount;    // 過不足調整額 (+還付 / -徴収)
  final bool isConfirmed;           // 給与・納税還流確定ロックフラグ
  final String? memo;               // メモ

  YearEndTaxRecord({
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
    required this.yearKey,
    this.totalGrossIncome = 0.0,
    this.totalSocialInsurance = 0.0,
    this.totalWithheldTax = 0.0,
    this.lifeInsuranceDeduction = 0.0,
    this.earthquakeInsuranceDeduction = 0.0,
    this.idecoDeduction = 0.0,
    this.spouseAndDependentDeduction = 0.0,
    this.housingLoanTaxCredit = 0.0,
    this.calculatedAnnualTax = 0.0,
    this.adjustmentAmount = 0.0,
    this.isConfirmed = false,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();
}
```
