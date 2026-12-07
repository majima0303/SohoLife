###### SOHO LIFE 仕様書 03：経費モジュール確定仕様書 (spec_expense-v7.md)
* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / TaxRoundingHelper / RecordHelper、ユーザー識別表示統制）は spec_core-v5.md を参照のこと。

###### 📸 経費モジュール (features/expense/) 【Phase 2 確定統合仕様】
カレンダー基準（毎月1日〜末日）の経費登録（①手動入力 ／ ②レシート連続撮影・オンデバイスOCR仮登録 ➔ 画像プレビュー照合手修正による統一合流）、定額固定費マスタの自動起票（BusinessDayHelper.adjustForward による土日祝後ろ倒し補正）、4段階精算ステータス管理（バッジ色分け・ロック保護・リアルタイム同期）、登録後の重複検知事後チェック（同一日・同一金額・同一支払先のワーニングバナー＆明細警告マーク）、TaxRoundingHelper 準拠の消費税計算、RecordHelper 準拠の採番統一、確定済み過年度ロック保護、電子帳簿保存法（電帳法）完全準拠の監査履歴・証憑ストレージ分離、および会計モジュール連動型自動仕訳制御を備えた完全独立モジュール。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ準拠 ＆ マルチユーザー書き込み原則
###### 1.1 共通基盤規則 ＆ 共通ヘルパー・ユーザー識別統制への同調
* **3軸カラー統治** : ディープフライトネイビー (0xFF102A43)、フライトオレンジ (0xFFF18F01)、成功グリーン (0xFF2E7D32) を基本配色とし、未処理タスク・仮登録要確認・重複疑い警告・要確認エラーをフライトオレンジ（および読み取りエラー時は警告レッド）で強調する。
* **5パターン動的テーマガバナンス** : AppThemePalette.fromMode(settings.themeMode) を通じ、ディープネイビー、OLEDブラック、スレートグレー、クリーンライト、OSシステム自動追従の全テーマで即座に表示反転・視認性を保護する。
* **等幅フォント (Monospace) 徹底** : 税込金額、消費税額、インボイスT番号、管理コード (displayCode)、発生日付、精算バッチID (settlementId) などの数値・識別記号はすべて等幅フォントで表記する。
* **ユーザー識別子の表示統制（UID非表示・氏名統一）** : 経費明細一覧・詳細および監査履歴（ExpenseAuditLog）の操作者表示では、認証基盤UID（userId / operatorUserId）を画面上に一切表示せず、ユーザーマスタ（TenantMember）に紐づく**表示名（氏名）**を表示する。
* **BaseRecord V3 メタデータ規約 ＆ 共通ヘルパー統一** :
  * すべての経費明細および固定費マスタは、内部主キー (id: RecordHelper.generateRecordId), 画面表示用コード (displayCode: RecordHelper.generateDailyDisplayCode / generateMasterDisplayCode), 組織識別子 (tenantId), 対象ユーザー (userId), 承認状態 (status), 作成・更新日時 (createdAt, updatedAt), バージョン (version), 論理削除フラグ (isDeleted) を保持する。
  * 内税消費税計算（1円未満切り捨て）は TaxRoundingHelper.calcConsumptionTax(amount: amount, rate: taxRate, isTaxIncluded: true) を使用する。
###### 1.2 マルチユーザー書き込みスコープ原則 ＆ 権限管理 (RBAC)
* **自己所有レコード限定の自動書き込み** : 定額固定費のさかのぼり自動起票 (rollInFixedCosts) および支払日到来時の自動消込確定 (autoSettleOnArrival) 処理は、**現在ログイン中のユーザー自身のレコード (userId == currentUser.id) のみが直接の自動書き込み対象**となる。他ユーザーのデータを裏側で自動変更しない。
* **テナント統合参照** : 会計モジュールや管理者（admin / accountant）画面からは、同一 tenantId 内の全ユーザーの経費・仕訳データを安全に横断集計・閲覧できる構造とする。
* **RBAC インターフェース適用** : 画面上のボタン制御・マスタ編集権限は PermissionProvider（admin / accountant / member）を経由する。

--------------------------------------------------------------------------------

