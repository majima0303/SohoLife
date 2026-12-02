# SOHO LIFE 仕様書 06：会計モジュール確定仕様書 (spec_accounting-v3.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、先祖返り防止バックアップ）は `spec_core-v3.md` を参照のこと。

#### 📒 会計モジュール (features/accounting/) 【Phase 5 確定仕様】

売上（発生主義・現金主義2段階仕訳・赤伝・貸倒）・経費・給与・納税モジュールの確定トランザクションからリアルタイムに元帳・PL/BSを合成する動的合成アーキテクチャ（Single Source of Truth）、12ヶ月通帳ビュー (AnnualLedgerSheet)、実口座残高差額検証、運営形態別決算月設定、外部会計ソフト互換エクスポート、および過年度ロック連携を備えた閲覧・分析統合モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ 動的合成原則

###### 1.1 動的合成アーキテクチャ (Single Source of Truth)
* **二重帳簿の完全排除**: 会計モジュール自体は独立した取引データベースを持たず、他モジュールの確定トランザクションから `LedgerSynthesisService` 経由でリアルタイムに仕訳元帳・損益計算書 (PL)・貸借対照表 (BS) を動的合成する。
  * **販売・売上モジュール (`vault_sales`)**:
    * `billed`（請求済）以降で **【仕訳① 発生主義】** を合成（発行日基準：`借方：売掛金 / 貸方：売上高・仮受消費税`）。
    * `paymentHistory`（一部入金・入金完了 `received`）ごとに **【仕訳② 現金主義】** を合成（各回着金日基準：`借方：普通預金・支払手数料・事業主貸(または仮払税金) / 貸方：売掛金`）。分割着金時は消費税を再度動かさず、手数料と源泉徴収税のみ各回の実発生ベースで計上。
    * `cancelled`（取消済）時は、取消操作日（`cancelledAt`）付で **【取消反対仕訳（赤伝）】** を自動合成（`billed` 取消は1組、`received` 取消は2組の反対仕訳）。
    * `badDebt`（貸倒済）時は、処理日（`cancelledAt`）付で **【貸倒損失仕訳】**（`借方：貸倒損失 / 貸方：売掛金`）を自動合成。
  * **経費モジュール (`vault_expenses`)**: 会社払い確定、または立替経費の精算消込済（`settled`）トランザクション。
  * **給与モジュール (`vault_payroll`)**: 支払完了（`paid`）トランザクション。
  * **納税モジュール (`vault_tax_payment`)**: 納付完了（`isPaid`）トランザクション。
* **データ不整合の構造的防止**: 各業務モジュールの確定データのみを参照するため、仕訳の二重計上や計算ズレが発生しない構造とする。

###### 1.2 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、実残高との差額や決算手続き通知をフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` により、全テーマで表組み・残高数値の可読性を保持する。
* **等幅フォント (Monospace) 徹底**: 期首残高、月次入出金、期末残高、損益金額、貸借金額はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: 決算設定および過去繰越レコードは `id`, `displayCode`, `tenantId`, `userId`, `status`, `createdBy`, `updatedBy`, `createdAt`, `updatedAt`, `version`, `isDeleted` を保持する。

---

##### 2. カード表示項目 (AccountingHomeCard / CockpitModuleCard 準拠)

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスク（`hasPendingTask == true`: 期首銀行残高未設定、または決算月接近）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) で強調し、アプリ起動時に最上部へ自動ピン留め・強制展開する。
* **タイトル**: `📒 会計・決算 // 今期累計損益`
* **メイン数値**: 当期累計純利益（例: `¥3,500,000` 等幅 Monospace）
* **アコーディオン部**:
  * 簡易 PL/BS サマリー（当期売上高、当期経費高、役員報酬・給与高、当期純利益）
  * 通帳残高一致バッジ（実残高差額ゼロ時: `成功グリーン OK`）
  * 右下詳細リンク: `[ 会計・決算詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ 📊 通帳ビュー・元帳確認 ＞ ]` クイックリンク

---

##### 3. 業務要件・通帳ビュー・決算設定ロジック

###### 3.1 運営形態別 決算月設定 (`AccountingSettings` / `vault_accounting`)
* **1人法人モード**: 決算月を 1月〜12月 の中から自由に入力・設定可能。
* **個人事業主モード**: 確定申告・暦年基準に基づき、決算月を **12月で固定ロック** する。

