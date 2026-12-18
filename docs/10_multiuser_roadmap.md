# 10. マルチユーザー・クラウド同期拡張ロードマップ仕様書

* **対象範囲**: テナント管理・RBAC権限・クラウドDB同期（Supabase）・オフラインキュー・リアルタイム通知・競合解決
* **関連ファイル**: `README.md`, `00_system_overview.md`, `01_common_foundation.md`

---

## 1. 3段階進化モデル（Single ➔ Cloud Drive Sync ➔ Local Multi ➔ Cloud DB Sync）

| ステージ      | 形態名                              | 実装状況      | アーキテクチャ・概要                                                                                                                                                                                                                                                                                                                                    |
| :------------ | :---------------------------------- | :------------ | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Stage 1**   | **Single-User Local**               | ✅ 完了        | 1人法人・個人事業主向け完全オフラインローカル動作（9領域 JSON Vault ＋ バイナリ分離）。オーナー1名（`admin`）で全機能を運用。                                                                                                                                                                                                                           |
| **Stage 1.5** | **Personal Multi-Device File Sync** | ✅ **完了**    | 1人複数端末（Windows / Mac / iOS / Android）でのデータ共有。統合JSONを「クラウド最新データ（`soho_life_sync_{tenantId}.json`）」と「純粋な世代バックアップ（`soho_life_backup_{tenantId}_{yyyyMMdd_HHmm}.json`）」に分離し、`file_picker` 経由の受け渡し・端末ローカル取込/出力日時記録・先祖返り＆テナント不一致ガード・ホーム未保存バッジで安全運用。 |
| **Stage 2**   | **Local Multi-User Simulation**     | ✅ Step 1 完了 | 同一端末内での複数メンバーマスタ登録・操作ユーザー切替・RBAC権限（`admin` / `accountant` / `member`）・承認ワークフロー・UID非表示統制の検証。                                                                                                                                                                                                          |
| **Stage 3**   | **Cloud Sync Multi-Tenant**         | ⏳ 計画中      | Supabase（PostgreSQL ＋ Auth ＋ Storage ＋ Realtime）をバックエンドとした複数人・同時編集リアルタイム同期（オフラインファースト維持）。                                                                                                                                                                                                                 |

---

## 2. テナント・メンバー・RBAC権限設計 (`TenantMember` / `UserRole`)

### 2.1 3ロール権限制御マトリクス
* **`admin`（管理者／代表者）**: 全データの閲覧・作成・編集・削除・承認・年度末繰越・ロック解除・メンバー管理・設定変更のフル権限。
* **`accountant`（経理・税理士）**: 全メンバーの勤怠・経費・販売・給与・会計・納税・年末調整の閲覧・承認・確定・帳票出力・仕訳処理が可能（メンバー権限変更・全データ初期化は不可）。
* **`member`（一般メンバー・従業員）**: 自身の勤怠打刻・自身の経費申請・自身の年末調整申告の閲覧・編集・提出および自身の確定済給与明細閲覧のみ可能（他メンバーのデータ・売上・会計・納税・システム設定は閲覧・編集不可）。

### 2.2 UID非表示・表示名変換の徹底
* 認証プロバイダ発行の `auth.uid()` は DB 内部の `tenant_members.user_id` および RLS ポリシー判定のみに使用し、クライアントUI・監査ログ・PDFには常に `display_name` / `employee_name`（および保存時スナップショット）を描画する。

---

## 3. Supabase データベース設計 ＆ Row Level Security (RLS)

