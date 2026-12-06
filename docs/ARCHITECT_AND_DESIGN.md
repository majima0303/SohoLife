# SOHO LIFE 全体アーキテクチャ ＆ システム設計書 (`ARCHITECT_AND_DESIGN.md`)

## 1. システム概念 ＆ 基本方針

### 1.1 システム概要
**SOHO LIFE** は、1人法人および小規模事業者（個人事業主・フリーランス）を対象とした、カレンダー起点型のビジネス運用・会計統合プラットフォームです。
プラグイン型コックピットアーキテクチャ（Feature-First × Riverpod）により、機能単位で独立開発・リリースし、必要な機能だけを柔軟にON/OFFして運用できます。
日常の勤怠打刻、経費精算、売上・請求管理、給与計算、年末調整、および納税スケジューリングをカレンダー・時系列に一元化し、それら業務データからリアルタイムに複式簿記の会計仕訳・財務諸表（P/L, B/S）を動的合成（Single Source of Truth）します。

### 1.2 時間軸の分離（締め日廃止）
* **カレンダー月基準（毎月1日〜末日）**: 勤怠・経費・販売売上は「締め日」の概念を廃止し、毎月1日〜末日の時系列データで統一管理します。
* **事業年度 / 暦年基準**: 会計・納税は事業年度（決算月連動）、給与・年末調整は暦年（1月1日〜12月31日）基準で明示的に分離します。

### 1.3 運営形態モード (`BusinessMode`)
ユーザーの事業形態に応じて、アプリ全体の機能・導線・計算エンジンが動的に切り替わります。
* **1人法人モード (`BusinessMode.corporate`)**:
  決算月を1月〜12月から任意選択（`AppSettings.effectiveFiscalEndMonth` 連動）。役員報酬・給与計算モジュール、立替経費の給与同時一括消込、年末調整モジュール、法人税・地方法人税・法人住民税・事業税・消費税・源泉所得税（納期特例: 7/10, 1/20）が完全有効化されます。
* **個人事業主モード (`BusinessMode.soleProprietor`)**:
  決算月は **12月固定ロック**。給与および年末調整モジュールが自動的に完全非表示（関連するOS通知・画面通知も自動抑止）となり、立替精算の概念を排除（入力即確定）。事業主貸／事業主借を前提とした申告所得税（予定納税/確定申告）、消費税、個人住民税、個人事業税の納付フローへ最適化されます。

---

## 2. 共通基盤アーキテクチャ (`spec_core-v5.md` 準拠)

### 2.1 デザインシステム ＆ 3軸カラー統治 (Primary Governance)
航空機のコックピットをイメージした高視認性 UI と、Apple Human Interface Guidelines (HIG) に準拠した美しい操作感（Inset Grouped スタイル・すりガラス `BackdropFilter`・Cupertinoコンポーネント・数値/金額/管理コードの等幅フォント Monospace 徹底）を両立します。

| カラー名称 | Hex コード | 役割・グラフィック表現 |
| :--- | :--- | :--- |
| **Deep Flight Navy** | `0xFF102A43` | 構造・主軸背景・静寂・信頼性を表現するメインベースカラー |
| **Flight Orange** | `0xFFF18F01` | 活力・未完了タスク警告（最上部ピン留め強調）・プライマリアクション |
| **Success Green** | `0xFF2E7D32` | 処理完了・着金・精算済・残高一致 OK を示すインジケーターカラー |

### 2.2 5パターン UI テーマガバナンス (`AppThemeMode`)
`AppThemePalette.fromMode()` により、全画面・全コンポーネントの色調を一括制御します。
1. **OS システム追従 (`system`)**: 端末のダークモード / ライトモードに自動連動。
2. **ディープネイビー (`navy`)**: コックピットの深遠な紺色をベースとした標準テーマ。
3. **漆黒 OLED (`oled`)**: 完全漆黒 (`0xFF000000`) 背景による省電力・高コントラストテーマ。
4. **スレートグレー (`slate`)**: シックで落ち着いたダークグレー (`0xFF1E293B`) テーマ。
5. **クリーンライト (`light`)**: 明るいホワイト系 (`0xFFF8FAFC`) 背景の高視認性ライトテーマ。

