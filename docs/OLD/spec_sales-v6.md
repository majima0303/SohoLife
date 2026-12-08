##### SOHO LIFE 仕様書 05：販売・売上入金管理モジュール確定仕様書 (spec_sales-v6.md)
*  ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / TaxRoundingHelper / RecordHelper / CurrencyFormatter、共通UI FiscalPeriodSelector / SohoDocumentPreviewPage、ユーザー識別表示統制）は spec_core-v5.md を、マルチフォームファクタ・2ペイン分割・統一明細タイル規則は spec_responsive-v1.md を参照のこと。

--------------------------------------------------------------------------------

###### 💰 販売・売上入金管理モジュール (features/sales/) 【Phase 4 確定仕様】
6ステータス状態遷移（見積→受注/請求待ち→請求済→入金完了＋取消・貸倒）、発生主義（売掛金）と現金主義（着金消込）の2段階会計仕訳、取消ボタンによる赤伝（反対仕訳）自動起票（操作日計上原則・過年度ロックピッカー制御）、複数明細行（合算請求・出精値引き・TaxRoundingHelper 準拠の税率別インボイス集計・値引き相殺後純税抜ベース源泉徴収自動計算）、契約期間・見積日・請求日の独立管理とテキストスナップショットによる見積書・適格請求書PDF動的再生成（共通設定 AppSettings 統合済み自社・取引先スナップショット＋印影合成・後登録印影フォールバック＋アセット同梱日本語フォント＋再発行時日付不変ガード＋外税/内税両対応インボイス内訳表）、電帳法監査履歴 (auditLogs) からの版数バッジ・過去版PDF再出力（共通プレビュー SohoDocumentPreviewPage 連携）、見積（1）に対する単月請求書（N）起票（初期ステータス「請求待ち」・親見積番号引き継ぎ＋編集シート経由単月調整）と事前自動保存付き連続コピー（複製）機能による複数月・継続請求対応、共通事業年度セレクター（AppSettings.effectiveFiscalEndMonth 完全連動）＆12ヶ月均等フィット複数範囲指定バー（FiscalPeriodSelector）による年度累計KPI・期間絞り込み表示、レスポンシブ2ペイン分割（SohoMasterDetailLayout）および統一明細タイル（SohoAdaptiveRecordTile）によるマルチフォームファクタ最適化、一部入金安全ガード（上限バリデーション・各回実発生ベース仕訳）、勤怠工数非同期リンク、および外貨 (USD) 拡張枠組みを備えた完全独立販売管理モジュール。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ準拠 ＆ マルチユーザー書き込み原則
###### 1.1 共通基盤規則 ＆ 共通ヘルパー・ユーザー識別統制への同調
*   **3軸カラー統治** : ディープフライトネイビー (0xFF102A43)、フライトオレンジ (0xFFF18F01)、成功グリーン (0xFF2E7D32) を基本配色とし、未請求・入金遅延・過不足入金・上限超過アラートをフライトオレンジで強調する。
*   **5パターン動的テーマガバナンス** : AppThemePalette.fromMode(settings.themeMode) により、全テーマで文字・カード・ダイアログの視認性を視覚保護する。
*   **等幅フォント (Monospace) 徹底** : 税抜小計、消費税額、源泉徴収税額、請求総額、振込手数料、為替レート、入金予定日、契約期間、見積日、請求日、版数バッジ、管理コード (displayCode / 例: EST-20261201-01, INV-20261201-01) はすべて等幅フォントで表記する。
*   **ユーザー識別子の表示統制（UID完全非表示）** : 画面上および監査履歴（`SalesAuditHistorySection`）では認証基盤UID（`userId` / `operatorUserId`）は一切表示しない。
*   **BaseRecord V3 メタデータ規約 ＆ 共通ヘルパー・削除アラート** :
    *  すべての販売レコードは id（RecordHelper.generateRecordId）, displayCode（RecordHelper.generateDailyDisplayCode）, tenantId, userId, status (ApprovalStatus), createdBy, updatedBy, createdAt, updatedAt, version, isDeleted を保持する。また、明細行（`itm`）・入金履歴（`pay`）・監査ログ（`aud`）の各子レコードIDもすべて `RecordHelper.generateRecordId` で採番する。
    *  明細行金額・税率別消費税計算および源泉徴収税の1円未満切り捨ては TaxRoundingHelper（calcConsumptionTax / floorToUnit）に統一し、入金予定日の休日後ろ倒し補正は BusinessDayHelper.adjustForward に統一する。
    *  削除操作時は共通仕様（spec_core-v5.md 2.2）に従い、必ずすりガラス背景の確認アラートダイアログ（SohoConfirmDeleteDialog）を表示した上で論理削除を実行する。
###### 1.2 マルチユーザー書き込みスコープ原則
*  ログイン中ユーザー自身の販売明細・取引先設定のみを書き込み対象とし、同一 tenantId 全体の売上・売掛・着金データは会計・管理者プロバイダ経由で安全に横断参照する。

--------------------------------------------------------------------------------

