##### SOHO LIFE 仕様書 04：給与モジュール確定仕様書 (spec_payroll-v7.md)
*  ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3 メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / CurrencyFormatter / RecordHelper、共通UI FiscalPeriodSelector / SohoDocumentPreviewPage / SohoLockBanner、ユーザー識別表示統制）は spec_core-v5.md および spec_home-v2.md を参照のこと。
*  ※レスポンシブ・マルチフォームファクタ（Breakpoints: compact / medium / expanded、Master-Detail 2ペイン分割 `SohoMasterDetailLayout`、統一右ペインヘッダー `SohoDetailPaneHeader`、適応型モーダル `showSohoAdaptiveSheet` ワイド2カラムレイアウト、`textScaler` クランプ、`FittedBox` 桁あふれ防止、状態保持、キーボード・マウス対応）は spec_responsive-v1.md に準拠する。

--------------------------------------------------------------------------------

###### 👔 給与モジュール (features/payroll/) 【Phase 3 確定統合仕様】
1人法人モード専用（将来マルチユーザー拡張対応）の役員報酬・従業員給与の支給計算、ユーザー共通設定（UserSettings）連動の扶養親族等数管理、ユーザー別固定控除・住民税12ヶ月分事前マスタ、電算機計算の特例による源泉所得税自動算出、対象年月選択による支払日自動確定（BusinessDayHelper による土日祝前倒し補正）、年度KPI・12ヶ月タイムラインと右ペイン明細詳細のレスポンシブ2ペイン分割（`SohoMasterDetailLayout` ＋ `SohoDetailPaneHeader`）＆ 適応型モーダル（`showSohoAdaptiveSheet` ワイド860pt 2カラム）、閲覧画面と編集・確定シートの権限分離、経費モジュールとの双方向検索紐づけ・一括申請承認フロー（1人法人自動承認／マルチ担当者承認）、3ステップ状態遷移（計画 ➔ 振込予約 ➔ 支払完了）、支払日7営業日前ローカル通知、給与支払明細書PDF動的生成（PayrollPdfGenerator ＋ SohoDocumentPreviewPage）、および確定済み過年度ロックを備えた完全独立モジュール。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ・レスポンシブ準拠 ＆ 運営形態・権限規則
###### 1.1 共通基盤規則 ＆ 共通ヘルパー・ユーザー識別統制への同調
*   **3軸カラー統治** : ディープフライトネイビー (0xFF102A43)、フライトオレンジ (0xFFF18F01)、成功グリーン (0xFF2E7D32) を基本配色とし、未支払タスク・未承認経費警告・7営業日前リマインド・支給額下限警告をフライトオレンジで強調する。
*   **5パターン動的テーマガバナンス** : AppThemePalette.fromMode(settings.themeMode) により、全テーマで視認性と配色を動的最適化する。
*   **等幅フォント (Monospace) 徹底** : 役員報酬・基本給、残業手当、各種手当、各種社会保険料・税額控除、立替経費精算額、年末調整還流額、差引手取支給額、振込予定日、管理コード (displayCode / 例: PAY-202612) はすべて等幅フォントで表記する。
*   **ユーザー識別子の表示統制（UID非表示・氏名統一）** : 給与詳細画面の対象者切替ピル・明細ヘッダー・PDF出力等では、認証基盤UID（`userId` / `targetUserId`）を画面上に一切表示せず、ユーザーマスタ（`TenantMember` / `UserSettings.employeeName`）に紐づく**表示名（氏名）**を表示する。
*   **BaseRecord V3 メタデータ規約** : すべての給与明細レコードおよびユーザー別給与マスタは id（RecordHelper.generateRecordId）, displayCode（RecordHelper.generateMonthlyDisplayCode / generateMasterDisplayCode）, tenantId, userId, status (ApprovalStatus), createdBy, updatedBy, createdAt, updatedAt, version, isDeleted を保持する。