###### 2. カード表示項目 (ExpenseHomeCard / CockpitModuleCard 準拠)
コックピットメイン画面に配置される経費ホームカードの表示および操作仕様は以下の通りである。
* **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスクあり（hasPendingTask == true: 仮登録 draft の要確認レシート存在、未精算の個人立替経費存在、T番号形式不備、または重複疑い明細あり）時は枠線をフライトオレンジ (0xFFF18F01, 1.5pt) へ変更し、アプリ起動時に最上部へ固定・自動強制展開する。
* **タイトル** : 📸 経費管理 // 今月の経費
* **メイン数値** : 今月の確定経費合計額（例: ¥99,999 等幅 Monospace ※status == ApprovalStatus.draft の仮登録明細は合計額から除外）
* **アコーディオン部** :
  * 仮登録要確認・未精算・T番号不備・重複疑い警告バナー（すりガラス BackdropFilter 適用、フライトオレンジ強調）
  * バッジサマリー行: 仮登録（要確認/エラー）件数バッジ、未精算立替件数バッジ（1人法人モード時）、重複疑い件数バッジ、T番号形式不備件数バッジ
  * 直近の経費登録明細リスト（今月分・最大3件・Inset Groupedサブカード内）
  * 右下詳細リンク: [ 経費詳細画面へ ＞ ] (CupertinoPageRoute で遷移)
* **常時アクションバー（下部固定）** : [ ＋ 経費登録 ]（手動入力シート起動）＋ [ 📷 連続撮影 ]（レシート連続撮影カメラ起動）のデュアルアクションボタン

--------------------------------------------------------------------------------

###### 3. 業務要件・登録導線・マスタ管理・自動起票・重複チェックロジック
###### 3.1 経費登録の2パターンと統一合流フロー
経費の登録導線は以下の2パターンで構成し、いずれも通常の登録完了状態（1人法人モード時は unsettled［未精算］から個別精算または給与紐づけへ進むフロー／個人事業主モード時は確定扱い）へ統一合流する。

| 入力パターン                                           | 初期生成時の状態                                                                                                                            | 確認・手修正後の遷移（合流地点）                                                                                                                                                                                             |
| :----------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------ | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **① 手動で入力**<br>（ExpenseQuickSheet 新規作成）     | ユーザーが各項目を入力して保存                                                                                                              | 保存実行で**通常登録完了**（status: ApprovalStatus.approved）。<br>・1人法人（立替ON時）：unsettled（未精算）となり、個別精算または給与紐づけの対象になる。<br>・個人事業主 / 会社直接払い：即座に確定・会計仕訳起票。       |
| **② レシート撮影 ➔ OCR仮登録**<br>（連続撮影一括送信） | 撮影・一括送信時に採番＋裏側OCR解析を実行し、**仮登録 (status: ApprovalStatus.draft)** として保存（合計額・会計仕訳・精算対象には含めない） | ユーザーがプレビュー画像を見ながら手修正して **[ 保存（登録完了） ]** を押した瞬間に**①とまったく同じ状態（status: ApprovalStatus.approved / 1人法人立替時は unsettled）へ合流**し、以降の個別精算・給与紐づけフローに乗る。 |

###### 3.2 レシート連続撮影 ＆ オンデバイスOCR仕様（スマホ優先・無料完結）
* **プラットフォーム方針 ＆ エンジン構成** :
  * **メイン対象（iOS / Android）** : **Google ML Kit Text Recognition（日本語モデル同梱・完全オンデバイス）** を採用し、オフライン・ランニングコストゼロで高速解析を行う。
  * **サブ対象（Windows / macOS）** : ネイティブOCR未対応時はエラーを出さず「画像・PDF添付＋手入力モード」へ自動フォールバックする（将来高精度API等を差し替え可能な抽象クラス ReceiptOcrEngine 経由で実装）。
* **連続撮影モーダル (ReceiptBatchCameraSheet) ＆ 一括送信キュー** :
  * [ 📷 連続撮影 ] から起動し、画面を閉じずに複数枚のレシートを連続撮影（またはアルバムから複数枚一括選択）できる。
  * サムネイル確認・個別削除後、**[ ○枚を一括送信（仮登録） ]** を押下すると UI を待たずに全枚数分のレコードを即時生成・ローカル保存し、バックグラウンドキュー（ReceiptOcrQueueNotifier / 別スレッド処理）で順次OCR解析を実行する（アプリ中断時は次回起動・経費画面表示時に未解析キューを自動再開）。
