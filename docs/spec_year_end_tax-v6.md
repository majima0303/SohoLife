##### SOHO LIFE 仕様書 07：年末調整モジュール確定仕様書 (spec_year_end_tax-v6.md)
*  ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / TaxRoundingHelper / RecordHelper、共通ヘッダー SohoGlassAppBar、共通プレビュー SohoDocumentPreviewPage、ユーザー識別表示統制）は spec_core-v5.md および spec_home-v2.md を参照のこと。
*  ※レスポンシブ・マルチフォームファクタ（Breakpoints: compact / medium / expanded、Pattern C 中央カラムコンテナ `SohoResponsiveContainer`、適応型モーダル `showSohoAdaptiveSheet` ワイド2カラムレイアウト、`textScaler` クランプ、`FittedBox` 桁あふれ防止、状態保持、キーボード・マウス対応）は spec_responsive-v1.md に準拠する。

--------------------------------------------------------------------------------

###### 📑 年末調整モジュール (features/year_end_tax/) 【Phase 6 確定統合仕様】
1人法人モード（および将来の複数従業員・承認ワークフロー拡張）に対応した暦年（1月1日〜12月31日）固定集計モジュール。給与モジュール（vault_payroll）の当該暦年（1〜12月）の支払実績（総支給額・社会保険料控除累計・既源泉徴収税額累計）のリアルタイム自動集計＋源泉徴収簿の必要項目（前職分給与・社会保険料・源泉税合算、本人人的控除、配偶者・扶養親族・16歳未満年少扶養・特定親族特別控除の詳細区分、控除額または証明書支払額に基づく自動計算、住宅借入金等特別控除）の入力、年度別税制パラメータテーブル（TaxRuleTableByYear：令和7年・令和8年税制改正対応）による税制改正追従、レスポンシブ Pattern C 中央幅制約コンテナ（maxWidth: 840pt）＆ 適応型モーダル（showSohoAdaptiveSheet ワイド860pt 2カラム：左証明書画像大プレビュー / 右4ステップ控除入力）、3段階ステータス遷移（入力中 ➔ 入力完了・承認待ち ➔ 完了）、12月給与支払日の5営業日前（BusinessDayHelper.subtractBusinessDays）を最終締め切りとする還付・徴収管理、12月給与（締切超過・再年調時は翌年1月給与）の源泉徴収還付への過不足額自動還流、確定済み過年度ロック保護、および「給与所得の源泉徴収票」＋「給与所得・退職所得に対する源泉徴収簿」完全オフラインA4 PDF動的生成（アセットフォント rootBundle ＋ 自社印影 companySealId 自動合成 ＋ SohoDocumentPreviewPage 連携）を備える。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ・レスポンシブ準拠 ＆ 運営形態・暦年固定原則
###### 1.1 運営形態モード別の振る舞い（個人事業主モード時は完全非表示）
*   **1人法人モード (BusinessMode.corporate)** : 役員・従業員の年末調整入力、承認ワークフロー、還付・徴収額算出、12月／翌1月給与への源泉徴収過不足還流、源泉徴収票・源泉徴収簿PDF出力がすべて有効。
*   **個人事業主モード (BusinessMode.soleProprietor)** : 事業主自身は確定申告（納税モジュール）で税額計算を行うため、設定画面のモジュールトグル状態に関わらず **スタート画面（ホームカード）および設定画面から自動的に完全非表示** とし、通知（ID: 4001 / 4002）も完全抑止する（1人法人モードへ戻すと再表示される）。

###### 1.2 暦年 (1月〜12月) 強制固定の原則
*   **決算月独立性** : 1人法人モード時の決算月設定（例: 3月決算等）に関わらず、年末調整の集計対象期間は **常に暦年（該当年の 1月1日〜12月31日、yearKey: "YYYY"）で厳格に固定** する。

###### 1.3 レスポンシブ・マルチフォームファクタ適応規約 (`spec_responsive-v1.md` 統合)
*   **Pattern C：中央カラムコンテナ ＆ KPIグリッド (`SohoResponsiveContainer`)** :
    *   年末調整詳細画面 (`YearEndTaxDetailPage`) は、控除内訳や源泉徴収簿サマリーカードが広幅画面 (`width >= 900pt`) で不自然に横長に崩れるのを防ぐため、全体を `Center` + `ConstrainedBox(maxWidth: 840pt)` で中央配置する。
    *   画面上部の過不足予定額KPIおよび収入・税額サマリーブロックは、`width < 600pt` (compact) では1カラム縦積み、`width >= 600pt` (medium / expanded) では2カラムグリッド配置へ自動最適化する。
