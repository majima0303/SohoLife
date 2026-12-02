# SOHO LIFE 仕様書 05：販売・売上入金管理モジュール確定仕様書 (`spec_sales-v4.md`)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v4.md` を参照のこと。

---

#### 💰 販売・売上入金管理モジュール (`features/sales/`) 【Phase 4 確定仕様】

6ステータス状態遷移（見積→受注→請求→入金＋取消・貸倒）、発生主義（売掛金）と現金主義（着金消込）の2段階会計仕訳、取消ボタンによる赤伝（反対仕訳）自動起票（操作日計上原則・過年度ロックピッカー制御）、複数明細行（合算請求・出精値引き・税率別インボイス集計・値引き相殺後純税抜ベース源泉徴収自動計算）、テキストスナップショットによる見積書・適格請求書PDF動的再生成（自社・取引先スナップショット＋印影合成＋アセット同梱日本語フォント）、複数月契約グループ展開（途中変更時の残月端数再集約）＆定期売上マスタさかのぼり冪等起票、一部入金安全ガード（上限バリデーション・各回実発生ベース仕訳）、勤怠工数非同期リンク、および外貨 (`USD`) 拡張枠組みを備えた完全独立販売管理モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ マルチユーザー書き込み原則

###### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未請求・入金遅延・過不足入金・上限超過アラートをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで文字・カード・ダイアログの視認性を視覚保護する。
* **等幅フォント (Monospace) 徹底**: 税抜小計、消費税額、源泉徴収税額、請求総額、振込手数料、為替レート、入金予定日、管理コード (`displayCode` / 例: `EST-20261201-01`, `INV-20261201-01`) はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての販売レコードおよび定期売上マスタは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

###### 1.2 マルチユーザー書き込みスコープ原則
* ログイン中ユーザー自身の販売明細・取引先設定のみを書き込み対象とし、同一 `tenantId` 全体の売上・売掛・着金データは会計・管理者プロバイダ経由で安全に横断参照する。

---

##### 2. カード表示項目 (`SalesHomeCard` / `CockpitModuleCard` 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 入金期限超過、受注済かつ未請求案件、勤怠未確定工数あり）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `💰 販売・売上管理 // 今月の売上`
* **メイン数値**: 今月の売上高（発生主義：請求済＋入金完了の合計、または受注見込切替、等幅 Monospace）
* **アコーディオン部**:
  * ステータスバッジ（`estimated` 見積中 / `ordered` 受注済 / `billed` 請求済 / `received` 入金完了 / `cancelled` 取消済 / `badDebt` 貸倒済）
  * バッジサマリー行: 未請求（受注済）件数バッジ、入金超過遅延バッジ（フライトオレンジ強調）
  * 今月の販売明細リスト（最大3件・Inset Groupedサブカード内）
  * 右下詳細リンク: `[ 販売管理詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ ＋ 見積・売上登録 ]` クイックシート起動ボタン

---

##### 3. 業務要件・状態遷移・会計仕訳・帳票PDFロジック

###### 3.1 ステータス遷移 ＆ 2段階会計仕訳（発生主義・現金主義の分離）

| ステータスコード | 表示ラベル | 会計モジュール (`LedgerSynthesisService`) 連動 | 勤怠連動・操作・取消権限 |
| :--- | :--- | :--- | :--- |
| **`estimated`** | 見積中 | **仕訳なし**（PL/BSには反映しない） | **見積書PDF**の出力・再生成が可能。不要時は `[ 削除 ]`（論理削除 `isDeleted: true`）。 |
| **`ordered`** | 受注済 | **仕訳なし**（今月の受注見込KPIには集計） | **勤怠モジュールの工数配分選択肢へ自動出現。** 不要時は `[ 削除 ]`（論理削除 `isDeleted: true`）。 |
| **`billed`** | 請求済 | **【仕訳① 発生主義】自動起票**<br>借方：`売掛金` ／ 貸方：`売上高`（＋仮受消費税） | **適格請求書PDF**の出力・再生成が可能。支払期限超過でオレンジ警告。取消時は **`[ 売上取消（赤伝） ]`** を実行。回収不能時は **`[ 貸倒処理 ]`**。 |
| **`received`** | 入金完了 | **【仕訳② 現金主義】自動起票**<br>借方：`普通預金`（＋支払手数料・事業主貸） ／ 貸方：`売掛金` | **金額・明細行を完全ロック**。通帳ビューに実着金額を反映。取消時は **`[ 売上・入金取消（赤伝） ]`** を実行。 |
| **`cancelled`** | 取消済 | **【取消仕訳（反対仕訳）】自動起票**<br>・`billed` からの取消：売上・売掛金の反対仕訳1組<br>・`received` からの取消：売上・売掛金＋入金消込の反対仕訳2組 | **完全ロック（閲覧専用）**。本体レコードは論理削除せず履歴として保持し、一覧上はグレーアウト＋「取消済」バッジ表示。 |
| **`badDebt`** | 貸倒済 | **【貸倒損失仕訳】自動起票**<br>借方：`貸倒損失` ／ 貸方：`売掛金` | **完全ロック（閲覧専用）**。回収不能となった残売掛金を損失計上。 |