###### 2. カード表示項目 (SalesHomeCard / CockpitModuleCard 準拠)
*   **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（hasPendingTask == true: 入金期限超過、受注済かつ未請求案件、勤怠未確定工数あり）時は枠線をフライトオレンジ (0xFFF18F01, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
*   **タイトル** : 💰 販売・売上管理 // 今月の売上
*   **メイン数値** : 今月の売上高（発生主義：請求済＋入金完了の合計、または受注見込切替、等幅 Monospace、`FittedBox` 桁あふれ防止）
*   **アコーディオン部** :
    *  ステータスバッジ（estimated 見積中 / ordered 受注済 / billed 請求済 / received 入金完了 / cancelled 取消済 / badDebt 貸倒済）
    *  バッジサマリー行: 未請求（受注済）件数バッジ、入金超過遅延バッジ（フライトオレンジ強調）
    *  今月の販売明細リスト（最大3件・Inset Groupedサブカード内）
    *  右下詳細リンク: [ 販売管理詳細画面へ ＞ ] (CupertinoPageRoute で遷移)
*   **常時アクションバー（下部固定）** : [ ＋ 見積・売上登録 ] クイックシート起動ボタン

--------------------------------------------------------------------------------

###### 3. 業務要件・状態遷移・会計仕訳・帳票PDFロジック
###### 3.1 ステータス遷移 ＆ 2段階会計仕訳（発生主義・現金主義の分離）

| ステータスコード | 画面表示ラベル<br>（見積 / 請求で出し分け）     | 会計モジュール (LedgerSynthesisService) 連動                                                                                                          | 勤怠連動・操作・取消権限                                                                                                                                                              |
| ---------------- | ----------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **estimated**    | **見積中**                                      | **仕訳なし** （PL/BSには反映しない）                                                                                                                  | **見積書PDF**  の出力・再生成が可能。不要時は確認アラート後に [ 削除 ]（論理削除 isDeleted: true）。                                                                                  |
| **ordered**      | • 見積：  **受注済** <br>• 請求：  **請求待ち** | **仕訳なし** （今月の受注見込KPIには集計）                                                                                                            | **勤怠モジュールの工数配分選択肢へ自動出現。**  見積からは [ 請求作成 ]（編集シート起動）、請求からは請求日確定で billed へ遷移。不要時は確認アラート後に [ 削除 ]。                  |
| **billed**       | **請求済**                                      | **【仕訳① 発生主義】自動起票** <br>借方：売掛金 ／ 貸方：売上高（＋仮受消費税）                                                                       | **適格請求書PDF**  の出力・再生成が可能。支払期限超過でオレンジ警告。入金確認時は  **[ 💰 入金登録 ]**  を実行。取消時は  **[ 売上取消（赤伝） ]** 、回収不能時は  **[ 貸倒処理 ]** 。 |
| **received**     | **入金完了**                                    | **【仕訳② 現金主義】自動起票** <br>借方：普通預金（＋支払手数料・事業主貸） ／ 貸方：売掛金                                                           | **金額・明細行を完全ロック** 。通帳ビューに実着金額を反映。取消時は  **[ 売上・入金取消（赤伝） ]**  を実行。                                                                         |
| **cancelled**    | **取消済**                                      | **【取消仕訳（反対仕訳）】自動起票** <br>・billed からの取消：売上・売掛金の反対仕訳1組<br>・received からの取消：売上・売掛金＋入金消込の反対仕訳2組 | **完全ロック（閲覧専用）** 。本体レコードは論理削除せず履歴として保持し、一覧上はグレーアウト＋「取消済」バッジ表示。                                                                 |
| **badDebt**      | **貸倒済**                                      | **【貸倒損失仕訳】自動起票** <br>借方：貸倒損失 ／ 貸方：売掛金                                                                                       | **完全ロック（閲覧専用）** 。回収不能となった残売掛金を損失計上。                                                                                                                     |

*   **直接登録の許容** : 見積や受注を経由せず、最初から billed（請求済）または ordered（請求待ち）で直接登録することも可能とする。
*   **契約期間・見積日・請求日の独立管理 ＆ ステータス連動オペレーション** :
    *  帳票PDFの再現性と会計計上日・電帳法検索要件（取引年月日）の正確性を担保するため、日付項目は  **contractStartDate（契約開始日）・contractEndDate（契約終了日）・estimateDate（見積日）・invoiceDate（請求日）**  として独立保持する。
    *   **estimated（見積中）登録・編集時** : 「見積日（estimateDate / 初期値：作成当日）」および「契約期間（開始日〜終了日）」を入力する。見積書PDF発行時はこの estimateDate を印字し、後に請求フェーズへ進んでも上書きせず保持する。
    *   **ordered（請求待ち）から billed（請求済）への遷移時（PDF出力なし取引も含む）** : 先方指定フォーマットでの請求や勤務表提出による検収など、アプリからPDFを出力しないケースを含め、ステータスを  **billed（請求済）へ変更・保存した当日（操作日）を初期値として「請求日（invoiceDate）」へ自動セット**  する（必要に応じてユーザーが日付ピッカーで任意の請求日に修正可能。なお、親見積から作成した「請求待ち」請求書においても予定の請求日を事前入力可能とする）。この invoiceDate（＝計上対象月 billingMonth）を起点として会計モジュールの発生主義仕訳（売掛金計上日）および支払サイトに基づく入金予定日（expectedPayDate / BusinessDayHelper.adjustForward 補正後）を自動算出する。
    *   **直接 billed（請求済）登録時** : 最初から「請求日（invoiceDate）」を入力して登録する（estimateDate は null）。
*   **入金ステータス更新の専用消込フロー (_showPaymentDialog / SalesPaymentSheet)** :
    *  billed（請求済）から received（入金完了）へのステータス変更は、単なるプルダウン変更ではなく専用の  **[ 💰 入金登録 ]**  ダイアログ・シートから行い、着金日（paidDate）と口座着金額（receivedAmount）を確定して通帳ビュー・会計仕訳へ反映する。確定済み過年度の着金日に対する消込操作はバリデーションにより禁止・ガードする。
*   **赤伝（取消仕訳）計上日の原則と過年度ロックガード** :
    *  [ 売上取消（赤伝） ] ボタン押下時は、確認ダイアログにて**取消理由の入力（必須）**と**取消計上日（cancelledAt）**を指定する。
    *  過去の月次帳簿の書き換えを防ぐため、**cancelledAt のデフォルトは「取消操作を行った当日（操作日）」**とする。
    *   **強制当期補正ガード** : ユーザーが過去日付を選択しようとした際、会計モジュールの確定完了年度リスト（closedFiscalYears / BusinessDayHelper.isClosedFiscalYear）に含まれる過年度の日付はガードし、必ず当期のオープンな日付でのみ起票を許可する。
###### 3.2 複数明細行 (List<SalesItem>) による合算請求・出精値引き・税率別集計
*   **明細行構造** : 1つの販売レコード（請求書）内に複数の明細行（品目名、数量、単位、単価、税率区分、源泉徴収対象フラグ）を保持する。各行の金額（`lineAmount`）は `TaxRoundingHelper.floorToUnit(quantity * unitPrice, 1)` により1円未満切り捨てで統一算出する。
*   **合算請求・出精値引き対応** :
    *  複数案件の合算や、取引先負担の立替交通費等の追加行に対応。
    *  単価にマイナス値を入力することで「出精値引き」「口座振込手数料相当額値引き」のマイナス明細行を作成可能。
*   **インボイス制度（適格請求書）対応消費税集計** :
    *  明細行ごとに税率区分（10% 標準 / 8% 軽減 / 0% 免税・輸出免税・対象外）および外税（税抜入力）・内税（税込入力）に対応。
    *  **税率ごとの合計額に対して TaxRoundingHelper.calcConsumptionTax で1回だけ端数処理（切り捨て）**を行い、適格請求書の法定記載要件（税率ごとの対価の額および消費税額）を自動算出する。
###### 3.3 源泉徴収税の自動天引き計算（純税抜ベース標準・個人事業主モード対応）
*   **フラグ制御** : 取引先マスタ (ClientPreset.defaultWithholdingTax) および売上明細行 (SalesItem.isWithholdingTarget) に「源泉徴収あり/なし」フラグを設ける。
*   **計算基準（相殺後の純税抜小計ベース）** :
    *  外税・内税どちらの入力モードであっても、 **原則として「税抜金額（内税時は税率で割り戻した税抜金額）」をベースに計算** する（例外として取引先マスタに「税込額ベースで源泉徴収計算する（初期値 false）」オプション切替を保持）。
    *   **マイナス値引き行（出精値引き）存在時の集計ルール** : isWithholdingTarget == true である明細行のうち、プラスの品目とマイナスの値引き行の**「相殺後の純税抜小計」**に対して源泉徴収率を乗じる（TaxRoundingHelper.floorToUnit(..., 1) で1円未満切り捨て）。純税抜小計が 0円 以下の場合は 0円 とする。
*   **自動計算式（復興特別所得税含む）** :
    *  対象純税抜小計が  **100万円以下** : 対象額 × 10.21%（1円未満切り捨て）
    *  対象純税抜小計が  **100万円超** : (対象額 - 1,000,000) × 20.42% + 102,100円（1円未満切り捨て）
*   **差引請求額 ＆ 会計仕訳分離** :
    *  最終差引請求額（振込予定額） ＝ 税込合計金額 − 源泉徴収税額
    *  着金時（received）に、「源泉徴収税（個人事業主モード時は 借方：事業主貸 / 法人時は 仮払税金）」と「振込手数料（借方：支払手数料）」を正確に分離して会計仕訳へ渡す。
###### 3.4 振込手数料 ＆ 一部入金・過不足入金時の消込安全ガード
着金登録時に請求額と実着金額の差額が発生した場合、一律で振込手数料とせず、差額内訳パネルで以下の消込モードを選択させる。
1.  **振込手数料として消込完了 (received)** :
    *  差額が  **1,000円以下**  の場合は初期選択（デフォルト）としてワンタップ確定可能。
    *  差額が  **1,001円以上**  の場合は、誤計上防止のため**フライトオレンジの警告バナー（「差額が1,000円を超えています。振込手数料として処理しますか？」）**を表示し、明示的な確認チェックを必須化。
2.  **一部入金（内入金）として残高繰越 (billed 維持) ＆ 上限バリデーション** :
    *  分割入金や誤振込による不足時に選択。実着金額分を paymentHistory（SalesPaymentEntry / `RecordHelper.generateRecordId('pay')` 採番）に追記し、レコード自体は billed（一部入金ありバッジ表示）のまま維持して**「残売掛金（remainingReceivableBalance）」**を自動表示する。
    *   **上限金額バリデーション** : 入力フォーム上で、今回の消込合計額（totalSettledReceivable ＝ 実着金額＋源泉税＋手数料＋値引き調整）が現在の**「残売掛金額（remainingReceivableBalance）」を超過して入力された場合**、**「⚠️ 消込合計額が請求残高を超過しています」**という警告メッセージを表示し、**消込確定ボタンを非活性（Disabled）**にする（過入金として処理する場合は「過入金（前受金計上）として登録」トグルを明示的にONにした場合のみ許容）。
    *   **分割着金時の仕訳ルール** :
        *   **消費税** : 請求時（billed）に100%確定・起票済みのため、 **分割着金時には消費税の仕訳処理を一切行わない** 。
        *   **振込手数料・源泉徴収税** : 按分計算は行わず、 **各回の着金時（SalesPaymentEntry ごと）に実際に差し引かれた金額を実発生ベースで計上** する（借方：普通預金・支払手数料・事業主貸 / 貸方：売掛金）。
3.  **出精値引き・雑損失として調整消込 (received)** :
    *  差額のうち「振込手数料」と「値引き・雑損失」を分けて入力し消込完了。
4.  **過入金（明示的過入金登録時）** :
    *  received とし、残売掛金を超過した差額分は会計仕訳で「前受金（または仮受金）」として自動計上する。
###### 3.5 帳票PDF動的再生成 ＆ 自社・取引先スナップショット・印影・日本語フォント
*   **PDFバイナリ非保持・軽量設計 ＆ 再発行時日付不変ガード** :
    *  生成したPDFファイルのバイナリ自体はDBに保存せず、**テキストスナップショット（明細行＋発行者スナップショット＋取引先スナップショット＋印影参照ID）**から SalesPdfGenerator によりいつでもA4サイズの「御見積書」「適格請求書」PDFを動的生成し、共通プレビュー画面 **SohoDocumentPreviewPage** でプレビュー・印刷・共有可能とする。
    *   **再発行時の日付不変ルール** : すでに estimateDate または invoiceDate が確定しているレコードに対して後から何度PDF出力・再発行を行っても、 **初回の確定日付をそのまま使用してPDFを生成し、日付の上書きや不要な AuditLog の生成は一切行わない** （ユーザーが編集画面で意図的に日付や金額を修正・保存した場合のみ電帳法ルールに従い AuditLog を記録する）。
*   **税率別インボイス内訳表の算出統一（外税・内税両対応）** :
    *  PDF内の明細テーブル最終列見出しは `taxMode` に応じて「金額（税抜）」または「金額（税込）」を動的に出し分け、下部のインボイス税率別内訳表は `SalesCalculator.calculateSubtotalsByTaxCategory` および `TaxRoundingHelper.calcConsumptionTax` を用いて算出することで、外税・内税いずれの入力モードでも内訳金額と合計表の金額を完全一致させる。
*   **発行者情報スナップショット (IssuerSnapshot) ＆ 共通基盤設定への一本化** :
    *  帳票発行者情報（会社名/屋号、郵便番号、住所、電話番号、インボイス登録番号 T+13桁、振込先口座情報、印影画像参照ID companySealId）は  **共通基盤設定（グループA：AppSettings / IssuerSealSection）に一本化**  し、販売設定（`SalesSettings` / グループB）側には重複フィールドおよび入力欄を持たせない。
    *  帳票作成・確定時（`confirmBill` 含む）および訂正時に、その時点の `AppSettings`（`settingsProvider`）から `IssuerSnapshot` をテキスト凍結保存する。
*   **取引先情報スナップショット (ClientSnapshot) ＆ スポット宛先制御** :
    *  帳票作成・確定時に、選択した取引先マスタ（または手入力スポット宛先）の会社名、部署名、担当者名、敬称、郵便番号、住所、メールアドレスをテキスト凍結保存する。
    *  マスタ登録済み取引先の場合、 **一律「手動再取得ボタン（[ 🔄 マスタの最新を反映 ]）」のみで更新** する仕様とし、マスタ編集による過去見積書・請求書宛先の意図しない自動書き換えを防止する。
    *   **スポット宛先（マスタ未登録取引先）の制御** : 画面上でスポット宛先を手入力した場合は ClientSnapshot.clientId を 'spot'（または空文字 ""）として保存し、登録モーダル・詳細画面上の  **[ 🔄 マスタの最新を反映 ] ボタンを自動的に非活性（Disabled）**  にする。
*   **印影登録・未登録時フォールバック ＆ 後登録反映 (AppSettings.companySealId)** :
    *  共通基盤設定画面にて透過PNGの角印・丸印画像を登録し、実体バイナリは ReceiptStorageRepository（分離ストレージ）へ保存する。
    *   **印影未登録時 (companySealId == null)** : ダミー枠や「印」文字を表示せず、**印影枠そのものを非表示（描画スキップ）**とし、発行者情報を右端に詰めてレイアウトする。
    *   **見積書・印影未設定時のフォールバック** : 見積書（未確定帳票 isEstimateRecord == true）またはスナップショット側の companySealId が未設定（null / 空文字）の場合は、PDF生成時に最新の AppSettings.companySealId をフォールバックとして参照し、帳票作成後に登録した印影も自動的に反映可能とする。
*   **PDF日本語フォント方針（完全オフライン対応）** :
    *  Google Fonts の  **Noto Sans JP（Regular / Bold）**  の .ttf ファイルをアセット（assets/fonts/）にバンドルして使用する。ネットワーク接続不要で全プラットフォーム（iOS / Android / Windows / macOS）同一レイアウトの日本語PDFを生成可能とする。
###### 3.6 見積からの請求起票（1：N 紐づけ）＆ 事前保存付き連続コピー（複製）機能
複雑な定期自動バッチや自動分割ロジックを排し、直感的かつ誤紐づけを構造的に防ぐ「見積からの請求起票」および「連続コピー機能」を採用する。
1.  **見積からの単月請求書起票（見積：請求 ＝ 1：N 紐づけ）** :
    *  見積レコード（estimated / ordered 受注済）のカードボタン  **[ 請求作成 ]**  を押下すると、親見積ID（sourceEstimateId）および親見積番号（sourceEstimateDisplayCode / 例: EST-20261201-01）を引き継いだ単月請求書の下書き（buildDraftInvoiceFromEstimate）を **初期ステータス「請求待ち（SalesStatus.ordered）」・請求日未確定（invoiceDate: null）** で生成し、 **そのまま登録・編集シート（SalesQuickSheet / isNewFromEstimate: true）を起動** する。
    *  シート上では**取引先・件名が親見積から固定ロック（読み取り専用）**され、ステータスは「請求待ち（ordered）」または「請求済（billed）」から選択できる。ユーザーは単月分の金額・数量・契約期間・予定請求日を調整した上で登録を確定する（元見積レコードは総額・全期間の見積書PDF再現用・仕訳ゼロのまま保持され、二重計上を構造的に排除する）。
2.  **レコードコピー（複製）機能の引き継ぎルール ＆ シート内連続起票フロー** :
    *   **事前自動保存 ＆ 編集シート内連続切替** : 編集シート右上のコピーボタンまたは下部の [ 保存して翌月複製 ] を押下すると、現在編集中の内容（期間・金額・明細行等）を**先に自動保存**したうえで翌月シフトした新規レコードを生成し、**編集シートを閉じずにそのまま新レコードの編集画面へ切り替える**ことで複数月分の連続起票を可能とする。
    *   **見積レコードのコピー** : 取引先・件名・明細行を引き継いだ独立した新規見積（estimated /  **sourceEstimateId: null** ）として複製する（類似案件の新規見積作成用であり、コピー元とは紐づけない）。
    *   **請求レコードのコピー（複数月・継続請求対応）** : 取引先・件名・明細行・金額に加えて  **親見積への紐づけ（sourceEstimateId / sourceEstimateDisplayCode）をそのまま引き継ぎ** 、契約期間（contractStartDate〜contractEndDate）および請求日（invoiceDate）を翌月へスライドした新規請求レコードを作成する（入金履歴・監査履歴はリセット）。これにより、複数月契約や毎月同額請求において別の見積と取り違えるミスを完全に防止する。
###### 3.7 入金予定日の土日祝後ろ倒し自動補正 (BusinessDayHelper.adjustForward 連携)
*  支払サイトに基づき算出された入金予定日が土曜日・日曜日および日本の祝日 (holiday_jp) に該当する場合、 **BusinessDayHelper.adjustForward により翌営業日（平日）へ自動後ろ倒し算出** して入金予定日 (expectedPayDate) とする。
###### 3.8 勤怠モジュール工数連動（非同期スナップショット ＆ 採算分析リンク）
*   **非同期・切り離し原則** : [ 📊 勤怠の月間工数から引用 ] を実行して SalesRecord を保存した後は、勤怠側の打刻や工数配分が後から修正されても、確定済みの売上金額や明細行（SalesItem）が自動変更されたり差分警告が出たりすることはない（請求金額の安定性を保護）。
*   **採算分析リンク (taskPresetId)** : SalesItem に保持する taskPresetId は、詳細画面・分析画面にて「この案件に今月何時間稼働したか（実質時間単価 ＝ 売上金額 ÷ 勤怠実績工数）」をリアルタイム参照するための紐づけキーとして機能する。
###### 3.9 外貨取引 (USD) 拡張枠組み（先行モデル定義）
*  データモデルには最初から currency（初期値 JPY）、exchangeRate（初期値 1.0）、amountInBaseCurrency（円換算確定額）、exchangeGainLoss（為替差損益）を保持する。
*  初期フェーズでは円貨 (JPY) 固定で動作させ、外貨対応フェーズにてUIの通貨切替・レート入力欄および着金時為替差損益算出を有効化する（モデル変更・マイグレーション不要）。

--------------------------------------------------------------------------------

###### 4. 電帳法対応 不可逆監査履歴 (auditLogs) ＆ 過去版PDF再出力
*   **記録対象トリガーの範囲（ノイズ防止）** :
    *  新規作成直後の下書きや、estimated（見積中）・ordered（受注済）段階での金額・品目の試行錯誤・軽微修正では auditLogs を生成しない。
    *   **billed（請求済）へ確定した瞬間を起点** とし、それ以降の「請求確定（confirmBill）」「内容訂正（update）」「一部入金消込（paymentEntry）」「入金完了消込（statusChange）」「取消赤伝（cancel）」「貸倒処理（badDebt）」の実行時に、変更前レコード全体（明細行、IssuerSnapshot、ClientSnapshot を含むJSON）を SalesAuditLog へ不可逆で追記保持する。
    *   **多重ネスト防止とJSON正規化保存** : snapshotBefore 保存時は過去ログの重複肥大化を防ぐため auditLogs: [] とした純粋な版スナップショットを記録し、Vault（Hive）読み込み時は jsonDecode(jsonEncode(...)) によりネスト階層の型整合性を保証する。
*   **版数バッジ ＆ 改訂履歴UI (SalesAuditHistorySection) からの過去版PDF再出力** :
    *  改訂履歴が存在するレコード（auditLogs.isNotEmpty）は、一覧カード上に現行版数バッジ（例：第2版）を表示する。
    *  編集シート（SalesQuickSheet）下部の折りたたみセクション「電子帳簿保存法・改訂履歴」にて、現行保存版および過去の全操作ログ（操作日時・操作種別・訂正理由・版数［※UIDは非表示］）を一覧表示し、各版の  **[ 第X版再現 ]**  ボタンから当時のスナップショットを忠実に再現した適格請求書PDF（右上に 第X版 (履歴再現) バッジ印字）を共通プレビュー画面 **SohoDocumentPreviewPage** でいつでもプレビュー・印刷・再出力できる。

--------------------------------------------------------------------------------

###### 5. OS ローカル通知連携 (SalesNotificationHandler)
*   **入金予定日当日の朝通知 (Notification ID: 200000 + record.id.hashCode.abs() % 100000)** :
    *  端末ローカル処理（100,000通りのハッシュ範囲で衝突防止）として、ログイン中ユーザー自身の未入金レコード（expectedPayDate）に対し、 **当日の朝 08:00**  に「本日は〇〇様の売上入金予定日です。着金をご確認ください」というローカル通知を自動予約する（received 完了または cancelled 時に自動キャンセル）。
--------------------------------------------------------------------------------
###### 6. 明細データモデル設計 (sales_model.dart / vault_sales)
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
  final String id;                  // 行UUID (RecordHelper.generateRecordId('itm'))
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

  /// 行金額 (TaxRoundingHelper 1円未満切り捨て)
  double get lineAmount => TaxRoundingHelper.floorToUnit(quantity * unitPrice, 1);
}
/// 🏢 発行者情報スナップショット (帳票PDF自社欄再現用テキスト凍結データ / 共通設定 AppSettings より生成)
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