*   **適応型入力モーダル (`showSohoAdaptiveSheet`) 2段階変形** :
    *   **外枠変形** : `width < 600pt` では画面下端すりガラスボトムシート（高さ最大 90%）、`width >= 600pt` では画面中央すりガラスダイアログへ変形する。
    *   **控除・証明書入力シート (`YearEndTaxEditSheet`) のワイド2カラム化** : `width >= 720pt` では `maxWidth: 860pt` のワイドモーダルとして展開され、**「左カラム：添付された控除証明書・前職源泉徴収票の画像/PDF拡大プレビュー (`certificateImageIds`) ＆ 添付ファイル一覧」「右カラム：4ステップアコーディオン控除入力（①本人・家族、②保険料・iDeCo、③住宅ローン・前職、④計算結果プレビュー）」「下部固定：提出・承認アクションボタンバー」** の左右2列構造へレイアウトを自動切り替えする。
*   **アクセシビリティ・文字桁あふれガード ＆ 状態保持** :
    *   `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` によりOSの文字サイズ拡大に追従しつつUI破綻をガードする。
    *   過不足金額（`+¥15,000` / `-¥5,000` Monospace）や控除額数字は `FittedBox(fit: BoxFit.scaleDown)` を適用し、桁あふれを防止する。
    *   画面回転や折り畳み展開時も入力中の各控除入力値・添付ファイル状態を保持する。デスクトップ操作時は `Esc` キーで安全にダイアログを閉じ、マウスホバーフィードバックを適用する。

###### 1.4 共通基盤規則 ＆ 共通ヘルパー・ユーザー識別統制への同調
*   **3軸カラー統治** : ディープフライトネイビー (0xFF102A43)、フライトオレンジ (0xFFF18F01)、成功グリーン (0xFF2E7D32) を基本配色とし、未提出・承認待ちタスクおよび締め切り超過アラートをフライトオレンジ、承認完了を成功グリーンで強調する。
*   **5パターン動的テーマガバナンス** : AppThemePalette.fromMode(settings.themeMode) により、全テーマで入力フォームや税額計算結果の視認性を保持する。
*   **等幅フォント (Monospace) 徹底** : 支払総額、社会保険料控除額、源泉徴収税額、各種控除額、年調年税額、過不足額（例: +¥15,000 還付 / -¥5,000 徴収）、締め切り日はすべて等幅フォントで表記する。
*   **ユーザー識別子の表示統制（UID非表示・氏名統一）** : 詳細画面のメンバー切替ピル、承認者履歴、および出力帳票PDFにおいて認証基盤UID（`userId` / `approvedByUserId` / `operatorUserId`）を画面上に一切表示せず、ユーザーマスタ（`TenantMember` / `AppSettings`）に紐づく**表示名・受給者氏名（`employeeName`）**に変換して描画する。
*   **BaseRecord V3 メタデータ規約 ＆ 共通ヘルパー統一** :
    *  年末調整レコードは id（RecordHelper.generateRecordId）, displayCode（RecordHelper.generateYearlyDisplayCode('YET', year) / 例: YET-2026）, tenantId, userId, status (ApprovalStatus), createdBy, updatedBy, createdAt, updatedAt, version, isDeleted を保持する。
    *  税額端数切り捨て処理（課税給与所得1,000円未満切捨・年調年税額100円未満切捨）は TaxRoundingHelper.floorToUnit に統一し、12月還流締切日は BusinessDayHelper.subtractBusinessDays で算出する。

--------------------------------------------------------------------------------

