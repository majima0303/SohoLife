# SOHO LIFE 仕様書 07：年末調整モジュール確定仕様書 (`spec_year_end_tax-v4.md`)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、バイナリ分離ストレージ `ReceiptStorageRepository`、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v4.md` を参照のこと。

---

#### 📑 年末調整モジュール (`features/year_end_tax/`) 【Phase 6 確定仕様】

1人法人モード（および将来の複数従業員・承認ワークフロー拡張）に対応した暦年（1月1日〜12月31日）固定集計モジュール。控除証明書画像の複数添付保存（`ReceiptStorageRepository` 分離ストレージ）、年度別税制パラメータテーブル（`TaxRuleTableByYear`）による税制改正追従、3段階ステータス遷移（入力中 ➔ 入力完了・承認待ち ➔ 完了）、源泉徴収担当者への承認依頼通知、12月給与支払日の5営業日前を最終締め切りとする源泉徴収還付反映（締め切り超過・再年調時の翌年1月給与還付フォールバック対応）、および給与所得の源泉徴収票PDF動的生成を備える。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 運営形態・暦年固定原則

###### 1.1 運営形態モード別の振る舞い（個人事業主モード時は完全非表示）
* **1人法人モード (`BusinessMode.corporate`)**: 役員・従業員の年末調整入力、控除証明書画像添付、承認ワークフロー、12月/翌1月給与の源泉徴収還付反映、源泉所得税納期特例相殺、源泉徴収票PDF出力がすべて有効。
* **個人事業主モード (`BusinessMode.soleProprietor`)**: 事業主自身は確定申告（納税モジュール）で税額計算を行うため、給与モジュール（`spec_payroll-v4.md`）と同様に、設定画面のモジュールトグル状態に関わらず**スタート画面（ホームカード）および設定画面から自動的に完全非表示**とする（1人法人モードへ戻すと再表示される）。

###### 1.2 暦年 (1月〜12月) 強制固定の原則
* **決算月独立性**: 1人法人モード時の決算月設定（例: 3月決算等）に関わらず、年末調整の集計対象期間は**常に暦年（該当年の 1月1日〜12月31日、`yearKey: "YYYY"`）で厳格に固定**する。

###### 1.3 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未提出・承認待ちタスクおよび締め切り超過アラートをフライトオレンジ、承認完了を成功グリーンで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで入力フォームや税額計算結果の視認性を保持する。
* **等幅フォント (Monospace) 徹底**: 支払総額、社会保険料控除額、源泉徴収税額、各種控除額、年調年税額、過不足額（例: `+¥15,000` 還付 / `-¥5,000` 徴収）、締め切り日はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 年末調整レコードは `id`, `displayCode`, `tenantId`, `userId`, `status` (`ApprovalStatus`), `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

##### 2. カード表示項目 (`YearEndTaxHomeCard` / `CockpitModuleCard` 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 12月1日〜翌年1月31日でステータスが `completed` 完了以外）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `📑 年末調整 // 対象年: YYYY年`
* **メイン数値**: 源泉徴収過不足（還付・徴収）予定額（例: `+¥15,000` 等幅 Monospace）
* **アコーディオン部**:
  * ワークフローステータスバッジ（`入力中` / `入力完了・承認待ち` / `差し戻し` / `完了（12月給与反映済）` / `完了（翌1月給与反映済）`）
  * 締め切りカウントダウン表示（例: `12月給与還流締切: 12/18（支払5営業日前）`）
  * 収入・税額サマリー行: 支払総額 (給与+賞与)、社会保険料控除額、源泉徴収税額、算定年税額
  * 右下詳細リンク: `[ 年末調整詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 控除証明書入力・承認画面へ ＞ ]` クイックリンク

---

##### 3. 業務要件・3ステップ計算承認フロー ＆ 税制改正追従ロジック