/// 💳 一部入金・着金履歴モデル (分割入金消込・各回実発生ベース仕訳対応)
class SalesPaymentEntry {
  final String id;                  // 入金履歴UUID (RecordHelper.generateRecordId('pay'))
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
/// 🔒 販売監査ログ (電帳法・billed以降確定後の不可逆スナップショット)
class SalesAuditLog {
  final String id;                  // ログUUID (RecordHelper.generateRecordId('aud'))
  final DateTime timestamp;         // 操作日時
  final String operatorUserId;      // 操作者ユーザーID (内部識別用・UI完全非表示)
  final String action;              // 'confirmBill' / 'update' / 'paymentEntry' / 'statusChange' / 'cancel' / 'badDebt'
  final Map<String, dynamic> snapshotBefore; // 変更前レコードJSON (多重ネスト防止のため auditLogs: [] で正規化)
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
  final String id;                  // 内部UUID (RecordHelper.generateRecordId)
  @override
  final String displayCode;         // 管理コード (例: EST-20261201-01, INV-20261201-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 所有ユーザーID (UI完全非表示・内部識別用)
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

  // 見積紐づけ（見積：請求 ＝ 1：N 対応 / 請求コピー時も自動引き継ぎ）
  final String? sourceEstimateId;          // 親見積レコードのUUID (見積本体・直接請求時は null)
  final String? sourceEstimateDisplayCode; // 親見積の管理コード (例: EST-20261201-01 / 画面・帳票参照用)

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