### 3.1 コアテーブル構成（`BaseRecord` V3 準拠）
* `tenants`（`id`, `company_name`, `business_mode`, `fiscal_end_month`, `invoice_number`, ...）
* `tenant_members`（`id`, `tenant_id`, `user_id`, `display_name`, `employee_name`, `role`, `dependents_count`, `is_active`）
* 各業務テーブル（`attendances`, `expenses`, `fixed_costs`, `sales`, `payrolls`, `manual_journals`, `opening_balances`, `year_end_taxes`, `tax_payments`, `audit_logs`）はすべて `BaseRecord` V3 カラム（`id`, `display_code`, `tenant_id`, `user_id`, `status`, `created_by`, `updated_by`, `created_at`, `updated_at`, `version`, `is_deleted`）を標準装備する。
* バイナリファイル（領収書・控除証明書・自社印影）は Supabase Storage のプライベートバケット（`tenant-assets/{tenant_id}/{category}/{file_id}`）へ暗号化格納し、Signed URL 経由で取得・ローカルキャッシュする（`LocalDeviceSettingsStorage` の Gemini APIキーやテーマ設定はクラウドへ同期しない）。

### 3.2 RLS（行レベルセキュリティ）ポリシー原則
* 全テーブルで RLS を強制有効化し、`tenant_id IN (SELECT tenant_id FROM tenant_members WHERE user_id = auth.uid() AND is_active = true)` を基本境界とする。
* 一般メンバー（`member`）に対しては `user_id = auth.uid()` の行のみ SELECT / INSERT / UPDATE を許可する（確定済み給与明細は SELECT のみ許可）。
* **監査ログのDBレベル改ざん防止**: `audit_logs` テーブルには `SELECT` と `INSERT` ポリシーのみを付与し、`UPDATE` / `DELETE` ポリシーを一切定義しない（DBレベルで不可逆性を保証）。

---

## 4. オフラインファースト同期エンジン（Outboxキュー ＆ 競合解決）

1. **Outboxパターン (`SyncOutboxQueue`)**:
   * ローカルでの作成・更新・論理削除は即座にローカルVaultへ反映したうえで、差分ペイロードを `sync_outbox` キューへ積む。オンライン検知時にバックグラウンドで順次サーバーへ Push し、サーバー変更は Delta Pull（`updated_at > last_synced_at`）で取得する。
2. **楽観的ロック ＆ 競合解決 (`version` / `updatedAt`)**:
   * 更新時は `version` 番号を照合し、同一レコードの同時編集競合を検知した場合は原則 **Last-Write-Wins (`updatedAt` 優先)** で自動マージしつつ、確定済みステータス（`approved` / `paid` / `completed`）や会計ロック（`closedFiscalYears`）に対する上書き衝突はサーバー側トリガーで拒否しクライアントへ競合通知を返す。

---

#### 5. 段階移行ロードマップ（フェーズA完了 ＆ Phase 8 クラウド拡張計画）

##### 5.0 【完了】フェーズA：横断リファクタリング ＆ 共通基盤・UI統一
マルチユーザー・クラウド同期（Stage 3）および機能UX高度化へ進む前の土台として、全7業務モジュールのアーキテクチャ・UI・ビジネスロジックを統一完了。
*   **✅ Step 1：命名規約・リポジトリ基底契約・集計サービス・テスト基盤の統一**
    *   全モジュールで `<feature>_edit_sheet.dart` / `<feature>_pdf_service.dart` へ命名を統一し、`SohoRecordRepository` / `SohoAggregateRepository` / `SohoSettingsRepository` の共通インターフェースを導入。
*   **✅ Step 2：テーマ解決および共通UIコンポーネントの統一**
    *   `watchSohoTheme` レコード型テーマ解決、および `SohoSearchField` / `sohoInputDecoration` / `SohoSheetHeader` による全画面・全シートの入力UI標準化を完了。
*   **✅ Step 3：過年度繰越ロック判定・RBAC権限ガード・計算ロジックの共通化**
    *   `lib/core/utils/soho_domain_guard.dart` を新設し、`Ref` / `WidgetRef` 拡張（`isDateClosed` / `watchIsDateClosed` / `watchIsFiscalYearClosed` / `canManageRecords` / `watchCanManageRecords`）へ全モジュールのロック・権限判定を集約。