###### 3.1 ステップ①：控除証明書の画像保存 ＋ 支払額入力（`draft` 入力中 ➔ `pendingApproval` 入力完了・承認待ち）
* **控除証明書画像の保存 (`certificateImageIds`)**:
  * ユーザーは手元の控除証明書（生命保険・地震保険・iDeCo・住宅ローン残高証明書等）をカメラ撮影またはギャラリーから**複数枚添付**して保存する。
  * 画像本体は共通基盤（`spec_core-v4.md` 3.2）の **`ReceiptStorageRepository`（バイナリ分離ストレージ）** にリサイズ圧縮保存し、レコードには参照IDリストのみを保持する。
* **給与実績データの自動引用**: 該当暦年（1〜12月）の給与明細（`vault_payroll`）から「支払総額 (`totalGrossIncome`)」「社会保険料控除累計（4項目合計 `totalSocialInsurance`）」「既源泉徴収税額累計 (`totalWithheldTax`)」を自動集計。
* **控除証明書ベースの支払額入力項目**:
  * **生命保険料**: 一般生命保険料（新・旧）、介護医療保険料、個人年金保険料（新・旧）の各年間支払金額。
  * **地震保険料**: 地震保険料の年間支払金額（および旧長期損害保険料）。
  * **小規模企業共済等掛金**: iDeCo・小規模企業共済の年間払込金額。
  * **配偶者・扶養・住宅ローン**: 配偶者・扶養親族・特定親族区分、住宅ローン年末残高・控除率。
* **提出アクション**: 入力途中は **`draft`（入力中）** として保存可能。入力・画像添付完了後に `[ 入力完了・提出する ]` を押すと、ステータスが **`pendingApproval`（入力完了・承認待ち）** へ遷移する。

###### 3.2 ステップ②：税制改正追従テーブル（`TaxRuleTableByYear`）による控除額・年税額の自動算出
毎年の税制改正（基礎控除・給与所得控除の見直し、新控除の創設等）に柔軟に追従できるデータ駆動型の計算エンジンを備える。
* **年度別税制パラメータテーブル (`TaxRuleTableByYear`)**:
  * 対象暦年（`yearKey`）ごとに、2025年（令和7年）・2026年（令和8年）以降の税制改正（給与所得控除の最低保障額65万円引き上げ、基礎控除の引き上げ・合計所得金額に応じた段階控除、特定親族特別控除等）に対応したパラメータテーブルを保持する。
  * 将来の税制改正時も、アプリのアップデートまたは設定画面からの税制ルールJSONインポートにより、過去年の計算結果を破壊せず最新年度の税制ルールを追加適用可能とする。
* **法定計算式 ＆ 上限キャップ自動適用**:
  * **生命保険料控除**: 区分ごとに `2万円以下: 全額` / `4万円以下: 支払額×1/2＋1万円` / `8万円以下: 支払額×1/4＋2万円` / `8万円超: 上限4万円` で算出し、一般・介護医療・個人年金の合計に対し**全体上限12万円**を自動キャップ。
  * **地震保険料控除**: 支払額を控除額とし、**上限5万円**で自動キャップ。
  * **小規模企業共済等掛金控除**: 払込額の**全額**を控除。
  * **年調年税額 ＆ 源泉徴収過不足額の確定式**:
    * `課税給与所得金額 ＝ 支払総額 − 給与所得控除 − 各種所得控除合計`（1,000円未満切り捨て）
    * `算出所得税額 ＝ 課税給与所得金額 × 税率 − 控除額 − 住宅ローン特別控除`
    * `年調年税額 ＝ 算出所得税額 × 102.1%`（復興特別所得税含む・100円未満切り捨て）
    * `源泉徴収過不足額 ＝ 既源泉徴収税額 − 年調年税額`（プラスは源泉徴収還付、マイナスは追加徴収）