* **仮登録 (status: ApprovalStatus.draft) レコードの初期値 ＆ 除外ガードルール** :
  * **管理コード** : RecordHelper.generateRecordId('exp') / RecordHelper.generateDailyDisplayCode('EXP', today) を即時採番。
  * **勘定科目 (category)** : **雑費** を初期セット（手修正時に任意の科目へ変更可能）。
  * **個人立替フラグ (isReimbursable)** :
    * **1人法人モード (BusinessMode.corporate)** : **true（立替ON）** を初期セット。
    * **個人事業主モード (BusinessMode.soleProprietor)** : **false（立替OFF）** を初期セット。
  * **証憑分離保存** : ReceiptStorageRepository へ画像を分離保存し、receiptIds と storageType: ExpenseStorageType.scanner を紐づけ。
  * **集計・精算・重複チェックからの完全除外ガード** : 仮登録（status == ApprovalStatus.draft）の明細は「今月の経費合計」「会計仕訳」「個別精算の一括選択リスト」「給与モジュールからの未精算経費取り込み検索（linkExpensesToPayroll）」「重複検知事後チェック」のすべてから完全に除外する。
* **確定済み過年度日付のOCR抽出時ガード（デッドロック防止）** :
  * バックグラウンドOCR解析で抽出された日付が会計モジュールの確定済み過年度（BusinessDayHelper.isClosedFiscalYear）に該当する場合、レコードの date 自体を過年度日付へ上書きすると編集・削除ロックがかかってしまうため、**date は撮影当日のまま保持**しつつ、ocrStatus = OcrStatus.error および ocrErrorMessage に過年度検知メッセージをセットする。
* **OCR解析ステータス (OcrStatus) と一覧バッジ表示** :

| OcrStatus                   | 判定条件                                                                                                     | 画面バッジ表示                                                    |
| :-------------------------- | :----------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------- |
| **analyzing**（解析中）     | バックグラウンドキューでOCR解析待ち・実行中                                                                  | スレートグレー (Colors.blueGrey) / スピナー表示 OCR解析中...      |
| **completed**（解析完了）   | 日付・金額（1円以上）・支払先の主要項目が抽出でき、形式エラーがない状態                                      | **フライトオレンジ (0xFFF18F01)** バッジ 仮登録・要確認           |
| **error**（読み取りエラー） | 金額 0円、認識率30%以下相当の抽出失敗、T番号形式不備（T+13桁不一致）、または確定済み過年度日付を検知した状態 | **警告レッド (Colors.redAccent)** バッジ 要修正（読み取りエラー） |
###### 3.3 通貨・金額入力の前提条件
* **日本円 (JPY) 確定金額運用** : 外貨での直接入力・動的レート変換は経費モジュール内では行わず、**日本円（JPY）換算後の確定税込金額**を入力・保持する運用に統一する。
###### 3.4 勘定科目マスタ管理 (テナント共通マスタ × ユーザー別表示フィルタ)
* **テナント共通マスタ (tenantId 単位)** : 会社全体で共有される勘定科目マスタ（旅費交通費、通信費、地代家賃、会議費、消耗品費、新聞図書費、支払手数料、雑費等）として管理する。
* **デフォルト科目の保護** : システム初期設定のデフォルト科目は物理削除不可とし、テナント単位での有効/無効 (isActive) 切替のみを許容する。
* **ユーザー追加科目の削除制限 (参照整合性ガード)** :
  * **未使用科目（利用実績 0件）** : 物理削除が可能。
  * **使用済み科目（利用明細 1件以上あり）** : 過去の集計データ整合性を保持するため物理削除をロックし、テナント無効化 (isActive: false) または論理削除 (isDeleted: true) のみを適用する。