###### 3.2 通帳ビュー (`AnnualLedgerSheet`) ＆ 残高一致検証
* **12ヶ月資金繰り推移表**: 期首銀行残高 (`openingBalance`) を起点とし、決算期に応じた12ヶ月間の月別入金（実際の口座着金額ベース）・出金・月末推算残高を動的表示する。
* **実残高入力 ＆ 差額検証**: ユーザーが現在の実際の銀行口座残高 (`actualBalance`) を入力した際、推算残高との差額をリアルタイム計算し、差額ゼロのとき `OK` バッジを点灯、差額が存在する場合は警告を表示する。

###### 3.3 勘定科目マッピング ＆ BS 売掛金・役員借入金対応
* **売掛金・源泉徴収・過入金の BS マッピング**:
  * 販売モジュールで請求済（`billed`）かつ未回収の残高（`remainingReceivableBalance`）は、BSの資産の部に **「売掛金」** として自動集計する。
  * 着金時に天引きされた源泉徴収税は、個人事業主モード時は **「事業主貸」**、1人法人モード時は **「仮払税金」** へ自動マッピングする。
  * 明示的過入金登録時の超過額は、BSの負債の部に **「前受金」** として自動計上する。
  * 外貨取引（`USD`）の着金時換算差額は **「為替差損」 / 「為替差益」** へ自動計上する。
* **個人立替金の BS マッピング**: 経費モジュールで発生した未精算個人立替経費 (`isReimbursable == true` かつ未精算) は、BS（貸借対照表）の負債の部に **「役員借入金」**（または未払金）として自動計上する。給与合算精算 (`settlementId`) 完了時に役員借入金が自動相殺減額される。
* **消費税区分の自動判定**:
  * 売上: 明細行の税率区分（課税売上 10% / 軽減 8% / 免税・対象外 0%）に応じた税率別合成
  * 経費: 勘定科目マスタに設定された標準税区分（課税仕入 10% / 8% / 非課税・対象外）
  * 給与・役員報酬・納税: 対象外（非課税）

###### 3.4 外部会計ソフト互換エクスポート ＆ 年度末繰越ロック (`closedFiscalYears`)
* **主要会計ソフト互換 CSV**: 年間仕訳元帳のエクスポート時、汎用 CSV に加え「弥生会計」「freee」「マネーフォワード クラウド」の仕訳インポート用フォーマット（日付, 借方科目, 借方金額, 貸方科目, 貸方金額, 摘要, 税区分）で出力できる。
* **年度末繰越ロック (`fiscalYearClose`) ＆ 全モジュール日付ガード**: `[ 年度末繰越を実行 ]` ボタン押下時、該当年度を `closedFiscalYears` に追加して全確定データ（売上・経費・給与・納税）を編集不可（`isOpeningBalanceLocked: true`）として確定ロックし、期末残高を翌年度の期首銀行残高へ自動引き継ぎする。各業務モジュールの新規登録・赤伝取消日（`cancelledAt`）ピッカーでも、`closedFiscalYears` に含まれる過年度の日付選択を完全にブロックする。

---

##### 4. データモデル設計 (accounting_model.dart / vault_accounting)

```dart
/// 📒 会計決算設定モデル (AccountingSettings - BaseRecord V3 準拠)
class AccountingSettings implements BaseRecord {
  @override
  final String id;                  // UUID
  @override
  final String displayCode;         // 表示コード
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 対象ユーザーID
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
  final double openingBalance;      // 期首銀行残高
  final bool isOpeningBalanceLocked;// 繰越実行によるロックフラグ
  final List<int> closedFiscalYears;// 確定完了年度リスト (例: [2024, 2025] - 全モジュール過年度日付ロック参照用)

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
    this.openingBalance = 0.0,
    this.isOpeningBalanceLocked = false,
    List<int>? closedFiscalYears,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        closedFiscalYears = closedFiscalYears ?? [];
}

/// 📒 合成仕訳アイテムモデル (LedgerEntry)
class LedgerEntry {
  final String id;                  // トランザクションID (複数仕訳時はサフィックス付与)
  final DateTime date;              // 発生日 / 取引日 / 着金日 / 赤伝取消日
  final String debitAccount;        // 借方科目
  final double debitAmount;         // 借方金額
  final String creditAccount;       // 貸方科目
  final double creditAmount;        // 貸方金額
  final String description;         // 摘要
  final String taxCategory;         // 消費税区分 (10% / 8% / 免税・対象外)
  final String sourceModule;        // 発生元モジュール ('sales', 'expense', 'payroll', 'tax')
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
```

---