###### 3.3 ステップ③：源泉徴収担当者への通知 ➔ 承認（`completed` 完了）で給与の源泉徴収還付へ反映
* **担当者通知と確認・承認フロー**:
  * ステータスが `pendingApproval`（入力完了・承認待ち）になると、源泉徴収担当者（`accountant` / `admin` 権限）へ通知が送信される。
  * 担当者は画面上で**添付された控除証明書画像と入力金額を突き合わせ**、`[ 承認して給与の源泉徴収還付に反映（完了） ]` を実行する（※不備がある場合は理由を添えて差し戻し `rejected` ➔ 本人の `draft` へ復帰。なお1人法人モードで本人が `admin` 権限を兼ねる場合は「提出と同時に承認・完了」する1タップ操作も可能）。
* **給与への反映先自動判定（12月給与支払日の5営業日前締め切りルール）**:
  1. **12月給与の源泉徴収還付へ反映（原則ルート）**: 承認日が **「12月給与支払予定日（土日前倒し補正後）の5営業日前（`holiday_jp` 除く）」以前** で、かつ12月給与が `planned` の場合、**12月支給給与** の `yearEndTaxAdjustment` および **翌年1月20日納期の源泉所得税（納期特例）** へ過不足額を自動反映する。
  2. **締め切り超過・再年調時の「翌年1月給与還付」フォールバック**: 締め切り日を過ぎた場合、12月給与がすでに `reserved` / `paid` の場合、または承認後にロック解除（再年調）を行った場合は、**翌年1月支給給与**へ差額を自動反映する（源泉徴収票の法定交付期限である翌年1月31日まで再年調可能）。
* **過年度ロック (`closedFiscalYears`) 連動**: 会計モジュールで該当年度が繰越確定済みの場合はロック解除不可。

---

##### 4. 帳票PDF出力 ＆ OSローカル通知仕様

###### 4.1 給与所得の源泉徴収票 ＆ 年末調整計算明細書 PDF (`YearEndTaxDocumentGenerator`)
* アセット同梱の日本語フォント（`Noto Sans JP` Regular / Bold）を使用し、`completed`（完了）レコードから**「給与所得の源泉徴収票（受給者交付用レイアウト）」**および**「年末調整控除・年税額計算明細書」**のPDFを動的生成・プレビュー・共有可能とする。

###### 4.2 OSローカル通知連携 (`YearEndTaxNotificationHandler`)
* **従業員向け：年末調整実施リマインド (Notification ID: `4001`)**:
  * **発火タイミング**: 毎年 **12月1日の朝 08:00**（該当年のステータスが `completed` 以外の場合に発火）。
  * **通知文言**: `【年末調整のお知らせ】控除証明書を準備し、年末調整の入力・提出を行ってください（12月給与へ反映するには支払日の5営業日前が最終締め切りです）。`
* **源泉徴収担当者向け：入力完了・承認待ち通知 (Notification ID: `4002`)**:
  * **発火タイミング**: ユーザーが `[ 入力完了・提出する ]`（`pendingApproval`）を実行したタイミング。
  * **通知文言**: `【年末調整：承認待ち】年末調整の控除入力が完了しました。添付された控除証明書を確認し、承認・給与反映を実行してください。`
---

##### 5. 明細データモデル設計 (`year_end_tax_model.dart` / `vault_year_end_tax`)