* **直接登録の許容**: 見積や受注を経由せず、最初から `billed`（請求済）で直接登録することも可能とする。
* **赤伝（取消仕訳）計上日の原則と過年度ロックガード**:
  * `[ 売上取消（赤伝発行） ]` ボタン押下時は、確認ダイアログにて**取消理由の入力（必須）**と**取消計上日（`cancelledAt`）**を指定する。
  * 過去の月次帳簿の書き換えを防ぐため、**`cancelledAt` のデフォルトは「取消操作を行った当日（操作日）」**とする。
  * **強制当期補正ガード**: ユーザーが過去日付を選択しようとした際、会計モジュールの確定完了年度リスト（`closedFiscalYears`）に含まれる過年度の日付は**カレンダーピッカー上で選択不可（非活性）**とし、必ず当期のオープンな日付でのみ起票を許可する。

###### 3.2 複数明細行 (`List<SalesItem>`) による合算請求・出精値引き・税率別集計
* **明細行構造**: 1つの販売レコード（請求書）内に複数の明細行（品目名、数量、単位、単価、税率区分、源泉徴収対象フラグ）を保持する。
* **合算請求・出精値引き対応**:
  * 複数案件の合算や、取引先負担の立替交通費等の追加行に対応。
  * 単価にマイナス値を入力することで「出精値引き」「口座振込手数料相当額値引き」のマイナス明細行を作成可能。
* **インボイス制度（適格請求書）対応消費税集計**:
  * 明細行ごとに税率区分（`10%` 標準 / `8%` 軽減 / `0%` 免税・輸出免税・対象外）および外税（税抜入力）・内税（税込入力）に対応。
  * **税率ごとの合計額に対して1回だけ端数処理（切り捨て）**を行い、適格請求書の法定記載要件（税率ごとの対価の額および消費税額）を自動算出する。

###### 3.3 源泉徴収税の自動天引き計算（純税抜ベース標準・個人事業主モード対応）
* **フラグ制御**: 取引先マスタ (`ClientPreset.defaultWithholdingTax`) および売上明細行 (`SalesItem.isWithholdingTarget`) に「源泉徴収あり/なし」フラグを設ける。
* **計算基準（相殺後の純税抜小計ベース）**:
  * 外税・内税どちらの入力モードであっても、**原則として「税抜金額（内税時は税率で割り戻した税抜金額）」をベースに計算**する（例外として取引先マスタに「税込額ベースで源泉徴収計算する（初期値 `false`）」オプション切替を保持）。
  * **マイナス値引き行（出精値引き）存在時の集計ルール**: `isWithholdingTarget == true` である明細行のうち、プラスの品目とマイナスの値引き行の**「相殺後の純税抜小計」**に対して源泉徴収率を乗じる（1円未満切り捨て）。純税抜小計が 0円以下の場合は 0円とする。
* **自動計算式（復興特別所得税含む）**:
  * 対象純税抜小計が **100万円以下**: `対象額 × 10.21%`（1円未満切り捨て）
  * 対象純税抜小計が **100万円超**: `(対象額 - 1,000,000) × 20.42% + 102,100円`（1円未満切り捨て）
