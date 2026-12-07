##### SOHO LIFE 仕様書 06：会計モジュール確定仕様書 (spec_accounting-v5.md)
*  ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / TaxRoundingHelper / RecordHelper、共通UI FiscalPeriodSelector / SohoDocumentPreviewPage、ユーザー識別表示統制）は spec_core-v5.md を参照のこと。

--------------------------------------------------------------------------------

###### 📒 会計モジュール (features/accounting/) 【Phase 5 確定統合仕様】
売上（発生主義・現金主義2段階仕訳・赤伝・貸倒）・経費（法定福利費・固定費含む）・給与・役員報酬（支払完了 paid 仕訳自動合成）・納税モジュールの確定トランザクションからのリアルタイム動的合成（Single Source of Truth）に加え、期末残高通知代・受取利息・減価償却・決算整理等の特例ダイレクト振替伝票（ManualJournalEntry）、主要BS科目の期首残高設定＆翌期自動引き継ぎ（繰越自動設定時の編集ロック保護付き）、共通事業年度セレクター（FiscalPeriodSelector / AppSettings.effectiveFiscalEndMonth 完全連動）、閲覧専用12ヶ月通帳ビュー (AnnualLedgerSheet)、実口座残高差額検証、外部会計ソフト互換CSVエクスポート、PL/BS/仕訳帳A4 PDF動的生成（SohoDocumentPreviewPage 連携）、および監査ログ付き年度末繰越ロック・再オープンを備えた統合会計モジュール。

--------------------------------------------------------------------------------

###### 1. 共通基盤・アーキテクチャ準拠 ＆ 動的合成・特例仕訳原則
###### 1.1 動的合成アーキテクチャ (Single Source of Truth) ＋ 特例ダイレクト仕訳
*   **日常取引の二重帳簿排除** : 日常の営業・労務・税務トランザクションは各業務モジュールの確定データのみから LedgerSynthesisService 経由でリアルタイムに仕訳元帳・損益計算書 (PL)・貸借対照表 (BS) を動的合成し、二重計上を構造的に防止する。
    *   **販売・売上モジュール (vault_sales)** :
        *  billed（請求済）以降で  **【仕訳① 発生主義】**  を合成（請求日 invoiceDate 基準：借方：売掛金 / 貸方：売上高・仮受消費税）。
        *  paymentHistory（一部入金・入金完了 received）ごとに  **【仕訳② 現金主義】**  を合成（各回着金日 paidDate 基準：借方：普通預金・支払手数料・事業主貸(または仮払税金) / 貸方：売掛金）。分割着金時は消費税を再度動かさず、手数料と源泉徴収税のみ各回の実発生ベースで計上。
        *  cancelled（取消済）時は、取消操作日（cancelledAt）付で  **【取消反対仕訳（赤伝）】**  を自動合成（billed 取消は1組、received 取消は2組の反対仕訳）。
        *  badDebt（貸倒済）時は、処理日（cancelledAt）付で  **【貸倒損失仕訳】** （借方：貸倒損失 / 貸方：売掛金）を自動合成。
    *   **経費モジュール (vault_expenses / vault_fixed_costs)** : 会社払い確定、または立替経費の精算消込済（settled）トランザクション。 **社会保険料の会社負担分（法定福利費）も経費・定額固定費側の確定明細から合成** し、会計側での二重合成は行わない。
    *   **給与・役員報酬モジュール (vault_payroll ※1人法人モード時)** :
        *  **支払完了 (`PayrollStatus.paid`)** となった給与明細のみを対象とし、支払日（`scheduledPayDate`）基準で自動的に複式簿記仕訳を合成する（`planned` / `reserved` 段階では未確定のため仕訳に含めない）。
        *  **借方**: 役員報酬（または給料手当）`grossPay` ＋ 役員借入金（立替経費精算分）`reimbursedExpenseTotal`
        *  **貸方**: 預り金（社会保険料合計 `totalSocialInsurance` ＋ 源泉所得税 `incomeTax` ＋ 住民税 `residentTax` ＋ その他控除 `otherDeductions` − 年調還付額 `yearEndTaxAdjustment` ※徴収時は加算）＋ 普通預金（差引手取支給額 `netPay`）
    *   **納税モジュール (vault_tax_payment)** : 申告書確定日（fiscalClosingDate）の未払計上仕訳および納付完了（isPaid / paidDate 基準）トランザクション。