```dart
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

/// 📑 年末調整明細モデル (YearEndTaxRecord - BaseRecord V3 準拠)
class YearEndTaxRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID
  @override
  final String displayCode;         // 管理コード (例: YET-2026)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象社員・役員ユーザーID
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

  final String employeeName;        // 受給者氏名スナップショット (源泉徴収票印字用)
  final String yearKey;             // 対象暦年 (YYYY)
  final YearEndTaxStatus workflowStatus; // 年調ワークフローステータス (draft/pendingApproval/rejected/completed)
  final String? rejectionReason;    // 差し戻し時の理由コメント

  // 給与実績集計
  final double totalGrossIncome;    // 1〜12月支給総額 (給与+賞与)
  final double totalSocialInsurance;// 1〜12月社会保険料控除累計 (4項目合計)
  final double totalWithheldTax;    // 1〜12月既源泉徴収税額累計

  // ① 控除証明書画像ID & 証明書ベースの支払金額入力フィールド
  final List<String> certificateImageIds;   // 控除証明書画像IDリスト (ReceiptStorageRepository参照)
  final double generalLifeInsurancePaid;    // 一般生命保険料 支払額 (新)
  final double oldGeneralLifeInsurancePaid; // 一般生命保険料 支払額 (旧)
  final double medicalCareInsurancePaid;    // 介護医療保険料 支払額
  final double pensionInsurancePaid;        // 個人年金保険料 支払額 (新)
  final double oldPensionInsurancePaid;     // 個人年金保険料 支払額 (旧)
  final double earthquakeInsurancePaid;     // 地震保険料 支払額
  final double idecoPaid;                   // iDeCo・小規模企業共済 払込額
  final double housingLoanYearEndBalance;   // 住宅ローン年末残高

  // ② 税制パラメータテーブル＆計算式により自動確定された各種控除額
  final String appliedTaxRuleVersion;       // 適用した税制パラメータバージョン (例: "2026.1")
  final double basicDeduction;              // 基礎控除 (年別税制テーブル自動算出)
  final double lifeInsuranceDeduction;      // 生命保険料控除 (計算式＋上限12万キャップ)
  final double earthquakeInsuranceDeduction;// 地震保険料控除 (計算式＋上限5万キャップ)
  final double idecoDeduction;              // iDeCo・小規模企業共済掛金控除 (全額)
  final double spouseAndDependentDeduction; // 配偶者・扶養・特定親族特別控除
  final double housingLoanTaxCredit;        // 住宅ローン特別控除

  // ③ 算出税額・承認完了・給与源泉徴収還付への反映
  final double calculatedAnnualTax;         // 算出年調年税額
  final double adjustmentAmount;            // 源泉徴収過不足額 (+還付 / -徴収)
  final double alreadyReflectedAmount;      // すでに給与へ反映済みの累計額 (再年調差額用)
  final TaxAdjustmentTargetMonth targetMonth; // 反映先給与月 (12月 / 翌年1月)
  final String? approvedByUserId;           // 承認した源泉徴収担当者ID
  final DateTime? approvedAt;               // 承認・完了実行日時
  final String? memo;                       // メモ

  YearEndTaxRecord({
    required this.id,
    required this.displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.draft,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    this.employeeName = '',
    required this.yearKey,
    this.workflowStatus = YearEndTaxStatus.draft,
    this.rejectionReason,
    this.totalGrossIncome = 0.0,
    this.totalSocialInsurance = 0.0,
    this.totalWithheldTax = 0.0,
    List<String>? certificateImageIds,
    this.generalLifeInsurancePaid = 0.0,
    this.oldGeneralLifeInsurancePaid = 0.0,
    this.medicalCareInsurancePaid = 0.0,
    this.pensionInsurancePaid = 0.0,
    this.oldPensionInsurancePaid = 0.0,
    this.earthquakeInsurancePaid = 0.0,
    this.idecoPaid = 0.0,
    this.housingLoanYearEndBalance = 0.0,
    this.appliedTaxRuleVersion = '2026.1',
    this.basicDeduction = 0.0,
    this.lifeInsuranceDeduction = 0.0,
    this.earthquakeInsuranceDeduction = 0.0,
    this.idecoDeduction = 0.0,
    this.spouseAndDependentDeduction = 0.0,
    this.housingLoanTaxCredit = 0.0,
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

  /// 完了（承認ロック済）判定
  bool get isCompleted => workflowStatus == YearEndTaxStatus.completed;

  /// 今回新たに給与へ反映すべき差額 (初回は adjustmentAmount 全額、再年調時は前回との差額)
  double get pendingReflectionDelta => adjustmentAmount - alreadyReflectedAmount;
}
```