### 2.3 BaseRecord V3 メタデータ設計規約 ＆ ユーザー識別表示統制
すべての業務モジュール（勤怠・経費・売上・給与・会計・年調・納税）のデータモデルは、将来のRDB/クラウド移行に備え共通メタデータを包含します。
* `id`: 一意のUUID（`RecordHelper.generateRecordId`） / `displayCode`: 人間可読な管理コード（`ATT-`, `EXP-`, `EST-`, `INV-`, `JRN-`, `YET-`, `TAX-`）
* `tenantId`: マルチテナント分離キー（既定: `'default-tenant'`） / `userId`: 所有ユーザーID（既定: `'owner'`）
* `status`: 承認・確定ステータス (`ApprovalStatus`) / `createdBy` / `updatedBy`: 作成者・最終更新者ID
* `createdAt` / `updatedAt`: ISO-8601 タイムスタンプ / `version`: 楽観的排他制御用リビジョン番号
* `isDeleted`: 論理削除フラグ（物理削除は原則禁止。全UIで**すりガラス確認ダイアログ `SohoConfirmDeleteDialog`** 必須化）
* **UID非表示統制**: 画面UIおよび帳票PDF上では内部UID文字列を完全非表示とし、必ず表示名・受給者氏名（`displayName` / `employeeName`）に変換して描画します。

### 2.4 3階層ストレージ構造 ＆ バイナリ分離
* **第1階層: 組織 / テナント設定 (`AppSettings`)**: 事業者名/屋号、運営形態、決算月、インボイス番号（`T+13桁`）、振込先口座、自社印影参照ID（`companySealId`）、有効化モジュール一覧、通知ルール設定を一元保持。
* **第2階層: VaultStorage (JSON 9領域)**: `vault_settings`, `vault_attendance`, `vault_expenses`, `vault_fixed_costs`, `vault_sales`, `vault_payroll`, `vault_accounting`, `vault_year_end_tax`, `vault_tax_payment` の軽量 JSON トランザクション。統合バックアップ出力時は `lastUpdatedAt` 比較による**先祖返り（Degradation）防止ガード**を実行。
* **第3階層: ReceiptStorageRepository (バイナリ分離保存)**:
  経費領収書画像/PDF、自社印影透過 PNG、および日本語フォント（`NotoSansJP-Regular/Bold.ttf`）を JSON 本体から切り離し、テナント別分離ストレージ領域（`soho_vault_binaries/<tenantId>/<blobId>`）で管理（バックアップ時はBase64変換同梱）。

### 2.5 共通ヘルパーユーティリティ ＆ 共通UI部品 (`core/utils/`, `core/widgets/`)
* **`BusinessDayHelper`**: `holiday_jp` と連携し、土日祝日の自動判定、営業日の前倒し（給与支払基準日等）／後ろ倒し（売上入金予定日・納付期限・定額経費起票日等）補正、過年度ロック判定（`isClosedFiscalYear`）を一元提供。
* **`TaxRoundingHelper`**: 税法基準の切り捨て処理（1円 / 100円 / 1,000円未満切捨）および税率別消費税計算（10% / 8%）を一元提供。
* **`RecordHelper`**: 衝突防止UUID（`id`）と連番管理コード（`displayCode`）の採番統一。
* **`SohoDocumentPreviewPage` / `FiscalPeriodSelector`**: 全帳票PDF共通プレビュー画面および事業年度連動12ヶ月期間指定バー。

### 2.6 設定画面一元管理型 OS ローカル通知基盤 (`NotificationRuleConfig`)
* 外部サーバー不要のスタンドアロン通知。設定画面の `NotificationSettingsSection` から機能別に「通知ON/OFF」「基準日の○営業日前開始」「通知時刻（初期 08:00）」を変更可能。
* 未完了タスクが存在する場合のみ毎日発火し、タスク完了時に自動キャンセル（`cancelNotification`）されるノイズゼロ制御。さらに画面上の `hasPendingTask`（最上部ピン留め＋フライトオレンジ強調）がセーフティネットとして機能。

---
## 3. モジュール別設計仕様 (Features Architecture)

### 3.1 勤怠管理モジュール (`features/attendance/` - `spec_attendance-v7.md`) 【Phase 1】
* **予実統合明細方式**: カレンダー起点で 1 日 1 レコードを事前明細生成（当月1日〜末日、初期予定は `0.0h` 未設定扱い、土日祝は `BusinessDayHelper` で自動公休セット）。
* **端数丸め ＆ 二重打刻防止ロック**: 出勤切り上げ・退勤切り捨ての端数丸め（`0.1h` 6分単位 / `0.5h` 30分単位切替）と、退勤完了後の出退勤ボタン自動ロック。日跨ぎ勤務は `翌03:00` 表記、労働時間は小文字 `9.9h` 表記。
* **自動ミュート ＆ 販売連動**: 有休・特別休暇・土日祝日は GPS 自動出勤および打刻漏れ通知を自動ミュート。売上モジュール有効時は有効案件＋非課金プリセットから案件別工数配分を登録（合計が純労働時間と不一致なら保存ブロック）。