###### 1.2 レスポンシブ・マルチフォームファクタ適応規約 (`spec_responsive-v1.md` 統合)
*   **Master-Detail 2ペイン分割 (`SohoMasterDetailLayout` / `SohoDetailPaneHeader`)** :
    *   **`width >= 760pt`（タブレット横・デスクトップ・広幅環境）**:
        *   **左ペイン（幅 `420pt` 固定）**: 事業年度切替ヘッダー・年度KPI4指標（課税総支給累計 / 社保・税控除計 / 立替経費精算累計 / 差引手取支給計）・未精算立替経費一括合算バナー・12ヶ月月別給与タイムライン一覧を描画（選択中の月はフライトオレンジ枠線で強調）。
        *   **右ペイン（残り幅・上寄せ `Alignment.topCenter`・最大 `760pt`）**: 共通3段ヘッダー（`SohoDetailPaneHeader`：ステータスバッジ・月別タイトル＆控えめ管理ID・左寄せ「金額・ステータス編集」ボタン）＋ 選択月の差引手取支給額サマリー・支給/控除2カラム内訳テーブル・紐づけ済み立替経費一覧（解除操作可）・メモを常時表示する（未作成月は右ペインからワンタップでマスタ初期作成可能）。
    *   **`width < 760pt`（スマホ縦・折り畳み閉・半画面分割）**: 1カラム縦スクロールとし、月カードタップで `PayrollEditSheet` を起動する。
*   **適応型入力モーダル (`showSohoAdaptiveSheet`) 2段階変形** :
    *   **外枠変形** : `width < 600pt` では画面下端から出現するすりガラスボトムシート（高さ最大 90%）、`width >= 600pt` では画面中央に浮かぶすりガラスモーダルダイアログへ変形する。
    *   **給与編集シート (`PayrollEditSheet`) のワイド2カラム化** : `width >= 720pt` の大画面環境では `maxWidth: 860pt` のワイドモーダルとして展開され、**「左カラム：基本給・残業代・各種手当入力 ＆ 電算機計算の特例による所得税リアルタイム試算プレビュー」「右カラム：社会保険料4項目・住民税・その他控除編集 ＆ 承認待ち立替経費一覧」「下部固定：3ステップステータス遷移ボタンバー」** の左右2列にレイアウトを自動最適化する。
   **12ヶ月横スクロールバー (`SohoSingleMonthBar`) のレスポンシブ短縮** :
    *   画面幅や分割ウィンドウの狭幅時 (`width < 360pt`) は、月ラベル（例: `12月` ➔ `12`）を自動短縮し、文字折り返しや水平食い出しを防止する。
*   **アクセシビリティ・文字桁あふれガード ＆ 状態保持** :
    *   `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` によりOSの文字サイズ拡大に追従しつつUI破綻をガードする。
    *   手取支給額や控除金額（Monospace）は `FittedBox(fit: BoxFit.scaleDown)` を適用し、桁あふれを防止する。
    *   画面回転や折り畳み展開時も入力中のテキストコントローラー状態や選択月を保持する。デスクトップ操作時は `Esc` キーで安全にダイアログを閉じ、マウスホバーフィードバックを適用する。

###### 1.3 運営形態モード別の振る舞い（個人事業主モード時は完全非表示）
*   **1人法人モード (BusinessMode.corporate)** : 役員報酬・従業員給与の計算、社会保険料控除、立替経費の給与合算精算、年末調整還流がすべて有効。
*   **個人事業主モード (BusinessMode.soleProprietor)** : 事業主自身に給与の概念が存在しないため、設定画面のモジュールトグル状態に関わらず、 **スタート画面（ホームカード）および設定画面から給与モジュールを自動的に完全非表示** とする（過去の入力データがある場合は vault_payroll に安全に保持され、1人法人モードへ戻すと再表示される）。

###### 1.4 マルチユーザー前提と権限・画面分離（RBAC）
*   **閲覧画面と入力・確定シートの完全分離** :
    *   **閲覧画面 (PayrollDetailPage)** : 全対象ユーザー（admin / accountant / member）がアクセス可能。単月明細内訳の確認、給与支払明細書PDF出力、および確定前（planned）における立替経費の検索取込・解除操作を行う。
    *   **入力・確定専用シート (PayrollEditSheet)** : 給与担当者権限（admin / accountant）のみ起動可能。PermissionProvider で権限判定を行い、一般ユーザー（member）には編集・確定ボタン自体を非表示とする。