*   **特例ダイレクト仕訳 (ManualJournalEntry / vault_accounting)** :
    *  決算期末の銀行残高通知（残高証明書）発行手数料の引き落とし、受取利息、減価償却費、決算整理仕訳、給与・年調の個別調整など他モジュールに属さない特例取引をダイレクト仕訳（振替伝票）として登録・合成できる。
###### 1.2 共通基盤規則 ＆ 共通ヘルパー・ユーザー識別統制への同調
*   **3軸カラー統治** : ディープフライトネイビー (0xFF102A43)、フライトオレンジ (0xFFF18F01)、成功グリーン (0xFF2E7D32) を基本配色とし、実残高との差額や決算手続き通知をフライトオレンジで強調する。
*   **5パターン動的テーマガバナンス** : AppThemePalette.fromMode(settings.themeMode) により、全テーマで表組み・残高数値の可読性を保持する。
*   **等幅フォント (Monospace) 徹底** : 期首残高、月次入出金、期末残高、損益金額、貸借金額、伝票コード (displayCode) はすべて等幅フォントで表記する。
*   **ユーザー識別子の表示統制（UID非表示・氏名統一）** : 年度繰越・再オープン監査履歴（`FiscalLockAuditLog`）や伝票登録者表示では認証基盤UID（`userId` / `operatorUserId`）を画面上に一切表示せず、ユーザーマスタ（`TenantMember`）に紐づく**表示名（氏名）**に変換して描画する。
*   **BaseRecord V3 メタデータ規約 ＆ 共通ヘルパー・削除アラート** :
    *  決算設定、期首残高、特例ダイレクト仕訳は id（RecordHelper.generateRecordId）, displayCode（RecordHelper.generateDailyDisplayCode 等）, tenantId, userId, status, createdBy, updatedBy, createdAt, updatedAt, version, isDeleted を保持する。
    *  特例ダイレクト仕訳の論理削除操作時は共通仕様（spec_core-v5.md 2.2）に従い、必ずすりガラス背景の確認アラートダイアログ（`SohoConfirmDeleteDialog`）を表示する。

--------------------------------------------------------------------------------