  // 日付・契約期間・消込・ステータス
  final String billingMonth;               // 計上対象月 (YYYY-MM / invoiceDate 基準)
  final DateTime? contractStartDate;       // 契約開始日 (対象期間開始)
  final DateTime? contractEndDate;         // 契約終了日 (対象期間終了)
  final DateTime? estimateDate;            // 見積日 (見積書PDF再現用・請求後も保持)
  final DateTime? invoiceDate;             // 請求日 (適格請求書PDF再現用・発生主義仕訳基準日)
  final DateTime? expectedPayDate;         // BusinessDayHelper.adjustForward 後ろ倒し補正後入金予定日
  final List<SalesPaymentEntry> paymentHistory; // 入金履歴 (一部入金・分割消込対応)
  final DateTime? actualPayDate;           // 最終着金日
  final double actualReceivedAmount;       // 累計口座着金額
  final double transferFee;                // 累計振込手数料
  final SalesStatus salesStatus;           // 6ステップステータス
  final DateTime? cancelledAt;             // 取消日 / 貸倒日 (赤伝・貸倒仕訳起票日・操作日原則・過年度ロック対象)

  // 帳票再現・監査履歴
  final IssuerSnapshot? issuerSnapshot; // 発行時点の自社情報・印影参照スナップショット (AppSettings由来)
  final List<SalesAuditLog> auditLogs;  // billed以降確定後の不可逆監査履歴
  final String? memo;               // 備考・帳票記載メモ