* **ユーザー別表示フィルタ (UserSettings.hiddenCategoryIds)** : 各ユーザーは自身の個人設定として、入力モーダル (ExpenseQuickSheet) のドロップダウンに表示する勘定科目の非表示リスト (hiddenCategoryIds) を個別に設定できる。
###### 3.5 定額固定費マスタ管理 (FixedCostRecord / vault_fixed_costs)
* **テナント共通マスタ管理** : 地代家賃、通信費、定期サブスクリプション等の固定費マスタを tenantId 単位で管理し、追加・編集・削除権限は RBAC で制御する。
* **UI ＆ バリデーション連動** : 「当月末日 (isMonthEnd)」スイッチを **ON** に切り替えた瞬間、引き落とし日入力欄 (payDay) を**即座にクリア (空欄・非活性)** にする。
* **安全な削除ダイアログ** : 固定費マスタの削除ボタン押下時は直接削除せず、「来月以降の自動起票が停止し、過去の起票済み明細は保持されます」旨を記載した確認アラートダイアログを表示した上で論理削除 (isDeleted: true) を行う。
* **さかのぼり自動起票 (rollInFixedCosts)** :
  * アプリ起動時および経費画面表示時に自動実行する。前回起票済み月から当月までの間に未起票月が存在する場合（年跨ぎ含む）、**過去の未起票月分をさかのぼって一括生成**する。
  * 発生日（引落日）が土日および日本の祝日 (holiday_jp) にあたる場合は、**BusinessDayHelper.adjustForward(targetDate) により自動的に翌営業日（平日）へ後ろ倒し補正**した日付で起票する（補正後の日付が確定済み過年度に該当する場合は自動起票をスキップ）。
  * 自動起票された明細は初期状態の精算ステータスを unsettled とし、1人法人モード時は固定費マスタの立替初期値 (defaultIsReimbursable) を引き継ぐ。
###### 3.6 登録後の重複検知事後チェック機能（ワーニングバナー ＆ 明細マーク）
* **重複判定ロジック（仮登録除外スコープ）** : 論理削除されておらず（isDeleted == false）、**通常登録完了済み（status != ApprovalStatus.draft）**かつ除外フラグが未設定（ignoreDuplicateWarning == false）の明細のうち、**①取引年月日（YYYY-MM-DD）・②税込金額（amount）・③支払先（正規化後 vendor、空欄除く）の3項目すべてが一致するレコードが2件以上存在する場合**に重複候補と判定する（OCR誤認識を含む未確認の仮登録データ同士での重複エラー乱発を防止）。
* **経費詳細画面 (ExpenseDetailPage) 上部ワーニングバナー** :
  * 当該表示月（または選択期間内）に重複候補が存在する場合、KPIカード直下・明細リスト最上部に**フライトオレンジ (0xFFF18F01) 枠線＋薄オレンジ背景のワーニングバナー**（⚠️ 重複の可能性がある明細が ○件 見つかりました（同一日・同一金額・同一支払先））を表示する（0件時は非表示）。
  * バナータップで「重複候補のみ表示」フィルタが即座に適用され、該当明細を並べて確認・不要分の論理削除ができる。
* **対象明細行の警告マーク ＆ 誤検知除外** :
  * 重複判定に該当したすべての明細カード（1件目・2件目以降の両方）に、**フライトオレンジの警告アイコン (Icons.warning_amber_rounded) ＋「重複疑い」バッジ**を表示する。
  * 正当な同日・同額取引である場合は、編集シート（ExpenseQuickSheet）内の **[ 重複警告を除外（別取引として確定） ]** スイッチ（ignoreDuplicateWarning = true）を ON にすることで警告対象から除外できる。

--------------------------------------------------------------------------------