* **差引請求額 ＆ 会計仕訳分離**:
  * `最終差引請求額（振込予定額） ＝ 税込合計金額 − 源泉徴収税額`
  * 着金時（`received`）に、「源泉徴収税（個人事業主モード時は借方：`事業主貸` / 法人時は `仮払税金`）」と「振込手数料（借方：`支払手数料`）」を正確に分離して会計仕訳へ渡す。
###### 3.4 振込手数料 ＆ 一部入金・過不足入金時の消込安全ガード
着金登録時に請求額と実着金額の差額が発生した場合、一律で振込手数料とせず、差額内訳パネルで以下の消込モードを選択させる。
1. **振込手数料として消込完了 (`received`)**:
   * 差額が **1,000円以下** の場合は初期選択（デフォルト）としてワンタップ確定可能。
   * 差額が **1,001円以上** の場合は、誤計上防止のため**フライトオレンジの警告バナー（「差額が1,000円を超えています。振込手数料として処理しますか？」）**を表示し、明示的な確認チェックを必須化。
2. **一部入金（内入金）として残高繰越 (`billed` 維持) ＆ 上限バリデーション**:
   * 分割入金や誤振込による不足時に選択。実着金額分を `paymentHistory`（`SalesPaymentEntry`）に追記し、レコード自体は `billed`（一部入金ありバッジ表示）のまま維持して**「残売掛金（`remainingReceivableBalance`）」**を自動表示する。
   * **上限金額バリデーション**: 入力フォーム上で、今回の消込合計額（`totalSettledReceivable` ＝ 実着金額＋源泉税＋手数料＋値引き調整）が現在の**「残売掛金額（`remainingReceivableBalance`）」を超過して入力された場合**、**「請求残高（¥〇〇）を超える消込金額が入力されています」**というフライトオレンジ警告メッセージを表示し、**保存ボタンを非活性（Disabled）**にする（過入金として処理する場合は「過入金（前受金計上）として登録」トグルを明示的にONにした場合のみ許容）。
   * **分割着金時の仕訳ルール**:
     * **消費税**: 請求時（`billed`）に100%確定・起票済みのため、**分割着金時には消費税の仕訳処理を一切行わない**。
     * **振込手数料・源泉徴収税**: 按分計算は行わず、**各回の着金時（`SalesPaymentEntry` ごと）に実際に差し引かれた金額を実発生ベースで計上**する（`借方：普通預金・支払手数料・事業主貸 / 貸方：売掛金`）。
3. **出精値引き・雑損失として調整消込 (`received`)**:
   * 差額のうち「振込手数料」と「値引き・雑損失」を分けて入力し消込完了。
4. **過入金（明示的過入金登録時）**:
   * `received` とし、残売掛金を超過した差額分は会計仕訳で「前受金（または仮受金）」として自動計上する。

###### 3.5 帳票PDF動的再生成 ＆ 自社・取引先スナップショット・印影・日本語フォント
* **PDFバイナリ非保持・軽量設計**: 生成したPDFファイルのバイナリ自体はDBに保存せず、**テキストスナップショット（明細行＋発行者スナップショット＋取引先スナップショット＋印影参照ID）**から `PdfDocumentGenerator` によりいつでもA4サイズの「見積書」「適格請求書」PDFを動的生成・プレビュー・共有可能とする。
* **発行者情報スナップショット (`IssuerSnapshot`)**: 帳票確定時（`estimated` / `billed`）および訂正時に、その時点のテナント設定（会社名/屋号、郵便番号、住所、電話番号、インボイス登録番号 `T+13桁`、振込先口座情報、印影画像参照ID `companySealId`）をテキスト凍結保存する。
* **取引先情報スナップショット (`ClientSnapshot`) ＆ スポット宛先制御**:
  * 帳票作成・確定時に、選択した取引先マスタ（または手入力スポット宛先）の会社名、部署名、担当者名、敬称、郵便番号、住所、メールアドレスをテキスト凍結保存する。
  * マスタ登録済み取引先の場合、**一律「手動再取得ボタン（`[ 🔄 マスタの最新情報を反映 ]`）」のみで更新**する仕様とし、マスタ編集による過去見積書・請求書宛先の意図しない自動書き換えを防止する。
  * **スポット宛先（マスタ未登録取引先）の制御**: 画面上でスポット宛先を手入力した場合は `ClientSnapshot.clientId` を `'spot'`（または空文字 `""`）として保存し、登録モーダル・詳細画面上の **`[ 🔄 マスタの最新情報を反映 ]` ボタンを自動的に非活性（Disabled）** にする。
