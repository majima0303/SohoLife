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

## 5. 段階移行ロードマップ（Phase 8：混合全6ステップ確定版）

1. **✅ Step 1：疑似マルチユーザーモード実装 ＆ ローカルE2E検証（Stage 1.5 ＆ Stage 2 完了）**
   * **完了済（Stage 1.5：1人複数端末統合JSON受け渡し＆保護ガード）**：全9領域Vault＋証憑バイナリBase64を1ファイル化する統合JSONを「端末間受け渡し正本（`sync`）」と「日時付き世代バックアップ（`backup`）」へ分離し、`file_picker` による保存・復元UI、第3階層（`LocalDeviceSettingsStorage`）への端末別最終取込・保存日時記録、先祖返り防止・テナント不一致ガード、リストア直後の全モジュール即時リフレッシュ（`ref.invalidate`）、およびホーム画面ヘッダーの「未保存」バッジを実装・検証完了。
   * **完了済（Stage 2：疑似マルチユーザー・RBAC統制）**：既存の9領域Vault上で、複数 `TenantMember` の登録・操作ユーザー切替・対象者切替ピル（2名以上時のみ表示）・3ロールRBAC権限ガード・UID完全非表示統制・部門横断承認ワークフロー（経費申請➔承認➔給与精算、年調提出➔承認➔給与/納税還流）を実装・検証完了。
2. **🔄 Step 2：リポジトリ抽象化層の導入 ＆ クラウド基盤構築（Supabase）**
   * **完了済（リポジトリ抽象化層・共通インターフェース統一）**：`lib/core/vault/base_repository.dart`（`SohoRecordRepository` / `SohoAggregateRepository` / `SohoSettingsRepository`）を定義し、全7業務モジュールのリポジトリおよび Provider 呼び出しを統一命名規約へリファクタリング完了。
   * **残タスク（Supabase クラウド基盤構築）**：Supabase プロジェクトを構築し、Supabase Auth（Magic Link / OAuth・招待コード参加）、`BaseRecord` V3 テーブル群、RLSポリシー（監査ログ `UPDATE`/`DELETE` 禁止含む）、プライベート Storage バケットを整備する。
3. **⏳ Step 3：オフライン・ファースト同期エンジン ＆ 初回クラウド移行ツール**
   * ローカル即反映＋差分ペイロードを積む `SyncOutboxQueue`（オンライン検知時の順次 Push および `updated_at` 基準の Delta Pull）を実装する。
   * 既存のローカル統合JSONバックアップ（9領域Vault＋バイナリ）からクラウドテナントへ安全に一括インポートする初回データ移行ツールを実装する。
4. **⏳ Step 4：リアルタイム通知 ＆ 承認ワークフロー連携（FCM / APNs）**
   * Supabase Realtime および FCM / APNs と連携し、経費申請・年調提出・承認・差戻しイベント発生時の承認者／申請者へのプッシュ通知、アプリ内通知バッジ、同期ステータスインジケーターを実装する。
5. **⏳ Step 5：競合解決 UI ＆ マルチデバイスロック制御**
   * 複数端末での同時編集時に `version` / `updatedAt` の衝突を検知した際の比較マージ・競合通知UIを実装し、確定済みステータス（`approved` / `paid` / `completed`）および会計ロック年度（`closedFiscalYears`）に対する上書き衝突をサーバー・クライアント双方で確実に遮断する。
6. **⏳ Step 6：本番セキュリティ監査 ＆ パフォーマンス・負荷テスト**
   * 別テナント・別ロール（`member` による他者給与/会計アクセスや監査ログ改ざん試行等）の遮断を確認するペネトレーションテスト、および数千件規模の明細・仕訳合成・同期負荷テストを実施する。