###### 4. 登録・編集モーダル (ExpenseQuickSheet) 仕様
###### 4.1 UI 構造 ＆ 画像プレビュー照合UI ＆ 発生日ピッカー
* **モーダル外観** : iOS風角丸16ptすりガラスブラー (BackdropFilter) モーダル。
* **画像プレビュー照合UI（仮登録手修正・証憑添付時）** :
  * 証憑画像が添付されている明細を ExpenseQuickSheet で開いた際、**スマホ縦画面では上部（日付バー直下）に高さ 180pt のピンチズーム・上下スクロール対応レシート画像プレビュー領域を固定配置**し、下部入力フォームのみを縦スクロールさせる（タップで全画面拡大ビューアも開閉可能）。
  * PC・タブレット横画面（幅 768px 以上）では、左ペインにレシート全体プレビュー、右ペインに入力フォームを並べる**左右2ペイン表示**へ自動切替する。
  * OCR読み取りエラー項目（金額0円・T番号不備等）は入力欄の枠線を赤色で強調する。
  * **確定済み過年度日付のOCR抽出時ワーニング表示** : ocrErrorMessage に過年度検知が記録されている場合、プレビュー直下に警告レッドのエラーバナーを表示して原則削除を促し、真に必要な場合の正規解除手順を明示する：
    > ⚠️ 確定済みの過年度日付（YYYY/MM/DD）が読み取られました。原則としてこの仮登録明細を削除してください。本当に過年度への計上が必要な場合は、先に「会計・決算」画面から管理者権限で確定ロックを解除（再オープン）して登録したあと、再度「年度末繰越」を実行してください。
* **easy_date_timeline カレンダーバー** : モーダル上部に横スクロール可能な日付タイムラインバー（日本語 ja ロケール、等幅フォント、選択日フライトオレンジ強調）を常駐配置。
* **クイックジャンプチップ ＆ カレンダーボタン** :
  * タイムライン上部に **[ 今日 ] [ 昨日 ] [ 先月末 ]** のワンタップ移動チップを配置。
  * 過去月・長距離の日付選択用に **[ 📅 カレンダー ]** ボタンを併設し、タップで CupertinoDatePicker ドラムロールを起動する。
###### 4.2 連続入力アクション (「保存して次を入力」) ＆ 勘定科目連動保持ルール
* **効率化項目保持仕様** : 同一店舗・出張先での複数レシートを高速入力するため、[ 保存して次を入力 ] 押下時は **「証憑ファイル参照 (receiptIds / receiptBase64)」および「自動採番ID/表示コード」のみをクリア** し、以下のすべての入力項目を保持したまま次の入力状態へ移行する：
  * **保持対象項目** : 発生日 (date)、支払先 (vendor)、件名・摘要 (title)、勘定科目 (category)、税込金額 (amount)、消費税率 (taxRate)、消費税額 (taxAmount)、インボイス登録番号 (invoiceNumber)、個人立替フラグ (isReimbursable)、保存区分 (storageType)、メモ (memo)。
* **勘定科目変更時の自動リセットルール** : 連続入力状態（または新規入力中）において、ユーザーが **勘定科目 (category) を別の科目へ切り替えた場合** は、直前の入力内容（支払先・件名・金額・メモ等）の引き継ぎを解除して初期状態へリセットする（同一勘定科目が維持されている間のみ入力内容を継続保持する）。
* **重複登録防止ダイアログ（自己・仮登録除外）** : 現在編集中のレコード自身（e.id != currentRecord.id）および仮登録明細（e.status != ApprovalStatus.draft）を除いた既存の本登録明細の中に、同一日付・同一金額・同一支払先（または同一件名）のレコードが存在する場合、保存時に二重保存確認ワーニングを表示する。
* **過年度ロック ＆ バリデーションガード** : 会計モジュールで確定済みの過年度（BusinessDayHelper.isClosedFiscalYear）に該当する日付では SohoLockBanner を表示し、登録・更新・削除を完全ロックする。また、インボイス登録番号が空欄以外で T+13桁 形式に一致しない場合は保存前にバリデーションエラーを表示する。

--------------------------------------------------------------------------------

###### 5. 精算ステータス・UI色分け・編集ロック保護・個別精算 ＆ 会計自動仕訳タイミング
###### 5.1 精算ステータス Enum (SettlementStatus)・バッジ色分け ＆ ロック保護
1人法人モード時、通常登録完了後（status == ApprovalStatus.approved）の経費明細は以下の 4 段階の精算ステータスを持ち、ExpenseDetailPage 上部のフィルタチップで即座に絞り込める（個人事業主モード時は精算概念を非表示とし、通常登録即確定扱いとする）。なお、仮登録状態（status == ApprovalStatus.draft）の明細はいかなる精算・給与紐づけの候補にも含めない。また、視覚識別性の向上および紐づけ後のデータ改ざん防止のため、ステータスごとにバッジ色を分離し、unsettled 以外の明細は編集・削除をロック保護する。