### 3.2 経費・固定費管理モジュール (`features/expense/` - `spec_expense-v6.md`) 【Phase 2】
* **定額固定費さかのぼり自動起票**: 未起票月をさかのぼって一括自動生成し、休日時は `BusinessDayHelper.adjustForward` で翌営業日へ後ろ倒し補正。
* **4段階精算フロー ＆ ロック保護**: `unsettled`（未精算） ➔ `scheduled`（支払予定） ➔ `payrollLinked`（給与紐づけ済） ➔ `settled`（精算済）。`unsettled` 以外は金額編集・削除をロックし、支払日到来時に自動 `settled` 化＆会計仕訳を冪等起票。
* **連続入力 ＆ 電帳法対応**: `[ 保存して次を入力 ]` 時は同一勘定科目が維持されている間のみ入力項目を継続保持（科目変更時は自動リセット）。T+13桁インボイス監査、不可逆 `auditLogs`、証憑画像/PDFのバイナリ分離ストレージ保存に対応。

### 3.3 給与・役員報酬モジュール (`features/payroll/` - `spec_payroll-v6.md`) 【Phase 3】
* **1人法人専用・RBAC分離**: 1人法人モードのみ有効。閲覧画面 (`PayrollDetailPage`) と管理者専用編集シート (`PayrollEditSheet`) を完全分離。
* **未精算立替経費の同時消込**: 給与ID（`linkedSalaryId`）で双方向紐づけされた未精算経費を手取り支給額に合算し、給与支払確定（`paid`）時に一括消込。
* **3ステップ状態遷移**: `planned`（計画） ➔ `reserved`（振込予約・土日祝前倒し補正・未承認経費残存時は遷移ブロック） ➔ `paid`（支払完了・完全ロック・経費一括消込・会計自動仕訳）。
* **法定明細 PDF 動的生成**: A4 サイズ給与支払明細書 PDF の動的作成・プレビュー・共有。

### 3.4 販売・売上入金管理モジュール (`features/sales/` - `spec_sales-v5.md`) 【Phase 4】
* **6ステータスワークフロー**: `estimated`（見積中） ➔ `ordered`（受注済/請求待ち） ➔ `billed`（請求済） ➔ `received`（入金完了） / `cancelled`（赤伝取消） / `badDebt`（貸倒）。
* **発生主義・現金主義2段階仕訳 ＆ 赤伝**: 請求確定時に発生主義仕訳（売掛金/売上高）を計上し、着金・消込履歴（`paymentHistory`）ごとに実発生ベースで現金主義仕訳（普通預金・手数料・源泉税/売掛金）を起票。取消時は操作日付で赤伝反対仕訳を自動合成（過年度ロックピッカー制御付き）。
* **`FiscalPeriodSelector` ＆ 12ヶ月バー**: 12ヶ月の単月・複数月範囲選択に対応。2×2 KPI カード（発生売上・売掛金残高・着金額・源泉税累計）は常に選択年度の累計指標を安定表示。
* **1:N 見積請求連携 ＆ 適格請求書PDF**: 親見積ID・親見積番号を引き継ぎ、取引先・件名をロックした状態で単月請求書を起票。テキストスナップショット（自社・取引先・印影ID）からA4見積書・適格請求書PDFを動的生成し、電帳法 `auditLogs` から過去版PDFも再現可能。

### 3.5 会計・決算モジュール (`features/accounting/` - `spec_accounting-v4.md`) 【Phase 5】
* **Single Source of Truth (SSOT) 動的合成**: 勤怠・経費・売上・給与・年調・納税の確定トランザクションから、`LedgerSynthesisService` 経由で仕訳帳・総勘定元帳・損益計算書 (P/L)・貸借対照表 (B/S) をリアルタイム動的合成（二重記帳ゼロ）。
* **閲覧専用12ヶ月通帳ビュー (`AnnualLedgerSheet`) ＆ 特例ダイレクト仕訳**: 年末・決算機能から一元起動する閲覧専用通帳ビュー（実口座残高との差額検証バッジ付き）および期末残高通知手数料・受取利息・減価償却・決算整理等のダイレクト振替伝票（`ManualJournalEntry`）に対応。
* **主要BS期首残高自動繰越 ＆ 監査ログ付き年度末ロック**: 年度末繰越確定時、期末BS残高を翌期期首残高（`isAutoCarriedOver: true` 編集ロック付）へ自動引き継ぎし、`closedFiscalYears` で全業務モジュールの過年度変更・削除を不可逆ロック（管理者 `admin` による理由入力必須の再オープン監査ログ機能付き）。弥生・freee・マネーフォワード互換CSV出力対応。