###### 2. カード表示項目 (YearEndTaxHomeCard / CockpitModuleCard 準拠)
*   **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（hasPendingTask == true: 12月還流締切の14日前〜翌年1月31日でステータスが completed 完了以外、または担当者に pendingApproval が届いている状態）時は枠線をフライトオレンジ (0xFFF18F01, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
*   **タイトル** : 📑 年末調整 (YYYY年分) // 過不足精算見込
*   **メイン数値** : 源泉徴収過不足（還付・徴収）予定額（例: +¥15,000 等幅 Monospace / FittedBox スケールダウン）
*   **アコーディオン部** :
    *  ワークフローステータスバッジ（入力中 / 入力完了・承認待ち / 差し戻し / 完了）
    *  締め切りカウントダウン表示（例: 12月給与還流締切: 12/18（5営業日前））または反映先表示（12月給与 / 翌年1月給与）
    *  収入・税額サマリー行 (width >= 600pt 時は2カラムグリッド配置): 年間支払総額 (本社＋前職)、所得控除額の合計、年調年税額（復興税込）、既源泉徴収税額合計
    *  右下詳細リンク: [ 年末調整詳細画面へ ＞ ] (CupertinoPageRoute で遷移)
*   **常時アクションバー（下部固定）** : [ 控除申告・証明書を入力 ]（完了時は [ 源泉徴収票・源泉徴収簿を確認 ]）クイックリンク

--------------------------------------------------------------------------------

###### 3. 業務要件・源泉徴収簿項目網羅・3ステップ計算承認フロー
###### 3.1 ステップ①：年間給与実績自動集計 ＋ 源泉徴収簿の控除・前職入力（draft ➔ pendingApproval）
*   **年間給与実績のリアルタイム自動集計（`vault_payroll` 連動）** :
    *  `yearEndTaxProvider` が `payrollProvider` の変更を監視（`ref.listen`）し、未完了（`workflowStatus != completed`）のレコードに対して該当暦年（1〜12月）の給与明細から「本社支払総額 (totalGrossIncome)」「本社社会保険料控除累計 (totalSocialInsurance)」「本社既源泉徴収税額累計 (totalWithheldTax)」を自動的に合算・再計算する（完了済レコードは保護）。
*   **前職分データ入力（年の中途入社・1人法人設立初年度対応）** :
    *  前職の源泉徴収票に記載された「前職支払金額 (previousJobGrossIncome)」「前職社会保険料等の金額 (previousJobSocialInsurance)」「前職源泉徴収税額 (previousJobWithheldTax)」「前職支払者名称」「前職退職年月日」を入力でき、本社分と合算した年間合計で年調計算を行う。
*   **源泉徴収簿ベースの全控除入力項目 ＆ 控除証明書添付** :
    1.  **本人属性（人的控除）** : 障害者区分（なし / 一般障害者 27万 / 特別障害者 40万 / 同居特別障害者 75万）、ひとり親（35万）、寡婦（27万）、勤労学生（27万）。
    2.  **配偶者・扶養親族・特定親族区分（AppSettings.dependentsCount と整合連動）** :
        *   **配偶者情報** : 配偶者の有無（hasSpouse）、配偶者の合計所得見積額（spouseEstimatedIncome）、70歳以上老人控除対象フラグ（isElderlySpouse）、配偶者の障害者区分。
        *   **扶養親族の内訳人数** :
            *  一般扶養親族（16〜18歳 / 23〜69歳：38万円）
            *  特定扶養親族（19〜22歳：63万円）
            *  老人扶養親族・同居老親等（70歳以上同居：58万円）
            *  老人扶養親族・その他（70歳以上別居：48万円）
            *  16歳未満の扶養親族（年少扶養：under16DependentsCount ※所得税控除は0円だが源泉徴収簿・源泉徴収票の記載および住民税判定に必須）
            *   **特定親族特別控除** （令和7年税制改正〜：19〜22歳で合計所得が58万円超〜123万円以下の親族の人数・所得見積額）
            *  扶養親族の障害者人数（一般・特別・同居特別）
    3.  **保険料控除・掛金** :
        *   **給与天引き以外の社会保険料**  (otherSocialInsurancePaid: 国民年金・国民健康保険・任意継続等)
        *   **小規模企業共済等掛金**  (idecoPaid: iDeCo・小規模企業共済等)
        *   **生命保険料控除**  (一般生命［新・旧］・介護医療・個人年金［新・旧］の支払額から法定式で算出、全体上限12万円キャップ適用)
        *   **地震保険料控除**  (地震保険料・旧長期損害保険料の支払額から法定式で算出、全体上限5万円キャップ適用)
    4.  **住宅借入金等特別控除（住宅ローン控除）** :
        *  適用区分（一般住宅・認定長期優良等・ZEH/省エネ・特定増改築等）、居住開始年月日、住宅ローン年末残高 (housingLoanYearEndBalance)、税務署証明書記載の控除可能額 (housingLoanDeductionLimit)。
    5.  **控除証明書・前職源泉徴収票の添付 (`certificateImageIds`)** :
        *  バイナリ分離ストレージ（`ReceiptStorageRepository`）へ画像/PDFを保存し、添付件数・IDをレコードに紐づけ管理する。
*   **提出アクション** : 入力途中は  **draft（入力中）**  として保存可能。入力完了後に [ 入力完了・提出する ] を押すと  **pendingApproval（入力完了・承認待ち）**  へ遷移する。

###### 3.2 ステップ②：税制改正追従テーブル（TaxRuleTableByYear）による控除額・年税額の自動算出
毎年の税制改正（基礎控除・給与所得控除の引き上げ、特定親族特別控除の創設等）に柔軟に追従できるデータ駆動型の計算エンジンを備える。
*   **年度別税制パラメータテーブル (TaxRuleTableByYear)** :
    *  対象暦年（yearKey）ごとに、令和6年以前・令和7年（2025年）・令和8年（2026年）以降の税制改正（給与所得控除の最低保障額65万円引き上げ、基礎控除の引き上げ・合計所得金額に応じた段階控除、特定親族特別控除等）に対応したパラメータテーブルを保持する。
    *  将来の税制改正時も、過去年の計算結果を破壊せず最新年度の税制ルールを追加適用可能とする。
*   **法定計算式 ＆ 上限キャップ自動適用（TaxRoundingHelper 準拠）** :
    1.  **合算給与収入 (combinedGrossIncome)** : 本社支払総額 (totalGrossIncome) + 前職支払金額 (previousJobGrossIncome)
    2.  **給与所得控除後の給与等の金額 (afterEmploymentIncomeDeduction)** : 合算給与収入から税制テーブルに基づく給与所得控除額を差し引いた金額（所得金額調整控除［給与収入850万円超かつ23歳未満扶養親族または特別障害者該当時に最大15万円控除］も自動判定適用）。
    3.  **社会保険料等控除 (totalSocialInsuranceDeduction)** : 本社社会保険料 (totalSocialInsurance) + 前職社会保険料 (previousJobSocialInsurance) + 給与外社会保険料 (otherSocialInsurancePaid) + 小規模企業共済等掛金 (idecoPaid)（全額控除）。
    4.  **生命保険料控除 (lifeInsuranceDeduction)** : 新旧区分別算定後、法定上限（生命保険料上限12万円）を自動キャップ。
    5.  **地震保険料控除 (earthquakeInsuranceDeduction)** : 地震・旧長期区分別算定後、法定上限（地震保険料上限5万円）を自動キャップ。
    6.  **基礎控除・配偶者（特別）控除・扶養控除・特定親族特別控除・本人人的控除** : 合計所得金額見積額（給与所得控除後の金額＋給与外所得見積額）および入力された家族区分・本人属性から TaxRuleTableByYear に基づき自動算出。
    7.  **年調年税額 ＆ 源泉徴収過不足額の確定式** :
        *  課税給与所得金額 ＝ TaxRoundingHelper.floorToUnit(給与所得控除後の金額 − 各種所得控除合計, 1000)（1,000円未満切り捨て）
        *  算出所得税額 ＝ 課税給与所得金額 × 税率 − 速算控除額 − 住宅借入金等特別控除 (housingLoanTaxCredit)（0円未満は0円）
        *  年調年税額 ＝ TaxRoundingHelper.floorToUnit(算出所得税額 × 1.021, 100)（復興特別所得税含む・100円未満切り捨て）
        *  合算既徴収税額 ＝ totalWithheldTax + previousJobWithheldTax
        *  源泉徴収過不足額 ＝ 合算既徴収税額 − 年調年税額（プラスは源泉徴収還付、マイナスは追加徴収）

###### 3.3 ステップ③：確認・承認（completed 完了）および給与・会計・納税への連動
*   **担当者通知と確認・承認フロー** :
    *  ステータスが pendingApproval（入力完了・承認待ち）になると、担当者（accountant / admin 権限）へ通知（ID: 4002）が送信される（1人法人モードで本人が admin 権限を兼ねる場合は「承認して完了・給与へ反映」の1タップ操作が可能）。
*   **給与モジュール（`vault_payroll`）への自動還流 (`approveAndReflectToPayroll`)** :
    *  承認日が  **BusinessDayHelper.subtractBusinessDays(decemberPayDate, 5)（12月給与支払予定日の5営業日前）以前**  **かつ**  12月給与が未確定（`PayrollStatus.planned`）の場合は  **12月給与（`decemberPayroll` / `'YYYY-12'`）**  へ、締め切り超過・12月給与確定済・再年調時は  **翌年1月給与（`nextJanuaryPayroll` / `'YYYY+1-01'`）**  の源泉徴収還付（`yearEndTaxAdjustment`）へ過不足額（`pendingReflectionDelta`）を自動反映する（源泉徴収票の法定交付期限である翌年1月31日までロック解除・再年調可能）。
*   **過年度ロック (closedFiscalYears) 連動** : 会計モジュールで該当年度が繰越確定済みの場合は `SohoLockBanner` を表示し、下書き保存・提出・承認・差し戻し・ロック解除のすべてを不可とする（BusinessDayHelper.isClosedFiscalYear）。

--------------------------------------------------------------------------------

###### 4. 帳票PDF出力 ＆ OSローカル通知仕様
###### 4.1 給与所得の源泉徴収票 ＆ 源泉徴収簿 PDF (YearEndTaxPdfGenerator ＋ SohoDocumentPreviewPage)
*  完全オフライン対応のため、アセット同梱の日本語フォント（`assets/fonts/NotoSansJP-Regular.ttf` / `Bold.ttf`）を `rootBundle` で読み込み、共通基盤設定（AppSettings）の支払者（会社）情報および自社印影（`companySealId` が登録済みの場合のみバイナリ読み込み・自動合成、未登録時は枠ごと非表示）を使用し、completed（完了）レコード（および試算プレビュー）から以下の2種類のA4 PDFを動的生成し、共通の  **SohoDocumentPreviewPage**  でプレビュー・印刷・共有可能とする。
    1.  **給与所得の源泉徴収票（受給者交付用レイアウト）** : 支払金額、給与所得控除後の金額、所得控除の額の合計額、源泉徴収税額、控除対象配偶者・扶養親族・16歳未満年少扶養・特定親族の内訳、社会保険料等の金額、生命保険料・地震保険料控除額、住宅借入金等特別控除の額、前職分摘要、給与支払者情報＋自社印影を網羅。
    2.  **給与所得・退職所得に対する源泉徴収簿（A4レポート）** : 1月〜12月の月別給与・社会保険料・源泉徴収税額・年調過不足反映の集計表と、年末調整控除・年税額計算の全項目を1枚にまとめた法定保存・税理士提出用帳票。

###### 4.2 OSローカル通知連携 (YearEndTaxNotificationHandler / spec_core-v5.md 第7章準拠)
*   **従業員・本人向け：年末調整締切リマインド (Notification ID: 4001)** :
    *   **発火タイミング** : 12月給与還流締切日（BusinessDayHelper.subtractBusinessDays(decemberPayDate, 5)）を基準とし、設定画面の通知ルール（初期値：7 営業日前）から基準日まで毎日  **朝 08:00**  にステータスが completed 以外の場合に発火（completed 確定で自動停止）。
    *   **通知文言** : 【年末調整のお知らせ】控除証明書を準備し、年末調整の入力・提出を行ってください（12月給与へ反映するには支払日の5営業日前が最終締め切りです）。
*   **源泉徴収担当者向け：入力完了・承認待ち通知 (Notification ID: 4002)** :
    *   **発火タイミング** : ユーザーが [ 入力完了・提出する ]（pendingApproval）を実行したタイミング（承認完了または差し戻し時に自動停止）。
    *   **通知文言** : 【年末調整：承認待ち】年末調整の控除入力が完了しました。添付された控除証明書を確認し、承認・給与反映を実行してください。

--------------------------------------------------------------------------------

###### 5. 明細データモデル設計 (year_end_tax_model.dart / vault_year_end_tax)
~~~dart
/// 📑 年末調整ワークフローステータス
enum YearEndTaxStatus {
  draft('draft', '入力中'),
  pendingApproval('pendingApproval', '入力完了・承認待ち'),
  rejected('rejected', '差し戻し'),
  completed('completed', '完了');

  const YearEndTaxStatus(this.code, this.label);
  final String code;
  final String label;
}

/// 📑 年末調整還流先区分
enum TaxAdjustmentTargetMonth {
  decemberPayroll('decemberPayroll', '12月給与の源泉徴収還付へ反映'),
  nextJanuaryPayroll('nextJanuaryPayroll', '翌年1月給与の源泉徴収還付へ反映（締切後・再年調）');

  const TaxAdjustmentTargetMonth(this.code, this.label);
  final String code;
  final String label;
}

/// 📑 障害者控除区分（本人・配偶者・扶養親族共通）
enum DisabilityCategory {
  none('none', '該当なし', 0.0),
  general('general', '一般障害者', 270000.0),
  special('special', '特別障害者', 400000.0),
  cohabitingSpecial('cohabitingSpecial', '同居特別障害者', 750000.0);

  const DisabilityCategory(this.code, this.label, this.deductionAmount);
  final String code;
  final String label;
  final double deductionAmount;
}

/// 📑 住宅借入金等特別控除区分
enum HousingLoanCategory {
  general('general', '一般住宅（住）'),
  certified('certified', '認定長期優良・低炭素住宅（認）'),
  zehOrEnergySaving('zehOrEnergySaving', 'ZEH水準・省エネ基準適合住宅'),
  renovation('renovation', '特定増改築等（増）');

  const HousingLoanCategory(this.code, this.label);
  final String code;
  final String label;
}

/// 📑 年度別税制パラメータテーブル (TaxRuleTableByYear)
class TaxRuleTableByYear {
  final int year;                        // 対象暦年 (例: 2025, 2026)
  final String version;                  // ルールバージョン (例: "2026.1")
  final double minEmploymentIncomeDeduction; // 給与所得控除の最低保障額 (令和7年〜: 650,000円)
  final double baseBasicDeduction;       // 基礎控除の基準額
  final double spouseIncomeThreshold;    // 配偶者控除所得上限 (580,000円)
  final double specialRelativeIncomeMin; // 特定親族特別控除下限 (580,000円)
  final double specialRelativeIncomeMax; // 特定親族特別控除上限 (1,230,000円)

  const TaxRuleTableByYear({
    required this.year,
    required this.version,
    required this.minEmploymentIncomeDeduction,
    required this.baseBasicDeduction,
    required this.spouseIncomeThreshold,
    required this.specialRelativeIncomeMin,
    required this.specialRelativeIncomeMax,
  });
}

/// 📑 年末調整明細モデル (YearEndTaxRecord - BaseRecord V3 準拠・源泉徴収簿対応)
class YearEndTaxRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID (RecordHelper.generateRecordId)
  @override
  final String displayCode;         // 管理コード (例: YET-2026 / RecordHelper.generateYearlyDisplayCode)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象社員・役員ユーザーID (UI完全非表示・内部識別用)
  @override
  final ApprovalStatus status;      // 共通基盤承認ステータス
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

  final String employeeName;        // 受給者氏名スナップショット (源泉徴収票・源泉徴収簿印字用)
  final String yearKey;             // 対象暦年 (YYYY)
  final YearEndTaxStatus workflowStatus; // 年調ワークフローステータス (draft/pendingApproval/rejected/completed)
  final String? rejectionReason;    // 差し戻し時の理由コメント

  // 給与実績集計（本社給与モジュール自動同期分 + 前職分）
  final double totalGrossIncome;           // 本社 1〜12月支給総額 (`vault_payroll` 自動集計)
  final double totalSocialInsurance;       // 本社 1〜12月社会保険料控除累計 (`vault_payroll` 自動集計)
  final double totalWithheldTax;           // 本社 1〜12月既源泉徴収税額累計 (`vault_payroll` 自動集計)
  final double previousJobGrossIncome;     // 前職 支払金額 (中途入社・設立初年度用)
  final double previousJobSocialInsurance; // 前職 社会保険料等の金額
  final double previousJobWithheldTax;     // 前職 源泉徴収税額
  final String? previousJobPayerName;      // 前職 支払者名称 (源泉徴収票摘要欄印字用)
  final DateTime? previousJobRetirementDate; // 前職 退職年月日 (源泉徴収票摘要欄印字用)

  // ① 本人属性（人的控除）・配偶者・扶養親族・特定親族区分（源泉徴収簿ベース）
  final double otherIncomeEstimate;        // 本人の給与以外の所得見積額 (基礎控除判定用、通常 0.0)
  final DisabilityCategory selfDisability; // 本人：障害者区分
  final bool isSingleParent;               // 本人：ひとり親該当 (35万円)
  final bool isWidow;                      // 本人：寡婦該当 (27万円)
  final bool isWorkingStudent;             // 本人：勤労学生該当 (27万円)

  final bool hasSpouse;                    // 配偶者の有無
  final double spouseEstimatedIncome;      // 配偶者の合計所得見積額
  final bool isElderlySpouse;              // 老人控除対象配偶者（70歳以上）フラグ
  final DisabilityCategory spouseDisability; // 配偶者の障害者区分

  final int generalDependentsCount;        // 一般扶養親族数（16〜18歳 / 23〜69歳）
  final int specificDependentsCount;       // 特定扶養親族数（19〜22歳）
  final int cohabitingElderlyDependentsCount; // 老人扶養親族数（同居老親等・70歳以上）
  final int otherElderlyDependentsCount;   // 老人扶養親族数（その他・70歳以上）
  final int under16DependentsCount;        // 16歳未満年少扶養親族数（所得税0円・徴収簿/徴収票記載用）
  final int specialRelativeCount;          // 特定親族特別控除対象人数（19〜22歳・所得58万超〜123万以下）
  final double specialRelativeTotalIncome; // 特定親族の合計所得見積額（段階控除算出用）
  final int generalDisabledDependentsCount;// 扶養親族の一般障害者数
  final int specialDisabledDependentsCount;// 扶養親族の特別障害者数
  final int cohabitingSpecialDisabledDependentsCount; // 扶養親族の同居特別障害者数

  // ② 控除証明書画像/PDF ID & 証明書ベースの支払金額入力フィールド
  final List<String> certificateImageIds;         // 添付控除証明書・前職源泉徴収票バイナリID一覧
  final double otherSocialInsurancePaid;          // 給与天引き以外の社会保険料 (国民年金・国保等)
  final double idecoPaid;                         // iDeCo・小規模企業共済 払込額
  final double generalLifeInsurancePaid;          // 一般生命保険料（新契約）払込額
  final double oldGeneralLifeInsurancePaid;       // 一般生命保険料（旧契約）払込額
  final double medicalCareInsurancePaid;          // 介護医療保険料（新契約）払込額
  final double pensionInsurancePaid;              // 個人年金保険料（新契約）払込額
  final double oldPensionInsurancePaid;           // 個人年金保険料（旧契約）払込額
  final double earthquakeInsurancePaid;           // 地震保険料 払込額
  final double oldLongTermDamageInsurancePaid;    // 旧長期損害保険料 払込額
  final HousingLoanCategory housingLoanCategory;  // 住宅借入金等特別控除区分
  final DateTime? housingLoanMoveInDate;          // 居住開始年月日
  final double housingLoanYearEndBalance;         // 住宅ローン年末残高
  final double housingLoanDeductionLimit;         // 税務署証明書記載の控除可能額

  // ③ 税制パラメータテーブル＆計算式により自動確定された各種控除額
  final String appliedTaxRuleVersion;             // 適用した税制パラメータバージョン (例: "2026.1")
  final double afterEmploymentIncomeDeduction;    // 給与所得控除後の給与等の金額（所得金額調整控除後）
  final double basicDeduction;                    // 基礎控除 (年別税制テーブル自動算出)
  final double socialInsuranceTotalDeduction;     // 社会保険料等控除合計 (本社+前職+給与外+iDeCo)
  final double lifeInsuranceDeduction;            // 生命保険料控除 (上限12万キャップ後)
  final double earthquakeInsuranceDeduction;      // 地震保険料控除 (上限5万キャップ後)
  final double spouseDeduction;                   // 配偶者控除 / 配偶者特別控除
  final double dependentDeduction;                // 扶養控除・特定親族特別控除合計
  final double personalAttributeDeduction;        // 障害者・ひとり親・寡婦・勤労学生控除合計
  final double housingLoanTaxCredit;              // 住宅ローン特別控除 (算出所得税額上限キャップ後)

  // ④ 算出税額・承認完了・過不足還流の反映
  final double taxableIncome;                     // 課税給与所得金額 (1,000円未満切捨)
  final double calculatedAnnualTax;               // 算出年調年税額 (復興特別所得税含む・100円未満切捨)
  final double adjustmentAmount;                  // 源泉徴収過不足額 (+還付 / -徴収)
  final double alreadyReflectedAmount;            // すでに給与へ反映済みの累計額 (再年調差額用)
  final TaxAdjustmentTargetMonth targetMonth;     // 反映先区分 (12月給与 / 翌年1月給与)
  final String? approvedByUserId;                 // 承認した担当者ID (内部識別用・UI表示時は氏名へ変換)
  final DateTime? approvedAt;                     // 承認・完了実行日時
  final String? memo;                             // メモ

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
    required this.employeeName,
    required this.yearKey,
    this.workflowStatus = YearEndTaxStatus.draft,
    this.rejectionReason,
    this.totalGrossIncome = 0.0,
    this.totalSocialInsurance = 0.0,
    this.totalWithheldTax = 0.0,
    this.previousJobGrossIncome = 0.0,
    this.previousJobSocialInsurance = 0.0,
    this.previousJobWithheldTax = 0.0,
    this.previousJobPayerName,
    this.previousJobRetirementDate,
    this.otherIncomeEstimate = 0.0,
    this.selfDisability = DisabilityCategory.none,
    this.isSingleParent = false,
    this.isWidow = false,
    this.isWorkingStudent = false,
    this.hasSpouse = false,
    this.spouseEstimatedIncome = 0.0,
    this.isElderlySpouse = false,
    this.spouseDisability = DisabilityCategory.none,
    this.generalDependentsCount = 0,
    this.specificDependentsCount = 0,
    this.cohabitingElderlyDependentsCount = 0,
    this.otherElderlyDependentsCount = 0,
    this.under16DependentsCount = 0,
    this.specialRelativeCount = 0,
    this.specialRelativeTotalIncome = 0.0,
    this.generalDisabledDependentsCount = 0,
    this.specialDisabledDependentsCount = 0,
    this.cohabitingSpecialDisabledDependentsCount = 0,
    List<String>? certificateImageIds,
    this.otherSocialInsurancePaid = 0.0,
    this.idecoPaid = 0.0,
    this.generalLifeInsurancePaid = 0.0,
    this.oldGeneralLifeInsurancePaid = 0.0,
    this.medicalCareInsurancePaid = 0.0,
    this.pensionInsurancePaid = 0.0,
    this.oldPensionInsurancePaid = 0.0,
    this.earthquakeInsurancePaid = 0.0,
    this.oldLongTermDamageInsurancePaid = 0.0,
    this.housingLoanCategory = HousingLoanCategory.general,
    this.housingLoanMoveInDate,
    this.housingLoanYearEndBalance = 0.0,
    this.housingLoanDeductionLimit = 0.0,
    this.appliedTaxRuleVersion = '2026.1',
    this.afterEmploymentIncomeDeduction = 0.0,
    this.basicDeduction = 0.0,
    this.socialInsuranceTotalDeduction = 0.0,
    this.lifeInsuranceDeduction = 0.0,
    this.earthquakeInsuranceDeduction = 0.0,
    this.spouseDeduction = 0.0,
    this.dependentDeduction = 0.0,
    this.personalAttributeDeduction = 0.0,
    this.housingLoanTaxCredit = 0.0,
    this.taxableIncome = 0.0,
    this.calculatedAnnualTax = 0.0,
    this.adjustmentAmount = 0.0,
    this.alreadyReflectedAmount = 0.0,
    this.targetMonth = TaxAdjustmentTargetMonth.decemberPayroll,
    this.approvedByUserId,
    this.approvedAt,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        certificateImageIds = certificateImageIds ?? [];

  /// 合算支払総額 (本社＋前職)
  double get combinedGrossIncome => totalGrossIncome + previousJobGrossIncome;

  /// 合算既徴収源泉税額 (本社＋前職)
  double get combinedWithheldTax => totalWithheldTax + previousJobWithheldTax;

  /// 所得控除合計額
  double get totalIncomeDeductions =>
      basicDeduction +
      socialInsuranceTotalDeduction +
      lifeInsuranceDeduction +
      earthquakeInsuranceDeduction +
      spouseDeduction +
      dependentDeduction +
      personalAttributeDeduction;

  /// 完了（承認ロック済）判定
  bool get isCompleted => workflowStatus == YearEndTaxStatus.completed;

  /// 今回新たに反映すべき差額 (初回は adjustmentAmount 全額、再年調時は前回との差額)
  double get pendingReflectionDelta => adjustmentAmount - alreadyReflectedAmount;
}
~~~