| ステータスコード | 表示ラベル   | バッジカラー                              | 概要 ＆ 操作・ロック権限                                                                                                                          |
| :--------------- | :----------- | :---------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------ |
| unsettled        | 未精算       | フライトオレンジ (AppColors.flightOrange) | 手動登録またはOCR仮登録手修正保存直後（status == approved）の未精算状態。金額・日付の編集、論理削除、個別精算・給与紐づけの対象選択がすべて可能。 |
| scheduled        | 支払予定     | アンバー (AppColors.warningOrange)        | 個別精算にて未来の支払日 (settlementDate) が設定され、支払日到来を待っている状態。**編集・削除ロック**（支払日到来時に自動 settled 化）。         |
| payrollLinked    | 給与紐づけ済 | スカイブルー (Colors.lightBlueAccent)     | 給与支給へ紐づけられた精算予定状態。**経費側での金額編集・論理削除を完全ロック**（紐づけ解除すれば unsettled へ即時復帰）。                       |
| settled          | 精算済       | 成功グリーン (AppColors.successGreen)     | 支払日が到来し、精算完了および会計仕訳の自動起票が確定した状態（**編集・削除完全ロック**）。                                                      |

* **リアルタイム同期** : 立替経費の紐づけ（linkExpensesToPayroll）・解除（unlinkExpenseFromPayroll）・支払完了消込（completePayrollExpenseSettlement）・ロールバック（revertPayrollExpenseSettlement）および経費詳細画面の表示時に ExpenseNotifier.loadExpenses() を即時同期し、アプリ再起動なしで最新ステータスを反映する。
###### 5.2 個別精算フロー (一括選択 ＆ 支払日設定)
* ExpenseDetailPage にて 未精算（status == approved && settlementStatus == unsettled）をフィルタ表示し、チェックボックスで複数の個人立替経費を選択して「精算実行」をタップする。
* ダイアログにて「支払日 (settlementDate)」および「精算方式 (individual)」を指定すると、一意の精算バッチID (settlementId) が全対象明細に刻印され、支払日が未来の場合は scheduled へ遷移する。
###### 5.3 会計モジュール (銀行出金・役員借入金) への自動仕訳起票タイミング
* **仮登録明細 (status == ApprovalStatus.draft)** : 会計仕訳は**一切起票しない**。
* **会社直接払い経費 (status == approved かつ isReimbursable == false)** :
  * 登録確定時および固定費自動起票時に、**即座に会計仕訳（借方: 各勘定科目 / 貸方: 預金・現金等）を自動起票**する。
* **個人立替経費 (status == approved かつ isReimbursable == true)** :
  * **支払日到来「前」 (scheduled / payrollLinked)** : 会計仕訳は**一切起票しない**（支払日前の金額変更や取消による相殺仕訳の乱立を防ぐ）。
  * **支払日到来「時」 (settlementDate <= currentDate)** : 支払日当日以降にユーザーがアプリを起動または画面表示したタイミングで、システムが自動的に settled へステータスを更新し、**会計仕訳（借方: 各勘定科目 / 貸方: 役員借入金・預金等）を1バッチとして自動起票**する（過去日を指定して精算した場合は即時確定・起票）。
  * **二重起票防止機構** : 明細ID (id) および精算バッチID (settlementId) を冪等性キーとして照合し、既に仕訳起票済みの明細の重複起票を完全にブロックする。
###### 5.4 OS ローカル通知連携 (ExpenseNotificationHandler)
* **精算確定促進リマインド (Notification ID: 3002)** : 個別精算で支払日 (settlementDate) が設定された際、**支払日当日の朝 08:30** に「本日が立替経費の精算支払日です。アプリを起動して精算を確定してください」というローカル通知を自動予約する。
* **未精算立替経費リマインド (Notification ID: 3001)** : 給与支払基準日の 7 営業日前朝 08:00 に未精算の立替経費が存在する場合の精算促進リマインドも並行して運用する。
--------------------------------------------------------------------------------