*   **対象ユーザー切替UIの表示条件** :
    *  PermissionProvider で admin / accountant（給与担当者権限）を持ち、 **かつ有効ユーザー数が2名以上の場合のみ** 、閲覧画面の最上部にユーザー切り替えピル（対象者表示名＋ステータスインジケーター付き）を表示する。
    *  利用者が1名のみ（1人法人）、または一般ユーザー（member）の場合は切り替えUIを **完全非表示** とする。

--------------------------------------------------------------------------------

###### 2. カード表示項目 (PayrollHomeCard / CockpitModuleCard 準拠)
*   **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（hasPendingTask == true: 支払予定日到来かつ未支払 payrollStatus != paid、支払7営業日前以内で未精算立替経費が存在、または担当者に承認待ち立替経費申請が届いている状態）時は枠線をフライトオレンジ (0xFFF18F01, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
*   **タイトル** : 👔 給与管理 // 今月の給与
*   **メイン数値** : 今月の差引手取支給額（例: ¥450,000 等幅 Monospace / FittedBox スケールダウン）
*   **アコーディオン部** :
    *  3ステップステータスバッジ（planned 計画 / reserved 振込予約 / paid 支払完了）
    *  承認待ち経費通知バナー（マルチユーザー時に未承認申請がある場合、フライトオレンジ強調表示）
    *  内訳サマリー行 (width >= 600pt 時は2カラムグリッド配置): 役員報酬・基本給＋残業手当、社会保険料合計、源泉所得税・住民税、立替経費合算額、年末調整還付・徴収額
    *  右下詳細リンク: [ 給与詳細画面へ ＞ ] (CupertinoPageRoute で遷移)
*   **常時アクションバー（下部固定）** : [ 給与詳細・明細確認 ＞ ] クイックアクション

--------------------------------------------------------------------------------

###### 3. 業務要件・ユーザー共通属性・支給計算ロジック
###### 3.1 データの所有境界（Single Source of Truth）
*   **ユーザー共通設定 (UserSettings / vault_settings 第2階層) が保持する項目** :
    *  氏名 (employeeName)、 **税法上の扶養親族等の数 (dependentsCount)** 、障害者・ひとり親該当区分。
    *  給与設定画面および年末調整画面のどちらからでも連動して編集・参照可能とし、二重入力を排除する。
*   **ユーザー別給与・控除事前マスタ (UserPayrollMaster / vault_payroll) が保持する項目** :
    *  基本支給項目: 標準役員報酬・基本給 (defaultBaseSalary)、標準各種手当 (defaultAllowances)。
    *  社会保険料（個別項目登録）: 健康保険料 (healthInsurance)、介護保険料 (nursingCareInsurance)、厚生年金保険料 (welfarePension)、雇用保険料 (employmentInsurance)。
    *   **住民税 12ヶ月分事前登録 (residentTaxByMonth)** : 毎年6月改定（6月〜翌年5月）の住民税特別徴収税額通知書に対応し、 **1月〜12月の各月ごとの住民税額（Map<int, double>）を12ヶ月分まとめて事前登録** できる（6月のみ端数で金額が異なるケースに完全対応）。
    *  源泉所得税計算モード: 電算機計算の特例による自動算出（初期値 true）または手動固定値 (defaultIncomeTax)。

###### 3.2 支給額・残業代・源泉所得税（電算機計算の特例）算出ロジック
1. **課税総支給額 (grossPay)** :
   *  基本給・役員報酬 (baseSalary) + 残業手当 (overtimePay: 金額直接入力) + 各種手当 (allowances)
2. **源泉所得税 (incomeTax) の自動算出（電算機計算の特例）** :
   *  国税庁「月額表の甲欄を適用する給与等に対する税額の電算機計算の特例」の算式を適用し、課税総支給額 - 社会保険料合計（社会保険料控除後の給与等の金額）に対し、給与所得控除相当額・基礎控除相当額・UserSettings.dependentsCount に基づく扶養親族等控除額を差し引いた課税給与所得金額から税額を自動算出する（年調での最終精算を前提としつつ、編集シート上で手動微調整も可能）。
3. **非課税実費精算（立替経費 reimbursedExpenseTotal）** :
   *  立替経費の精算は現物・実費弁償扱いのため **課税総支給額および源泉所得税計算には一切影響させず** 、手取り算出時にそのまま加算する。

###### 3.3 12ヶ月タイムライン ＆ 選択月詳細ビュー・支給日自動確定（BusinessDayHelper 連携）
*   **年度KPI ＋ 12ヶ月タイムライン ＆ 選択月詳細ビュー** :
    *   画面上部に事業年度切替ヘッダー（例: 2026年度）および年度累計KPI4指標を配置し、その下に12ヶ月分の月別給与タイムライン（緑＝支払完了 / オレンジ＝銀行振込予約済 / グレー＝計画・未作成）を表示する。大画面（`width >= 760pt`）では左ペインで月を選択し、右ペインで支給・控除・立替精算・年調調整の詳細内訳を即時確認できる。
*   **土日祝前倒し補正** : 対象年月（monthKey: YYYY-MM）と支払日ルール（例: 当月25日払い / 翌月10日払い / 末日払い）から支給予定日 (scheduledPayDate) を自動算出し、土曜日・日曜日および日本の祝日（holiday_jp / BusinessDayHelper）に該当する場合は **直前の営業日（平日）へ自動前倒し算出** して確定する。
*   **年間12ヶ月分一括生成 ＆ 未来月反映ガード** :
    *   年度開始時に AppBar の `[ ⚡ 12ヶ月生成 ]` から12ヶ月分の給与枠（planned）を一括生成可能（確定済み過年度に該当する月は自動スキップ）。
    *   マスタや当月明細を変更した際は「当月のみ更新」または「未来の未支払（planned）明細へ一括反映」を選択でき、すでに reserved / paid となっている月および確定済み過年度月は保護ロックする。

--------------------------------------------------------------------------------

###### 4. 経費モジュール連動（双方向検索紐づけ ＆ 一括申請・承認フロー）
###### 4.1 親申請番号を作らない双方向紐づけ設計（ケース2 ＋ ケース3 両立）
独立した「経費申請書ヘッダ」は設けず、ExpenseRecord 側の linkedSalaryId（給与ID）と status（ApprovalStatus）・settlementStatus（SettlementStatus）の組み合わせにより、以下の2通りの操作導線を同一ロジックで実現する。
1. **給与画面からの検索・一括取り込み（ケース2）** :
   *  給与閲覧画面（PayrollDetailPage）の [ ＋ 未精算経費を取り込む ] から、日付範囲（例: 11/15〜12/5）やキーワードで未精算立替経費を検索・複数選択して対象給与月へ紐づける。
2. **経費画面からの検索・一括申請（ケース3）** :
   *  経費詳細画面で日付範囲（11/15〜12/5）等を検索して複数チェック選択し、[ 給与精算へ回す（申請） ] から未予約（planned）の給与月を指定して紐づける。

###### 4.2 1人法人・マルチユーザー共通の自動承認 ＆ 正式反映ロジック
*   **申請トリガー時の自動分岐** :
    *   **1人法人（有効ユーザー1名のみ）の場合** : 紐づけ・申請操作を実行した瞬間にシステムが自動的に status = ApprovalStatus.approved（承認済）をセットし、即座に給与明細の reimbursedExpenseTotal へ正式反映する。
    *   **マルチユーザー（有効ユーザー2名以上）の場合** : 従業員が検索してまとめて申請すると status = ApprovalStatus.pending（申請中）となり、給与担当者（admin / accountant）の画面に「〇〇さんから立替経費の申請が届いています」と通知表示される。担当者が申請中明細を抽出・確認して [ 承認する ] を押した瞬間に approved となり、給与明細の reimbursedExpenseTotal へ正式反映される（不備がある明細は個別差し戻し可能）。
*   **給与側の計算式（完全共通）** :
    *  給与明細の reimbursedExpenseTotal は、常に  **status == ApprovalStatus.approved かつ当該給与月に紐づく経費の合計額**  として自動計算される。

###### 4.3 振込予約前の安全ガード ＆ 一斉消込
*   **未承認経費ブロック** : 当該給与月に紐づいた status == ApprovalStatus.pending（承認待ち）の経費が1件でも残っている場合、編集・確定シートの「振込予約（reserved）へ進む」ボタンを非活性（ロック）とし、未承認経費の置き去りを防止する。
*   **振込予約（reserved）遷移時のロック** : 担当者が「給与＋承認済み立替経費」の最終差引手取支給額（netPay）を確認して銀行振込予約を行い、reserved へ遷移した時点で、給与金額および立替経費の追加・解除をロックする。
*   **支払完了（paid）遷移時の一斉消込** : paid へ遷移した瞬間、紐づいている全立替経費の settlementStatus を settled（精算済）へ一括更新し、一意の精算バッチID（settlementId）を刻印してロックする。

--------------------------------------------------------------------------------

###### 5. ステータス遷移・ロック制御・帳票PDF出力・通知仕様
###### 5.1 3ステップ状態遷移 (PayrollStatus)

| ステータスコード | 表示ラベル   | 概要 ＆ 操作・ロック権限                                                                               |
| ---------------- | ------------ | ------------------------------------------------------------------------------------------------------ |
| **planned**      | **計画**     | 支給・控除の試算および立替経費の紐づけ・承認・解除が可能。未承認経費がある場合は次ステップへ遷移不可。 |
| **reserved**     | **振込予約** | 銀行振込予約完了状態。 **支給・控除・立替経費の追加/解除をロック** （振込額確定保護）。                |
| **paid**         | **支払完了** | 支給確定・振込完了状態。 **完全ロック** し、立替経費の一斉消込（settled）および会計仕訳を確定起票。    |

###### 5.2 バリデーション・過年度ロック・ロールバック制御
*   **差引支給額下限ガード** : 課税総支給額 - 控除合計 + 承認済立替経費合算 + 年調調整額 < 0 となるマイナス支給での保存・確定をブロックし警告を表示する。
*   **過年度ロック (BusinessDayHelper.isClosedFiscalYear / closedFiscalYears) 連動** : 会計モジュールで年度末繰越が完了した確定年度に属する給与明細は、`SohoLockBanner` を表示してあらゆる編集・立替経費紐づけ・ステータス変更・確定解除を完全にブロックする。
*   **当期内の確定解除（ロールバック）フック** : 当期（未繰越年度）に限り、admin 権限により paid / reserved から planned へ戻すことが可能。paid から戻す際は紐づく立替経費の消込を一括解除（payrollLinked / unsettled へ復帰）し、会計仕訳から除外する。

###### 5.3 給与支払明細書PDF出力 (PayrollPdfGenerator ＋ SohoDocumentPreviewPage)
*  アセット同梱の日本語フォント（Noto Sans JP Regular / Bold）を使用し、確定済（または試算中）の給与明細からA4サイズの **「給与支払明細書」PDF** を動的生成し、全モジュール共通の  **SohoDocumentPreviewPage**  でプレビュー・印刷・共有可能とする（閲覧画面から全対象者が実行可能）。
*  ヘッダーには共通設定（`AppSettings`）の事業者名・郵便番号・所在地・電話番号を統一印字し、支給対象年月、支払日、所属・氏名、勤怠サマリー、支給内訳（役員報酬・基本給、残業手当、各種手当、課税総支給額）、控除内訳（健康保険・介護保険・厚生年金・雇用保険・源泉所得税・住民税・その他控除・控除合計）、立替経費精算額、年末調整還付/徴収額、差引手取支給額を記載する。

###### 5.4 OS ローカル通知連携 (PayrollNotificationHandler)
*   **支払日7営業日前の未精算経費リマインド (Notification ID: 3001)** :
    *   **発火タイミング** : 設定された給与支払予定日（土日前倒し補正後）から、土日および日本の祝日（holiday_jp）を除いて逆算した **「7営業日前の朝 08:00」** （銀行振込予約締め切り［支払5営業日前目安］に余裕を持って精算対象を確定させるため）。
    *   **発火条件** : 1人法人モードかつ給与モジュール・経費モジュールが有効で、起動・判定時点で未精算の個人立替経費が存在し、かつ対象月の給与が planned の場合に発火する（対象経費が0件、または reserved / paid に遷移した時点で自動キャンセル）。
    *   **通知文言** :
        *   **タイトル** : 【未精算経費のお知らせ】
        *   **本文** : 給与支払日の7営業日前です。未精算の経費明細が存在します。振込予約の締め切り前に給与合算の対象を選択してください。

--------------------------------------------------------------------------------

###### 6. 明細データモデル設計 (payroll_model.dart / vault_payroll)
~~~dart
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
/// ※氏名 (employeeName)・税法上の扶養親族等の数 (dependentsCount) は UserSettings (vault_settings) から連動取得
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
  final bool useAutoIncomeTax;      // 電算機計算の特例による所得税自動計算フラグ (初期値 true)
  final double defaultIncomeTax;    // 手動固定時の標準源泉所得税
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
    this.defaultBaseSalary = 0.0,
    this.defaultAllowances = 0.0,
    this.healthInsurance = 0.0,
    this.nursingCareInsurance = 0.0,
    this.welfarePension = 0.0,
    this.employmentInsurance = 0.0,
    this.useAutoIncomeTax = true,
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
  final String userId;              // 対象社員・役員ユーザーID (UI完全非表示・内部識別用)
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
  final int dependentsCountSnapshot;// 計算時の税法上扶養親族等数スナップショット
  final String monthKey;            // 支給対象年月 (YYYY-MM)
  final double baseSalary;          // 基本給・役員報酬
  final double overtimePay;         // 残業手当 (金額直接入力)
  final double allowances;          // 各種手当

  // 控除詳細項目
  final double healthInsurance;     // 健康保険料
  final double nursingCareInsurance;// 介護保険料
  final double welfarePension;      // 厚生年金保険料
  final double employmentInsurance; // 雇用保険料
  final double incomeTax;           // 源泉所得税控除 (電算機計算の特例自動算出 / 手修正可)
  final double residentTax;         // 住民税控除 (12ヶ月マスタより自動取得)
  final double otherDeductions;     // その他控除

  // 経費精算・年調連動 (※status == approved の立替経費のみ合算反映)
  final List<String> settledExpenseIds; // 紐づけ・承認済みの立替経費IDリスト
  final double reimbursedExpenseTotal;  // 合算立替経費総額 (非課税実費精算)
  final double yearEndTaxAdjustment;    // 年末調整過不足額 (+還付 / -徴収)

  // 日付・ステータス
  final DateTime scheduledPayDate;  // 年月より自動算出＆土日前倒し補正後支払日
  final PayrollStatus payrollStatus;// 3ステップステータス (planned / reserved / paid)
  final String? settlementId;       // 経費一斉消込バッチID
  final String? memo;               // メモ

  /// 課税総支給額 (基本給 + 残業手当 + 各種手当)
  double get grossPay => baseSalary + overtimePay + allowances;

  /// 社会保険料合計 (年末調整の社会保険料控除集計へ自動連携)
  double get socialInsuranceTotal =>
      healthInsurance + nursingCareInsurance + welfarePension + employmentInsurance;

  /// 控除合計額
  double get totalDeductions =>
      socialInsuranceTotal + incomeTax + residentTax + otherDeductions;

  /// 差引手取支給額 (手取り = 課税総支給額 - 控除合計 + 承認済立替経費 + 年調調整)
  double get netPay =>
      grossPay - totalDeductions + reimbursedExpenseTotal + yearEndTaxAdjustment;
}
~~~