--------------------------------------------------------------------------------

###### 6. UIコンポーネント構成・レスポンシブレイアウト (features/year_end_tax/)
*   **6.1 年末調整ホームカード (YearEndTaxHomeCard)** :
    *  対象暦年・過不足予定額（+¥15,000 等幅 Monospace / FittedBox）、ワークフローステータスバッジ、12月給与還流締切カウントダウン、収入・税額サマリー (width >= 600pt 時は2カラムグリッド)、[ 控除申告・証明書を入力 ] リンク。
*   **6.2 年末調整詳細・計算結果画面 (YearEndTaxDetailPage - Pattern C 適用)** :
    *  `SohoResponsiveContainer` により全体幅を `maxWidth: 840pt` で中央配置。
    *  すりガラスヘッダー（`SohoGlassAppBar` / `ModuleType.yearEndTax`）、右上 [ 給与実績と再同期 ] ボタン、暦年セレクター（2024年〜翌年まで動的拡張）、マルチユーザー時対象者切替ピル（admin / accountant かつ有効ユーザー2名以上時のみ、UIDではなく表示名［氏名］のみを表示）。
    *  源泉徴収簿サマリーカード（本社給与自動集計＋前職分＋控除内訳＋年調年税額＋還付/徴収差額のリアルタイム内訳表示）。
    *  ステータス別アクションバー（過年度ロック時は `SohoLockBanner` を優先表示して全操作をロック。未完了かつ当期・未来年時は控除申告・証明書入力シート起動、差し戻しダイアログ、承認して完了・給与へ反映ボタン。完了済かつ当期時はロック解除・再年調ボタン）。
    *  下部帳票PDF出力ボタン（[ 源泉徴収票 PDF ] / [ 源泉徴収簿 PDF ] ➔ アセットフォント＋自社印影合成の完全オフラインPDF生成 ➔ SohoDocumentPreviewPage 起動）。