###### 2. カード表示項目 (AccountingHomeCard / CockpitModuleCard 準拠)
*   **外観・テーマ規則** : 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（hasPendingTask == true: 期首残高未設定、実口座残高との不一致差額あり、または決算月接近）時は枠線をフライトオレンジ (0xFFF18F01, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
*   **タイトル** : 📒 会計・決算 // 今期累計損益
*   **メイン数値** : 当期累計純利益（例: ¥3,500,000 等幅 Monospace）
*   **アコーディオン部** :
    *  簡易 PL/BS サマリー（当期売上高、当期経費高、役員報酬・給与高、当期純利益）
    *  通帳残高一致バッジ（実残高差額ゼロ時: 成功グリーン OK）
    *  右下詳細リンク: [ 会計・決算詳細画面へ ＞ ] (CupertinoPageRoute で遷移)
*   **常時アクションバー（下部固定）** : [ 📊 通帳ビュー・元帳確認 ＞ ] クイックリンク

--------------------------------------------------------------------------------

###### 3. 業務要件・期首残高・通帳ビュー・決算ロックロジック
###### 3.1 運営形態別 決算月設定 (AppSettings.effectiveFiscalEndMonth 連動)
*   **共通設定との単一ソース化** : 事業年度決算月は共通基盤設定（`AppSettings.effectiveFiscalEndMonth`）と完全連動し、販売管理モジュールと同じ `FiscalPeriodSelector` で事業年度範囲を統一管理する。
*   **1人法人モード (BusinessMode.corporate)** : 決算月を 1月〜12月 の中から自由に入力・設定可能。
*   **個人事業主モード (BusinessMode.soleProprietor)** : 確定申告・暦年基準に基づき、決算月を  **12月で固定ロック**  する。
###### 3.2 主要BS科目の期首残高設定 ＆ 翌期自動引き継ぎ (FiscalYearOpeningBalance)
*   **科目別期首残高設定** : 年度ごとに以下の主要BS科目の期首残高を設定できる。
    *   **資産の部** : 普通預金（通帳ビュー起点残高 bankOpeningBalance）、売掛金、仮払税金（法人時）
    *   **負債の部** : 未払金、役員借入金（法人時・未精算個人立替繰越）、前受金、預り金
    *   **純資産の部（自動バランス算出）** : 上記資産合計と負債合計の差額を、1人法人モード時は  **「繰越利益剰余金（＋資本金）」** 、個人事業主モード時は  **「元入金」**  として自動計算し、期首BSの貸借を必ず一致させる。
*   **期首残高（bankOpeningBalance 等）の編集可否ガード（isAutoCarriedOver 連動）** :
    *  前年度の「年度末繰越処理」によって自動生成・引き継ぎされた期首残高（isAutoCarriedOver == true）は、設定画面上では**読み取り専用（編集ロック・ロックアイコン表示）**とし、直接の数値書き換えを禁止する（修正が必要な場合は前年度を管理者権限で再オープンし、再度年度末繰越を実行することで自動更新する）。
    *  初年度や前年度繰越データが未存在の場合（isAutoCarriedOver == false または未設定時）のみ、設定画面から **手動入力・編集が可能** とする。
*   **年度末繰越時の自動引き継ぎ** : 会計・決算詳細画面（年度末決算画面）の最下部に配置された  **[ 年度末繰越を実行 ]**  ボタン押下時、当期末の各BS科目残高（普通預金・未回収売掛金・未精算役員借入金・未納預り金等）を算出し、翌年度の FiscalYearOpeningBalance（isAutoCarriedOver = true）へ自動生成・引き継ぎする。
###### 3.3 閲覧専用通帳ビュー (AnnualLedgerSheet) ＆ 残高一致検証
*   **画面遷移導線（会計・決算機能からの一元起動）** : 通帳ビュー（AnnualLedgerSheet）は共通設定画面からは切り離し、 **会計・決算機能セクション（AccountingHomeCard / AccountingDetailPage）からのみ遷移** する導線に統一する。
*   **完全閲覧専用仕様（Read-Only View）** : 通帳ビューは **データの確認・閲覧専用画面** として設計し、同画面内からのデータ新規登録・金額編集・削除などのデータ更新機能は一切持たせない。
*   **12ヶ月資金繰り推移表** : 期首普通預金残高 (bankOpeningBalance) を起点とし、決算期に応じた12ヶ月間の月別入金（実際の口座着金額ベース）・出金（給与振込出金・特例ダイレクト仕訳の預金入出金含む）・月末推算残高を動的表示する。
*   **実残高照合 ＆ 差額検証** : 現在の実際の銀行口座残高 (actualBalance) と推算残高の差額をリアルタイム検証し、差額ゼロのとき OK バッジを点灯、差額が存在する場合はフライトオレンジ警告を表示する。
###### 3.4 勘定科目マッピング ＆ BS 売掛金・役員借入金対応
*   **売掛金・源泉徴収・過入金の BS マッピング** :
    *  販売モジュールで請求済（billed）かつ未回収の残高（remainingReceivableBalance）は、BSの資産の部に  **「売掛金」**  として自動集計する。
    *  着金時に天引きされた源泉徴収税は、個人事業主モード時は  **「事業主貸」** 、1人法人モード時は  **「仮払税金」**  へ自動マッピングする。
    *  明示的過入金登録時の超過額は、BSの負債の部に  **「前受金」**  として自動計上する。
    *  外貨取引（USD）の着金時換算差額は  **「為替差損」 / 「為替差益」**  へ自動計上する。
*   **個人立替金の BS マッピング** : 経費モジュールで発生した未精算個人立替経費 (isReimbursable == true かつ未精算) は、BS（貸借対照表）の負債の部に  **「役員借入金」** （または未払金）として自動計上する。給与合算支払（`PayrollStatus.paid`）または個別精算完了時に役員借入金が自動相殺減額される。
*   **消費税区分の自動判定** :
    *  売上: 明細行の税率区分（課税売上 10% / 軽減 8% / 免税・対象外 0%）に応じた税率別合成
    *  経費: 勘定科目マスタに設定された標準税区分（課税仕入 10% / 8% / 非課税・対象外）
    *  給与・納税関連: 対象外（非課税）
    *  特例ダイレクト仕訳: 伝票入力時に選択した税区分（10% / 8% / 非課税・対象外）
###### 3.5 外部会計ソフト互換エクスポート・PDF出力 ＆ 監査ログ付き年度末繰越ロック・再オープン
*   **主要会計ソフト互換 CSV ＆ 帳票PDFプレビュー** : 年間仕訳元帳（動的合成仕訳＋特例ダイレクト仕訳統合済）のエクスポート時、汎用 CSV に加え「弥生会計」「freee」「マネーフォワード クラウド」の仕訳インポート用フォーマット（日付, 借方科目, 借方金額, 貸方科目, 貸方金額, 摘要, 税区分）で出力できる。また、PL・BS・仕訳元帳のA4 PDF出力時は共通プレビュー画面 **SohoDocumentPreviewPage** でプレビュー・印刷・共有を行い、ヘッダーには共通設定（`AppSettings`）の事業者名・郵便番号・所在地・電話番号・インボイス登録番号を統一印字する。
*   **年度末繰越ロック (closedFiscalYears)** : 年度末（決算）画面の最下部に配置された  **[ 年度末繰越を実行 ]**  ボタン押下時、該当年度を closedFiscalYears に追加して全業務モジュール（売上・経費・給与・年調・納税）および特例ダイレクト仕訳の該当年度データを完全編集不可として確定ロックし、期末BS残高を翌年度の期首残高（isAutoCarriedOver: true）へ自動引き継ぎする。
*   **管理者によるロック解除（再オープン）と監査ログ** :
    *  確定済み年度に税理士指摘や決算修正が生じた場合、admin 権限ユーザーに限り、決算設定画面の [ 確定ロックを解除（再オープン） ] から解除できる。
    *  解除時は誤操作防止の警告ダイアログを表示し、 **解除理由の入力を必須** として FiscalLockAuditLog（操作日時・操作者表示名［UIDではなくユーザーマスタの氏名］・対象年度・解除/再確定アクション・理由）へ不可逆記録する。再オープン後に再度 [ 年度末繰越を実行 ] を行うと、翌年度の期首残高も最新の期末残高で自動再計算・更新される。
--------------------------------------------------------------------------------

###### 4. データモデル設計 (accounting_model.dart / vault_accounting)
~~~dart
/// 📒 年度別・主要BS科目期首残高モデル (FiscalYearOpeningBalance)
class FiscalYearOpeningBalance {
  final int fiscalYear;             // 対象会計年度 (例: 2026)
  final double bankOpeningBalance;  // 普通預金・現金 期首残高
  final double accountsReceivable;  // 売掛金 期首残高
  final double prepaidTax;          // 仮払税金 期首残高
  final double accountsPayable;     // 未払金 期首残高
  final double officerLoan;         // 役員借入金 期首残高 (未精算立替繰越)
  final double unearnedRevenue;     // 前受金 期首残高
  final double capitalStock;        // 資本金 (1人法人時)
  final bool isAutoCarriedOver;     // 前年度繰越処理により自動生成されたか (true時は設定画面編集ロック)

  FiscalYearOpeningBalance({
    required this.fiscalYear,
    this.bankOpeningBalance = 0.0,
    this.accountsReceivable = 0.0,
    this.prepaidTax = 0.0,
    this.accountsPayable = 0.0,
    this.officerLoan = 0.0,
    this.unearnedRevenue = 0.0,
    this.capitalStock = 0.0,
    this.isAutoCarriedOver = false,
  });

  /// 貸借差額から自動算出される「繰越利益剰余金（法人）」または「元入金（個人）」
  double get retainedEarningsOrProprietorCapital {
    final totalAssets = bankOpeningBalance + accountsReceivable + prepaidTax;
    final totalLiabilitiesAndCapital =
        accountsPayable + officerLoan + unearnedRevenue + capitalStock;
    return totalAssets - totalLiabilitiesAndCapital;
  }
}

/// 🔒 年度繰越ロック・再オープン監査ログ (FiscalLockAuditLog)
class FiscalLockAuditLog {
  final String id;                  // ログUUID
  final DateTime timestamp;         // 操作日時
  final String operatorUserId;      // 操作者ユーザーID (内部識別用・UI表示時は氏名へ変換)
  final int fiscalYear;             // 対象年度
  final String action;              // 'close' (繰越確定) / 'reopen' (ロック解除)
  final String reason;              // 理由メモ (reopen時は入力必須)

  FiscalLockAuditLog({
    required this.id,
    required this.timestamp,
    required this.operatorUserId,
    required this.fiscalYear,
    required this.action,
    required this.reason,
  });
}

/// 📒 会計決算設定モデル (AccountingSettings - BaseRecord V3 準拠)
class AccountingSettings implements BaseRecord {
  @override
  final String id;                  // UUID (RecordHelper.generateRecordId)
  @override
  final String displayCode;         // 表示コード
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象ユーザーID (UI完全非表示・内部識別用)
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

  final int fiscalEndMonth;         // 決算月 (1〜12, 個人事業主は12固定)
  final Map<int, FiscalYearOpeningBalance> openingBalancesByYear; // 年度別期首残高マップ
  final List<int> closedFiscalYears;// 確定完了年度リスト (全モジュール過年度日付ロック参照用)
  final List<FiscalLockAuditLog> lockAuditLogs; // 年度繰越・再オープン監査履歴

  AccountingSettings({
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
    this.fiscalEndMonth = 12,
    Map<int, FiscalYearOpeningBalance>? openingBalancesByYear,
    List<int>? closedFiscalYears,
    List<FiscalLockAuditLog>? lockAuditLogs,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        openingBalancesByYear = openingBalancesByYear ?? {},
        closedFiscalYears = closedFiscalYears ?? [],
        lockAuditLogs = lockAuditLogs ?? [];
}
~~~
~~~dart
/// 📒 特例ダイレクト仕訳・振替伝票モデル (ManualJournalEntry - BaseRecord V3 準拠)
/// 用途: 期末銀行残高通知手数料、受取利息、減価償却費、決算整理仕訳等の特例入力専用
class ManualJournalEntry implements BaseRecord {
  @override
  final String id;                  // 内部UUID (RecordHelper.generateRecordId)
  @override
  final String displayCode;         // 管理コード (例: JRN-20261231-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 登録者ユーザーID (UI完全非表示・内部識別用)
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

  final DateTime date;              // 仕訳日付 (closedFiscalYears内の日付は選択不可)
  final String debitAccount;        // 借方科目 (例: 支払手数料, 普通預金, 減価償却費)
  final double debitAmount;         // 借方金額
  final String creditAccount;       // 貸方科目 (例: 普通預金, 受取利息, 減価償却累計額)
  final double creditAmount;        // 貸方金額
  final String taxCategory;         // 消費税区分 ('10%', '8%', '非課税', '対象外')
  final String description;         // 摘要 (例: 期末残高証明書発行手数料)
  final bool isClosingAdjustment;   // 決算整理仕訳フラグ

  ManualJournalEntry({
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
    required this.date,
    required this.debitAccount,
    required this.debitAmount,
    required this.creditAccount,
    required this.creditAmount,
    this.taxCategory = '対象外',
    required this.description,
    this.isClosingAdjustment = false,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();
}

/// 📒 統合仕訳アイテムモデル (LedgerEntry - 動的合成＋特例ダイレクト仕訳統合出力用)
class LedgerEntry {
  final String id;                  // トランザクションID (複数仕訳時はサフィックス付与)
  final DateTime date;              // 発生日 / 取引日 / 着金日 / 給与支払日 / 赤伝取消日
  final String debitAccount;        // 借方科目
  final double debitAmount;         // 借方金額
  final String creditAccount;       // 貸方科目
  final double creditAmount;        // 貸方金額
  final String description;         // 摘要
  final String taxCategory;         // 消費税区分 (10% / 8% / 非課税 / 対象外)
  final String sourceModule;        // 発生元 ('sales', 'expense', 'payroll', 'tax', 'manual')
  final bool isReversal;            // 赤伝（取消反対仕訳）フラグ

  LedgerEntry({
    required this.id,
    required this.date,
    required this.debitAccount,
    required this.debitAmount,
    required this.creditAccount,
    required this.creditAmount,
    required this.description,
    required this.taxCategory,
    required this.sourceModule,
    this.isReversal = false,
  });
}
~~~

--------------------------------------------------------------------------------

###### 5. UIコンポーネント構成 (features/accounting/)
*   **5.1 会計・決算詳細画面 (AccountingDetailPage)** :
    *  すりガラス BackdropFilter ヘッダー、共通部品 `FiscalPeriodSelector`（事業年度切替＋12ヶ月範囲指定）、損益計算書 (PL) サマリーカード、貸借対照表 (BS) サマリーカード、統合仕訳元帳リスト（発生元バッジ・赤伝バッジ・元伝票へのドリルダウン対応）、特例ダイレクト仕訳追加ボタン、外部会計ソフト互換 CSV エクスポート（汎用 / 弥生 / freee / MFクラウド）＆ 帳票PDFプレビュー起動（`SohoDocumentPreviewPage`／共通設定 `AppSettings` の事業者名・郵便番号・所在地・電話番号・インボイス登録番号をヘッダー統一印字）、最下部 `[ 年度末繰越を実行 ]` アクションバー。
*   **5.2 閲覧専用12ヶ月通帳ビュー (AnnualLedgerSheet)** :
    *  AccountingHomeCard および AccountingDetailPage からのみ遷移する完全閲覧専用シート。期首普通預金残高からの12ヶ月入出金・月末推算残高推移表（Monospace）および実口座残高（actualBalance）入力による差額一致照合バッジを表示。
*   **5.3 特例ダイレクト仕訳モーダル (ManualJournalSheet)** :
    *  すりガラスモーダル。過年度ロック（closedFiscalYears）内の日付選択不可ガード付き日付ピッカー、借方・貸方勘定科目選択、金額（貸借一致バリデーション）、消費税区分、摘要、決算整理仕訳トグル、削除時の確認アラート（`SohoConfirmDeleteDialog`）。
*   **5.4 設定画面セクション (AccountingSettingsSection)** :
    *  対象年度切替セレクター（前年度 `<` / 次年度 `>`：`selectedAccountingFiscalYearProvider` 連動）、年度別・主要BS科目期首残高設定（`isAutoCarriedOver == true` 時は読み取り専用ロック表示）、確定完了年度リスト管理（admin 権限時の理由入力必須再オープン機能＋`FiscalLockAuditLog` 履歴表示）。
