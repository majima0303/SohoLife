# SOHO LIFE 仕様書 08：納税モジュール確定仕様書 (`spec_tax_payment.md`)

* ※前提となる共通基盤規則（カラー、iOS UIルール、Vault仕様）は `spec_core.md` を参照のこと。

## 🏛️ 納税モジュール (`features/tax_payment/`) 【Phase 7】

運営形態（1人法人／個人事業主）に応じた対象税目のスケジュール管理、仮算出vs実納付乖離表示を行うモジュール。

---

### 1. カード表示項目 (`TaxPaymentHomeCard`)
* **タイトル**: `🏛️ 納税管理 // 次回納付予定`
* **メイン数値**: 次回納付予定額（`¥150,000` Monospace）
* **アコーディオン部**: 納期限カウントダウン、対象税目バッジ、試算額vs実納付額差額。
* **常時アクションバー**: `[ 納付完了として記録 ]` アクションボタン。
* **詳細画面リンク**: `[ 納税スケジュール一覧へ ＞ ]`

---

### 2. 明細データ項目 (`TaxPaymentRecord`)
* `id`: 納税レコードID (`String`)
* `taxType`: 税目種別 Enum (`corporate` 法人税 / `income` 所得税 / `consumption` 消費税 / `withholding` 源泉所得税 / `inhabitant` 住民税 / `enterprise` 事業税)
* `targetPeriod`: 対象年度・期 (`String`)
* `dueDate`: 納期限 (`DateTime`)
* `estimatedAmount`: 会計自動試算額 (`double`)
* `actualAmount`: 実際の納付額 (`double?`)
* `isPaid`: 納付完了フラグ (`bool`)
* `paidDate`: 実際の納付日 (`DateTime?`)
* `memo`: メモ (`String?`)

---

### 3. 入力・完了画面項目 (`TaxPaymentFormSheet` / スケジュール詳細画面)
* **税目選択 ＆ 納期限表示**:
  * 1人法人モード源泉所得税の納期特例（`7/10`, `1/20`）の自動固定表示。
* **金額入力**: システム試算額表示 ＋ 実際の納付書金額入力。
* **納付完了実行**: `[ 納付完了として記録 ]` ボタン（納付日入力）。

---

### 4. 設定画面項目 (`TaxPaymentSettingsSection` - `vault_tax_payments`)
* 運営形態別税目スケジュール設定（1人法人 vs 個人事業主自動切り替え）。
* 源泉所得税納期特例ON/OFF。

---

### 5. 機能間連携項目
* ➔ **会計モジュール**: 納付完了 (`isPaid == true`) 時に、年間元帳へ「租税公課」または「未払法人税等」として出金レコードを自動還流。