--------------------------------------------------------------------------------

###### 7. UIコンポーネント構成・レスポンシブレイアウト (features/payroll/)
*   **7.1 給与ホームカード (PayrollHomeCard)** :
    *  差引手取支給額（Monospace / FittedBox）、3ステップステータスバッジ、承認待ち立替経費警告バナー（オレンジ強調）、内訳サマリー（width >= 600pt 時は2カラムグリッド）、`[ 給与詳細・明細確認 ＞ ]` リンク。
*   **7.2 給与詳細・閲覧画面 (PayrollDetailPage - Master-Detail 2ペイン適用)** :
    *   共通すりガラスヘッダー（`SohoGlassAppBar` / `ModuleType.payroll` / `admin`・`accountant` のみ右上に `[ ⚡ 12ヶ月生成 ]` ボタン表示）。
    *   `SohoMasterDetailLayout`（`masterWidth: 420pt`, `maxDetailWidth: 760pt`）により、`width >= 760pt` では左ペインに「事業年度ヘッダー・年度KPI4指標・未精算立替経費一括合算バナー・12ヶ月タイムライン一覧」、右ペインに「`SohoDetailPaneHeader`（ステータスバッジ・月別タイトル＆控えめID・左寄せ `[ 金額・ステータス編集 ]` ボタン）・差引手取支給額サマリー・支給/控除2カラム内訳・紐づけ済み立替経費一覧・メモ」を常時表示する（未作成月選択時は右ペインからワンタップでマスタ初期作成）。
    *   `width < 760pt` では1カラム縦スクロールとし、月カードタップで `PayrollEditSheet` を起動する。
    *  条件付き対象ユーザー切替ピル（`admin` / `accountant` かつ有効ユーザー2名以上時のみ表示・UID非表示・表示名のみ描画）。
    *  事業年度セレクター ＋ 12ヶ月横スクロールバー (`SohoSingleMonthBar` / width < 360pt 時月表示自動短縮)。
    *  支給・控除・立替精算・年調・差引手取額の明細カード (手取り金額に FittedBox スケール適用)。
    *  立替経費連動セクション（`planned` 時は `[ ＋ 未精算経費を取り込む ]` 検索モーダル起動および選択中経費の承認ステータス表示・解除操作、`reserved` 以降はロック閲覧）。
    *  下部 `[ 給与支払明細書 PDF 出力 ]` ボタン（`PayrollPdfGenerator` ＋ `SohoDocumentPreviewPage` 起動）。