*   **6.3 源泉徴収簿・控除入力シート (YearEndTaxEditSheet - showSohoAdaptiveSheet Wide Modal 適用)** :
    *  `showSohoAdaptiveSheet` 経由で呼び出し。`width < 600pt` では下端ボトムシート、`width >= 600pt` では中央ダイアログ、`width >= 720pt` では `maxWidth: 860pt` の左右2カラム構造へ自動拡張。
    *  **左カラム (width >= 720pt 時)** : 添付された控除証明書・前職源泉徴収票の画像/PDF拡大プレビュー (`certificateImageIds`) ＆ 添付ファイル読み込み・リスト管理画面。
    *  **右カラム (width >= 720pt 時)** : 4ステップアコーディオン控除入力画面（①本人属性・配偶者・扶養親族、②保険料控除・iDeCo・給与外社会保険料、③住宅ローン控除・前職源泉徴収票、④年調年税額・過不足額リアルタイム試算プレビュー）。
    *  **下部固定バー** : 下書き保存ボタン、[ 入力完了・提出する ] ボタン、差し戻し確認・承認アクションバー。
*   **6.4 設定画面セクション (YearEndTaxSettingsSection)** :
    *  `SohoResponsiveContainer(maxWidth: 840pt)` ラッパー適用。対象暦年の年末調整ステータス表示、12月給与還流締切ルール説明、および AppSettings 連動の扶養親族数確認リンク。