* **印影登録 ＆ 未登録時フォールバック (`TenantSettings.companySealId`)**:
  * テナント設定画面にて透過PNGの角印・丸印画像を登録し、実体バイナリは `ReceiptStorageRepository`（分離ストレージ）へ保存する。
  * **印影未登録時 (`companySealId == null`)**: ダミー枠や「印」文字を表示せず、**印影枠そのものを非表示（描画スキップ）**とし、発行者情報を右端に詰めてレイアウトする。
* **PDF日本語フォント方針（完全オフライン対応）**:
  * Google Fonts の **`Noto Sans JP`（Regular / Bold）** の `.ttf` ファイルをアセット（`assets/fonts/`）にバンドルして使用する。ネットワーク接続不要で全プラットフォーム（iOS / Android / Windows / macOS）同一レイアウトの日本語PDFを生成可能とする。

###### 3.6 複数月契約（月またぎ展開）＆ 定期売上マスタ（毎月同額契約）
最小管理単位は**必ず「1カレンダー月＝1件の独立した `SalesRecord`」**とし、契約形態に応じて以下の2方式で管理する。
1. **パターンA：期間指定の複数月契約 (`ContractGroupInfo`)**:
   * 登録時に**対象月数分の `SalesRecord` を一括事前生成**し、共通の `contractGroupId` と回数メタ情報（`1/3回目`〜`3/3回目`）を付与。割り切れない1円未満の端数は**初月（1ヶ月目）へ集約**する。
   * **途中変更時の残月端数再集約ロジック**: 1ヶ月目などがすでに確定済（`billed` / `received`）の状態で、残りの未請求月（2〜3ヶ月目等）の契約金額や内容を途中変更する場合、**確定済みの過去月の金額（初月端数含む）はそのままロック固定**し、**「変更後の残契約総額」と「残りの未請求月数」に対して再度端数集約計算（残月の中の先頭月へ端数集約）を適用して分割展開**する。
   * 途中解約時は全対象月に対しステータスに応じた自動分岐（未請求月は論理削除、請求・入金済月は取消仕訳発行）を実行する。
2. **パターンB：期限のない毎月同額契約 (`RecurringSalesMaster`)**:
   * 月額顧問料・継続保守などの毎月同額契約は「定期売上マスタ」として登録する。マスタ側で「毎月の請求書発行日（`1日〜28日` または `当月末日 isMonthEnd`）」および「起票時の初期ステータス（`ordered`［推奨］ / `billed`）」を設定する。
   * **さかのぼり冪等自動起票 (`rollInRecurringSales`)**: アプリ起動時および販売管理画面表示時に自動実行し、前回起票済み月から当月までの未起票月分を**1ヶ月＝1レコードとしてさかのぼって一括生成**する（マスタID＋対象月 `YYYY-MM` を冪等性キーとし重複起票をブロック）。
   * **マスタ停止・削除時の過去明細保護**: マスタの有効スイッチを OFF（`isActive: false`）または削除（`isDeleted: true`）した場合、**過去起票済みの `SalesRecord` は一切変更・削除せず保護**し、将来月以降の自動起票のみを停止する（削除時は確認ダイアログを表示）。

###### 3.7 入金予定日の土日祝後ろ倒し自動補正 (`holiday_jp` 連携)
* 支払サイトに基づき算出された入金予定日が土曜日・日曜日および日本の祝日 (`holiday_jp`) に該当する場合、**翌営業日（平日）へ自動後ろ倒し算出**して入金予定日 (`expectedPayDate`) とする。