###### 6. 電子帳簿保存法 (電帳法) 完全対応仕様
###### 6.1 検索要件の確保 (必須項目 ＆ 複合検索機能)
* **法定必須要件の確保** : 通常登録保存（status: approved）時、取引年月日 (date)、取引金額 (amount)、取引先 (vendor) を必須入力項目としてバリデーションを適用する。
* **複合検索・フィルタ UI (ExpenseDetailPage)** :
  * **キーワード検索** : 支払先・件名・メモ・管理コードに対するテキスト検索
  * **金額範囲検索** : 最小金額〜最大金額の範囲指定フィルタ
  * **精算・登録ステータス絞り込み** : draft（仮登録・要確認） / unsettled / scheduled / payrollLinked / settled / duplicate（重複疑い） / all の切り替え
###### 6.2 真実性の確保 (訂正・削除・証憑差替の不可逆監査履歴 auditLogs)
* **記録起点と監査履歴追記規約** : 仮登録（status == ApprovalStatus.draft）状態の保存やOCR自動反映では監査ログを記録せず、**通常登録（status == ApprovalStatus.approved）として保存完了した時点（新規作成 create）を起点**とする。確定後明細に対して「内容訂正」「論理削除 (isDeleted: true)」「証憑ファイルの差し替え・削除」を行った際、旧データを上書き消去せず、以下の監査ログ構造をレコード内の auditLogs リストへ不可逆で追記保持する（画面上の操作者表示は operatorUserId ではなくユーザーマスタの表示名［氏名］を使用）。

enum AuditActionType {
  create('create', '新規作成'),
  update('update', '内容訂正'),
  softDelete('softDelete', '論理削除'),
  receiptSwap('receiptSwap', '証憑差し替え'),
  receiptRemove('receiptRemove', '証憑削除');

  const AuditActionType(this.code, this.label);
  final String code;
  final String label;
}

class ExpenseAuditLog {
  final String id;                  // ログUUID
  final DateTime timestamp;         // 操作日時
  final String operatorUserId;      // 操作者ユーザーID (内部識別用・UI表示時は氏名へ変換)
  final AuditActionType action;     // 操作種別
  final Map<String, dynamic> snapshotBefore; // 変更前データスナップショット
  final String? reason;             // 訂正・削除理由メモ
}

* **保存区分記録 (storageType)** : 証憑の入手ルートに応じて 'scanner'（紙領収書のスキャン/撮影）または 'electronic'（電子取引データ/PDF/Web明細）の保存区分コードを明細内に記録する。
###### 6.3 見読性の確保 ＆ 証憑ストレージ分離構造 (ReceiptStorageRepository)
* **PDF 添付・マルチフォーマット対応** : 画像ファイル (JPEG/PNG) に加え、電子取引の **PDF ファイル** の添付・インアプリ拡大表示ビューアに対応する。
* **データベース肥大化防止（バイナリ分離）** : ExpenseRecord 本体の JSON には証憑参照IDリスト (receiptIds: List<String>) のみを保持し、画像・PDFの実体バイナリ（Base64またはファイルパス）は独立した証憑ストレージ領域 (receipt_blobs_tenant_{tenantId}) へ分離保存する。

--------------------------------------------------------------------------------

###### 7. 明細データモデル設計 (expense_model.dart / vault_expenses)

/// 電帳法 保存区分
enum ExpenseStorageType {
  scanner('scanner', 'スキャナ保存/撮影'),
  electronic('electronic', '電子取引データ');

  const ExpenseStorageType(this.code, this.label);
  final String code;
  final String label;
}

/// 📸 OCR解析ステータス（仮登録 draft 明細用）
enum OcrStatus {
  none('none', '手入力'),
  analyzing('analyzing', 'OCR解析中'),
  completed('completed', '仮登録・要確認'),
  error('error', '読み取りエラー');

  const OcrStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 📸 経費明細モデル (ExpenseRecord - BaseRecord V3 準拠)
class ExpenseRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID (RecordHelper.generateRecordId)
  @override
  final String displayCode;         // 表示用管理コード (例: EXP-20261201-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 所有ユーザーID (UI完全非表示・内部識別用)
  @override
  final ApprovalStatus status;      // 承認ステータス (draft: 仮登録 / approved: 通常登録完了)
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