  /// 見積レコード判定 (親見積番号が未設定かつ見積中/受注済の場合)
  bool get isEstimateRecord =>
      sourceEstimateId == null &&
      (salesStatus == SalesStatus.estimated || salesStatus == SalesStatus.ordered) &&
      invoiceDate == null;

  /// レコード種別に応じた画面表示用ステータスラベル
  String get displayStatusLabel {
    switch (salesStatus) {
      case SalesStatus.estimated:
        return '見積中';
      case SalesStatus.ordered:
        return isEstimateRecord ? '受注済' : '請求待ち';
      case SalesStatus.billed:
        return '請求済';
      case SalesStatus.received:
        return '入金完了';
      case SalesStatus.cancelled:
        return '取消済';
      case SalesStatus.badDebt:
        return '貸倒済';
    }
  }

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

/// ⚙️ 売上管理設定モデル (SalesSettings - 発行者情報は共通設定 AppSettings へ一本化)
class SalesSettings {
  final String tenantId;
  final String userId;
  final String autoPrefixEstimate;
  final String autoPrefixInvoice;
  final List<ClientPreset> clientPresets;

  SalesSettings({
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.autoPrefixEstimate = 'EST-',
    this.autoPrefixInvoice = 'INV-',
    List<ClientPreset>? clientPresets,
  });
}
```

--------------------------------------------------------------------------------

###### 7. UIコンポーネント構成 ＆ レスポンシブ適応仕様 (features/sales/ ＆ core/widgets/ / spec_responsive-v1.md 準拠)
*   **7.0 共通・事業年度セレクター ＆ 12ヶ月期間指定バー (core/widgets/fiscal_period_selector.dart / 会計モジュール共通)** :
    *   **対象年度セレクター（左右矢印切替）** : AppSettings.effectiveFiscalEndMonth と完全連動し、個人事業主モード（soleProprietor）時は暦年（2026年度（2026/01～2026/12））、1人法人モード（corporate）時は決算月連動（例：3月決算なら 2026年度（2026/04～2027/03））をリアルタイム自動表示する。
    *   **期間指定バー（12ヶ月複数範囲選択タイル ＋ [ 全月 (年度) ] リセット）** : 初期状態は全12ヶ月選択（年度全体）。1タップ目で単月選択、2タップ目で1タップ目との連続範囲選択、同月再タップまたは [ 全月 (年度) ] ボタンで年度全体へリセットする（分割画面・2ペイン左列等の狭幅時は月ラベル自動短縮対応）。
*   **7.1 販売管理詳細画面 (SalesDetailPage / `SohoMasterDetailLayout` 適用)** :
    *  すりガラス BackdropFilter ヘッダー（SohoGlassAppBar）、共通部品 FiscalPeriodSelector、2×2 KPIカード（ **期間指定バーの単月・範囲絞り込みに影響されず、常に選択中の年度［12ヶ月全体］の累計指標を安定表示** ：売上高［当年度・発生主義］・売掛金残高［未回収］・着金額［当年度・現金主義］・源泉徴収累計［当年度］）、ステータスフィルタチップ（すべて / 見積中 / 受注済 / 請求待ち / 請求済 / 入金完了 / 取消済 / 貸倒済・`Wrap` による画面幅自動折り返し2行対応）、複合検索バー（ **伝票単位の文字列項目全般を検索対象とし、明細品目名・作業内容は検索ノイズ防止のため除外** ）、期間抽出ロジック（請求日・見積日・入金予定日・実着金日・契約期間・計上対象月のいずれかが選択期間に該当するレコードを抽出）、明細リスト（管理コード・改訂版数バッジ [第X版]・親見積番号バッジ・一部入金残高バッジ・[ 見積書PDF / 請求書PDF ] / [ 編集 ] / [ 請求作成 ] / [ 入金登録 ] / 取消赤伝・貸倒・論理削除メニュー対応）。
    *  **レスポンシブ2ペイン分割（`width >= 760pt`）** : 画面幅 `760pt` 以上では `SohoMasterDetailLayout` により左右2列に分割し、**左ペイン（幅 `360pt` 固定）**に `FiscalPeriodSelector`・複合検索・ステータスフィルタ・売上一覧（選択中はフライトオレンジ `1.5pt` 枠線）を、**右ペイン（残り幅・最大 `720pt`）**に年度累計KPIカードおよび選択中伝票のインライン詳細パネル（取引先スナップショット・複数明細行・着金履歴 `paymentHistory` タイムライン・監査履歴版数切替・帳票PDFプレビュー起動ボタン群）を常時描画する。`width < 760pt` では1カラム縦スクロールとし、明細タップで `showSohoAdaptiveSheet` を起動する。
    *  **統一明細タイル（`SohoAdaptiveRecordTile` ＆ `SohoStatusBadge`）** : 売上一覧の各行は描画幅に応じて「3行（`maxWidth < 420pt`：1行目＝請求日/見積日・`[第2版]`タグ［高さ `20pt`］・統一ステータスバッジ `SohoStatusBadge`［高さ `22pt`・最小横幅 `68pt`］、2行目＝取引先名／件名 最大2行、3行目＝管理コード `INV-`・入金予定日 ＋ 右端に税込請求額 `17pt` Monospace `FittedBox`、任意フッタースロット `bottomWidget` に一部入金残高警告バッジ） ⇔ 2行（`maxWidth >= 420pt`）」へ自動変形する。
*   **7.2 見積・売上登録シート (SalesQuickSheet) ＆ 監査履歴 (SalesAuditHistorySection) (`showSohoAdaptiveSheet` ワイド入力モーダル適用)** :
    *  適応型すりガラスモーダル（`< 600pt` は下端ボトムシート、`>= 600pt` は中央ダイアログ `maxWidth: 860pt`、`width >= 720pt` の横長時は「左カラム：取引先・日付・支払条件」「右カラム：複数明細行エディタ・リアルタイム税額集計・下部固定アクションバー」へ内部2カラム分割）、右上 [ 帳票PDFプレビュー ] ＆ [ 複製 ] アイコンボタン（現在編集中の内容を自動保存したうえで翌月シフトデータへ切り替え、シートを閉じずに連続作成可能）、取引先選択（ClientSnapshot 自動展開＋手動マスタ再反映ボタン［スポット時は自動非活性］＋スポット宛先手入力対応）、契約期間ピッカー（contractStartDate〜contractEndDate）、ステータス連動日付入力（estimated時は見積日 estimateDate、親見積からの請求待ちおよびbilled遷移時は請求日 invoiceDate 選択・編集可能）、複数明細行エディタ（品目・数量・単価・税率・源泉対象切替・値引き行追加・[ 📊 勤怠工数引用 ] ボタン）、税率別集計＆純税抜ベース源泉徴収リアルタイムプレビュー、下部折りたたみ  **SalesAuditHistorySection（電子帳簿保存法・改訂履歴：現行版および過去の全操作ログと [ 第X版再現 ] PDFプレビュー起動）** 、見積からの請求書作成モード（isNewFromEstimate: true：初期ステータス「請求待ち（ordered）」・親見積の取引先・件名固定ロック）、請求登録時の [ 保存して翌月複製 ] 連続入力アクション、削除時の確認アラート（SohoConfirmDeleteDialog）。
*   **7.3 入金消込ダイアログ・シート (_showPaymentDialog / SalesPaymentSheet / `showSohoAdaptiveSheet` 標準モーダル適用)** :
    *  `< 600pt` は下端ボトムシート、`>= 600pt` は最大幅 `520pt` の中央すりガラスダイアログとして1カラム描画。着金日・実着金額・差引振込手数料・源泉徴収天引き額・値引き調整額入力、上限バリデーション（残売掛金超過で警告＆消込確定ボタン非活性）、確定済み過年度の着金日ガード、入金完了ステータス遷移チェック対応。
*   **あああ** : 
*   **7.4 帳票PDF生成・プレビュー (SalesPdfGenerator / SohoDocumentPreviewPage)** :
    *  現在のレコードまたは auditLogs の過去バージョン（SohoDocumentPreviewPage.fromAuditLog）から「御見積書」「適格請求書」をA4レイアウト（Noto Sans JP アセットフォント・IssuerSnapshot 印影合成［未登録時は枠非表示／見積書や未登録スナップショット時は最新共通設定印影へフォールバック］・ClientSnapshot 宛先・外税/内税両対応インボイス税率別内訳表付き）でリアルタイム描画し、印刷・PDF保存・共有を実行（再発行時も確定済み日付を維持）。
*   **7.5 設定画面セクション (SalesSettingsSection)**:
    *  自動採番プレフィックス（見積 EST- / 請求 INV-）、取引先マスタ管理（支払サイト・振込手数料負担区分・源泉徴収デフォルト・税込ベース源泉例外オプション）。※自社発行者情報・印影設定は共通基盤設定（グループA：IssuerSealSection）へ一本化済。