###### 3.8 勤怠モジュール工数連動（非同期スナップショット ＆ 採算分析リンク）
* **非同期・切り離し原則**: `[ 📊 勤怠の月間工数から引用 ]` を実行して `SalesRecord` を保存した後は、勤怠側の打刻や工数配分が後から修正されても、確定済みの売上金額や明細行（`SalesItem`）が自動変更されたり差分警告が出たりすることはない（請求金額の安定性を保護）。
* **採算分析リンク (`taskPresetId`)**: `SalesItem` に保持する `taskPresetId` は、詳細画面・分析画面にて「この案件に今月何時間稼働したか（実質時間単価 ＝ 売上金額 ÷ 勤怠実績工数）」をリアルタイム参照するための紐づけキーとして機能する。

###### 3.9 外貨取引 (`USD`) 拡張枠組み（先行モデル定義）
* データモデルには最初から `currency`（初期値 `JPY`）、`exchangeRate`（初期値 `1.0`）、`amountInBaseCurrency`（円換算確定額）、`exchangeGainLoss`（為替差損益）を保持する。
* 初期フェーズでは円貨 (`JPY`) 固定で動作させ、外貨対応フェーズにてUIの通貨切替・レート入力欄および着金時為替差損益算出を有効化する（モデル変更・マイグレーション不要）。

---

##### 4. 電帳法対応 不可逆監査履歴 (`auditLogs`)

* **記録対象トリガーの範囲（ノイズ防止）**:
  * 新規作成直後の下書きや、`estimated`（見積中）・`ordered`（受注済）段階での金額・品目の試行錯誤・軽微修正では `auditLogs` を生成しない。
  * **`billed`（請求済）へ確定した瞬間を起点**とし、それ以降の「請求確定（`confirmBill`）」「内容訂正（`update`）」「ステータス変更（`statusChange`）」「取消赤伝（`cancel`）」「貸倒処理（`badDebt`）」「論理削除（`softDelete`）」の実行時に、変更前レコード全体（明細行、`IssuerSnapshot`、`ClientSnapshot` を含むJSON）を `SalesAuditLog` へ不可逆で追記保持する。
* **履歴からの過去版PDF再出力**: 詳細画面の監査履歴リストから過去のバージョン（第1版、第2版…）を選択し、その時点のスナップショットから当時の適格請求書PDFをいつでも再出力・確認できる。

---

##### 5. OS ローカル通知連携 (`SalesNotificationHandler`)

* **入金予定日当日の朝通知 (Notification ID: `200000 + record.id.hashCode.abs() % 100000`)**:
  * 端末ローカル処理（100,000通りのハッシュ範囲で衝突防止）として、ログイン中ユーザー自身の未入金レコード（`expectedPayDate`）に対し、**当日の朝 08:00** に「本日は〇〇様の売上入金予定日です。着金をご確認ください」というローカル通知を自動予約する（`received` 完了または `cancelled` 時に自動キャンセル）。
---

##### 6. 明細データモデル設計 (`sales_model.dart` / `vault_sales`)