  final DateTime date;              // 発生日 (取引年月日)
  final String title;               // 件名・摘要
  final double amount;              // 金額 (確定税込・JPY)
  final String category;            // 勘定科目 (OCR仮登録時は '雑費' を初期セット)
  final String vendor;              // 支払先 (取引先)
  final String invoiceNumber;       // インボイス登録番号 (T+13桁 / 空欄許容)
  final double taxRate;             // 消費税率 (0.10 または 0.08)
  final double taxAmount;           // 消費税額 (TaxRoundingHelper 算出)
  final bool isReimbursable;        // 個人立替フラグ (OCR仮登録時は法人true / 個人falseを初期セット)
  final SettlementStatus settlementStatus; // 4段階精算ステータス
  final String? settlementId;       // 精算バッチID
  final String? settlementMethod;   // 精算方式 ('payroll' / 'individual')
  final DateTime? settlementDate;   // 精算・支払予定日
  final String? linkedSalaryId;     // 給与振込連携ID
  final String? fixedCostMasterId;  // 固定費マスタ参照ID
  final ExpenseStorageType storageType; // 電帳法 保存区分
  final OcrStatus ocrStatus;        // OCR解析ステータス (none / analyzing / completed / error)
  final String? ocrErrorMessage;    // OCR解析エラー詳細 (過年度日付検知・抽出失敗理由等)
  final bool ignoreDuplicateWarning;// 重複警告除外フラグ (正当な同日同額取引確認済時 true)
  final List<String> receiptIds;    // 証憑分離ストレージ参照IDキーリスト
  final String? receiptBase64;      // 証憑サムネイル/データ参照
  final List<ExpenseAuditLog> auditLogs; // 不可逆監査履歴
  final String? memo;               // メモ

  /// T+13桁 インボイス番号の形式検証 (空欄は正常扱い)
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  /// 税込金額と税率から標準内税額を自動計算 (TaxRoundingHelper 共通基盤利用)
  static double calculateDefaultTaxAmount(double amount, double taxRate) {
    return TaxRoundingHelper.calcConsumptionTax(
      amount: amount,
      rate: taxRate,
      isTaxIncluded: true,
    );
  }
}

--------------------------------------------------------------------------------

###### 8. UIコンポーネント構成 (features/expense/)
* **8.1 経費詳細画面 (ExpenseDetailPage)** : すりガラス BackdropFilter ヘッダー、月度切替スライダー、今月経費合計・未精算立替・消費税内訳 KPI カード、**重複検知上部ワーニングバナー（タップで重複候補フィルタ切替）**、複合検索フィルタバー（キーワード・金額・ステータス［仮登録/重複疑い含む］）、日別経費明細リスト（OCRステータスバッジ・重複疑い警告マーク・4段階ステータス色分けバッジ・unsettled 以外の削除ロックアイコン表示）、一括精算アクション。
* **8.2 連続撮影カメラモーダル (ReceiptBatchCameraSheet)** : 連続シャッター撮影・複数枚アルバム選択・サムネイル確認＆個別削除・一括送信（即時採番＋バックグラウンドOCRキュー起動）。
* **8.3 入力・編集モーダル (ExpenseQuickSheet)** : すりガラスモーダル、**上部ピンチズーム対応レシート画像プレビュー照合UI（PC時は左右2ペイン）**、過年度日付OCR検知エラーバナー（削除誘導＆正規ロック解除手順案内）、重複警告バナー＆除外スイッチ、easy_date_timeline ＋ クイックジャンプ ([ 今日 ] [ 昨日 ] [ 先月末 ] [ 📅 カレンダー ])、税込金額 Monospace ＋ 10%/8% 切替、T番号バリデーション、個人立替 CupertinoSwitch / 家事按分注記、[ 保存して次を入力 ]（勘定科目が同一の間のみ入力項目を継続保持し、科目変更時はリセット）、カメラ/ギャラリー/PDF 添付、確定済み過年度および unsettled 以外の明細に対する保存ロックガード。
* **8.4 設定画面セクション (ExpenseSettingsSection)** : 自動採番キープレフィックス (autoPrefix)、定額固定費マスタ管理（RecordHelper 採番・当月末日スイッチ ON 時 payDay クリア・確認ダイアログ付き論理削除）、勘定科目マスタ管理（使用済み科目削除ロック・個人別非表示設定）、優先精算モード切替。
