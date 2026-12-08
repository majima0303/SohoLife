# SOHO LIFE 仕様書 03：経費モジュール確定仕様書 (`spec_expense-v2.md`)

* ※前提となる共通基盤規則（カラー、iOS UIルール、Vault仕様）は `spec_core.md` を参照のこと。

## 📸 経費モジュール (`features/expense/`) 【Phase 2】

日次経費登録・領収書管理・定額固定費マスタ・個人立替精算を管理するモジュール。

---

### 1. カード表示項目 (`ExpenseHomeCard`)
* **タイトル**: `📸 経費管理 // 今月の経費`
* **メイン数値**: 今月の経費合計額（`¥99,999` Monospace）
* **アコーディオン部**: 未精算の個人立替経費バッジ（`未精算 2件`）、インボイス番号不備バッジ（`T番号不備 1件`）。未精算/不備ありでオレンジ自動展開。
* **常時アクションバー**: `[ 経費登録 ]` クイックシート起動ボタン。
* **詳細画面リンク**: `[ 経費詳細画面へ ＞ ]`

---

### 2. 明細データ項目 (`ExpenseRecord` & `FixedCostRecord`)
* **`ExpenseRecord` (経費明細モデル)**:
  * `id`: 明細識別ID (`String`)
  * `date`: 発生日 (`DateTime`)
  * `title`: 件名・摘要 (`String`)
  * `amount`: 金額 (税込・`double`)
  * `category`: 勘定科目 (`String`, 例: '旅費交通費', '会議費', '雑費')
  * `vendor`: 支払先 (`String`)
  * `invoiceNumber`: インボイス登録番号 (`String`, T+13桁)
  * `taxRate`: 税率 (`double`, `0.10` または `0.08`)
  * `taxAmount`: 消費税額 (`double`, 自動算出)
  * `isReimbursable`: 個人立替（要精算）フラグ (`bool`, 1人法人時有効。旧 `isPersonalPaid` 互換)
  * `isSettled`: 精算・消込済みフラグ (`bool`)
  * `settlementMethod`: 精算方式 (`String`, 'payroll' 給与同時 / 'individual' 個別 / 'direct' 直払)
  * `settlementDate`: 清算日 (`DateTime?`, 旧 `payDate` 互換)
  * `linkedSalaryId`: 給与振込連携ID / 精算リファレンスID (`String?`, 旧 `settledPayrollId` 互換)
  * `fixedCostMasterId`: 固定費マスタ参照ID (`String?`, 旧 `fromFixedCostId` 互換)
  * `memo`: メモ (`String?`)
  * `receiptBase64`: 証憑領収書画像Base64データ (`String?`)
  * **検証メソッド**: `isValidInvoiceNumber` (T+13桁数字正規表現判定 `RegExp(r'^T\d{13}$')`)
* **`FixedCostRecord` (定額固定費マスタモデル)**:
  * `id`, `title`, `amount`, `category`, `vendor`, `invoiceNumber`, `taxRate`, `taxAmount`, `payDay` (引き落とし日 1〜31), `isMonthEnd` (当月末日フラグ), `memo`

---

### 3. 入力画面項目 (`ExpenseQuickSheet` / 明細編集画面)
* **発生日ピッカー**: カレンダー日付選択。
* **支払先 ＆ 件名**: テキスト入力。
* **金額 ＆ 勘定科目**: 税込金額入力（Monospace）、カテゴリドロップダウン。
* **インボイス登録番号**: T番号入力 ＋ リアルタイムT+13桁チェック（不備の場合警告表示）。
* **税率 ＆ 消費税額**: `10%` / `8%` セグメント選択 ＋ 消費税額自動表示。
* **個人立替（要精算）トグル**: 1人法人モード時のみ表示（ONで精算対象）。
* **証憑画像登録**: カメラ撮影 / ギャラリー選択 ➔ 自動小サイズ圧縮 Base64 エンコード。
* **連続入力保持ボタン**: `[保存して次を入力]`（日付・支払先・カテゴリを維持したまま連続登録）。

---

### 4. 設定画面項目 (`ExpenseSettingsSection` - `vault_expenses`, `vault_fixed_costs`)
* **定額固定費マスタ管理**: 地代家賃・通信費等の登録リスト（追加・編集・削除）。
  * **自動起票 (`rollInFixedCosts`) ルール**: 毎月1日に当月分を自動生成。支払日 (`payDay`) が土日祝日（`holiday_jp`）にあたる場合は、**自動的に翌営業日（平日）へ後ろ倒し補正**して起票。
* **精算モード設定 (1人法人モード時)**: 「給与同時一括消込」vs「個別の単独精算」の優先モード選択。

---

### 5. 機能間連携項目
* ➔ **給与モジュール**: 未精算の個人立替経費 (`isReimbursable && !isSettled`) を給与確定時に一括参照し、`linkedSalaryId` を刻印して自動消込。
* ➔ **会計モジュール**: 年間元帳（通帳ビュー）へ出金レコードをリアルタイム反映。未精算の役員立替分はBS「役員借入金」へ自動マッピング。

#### 6. OSローカル通知仕様 (`ExpenseNotificationHandler`)
* **未精算立替経費促進リマインド (Notification ID: `3001` - 給与モジュール連動)**:
  * **発火タイミング**: 次回給与支払日の「5日前の朝 8:00」。
  * **予約・判定挙動**: 給与確定・次回支給日設定時に5日前朝8:00へ予約。発火時（またはアプリ起動時）に未精算の個人立替経費（`isSettled == false && isReimbursable == true`）が存在する場合のみ通知を表示。全額精算完了時に予約クリア。
  * **通知文言**:
    * **タイトル**: `【経費精算の確認】`
    * **本文**: `5日後の給与支払日に向け、未精算の立替経費が残っています。給与合算または個別精算を実行してください。`