```dart
/// 💰 販売6ステータス
enum SalesStatus {
  estimated('estimated', '見積中'),
  ordered('ordered', '受注済'),
  billed('billed', '請求済'),
  received('received', '入金完了'),
  cancelled('cancelled', '取消済'),
  badDebt('badDebt', '貸倒済');

  const SalesStatus(this.code, this.label);
  final String code;
  final String label;

  /// 取消ボタン（赤伝・取消仕訳作成）を表示可能なポジションか
  bool get isCancellable => this == SalesStatus.billed || this == SalesStatus.received;

  /// 会計仕訳が起票されているステータスか
  bool get hasAccountingEntry =>
      this == SalesStatus.billed ||
      this == SalesStatus.received ||
      this == SalesStatus.cancelled ||
      this == SalesStatus.badDebt;
}

/// 💰 消費税区分
enum SalesTaxCategory {
  standard10('standard10', '課税 10%', 0.10),
  reduced8('reduced8', '軽減 8%', 0.08),
  exempt0('exempt0', '免税・対象外 0%', 0.0);

  const SalesTaxCategory(this.code, this.label, this.rate);
  final String code;
  final String label;
  final double rate;
}

/// 💰 税込・税抜入力モード
enum TaxCalculationMode {
  taxExcluded('taxExcluded', '税抜入力（外税）'),
  taxIncluded('taxIncluded', '税込入力（内税）');

  const TaxCalculationMode(this.code, this.label);
  final String code;
  final String label;
}

/// 💰 通貨 Enum (将来外貨拡張対応枠組み)
enum CurrencyType {
  jpy('JPY', '¥'),
  usd('USD', '\$');

  const CurrencyType(this.code, this.symbol);
  final String code;
  final String symbol;
}

/// 📄 販売明細行モデル (複数案件合算・出精値引き行・源泉徴収対応)
class SalesItem {
  final String id;                  // 行UUID
  final String? taskPresetId;       // 勤怠案件プリセットID (採算分析リンク用)
  final String itemName;            // 品目・作業内容
  final double quantity;            // 数量・工数
  final String unit;                // 単位 (式, 時間, 件, 月 等)
  final double unitPrice;           // 単価 (値引き時はマイナス値)
  final SalesTaxCategory taxCategory; // 消費税区分 (10% / 8% / 0%)
  final bool isWithholdingTarget;   // 源泉徴収対象行フラグ

  SalesItem({
    required this.id,
    this.taskPresetId,
    required this.itemName,
    this.quantity = 1.0,
    this.unit = '式',
    required this.unitPrice,
    this.taxCategory = SalesTaxCategory.standard10,
    this.isWithholdingTarget = false,
  });

  /// 行金額 (端数切り捨て)
  double get lineAmount => (quantity * unitPrice).floorToDouble();
}

/// 🏢 発行者情報スナップショット (帳票PDF自社欄再現用テキスト凍結データ)
class IssuerSnapshot {
  final String companyName;         // 当時の会社名 / 屋号
  final String postalCode;          // 郵便番号
  final String address;             // 所在地
  final String phoneNumber;         // 電話番号
  final String invoiceNumber;       // 適格請求書発行事業者登録番号 (T+13桁)
  final String bankAccountInfo;     // 振込先口座情報テキスト
  final String? companySealId;      // 当時の印影画像参照ID (null時は印影枠非表示)

  IssuerSnapshot({
    required this.companyName,
    this.postalCode = '',
    this.address = '',
    this.phoneNumber = '',
    this.invoiceNumber = '',
    this.bankAccountInfo = '',
    this.companySealId,
  });
}

/// 🏢 取引先情報スナップショット (帳票PDF宛先欄再現用テキスト凍結データ)
class ClientSnapshot {
  final String clientId;            // 元の取引先マスタID (スポット宛先時は 'spot' または '')
  final String clientName;          // 当時の会社名 / 屋号・個人名
  final String departmentName;      // 部署名・役職名
  final String contactPerson;       // 担当者名
  final String honorific;           // 敬称 ('御中' / '様')
  final String postalCode;          // 当時の郵便番号
  final String address;             // 当時の所在地
  final String email;               // 送信先メールアドレス

  ClientSnapshot({
    required this.clientId,
    required this.clientName,
    this.departmentName = '',
    this.contactPerson = '',
    this.honorific = '御中',
    this.postalCode = '',
    this.address = '',
    this.email = '',
  });

  /// マスタ紐付け済みか（スポット宛先でないか）の判定（再取得ボタン活性制御用）
  bool get hasLinkedMaster => clientId.trim().isNotEmpty && clientId != 'spot';
}

/// 📅 複数月契約（月またぎ展開）の紐付け情報
class ContractGroupInfo {
  final String contractGroupId;     // 親契約グループUUID（全月共通）
  final int installmentIndex;       // 第何回（例: 1, 2, 3）
  final int totalInstallments;      // 総回数（例: 3）
  final double totalContractAmount; // 契約全体の総額（参考表示用）

  ContractGroupInfo({
    required this.contractGroupId,
    required this.installmentIndex,
    required this.totalInstallments,
    required this.totalContractAmount,
  });

  String get progressLabel => 'installmentIndex/totalInstallments回目';
}

/// 💳 一部入金・着金履歴モデル (分割入金消込・各回実発生ベース仕訳対応)
class SalesPaymentEntry {
  final String id;                  // 入金履歴UUID
  final DateTime paidDate;          // 着金日
  final double receivedAmount;      // 口座着金額
  final double withholdingTaxAmount;// この着金時に天引きされた源泉徴収税額
  final double transferFee;         // この着金時に差し引かれた振込手数料
  final double discountAdjustment;  // 出精値引き・雑損失調整額
  final String? memo;               // メモ

  SalesPaymentEntry({
    required this.id,
    required this.paidDate,
    required this.receivedAmount,
    this.withholdingTaxAmount = 0.0,
    this.transferFee = 0.0,
    this.discountAdjustment = 0.0,
    this.memo,
  });

  /// この着金回で消し込まれた売掛金総額 (元本ベース)
  double get totalSettledReceivable =>
      receivedAmount + withholdingTaxAmount + transferFee + discountAdjustment;
}
```
```dart
/// 🔒 販売監査ログ (電帳法・billed以降確定後の不可逆スナップショット)
class SalesAuditLog {
  final String id;                  // ログUUID
  final DateTime timestamp;         // 操作日時
  final String operatorUserId;      // 操作者ユーザーID
  final String action;              // 'confirmBill' / 'update' / 'statusChange' / 'cancel' / 'badDebt' / 'softDelete'
  final Map<String, dynamic> snapshotBefore; // 変更前レコード全体JSON (明細・発行者・取引先情報含む)
  final String? reason;             // 訂正・取消・貸倒理由メモ

  SalesAuditLog({
    required this.id,
    required this.timestamp,
    required this.operatorUserId,
    required this.action,
    required this.snapshotBefore,
    this.reason,
  });
}

/// 💰 販売・売上明細モデル (SalesRecord - BaseRecord V3 準拠)
class SalesRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID
  @override
  final String displayCode;         // 管理コード (例: INV-20261201-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 所有ユーザーID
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

  final String clientId;            // 取引先ID (集計インデックス用、スポット時は 'spot')
  final ClientSnapshot clientSnapshot; // 取引先情報スナップショット (帳票宛先再現用)
  final String title;               // 件名・案件タイトル
  final List<SalesItem> items;      // 複数明細行リスト
  final TaxCalculationMode taxMode; // 外税 / 内税モード

  // 契約紐付け情報 (単発時は null)
  final ContractGroupInfo? contractGroupInfo; // 複数月分割契約グループ情報
  final String? recurringMasterId;            // 定期売上マスタID (毎月同額自動起票時)

  // 集計スナップショット金額
  final double subtotalAmount;      // 税抜合計金額
  final double taxAmount;           // 消費税合計金額 (税率別集計端数処理済)
  final double withholdingTaxAmount;// 源泉徴収税予定額 (純税抜小計ベース自動天引き計算)
  final double totalClaimAmount;    // 最終差引請求額 (税抜 + 消費税 - 源泉徴収予定額)

  // 外貨対応枠組み (初期は JPY / 1.0 固定)
  final CurrencyType currency;      // 通貨 (JPY / USD)
  final double exchangeRate;        // 請求時為替レート
  final double amountInBaseCurrency;// 円換算確定額 (JPY)
  final double exchangeGainLoss;    // 着金時為替差損益 (JPY)

  // 日付・消込・ステータス
  final String billingMonth;        // 計上対象月 (YYYY-MM)
  final DateTime issueDate;         // 見積日 / 請求書発行日
  final DateTime expectedPayDate;   // 後ろ倒し補正後入金予定日
  final List<SalesPaymentEntry> paymentHistory; // 入金履歴 (一部入金・分割消込対応)
  final DateTime? actualPayDate;    // 最終着金日
  final double actualReceivedAmount;// 累計口座着金額
  final double transferFee;         // 累計振込手数料
  final SalesStatus salesStatus;    // 6ステップステータス
  final DateTime? cancelledAt;      // 取消日 / 貸倒日 (赤伝・貸倒仕訳起票日・操作日原則・過年度ロック対象)

  // 帳票再現・監査履歴
  final IssuerSnapshot? issuerSnapshot; // 発行時点の自社情報・印影参照スナップショット
  final List<SalesAuditLog> auditLogs;  // billed以降確定後の不可逆監査履歴
  final String? memo;               // 備考・帳票記載メモ

  SalesRecord({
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
    required this.clientId,
    required this.clientSnapshot,
    required this.title,
    required this.items,
    this.taxMode = TaxCalculationMode.taxExcluded,
    this.contractGroupInfo,
    this.recurringMasterId,
    required this.subtotalAmount,
    required this.taxAmount,
    this.withholdingTaxAmount = 0.0,
    required this.totalClaimAmount,
    this.currency = CurrencyType.jpy,
    this.exchangeRate = 1.0,
    double? amountInBaseCurrency,
    this.exchangeGainLoss = 0.0,
    required this.billingMonth,
    required this.issueDate,
    required this.expectedPayDate,
    List<SalesPaymentEntry>? paymentHistory,
    this.actualPayDate,
    this.actualReceivedAmount = 0.0,
    this.transferFee = 0.0,
    this.salesStatus = SalesStatus.estimated,
    this.cancelledAt,
    this.issuerSnapshot,
    List<SalesAuditLog>? auditLogs,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        amountInBaseCurrency = amountInBaseCurrency ?? (currency == CurrencyType.usd ? totalClaimAmount * exchangeRate : totalClaimAmount),
        paymentHistory = paymentHistory ?? [],
        auditLogs = auditLogs ?? [];

  /// 残売掛金額 (一部入金時の未回収残高: 税込総額ベース)
  double get remainingReceivableBalance {
    final grossTotal = subtotalAmount + taxAmount;
    final settledTotal = paymentHistory.fold<double>(
      0.0,
      (sum, entry) => sum + entry.totalSettledReceivable,
    );
    return (grossTotal - settledTotal).clamp(0.0, double.infinity);
  }
}
```

