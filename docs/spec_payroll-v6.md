# SOHO LIFE 仕様書 04：給与モジュール確定仕様書 (`spec_payroll-v6.md`)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3 メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー `BusinessDayHelper` / `TaxRoundingHelper` / `RecordHelper`、共通UI `SohoSingleMonthBar` 等）は `spec_core-v5.md` を参照のこと。

---

## 👔 給与モジュール (`features/payroll/`) 【Phase 3 確定仕様】

1人法人モード専用（将来マルチユーザー拡張対応）の役員報酬・従業員給与の支給計算、ユーザー共通設定（`AppSettings`）連動の扶養親族等数・事業年度決算月管理、会社単位の給与共通設定（`PayrollSettings`）と個人単位の給与・固定控除・住民税マスタ（`UserPayrollMaster`）の明確な所有境界分離、特別徴収税額通知書サイクル準拠の年月別住民税事前マスタ（前年通知1〜5月ロック表示＋当年度6月〜翌年5月ブランク初期値・6月分コピー）、電算機計算の特例による源泉所得税自動算出、対象年月選択による支払日自動確定（`BusinessDayHelper.adjustBackward` による土日祝前倒し補正）、単月詳細ビュー＋12ヶ月均等フィット切替バー（`SohoSingleMonthBar`）、閲覧画面と編集・確定シートの権限分離、経費モジュールとの双方向検索紐づけ・リアルタイム同期・一括申請承認フロー（1人法人自動承認／マルチ担当者承認）、3ステップ状態遷移（計画 ➔ 振込予約 ➔ 支払完了）、支払日7営業日前ローカル通知、給与支払明細書PDF動的生成（`PayrollDocumentGenerator` ＋ `SohoDocumentPreviewPage`）、および過年度ロックを備えた完全独立モジュール。

---

### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態・権限規則

#### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未支払タスク・未承認経費警告・7営業日前リマインド・支給額下限警告をフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで視認性と配色を動的最適化する。
* **等幅フォント (Monospace) 徹底**: 役員報酬・基本給、残業手当、各種手当、各種社会保険料・税額控除、立替経費精算額、年末調整還流額、差引手取支給額、振込予定日、管理コード (`displayCode` / 例: `PAY-202612`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての給与明細レコードおよびユーザー別給与マスタは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

#### 1.2 運営形態モード別の振る舞い（個人事業主モード時は完全非表示）
* **1人法人モード (`BusinessMode.corporate`)**: 役員報酬・従業員給与の計算、社会保険料控除、立替経費の給与合算精算、年末調整還流がすべて有効。
* **個人事業主モード (`BusinessMode.soleProprietor`)**: 事業主自身に給与の概念が存在しないため、設定画面のモジュールトグル状態に関わらず、**スタート画面（ホームカード）および設定画面から給与モジュールを自動的に完全非表示**とする（過去の入力データがある場合は `vault_payroll` に安全に保持され、1人法人モードへ戻すと再表示される）。

#### 1.3 マルチユーザー前提と権限・画面分離（RBAC）
* **閲覧画面と入力・確定シートの完全分離**:
  * **閲覧画面 (`PayrollDetailPage`)**: 全対象ユーザー（`admin` / `accountant` / `member`）がアクセス可能。単月明細内訳の確認、給与支払明細書PDF出力、および確定前（`planned`）における立替経費の検索取込・解除操作を行う。
  * **入力・確定専用シート (`PayrollEditSheet`)**: 給与担当者権限（`admin` / `accountant`）のみ起動可能。`PermissionProvider` で権限判定を行い、一般ユーザー（`member`）には編集・確定ボタン自体を非表示とする。
* **対象ユーザー切替UIの表示条件**:
  * `PermissionProvider` で `admin` / `accountant`（給与担当者権限）を持ち、**かつ有効ユーザー数が2名以上の場合のみ**、閲覧画面の最上部にユーザー切り替えピル（対象者名＋ステータスインジケーター付き）を表示する。
  * 利用者が1名のみ（1人法人）、または一般ユーザー（`member`）の場合は切り替えUIを**完全非表示**とする。

---

### 2. カード表示項目 (`PayrollHomeCard` / `CockpitModuleCard` 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 支払予定日到来かつ未支払 `payrollStatus != paid`、支払7営業日前以内で未精算立替経費が存在、または担当者に承認待ち立替経費申請が届いている状態）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `👔 給与管理 // 今月の給与`
* **メイン数値**: 今月の差引手取支給額（例: `¥450,000` 等幅 Monospace）
* **アコーディオン部**:
  * 3ステップステータスバッジ（`planned` 計画 / `reserved` 振込予約 / `paid` 支払完了）
  * 承認待ち経費通知バナー（マルチユーザー時に未承認申請がある場合、フライトオレンジ強調表示）
  * 内訳サマリー行: 役員報酬・基本給＋残業手当、社会保険料合計、源泉所得税・住民税、立替経費合算額、年末調整還付・徴収額
  * 右下詳細リンク: `[ 給与詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 給与詳細・明細確認 ＞ ]` クイックアクション

---

### 3. 業務要件・設定の所有境界分離・支給計算ロジック

#### 3.1 データの所有境界（共通基盤 vs 会社給与設定 vs ユーザー共通 vs 個人給与マスタ）
1. **共通基盤テナント設定 (`AppSettings` / `vault_settings` 第1階層) が保持する項目**:
   * 事業年度決算月 (`fiscalEndMonth` / `effectiveFiscalEndMonth`：法人1〜12月選択・個人12月固定)。給与の当期12ヶ月一括生成および単月切替バーの年度期間と完全連動する。
2. **会社単位の給与共通設定 (`PayrollSettings` / `vault_payroll`) が保持する項目**:
   * 自動採番プレフィックス (`autoPrefix`、初期値 `'PAY-'`)
   * 支給月区分 (`payMonthType`: 当月払い / 翌月払い)、毎月支給日 (`payDay`: 10日 / 25日 / 末日)、土日祝の前倒し自動補正フラグ (`autoShiftWeekend`)
   * **源泉所得税の自動計算フラグ (`useAutoIncomeTax`、初期値 `true`)**: 会社全体の税計算ルールとして保持（ON時は電算機計算の特例で自動算出、OFF時のみ個人別マスタの手動固定源泉税入力欄を表示）。
3. **ユーザー共通設定 (`AppSettings` / `vault_settings` 第2階層) が保持する項目**:
   * 受給者氏名 (`employeeName`)、**税法上の扶養親族等の数 (`dependentsCount`)**。給与設定画面および年末調整画面のどちらからでも連動して編集・参照可能とし、二重入力を排除する。
4. **個人単位の給与・固定控除・住民税マスタ (`UserPayrollMaster` / `vault_payroll`) が保持する項目**:
   * 初期値はファイル冒頭の `PayrollDefaultPresets` に集約し、設定画面右上の `[ 初期値復元 ]` / `[ 0円クリア ]` ボタンでワンタップ切替可能。金額入力欄はタップ時にテキスト全選択し入力ストレスを排除する。
   * 基本支給項目: 標準役員報酬・基本給 (`defaultBaseSalary`)、標準各種手当 (`defaultAllowances`)。
   * 社会保険料（個別項目登録）: 健康保険料 (`healthInsurance`)、介護保険料 (`nursingCareInsurance`)、厚生年金保険料 (`welfarePension`)、雇用保険料 (`employmentInsurance`)。
   * **特別徴収税額通知書ベースの年月別住民税 (`residentTaxByYearMonth: Map<String, double>` / key: `'YYYY-MM'`)**:
     * 毎年6月改定（6月〜翌年5月）の住民税特別徴収税額通知書に対応し、**初期値はすべて空白（ブランク・未入力）** とする。未入力月は `null`（給与計算時は `0円` 扱い）と `0.0`（入力済）を厳格に区別する。
     * 選択中の通知年度（例: `2026年度通知`）画面では、**同年1月〜5月分を「前年通知登録済・変更不可」のロック付き読み取り専用ボックスで表示**し、**同年6月〜翌年5月分の12ヶ月をコンパクトな2列×6行レイアウトの編集可能欄**として表示する（年度切替時に未登録の6月以降がブランク表示されるため、入力済みと思い込む誤認を防止）。6月分入力後に使える `[ 7月〜5月へ6月分をコピー ]` ボタンを備える。
#### 3.2 支給額・残業代・源泉所得税（電算機計算の特例）算出ロジック
1. **課税総支給額 (`grossPay`)**:
   * 基本給・役員報酬 (`baseSalary`) + 残業手当 (`overtimePay`: 金額直接入力) + 各種手当 (`allowances`)
2. **源泉所得税 (`incomeTax`) の自動算出（電算機計算の特例）**:
   * `PayrollSettings.useAutoIncomeTax == true` の場合、国税庁「月額表の甲欄を適用する給与等に対する税額の電算機計算の特例」の算式を適用し、`課税総支給額 - 社会保険料合計`（社会保険料控除後の給与等の金額）に対し、給与所得控除相当額・基礎控除相当額・`AppSettings.dependentsCount` に基づく扶養親族等控除額を差し引いた課税給与所得金額から税額を自動算出する（年調での最終精算を前提としつつ、編集シート上で手動微調整も可能）。
3. **非課税実費精算（立替経費 `reimbursedExpenseTotal`）**:
   * 立替経費の精算は現物・実費弁償扱いのため**課税総支給額および源泉所得税計算には一切影響させず**、手取り算出時にそのまま加算する。

#### 3.3 単月詳細ビュー ＆ 12ヶ月均等フィットバー ＆ 支払日自動確定（`BusinessDayHelper` 連携）
* **単月詳細ビュー ＋ 12ヶ月均等フィット切替バー (`SohoSingleMonthBar`)**:
  * 給与詳細画面（`PayrollDetailPage`）では12ヶ月の一覧表示や年間累計サマリーを配置せず、選択された1ヶ月分の給与明細のみを集中表示する。
  * 画面上部に事業年度セレクター（例: `2026年度（2026/04～2027/03）`）と**12ヶ月均等フィットバー（`SohoSingleMonthBar` / `Row` + `Expanded` により画面幅変更時も全12ヶ月が画面内に収まって連動伸縮、各月チップにステータスインジケーター：緑＝支払完了 / オレンジ＝振込予約 / グレー＝計画を表示）**を配置し、タップで対象月を即時切り替える。
* **土日祝前倒し補正 (`BusinessDayHelper.adjustBackward`)**: 対象年月（`monthKey: YYYY-MM`）と支払日ルール（例: 当月25日払い / 翌月10日払い / 末日払い）から支給予定日 (`scheduledPayDate`) を自動算出し、土曜日・日曜日および日本の祝日（`holiday_jp`）に該当する場合は**直前の営業日（平日）へ自動前倒し算出**して確定する。
* **決算月連動・年間12ヶ月分一括生成 ＆ 未来月反映ガード**:
  * 設定画面の `[ 当期12ヶ月分の給与枠を一括生成（○月決算基準） ]` により、`AppSettings.effectiveFiscalEndMonth` に基づく12ヶ月分の給与枠（`planned`）を一括生成可能（既存月は保護）。
  * マスタや当月明細を変更した際は「当月のみ更新」または「未来の未支払（`planned`）明細へ一括反映」を選択する確認ダイアログを表示し、すでに `reserved` / `paid` となっている月は保護ロックする。

---

### 4. 経費モジュール連動（双方向検索紐づけ ＆ リアルタイム同期 ＆ 一括申請・承認フロー）

#### 4.1 親申請番号を作らない双方向紐づけ設計（ケース2 ＋ ケース3 両立）
独立した「経費申請書ヘッダ」は設けず、`ExpenseRecord` 側の `linkedSalaryId`（給与ID）と `status`（`ApprovalStatus`）・`settlementStatus`（`SettlementStatus.payrollLinked`）の組み合わせにより、以下の2通りの操作導線を同一ロジックで実現する。また、取り込み・解除・支払完了時は即座に `expenseProvider` と双方向リロード同期し、アプリ再起動なしで最新ステータスをリアルタイム反映する。
1. **給与画面からの検索・一括取り込み（ケース2）**:
   * 給与閲覧画面（`PayrollDetailPage`）の `[ ＋ 未精算経費を取り込む ]` から、キーワード等で未精算立替経費を検索・複数選択して対象給与月へ紐づける。
2. **経費画面からの検索・一括申請（ケース3）**:
   * 経費詳細画面で複数チェック選択し、`[ 給与精算へ回す（申請） ]` から未予約（`planned`）の給与月を指定して紐づける。

#### 4.2 1人法人・マルチユーザー共通の自動承認 ＆ 正式反映ロジック
* **申請トリガー時の自動分岐**:
  * **1人法人（有効ユーザー1名のみ）の場合**: 紐づけ・申請操作を実行した瞬間にシステムが自動的に `status = ApprovalStatus.approved`（承認済）かつ `settlementStatus = SettlementStatus.payrollLinked` をセットし、即座に給与明細の `reimbursedExpenseTotal` へ正式反映する。
  * **マルチユーザー（有効ユーザー2名以上）の場合**: 従業員が検索してまとめて申請すると `status = ApprovalStatus.pending`（申請中）となり、給与担当者（`admin` / `accountant`）の画面に「〇〇さんから立替経費の申請が届いています」と通知表示される。担当者が申請中明細を抽出・確認して `[ 承認する ]` を押した瞬間に `approved` となり、給与明細の `reimbursedExpenseTotal` へ正式反映される（不備がある明細は個別差し戻し可能）。
* **給与側の計算式（完全共通）**:
  * 給与明細の `reimbursedExpenseTotal` は、常に **`status == ApprovalStatus.approved` かつ当該給与月に紐づく経費の合計額** として自動計算される。

#### 4.3 振込予約前の安全ガード ＆ 一斉消込
* **未承認経費ブロック**: 当該給与月に紐づいた `status == ApprovalStatus.pending`（承認待ち）の経費が1件でも残っている場合、編集・確定シートの「振込予約（`reserved`）へ進む」ボタンを非活性（ロック）とし、未承認経費の置き去りを防止する。
* **振込予約（`reserved`）遷移時のロック**: 担当者が「給与＋承認済み立替経費」の最終差引手取支給額（`netPay`）を確認して銀行振込予約を行い、`reserved` へ遷移した時点で、給与金額および立替経費の追加・解除をロックする。
* **支払完了（`paid`）遷移時の一斉消込**: `paid` へ遷移した瞬間、紐づいている全立替経費の `settlementStatus` を `settled`（精算済）へ一括更新し、一意の精算バッチID（`settlementId`）を刻印してロックする。
---

### 5. ステータス遷移・ロック制御・帳票PDF出力・通知仕様

#### 5.1 3ステップ状態遷移 (`PayrollStatus`)

| ステータスコード | 表示ラベル | 概要 ＆ 操作・ロック権限 |
| :--- | :--- | :--- |
| **`planned`** | **計画** | 支給・控除の試算および立替経費の紐づけ・承認・解除が可能。未承認経費がある場合は次ステップへ遷移不可。 |
| **`reserved`** | **振込予約** | 銀行振込予約完了状態。**支給・控除・立替経費の追加/解除をロック**（振込額確定保護）。 |
| **`paid`** | **支払完了** | 支給確定・振込完了状態。**完全ロック**し、立替経費の一斉消込（`settled`）および会計仕訳を確定起票。 |

#### 5.2 バリデーション・過年度ロック・ロールバック制御
* **差引支給額下限ガード**: `課税総支給額 - 控除合計 + 承認済立替経費合算 + 年調調整額 < 0` となるマイナス支給での確定をブロックし警告を表示する。
* **過年度ロック (`closedFiscalYears`) 連動**: 会計モジュールで年度末繰越が完了した確定年度（`closedFiscalYears` / `BusinessDayHelper.isClosedFiscalYear`）に属する給与明細は、いかなる編集・ステータス変更・確定解除も完全にブロックする。
* **当期内の確定解除（ロールバック）フック**: 当期（未繰越年度）に限り、`admin` 権限により `paid` / `reserved` から `planned` へ戻すことが可能。`paid` から戻す際は紐づく立替経費の消込を一括解除（`payrollLinked` / `unsettled` へ復帰）し、会計仕訳から除外する。

#### 5.3 給与支払明細書PDF出力 (`PayrollDocumentGenerator` ＋ `SohoDocumentPreviewPage`)
* アセット同梱の日本語フォント（`Noto Sans JP` Regular / Bold）を使用し、確定済（または試算中）の給与明細からA4サイズの**「給与支払明細書」PDF**を動的生成し、全モジュール共通の **`SohoDocumentPreviewPage`** でプレビュー・印刷・共有可能とする（閲覧画面から全対象者が実行可能）。
* 記載項目：支給対象年月、支払日、所属・氏名、勤怠サマリー、支給内訳（役員報酬・基本給、残業手当、各種手当、課税総支給額）、控除内訳（健康保険・介護保険・厚生年金・雇用保険・源泉所得税・住民税・その他控除・控除合計）、立替経費精算額、年末調整還付/徴収額、差引手取支給額。

#### 5.4 OS ローカル通知連携 (`PayrollNotificationHandler`)
* **支払日7営業日前の未精算経費リマインド (Notification ID: `3001`)**:
  * **発火タイミング**: 設定された給与支払予定日（土日祝前倒し補正後）から、`BusinessDayHelper.subtractBusinessDays` で逆算した**「7営業日前の朝 08:00」**（銀行振込予約締め切り［支払5営業日前目安］に余裕を持って精算対象を確定させるため）。
  * **発火条件**: 1人法人モードかつ給与モジュール・経費モジュールが有効で、起動・判定時点で未精算の個人立替経費が存在し、かつ対象月の給与が `planned` の場合に発火する（対象経費が0件、または `reserved` / `paid` に遷移した時点で自動キャンセル）。
  * **通知文言**:
    * **タイトル**: 【未精算経費のお知らせ】
    * **本文**: 給与支払日の7営業日前です。未精算の経費明細が存在します。振込予約の締め切り前に給与合算の対象を選択してください。

---

### 6. 明細データモデル設計 (`payroll_model.dart` / `vault_payroll`)
```dart
    /// 🎛️ 給与・役員報酬マスタ 初期値プリセット（変更・リセット用）
    class PayrollDefaultPresets {
      PayrollDefaultPresets._();

      static const double baseSalary = 450000.0;
      static const double allowances = 0.0;
      static const double healthInsurance = 22500.0;
      static const double nursingCareInsurance = 0.0;
      static const double welfarePension = 41175.0;
      static const double employmentInsurance = 0.0;
    }

    /// 👔 給与3ステータス
    enum PayrollStatus {
      planned('planned', '計画'),
      reserved('reserved', '振込予約'),
      paid('paid', '支払完了');

      const PayrollStatus(this.code, this.label);
      final String code;
      final String label;
    }

    /// ⚙️ 会社単位の給与共通設定 (`PayrollSettings`)
    class PayrollSettings {
      final String autoPrefix;                // 伝票番号プレフィックス (初期値: 'PAY-')
      final PayrollPayMonthType payMonthType; // 当月払い / 翌月払い
      final int payDay;                       // 毎月支給日 (10, 25, 31=末日)
      final bool autoShiftWeekend;            // 土日祝の前倒し自動補正フラグ
      final bool useAutoIncomeTax;            // 会社共通：電算機計算の特例による源泉所得税自動計算フラグ (初期値 true)
    }
    /// 👔 個人単位の給与・固定控除・住民税マスタ (UserPayrollMaster - BaseRecord V3 準拠)
    /// ※氏名 (employeeName)・税法上の扶養親族等の数 (dependentsCount) は AppSettings (vault_settings) から連動取得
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
      final double defaultBaseSalary;   // 標準役員報酬・基本給
      final double defaultAllowances;   // 標準各種手当
      final double healthInsurance;     // 健康保険料
      final double nursingCareInsurance;// 介護保険料
      final double welfarePension;      // 厚生年金保険料
      final double employmentInsurance; // 雇用保険料
      final double defaultIncomeTax;    // 会社設定が手動時 (useAutoIncomeTax == false) の標準源泉所得税
      final Map<String, double> residentTaxByYearMonth; // 特別徴収税額通知書ベースの年月別住民税 (key: 'YYYY-MM', 未入力月はキーなし=ブランク)

      /// 社会保険料合計
      double get totalSocialInsurance =>
          healthInsurance + nursingCareInsurance + welfarePension + employmentInsurance;

      /// 指定年月 (YYYY-MM) の登録済み住民税を取得（未登録月は null）
      double? getResidentTaxOrNull(String yearMonth) => residentTaxByYearMonth[yearMonth];

      /// 指定年月 (YYYY-MM) の計算用住民税を取得（未登録月は 0.0）
      double getResidentTaxForCalculation(String yearMonth) => residentTaxByYearMonth[yearMonth] ?? 0.0;
    }

    /// 👔 給与明細モデル (PayrollRecord - BaseRecord V3 準拠)
    class PayrollRecord implements BaseRecord {
      // BaseRecord V3 メタデータ...
      final String employeeName;        // 支給対象者氏名スナップショット
      final int dependentsCountSnapshot;// 計算時の税法上扶養親族等数スナップショット
      final String monthKey;            // 支給対象年月 (YYYY-MM)
      final double baseSalary;          // 基本給・役員報酬
      final double overtimePay;         // 残業手当 (金額直接入力)
      final double allowances;          // 各種手当
      final double healthInsurance;     // 健康保険料
      final double nursingCareInsurance;// 介護保険料
      final double welfarePension;      // 厚生年金保険料
      final double employmentInsurance; // 雇用保険料
      final double incomeTax;           // 源泉所得税控除 (電算機計算の特例自動算出 / 手修正可)
      final double residentTax;         // 住民税控除 (residentTaxByYearMonth より自動取得)
      final double otherDeductions;     // その他控除
      final List<String> settledExpenseIds; // 紐づけ・承認済みの立替経費IDリスト
      final double reimbursedExpenseTotal;  // 合算立替経費総額 (非課税実費精算)
      final double yearEndTaxAdjustment;    // 年末調整過不足額 (+還付 / -徴収)
      final DateTime scheduledPayDate;  // 年月より自動算出＆土日祝前倒し補正後支払日
      final PayrollStatus payrollStatus;// 3ステップステータス (planned / reserved / paid)
      final String? settlementId;       // 経費一斉消込バッチID
      final String? memo;               // メモ

      double get grossPay => baseSalary + overtimePay + allowances;
      double get socialInsuranceTotal =>
          healthInsurance + nursingCareInsurance + welfarePension + employmentInsurance;
      double get totalDeductions =>
          socialInsuranceTotal + incomeTax + residentTax + otherDeductions;
      double get netPay =>
          grossPay - totalDeductions + reimbursedExpenseTotal + yearEndTaxAdjustment;
    }
```
---

### 7. UIコンポーネント構成 (`features/payroll/`)

* **7.1 給与ホームカード (`PayrollHomeCard`)**:
  * 差引手取支給額（Monospace）、3ステップステータスバッジ、承認待ち立替経費警告バナー（オレンジ強調）、内訳サマリー、`[ 給与詳細・明細確認 ＞ ]` リンク。
* **7.2 給与詳細・閲覧画面 (`PayrollDetailPage`)**:
  * 共通すりガラスヘッダー（`SohoGlassAppBar` / `ModuleType.payroll` / `admin`・`accountant` のみ右上に `[ 編集・確定 ]` ボタン表示）。
  * 条件付き対象ユーザー切替ピル（`admin` / `accountant` かつ有効ユーザー2名以上時のみ表示）。
  * **12ヶ月均等フィット単月切替バー（`SohoSingleMonthBar`）**：事業年度セレクター＋画面幅連動で全12ヶ月が収まる均等フィットチップ（ステータスドット付き）。
  * 支給・控除・立替精算・年調・差引手取額の明細カード。
  * 立替経費連動セクション（`planned` 時は `[ ＋ 未精算経費を取り込む ]` 検索モーダル起動および選択中経費の承認ステータス表示・解除操作、`reserved` 以降はロック閲覧、操作直後に `expenseProvider` と双方向リロード同期）。
  * 下部 `[ 給与支払明細書 PDF 出力 ]` ボタン（`PayrollDocumentGenerator` ＋ `SohoDocumentPreviewPage` 起動）。
* **7.3 給与入力・確定専用シート (`PayrollEditSheet` / 担当者専用)**:
  * すりガラスモーダル、マスタ転記ボタン、基本給・残業手当（金額直接入力）・各種手当入力、社会保険料4項目・住民税・その他控除編集、電算機計算の特例による源泉所得税自動計算プレビュー＆調整、未来の未支払月への一括反映スイッチ、3ステップステータス遷移ボタン（未承認経費がある場合は `reserved` 遷移ロック）、管理者用確定解除（ロールバック）アクション。
* **7.4 設定画面セクション (`PayrollSettingsSection`)**:
  * **会社共通設定**: 自動採番キープレフィックス (`PAY-`)、支払日ルール設定（当月/翌月・指定日/末日・土日祝前倒し自動補正）、源泉所得税の自動計算トグル (`useAutoIncomeTax`)。
  * **個人別設定**: `AppSettings` 連動の氏名・扶養親族等数入力、`[ 初期値復元 ]` / `[ 0円クリア ]` ボタン、金額欄タップ全選択、特別徴収税額通知書サイクル住民税マスタ（前年1〜5月ロック表示＋当年度6月〜翌年5月ブランク入力・コンパクト2列×6行・`[ 7月〜5月へ6月分をコピー ]`）、決算月連動 `[ 当期12ヶ月分の給与枠を一括生成 ]` ボタン。
