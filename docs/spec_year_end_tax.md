# SOHO LIFE 仕様書 07：年末調整モジュール確定仕様書 (`spec_year_end_tax.md`)

* ※前提となる共通基盤規則（カラー、iOS UIルール、Vault仕様）は `spec_core.md` を参照のこと。

## 📑 年末調整モジュール (`features/year_end_tax/`) 【Phase 6】

暦年固定（1月1日〜12月31日）で年間給与・控除を自動集計し、過不足額を還流するモジュール。

---

### 1. カード表示項目 (`YearEndTaxHomeCard`)
* **タイトル**: `📑 年末調整 // 控除・還付計算`
* **メイン数値**: 還付/追加徴収差額（`+¥15,000` または `-¥5,000` Monospace）
* **アコーディオン部**: 控除入力完了ステータスバッジ、年間給与総額、社会保険料控除額。
* **常時アクションバー**: `[ 年調控除入力 ]` アクションボタン。
* **詳細画面リンク**: `[ 年調詳細・控えへ ＞ ]`

---

### 2. 明細データ項目 (`YearEndTaxRecord`)
* `year`: 適用暦年 (`int`, 1月〜12月固定)
* `totalGrossSalary`: 年間総支給額 (`double`, `vault_payroll` から自動集計)
* `socialInsuranceTotal`: 年間社会保険料 (`double`)
* `withholdingTaxTotal`: 年間源泉徴収税額 (`double`)
* **控除入力フィールド群**: `basicDeduction` (基礎), `employmentIncomeDeduction` (給与所得), `socialInsuranceDeduction` (社保), `smallBusinessDeduction` (小規模共済/iDeCo), `lifeInsuranceDeduction` (生命保険), `earthquakeInsuranceDeduction` (地震保険), `dependentDeduction` (扶養), `housingLoanDeduction` (住宅ローン)
* `finalTaxAmount`: 算出年調年税額 (`double`)
* `taxDifference`: 過不足額 (`withholdingTaxTotal - finalTaxAmount`)

---

### 3. 入力画面項目 (`YearEndTaxFormPage`)
* **給与自動集計サマリー**: `vault_payroll` の1〜12月給与データ読み込み結果表示。
* **国税庁計算式準拠控除フォーム**: 各種控除額入力 ＋ 証明書画像添付 (Base64)。
* **税額自動計算 ＆ 還流選択**: 還付金/追加徴収額の試算結果表示 ＆ 還流先選択（12月給与還元 または 翌年1月納期特例納税へ合算）。

---

### 4. 設定画面項目 (`YearEndTaxSettingsSection` - `vault_year_end_tax`)
* 控除限度額パラメータ設定。
* 国税庁税制改正パラメータ更新。

---

### 5. 機能間連携項目
* ➔ **給与モジュール**: 1〜12月の給与・控除データを自動取得し、年調過不足額を12月給与明細へ自動還流。
* ➔ **納税モジュール**: 過不足額を1/20の納期特例源泉所得税へ還流。