---

##### 7. UIコンポーネント構成 (`features/sales/presentation/`)

* **7.1 販売管理詳細画面 (`SalesDetailPage`)**: すりガラス `BackdropFilter` ヘッダー、月度切替スライダー、KPIカード（今月売上高［発生主義］・売掛金残高・今月着金額・源泉徴収累計）、ステータスフィルタチップ（すべて / 見積中 / 受注済 / 請求済 / 入金完了 / 取消・貸倒）、複合検索バー、明細リスト（一部入金残高バッジ・取消赤伝ボタン［過年度ロック付ピッカー］・貸倒処理メニュー対応）。
* **7.2 見積・売上登録シート (`SalesQuickSheet`)**: すりガラスモーダル、取引先選択（`ClientSnapshot` 自動展開＋手動マスタ再反映ボタン［スポット時は自動非活性］＋スポット宛先手入力対応）、複数明細行エディタ（品目・数量・単価・税率・源泉対象切替・値引き行追加・`[ 📊 勤怠工数引用 ]` ボタン）、複数月契約展開設定（総額・月数指定・初月端数集約・途中変更時の残月端数再集約）、税率別集計＆純税抜ベース源泉徴収リアルタイムプレビュー、ステータス切替。
* **7.3 入金消込シート (`SalesPaymentSheet`)**: 着金日・実着金額入力、差額自動検知パネル（1,000円以下手数料デフォルト / 1,001円以上オレンジ警告・一部入金残高繰越・上限バリデーション［残売掛金超過で警告＆保存非活性］・値引き調整・各回実発生ベースの源泉徴収・手数料入力）。
* **7.4 帳票PDFプレビュー画面 (`SalesDocumentPreviewPage`)**: 現在のレコードまたは `auditLogs` の過去バージョンから「見積書」「適格請求書」をA4レイアウト（`Noto Sans JP` アセットフォント・`IssuerSnapshot` 印影合成［未登録時は枠非表示］・`ClientSnapshot` 宛先・インボイス税率別内訳表付き）でリアルタイム描画し、印刷・PDF保存・共有を実行。
* **7.5 設定画面セクション (`SalesSettingsSection`)**: 自動採番プレフィックス（見積 `EST-` / 請求 `INV-`）、取引先マスタ管理（支払サイト・振込手数料負担区分・源泉徴収デフォルト・税込ベース源泉例外オプション）、定期売上マスタ管理（毎月同額契約の発行日・初期ステータス・さかのぼり自動起票設定・過去明細保護付き停止/削除）、案件単価マスタ管理。