*   
*   **7.3 給与入力・確定専用シート (PayrollEditSheet - showSohoAdaptiveSheet Wide Modal 適用)** :
    *  `showSohoAdaptiveSheet` 経由で呼び出し。`width < 600pt` では下端ボトムシート、`width >= 600pt` では中央ダイアログ、`width >= 720pt` では `maxWidth: 860pt` の左右2カラム構造へ自動拡張。
    *  **左カラム (width >= 720pt 時)** : 基本給・残業手当（金額直接入力）・各種手当入力、電算機計算の特例による源泉所得税自動計算リアルタイム試算プレビュー、マスタ転記アクション。
    *  **右カラム (width >= 720pt 時)** : 社会保険料4項目・住民税・その他控除編集、承認待ち・紐づけ中立替経費リスト＆承認アクション、未来の未支払月への一括反映スイッチ。
    *  **下部固定バー** : 3ステップステータス遷移ボタン（未承認経費がある場合は `reserved` 遷移ロック）、管理者用確定解除（ロールバック）操作、過年度ロックバナー（`SohoLockBanner`）。
*   **7.4 設定画面セクション (PayrollSettingsSection)** :
    *  `SohoResponsiveContainer(maxWidth: 840pt)` ラッパー適用。自動採番キープレフィックス (`PAY-`)、支払日ルール設定（当月/翌月・指定日/末日・土日前倒し自動補正）、ユーザー別給与・固定控除事前マスタ（`UserSettings` 連動の氏名・扶養親族等数入力、住民税12ヶ月分入力テーブル、年間12ヶ月分一括生成ボタン）。