### 3.6 年末調整モジュール (`features/year_end_tax/` - `spec_year_end_tax-v5.md`) 【Phase 6】
* **1人法人専用 ＆ 暦年 (1/1〜12/31) 強制固定**: 給与実績引用 ＋ 前職合算 ＋ 源泉徴収簿の全控除項目（本人人的控除・配偶者・扶養親族・16歳未満年少扶養・特定親族特別控除・iDeCo・生命保険/地震保険控除額・住宅ローン控除）に対応。
* **年度別税制パラメータエンジン (`TaxRuleTableByYear`)**: 令和7年・8年以降の税制改正（基礎控除・給与所得控除引き上げ、特定親族特別控除等）にデータ駆動で動的適合し、源泉徴収過不足額を算定。
* **12月給与・翌1月納期特例還流 ＆ 法定帳票PDF**: 12月給与支払予定日の5営業日前までの承認で12月給与および翌1月20日納期特例源泉所得税へ自動還流。A4「給与所得の源泉徴収票」「源泉徴収簿」PDFを動的生成。

### 3.7 納税管理モジュール (`features/tax_payment/` - `spec_tax_payment-v4.md`) 【Phase 7】
* **運営形態別自動スケジュール生成**:
  * 1人法人: 法人税・地方法人税、法人事業税、法人住民税、消費税（中間・確定 / 本則・2割特例・簡易・免税）、源泉所得税（毎月納付 / 納期特例 7月10日・翌1月20日）。
  * 個人事業主: 申告所得税（予定納税・確定申告）、消費税、個人事業税、個人住民税（普通徴収 4期）。
* **営業日後ろ倒し補正 ＆ 2段階仕訳合成**: 法定納付期限を `BusinessDayHelper.adjustForward`（翌営業日）補正。システム仮算出額（資金引当用参考値）と申告書確定額の乖離を通帳一致で管理し、中間納付・決算未払計上・翌期納付の2段階複式簿記仕訳を自動合成。

---
## 4. データモデル ＆ 状態管理 (Riverpod / Vault Layer)

### 4.1 Feature-First × Riverpod アーキテクチャ ＆ 描画ライフサイクル防護
* 各モジュールは `Repository`（ストレージ抽象化） ➔ `StateNotifier` ➔ `Provider` の 3 階層で構成し、UIおよびNotifierからローカルストレージへの直接アクセスを禁止します。
* 画面制御・マスタ編集権限は `PermissionProvider`（`admin` / `accountant` / `member`）を経由して制御します。
* `build()` 内での同期的状態変更によるクラッシュを防ぐため、初期化時のデータ補完・自動起票は必ず `WidgetsBinding.instance.addPostFrameCallback` 経由で実行します。

```dart
// 状態管理プロバイダ構造例
final salesProvider = StateNotifierProvider<SalesNotifier, Map<String, SalesRecord>>((ref) {
  final repo = ref.watch(salesRepositoryProvider);
  return SalesNotifier(repo, ref);
});
```

---

## 5. 法令遵守・セキュリティ (Compliance & Security)

1. **電子帳簿保存法 (電帳法) 完全適合**:
   * **真実性の確保**: 確定後の訂正・削除・証憑差替履歴の不可逆監査ログ記録（`SalesAuditLog`, `ExpenseAuditLog`, `FiscalLockAuditLog`）および過去版スナップショットからの帳票PDF再現。
   * **検索性の確保**: 取引年月日、取引金額（範囲指定）、取引先名による複合検索フィルタおよび保存区分（`scanner` / `electronic`）管理。
2. **完全オフラインファースト ＆ データ分離**:
   * 外部サーバーへの依存を完全に排除し、端末ローカルの9領域 Vault ストレージと分離バイナリストレージにデータを保持。先祖返り防止ガード付き統合JSONバックアップにより安全な端末移行・復元を担保します。