*   **✅ Step 4：アイコン表現の Material Icons / `ModuleType.icon` 統一**
    *   UIテキスト内の絵文字を廃止し、全画面・設定セクションのアイコンを `ModuleType.icon` および標準 Material Icons へ統一。

---

##### 5.1 次期開発フェーズ（Phase 8 ＆ 機能高度化ステップ）
1.  **✅ Step 1：疑似マルチユーザーモード実装 ＆ ローカルE2E検証（Stage 1.5 ＆ Stage 2 完了）**
    *   **完了済（Stage 1.5：1人複数端末統合JSON受け渡し＆保護ガード）**：統合JSON（`sync` / `backup` 分離）、端末別最終取込・保存日時記録、先祖返り防止・テナント不一致ガード、ホーム画面「未保存」バッジを実装完了。
    *   **完了済（Stage 2：疑似マルチユーザー・RBAC統制）**：複数 `TenantMember` 登録、操作ユーザー切替、3ロールRBAC権限ガード（`admin` / `accountant` / `member`）、UID完全非表示統制、承認ワークフローを実装完了。
2.  **🔜 Step 2-A（直近優先）：機能UX高度化（個人／担当ビュー分離 ＆ 年末調整OCR拡張）**
    *   **個人・担当者ビューのUI分離（`SohoViewModeToggle` 導入）**：
        *   詳細画面（年末調整・勤怠・経費・給与）の「全員」チップを廃止し、画面最上部に共通トグル **`SohoViewModeToggle`（`個人` / `担当者`）** を配置。担当者モード選択時のみメンバー絞り込みピル（`SohoTargetUserSelectorPill`）を表示。
        *   ホームカード（年末調整・給与・勤怠・経費）では、権限保有者（2名以上）に対し既存「自分の情報」の直下に「チーム進捗帯」を同時表示し、個人ボタンは個人モード・チームボタンは担当者モードで詳細画面へ遷移。
    *   **年末調整の控除証明書 OCR 拡張**：経費モジュールで確立した `ExpenseOcrEngine` / `ReceiptStorageRepository` 基盤を活用し、生命保険料控除証明書・地震保険料控除証明書・前職源泉徴収票の AI-OCR 自動読取と控除額自動入力を実装。
3.  **⏳ Step 2-B：クラウド基盤構築（Supabase）＆ プラン別 DI 切替**
    *   `SubscriptionPlan`（Free：ローカル＋クラウドドライブ連携 / Pro：Supabase クラウドDB同期）に応じた Repository の DI 切替基盤を実装。
    *   Supabase プロジェクト構築（Auth・BaseRecord V3 テーブル群・RLSポリシー・監査ログ改ざん防止・プライベート Storage バケット）を整備。
4.  **⏳ Step 3：オフライン・ファースト同期エンジン ＆ 初回クラウド移行ツール**
    *   ローカル即反映＋差分ペイロードを積む `SyncOutboxQueue`（オンライン検知時の順次 Push および `updated_at` 基準の Delta Pull）を実装。
    *   既存のローカル統合JSONバックアップ（9領域Vault＋バイナリ）からクラウドテナントへ一括インポートする初回移行ツールを実装。
5.  **⏳ Step 4：リアルタイム通知 ＆ 承認ワークフロー連携（FCM / APNs）**
    *   Supabase Realtime および FCM / APNs と連携し、申請・承認・差戻し時のプッシュ通知、アプリ内バッジ、同期ステータスインジケーターを実装。
6.  **⏳ Step 5：競合解決 UI ＆ マルチデバイスロック制御**
    *   複数端末での同時編集時に `version` / `updatedAt` の衝突を検知した際の比較マージ・競合通知UIを実装し、確定済みステータスや会計ロック年度への上書き衝突を遮断。
7.  **⏳ Step 6：本番セキュリティ監査 ＆ パフォーマンス・負荷テスト**
    *   別テナント・別ロールによる不正アクセス遮断検証、および数千件規模の明細・仕訳合成・同期負荷テストを実施。
