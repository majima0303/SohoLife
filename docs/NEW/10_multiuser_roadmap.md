# 10. マルチユーザー・クラウド同期拡張ロードマップ仕様書

* **対象範囲**: テナント管理・RBAC権限・クラウドDB同期（Supabase）・オフラインキュー・競合解決
* **関連ファイル**: `README.md`, `00_system_overview.md`, `01_common_foundation.md`

---

## 1. 3段階進化モデル（Single ➔ Local Multi ➔ Cloud Sync）

| ステージ            | 形態名                          | アーキテクチャ・概要                                                                                                                           |
| :------------------ | :------------------------------ | :--------------------------------------------------------------------------------------------------------------------------------------------- |
| **Stage 1（現行）** | **Single-User Local**           | 1人法人・個人事業主向け完全オフラインローカル動作（9領域 JSON Vault）。オーナー1名（`admin`）で全機能を運用。                                  |
| **Stage 2（次期）** | **Local Multi-User Simulation** | 同一端末内での複数メンバーマスタ登録・ユーザー切替ピル・RBAC権限（`admin` / `accountant` / `member`）・承認ワークフロー・UID非表示統制の検証。 |
| **Stage 3（将来）** | **Cloud Sync Multi-Tenant**     | Supabase（PostgreSQL ＋ Auth ＋ Storage ＋ Realtime）をバックエンドとした複数端末・複数人リアルタイム同期（オフラインファースト維持）。        |

---

## 2. テナント・メンバー・RBAC権限設計 (`TenantMember` / `UserRole`)

### 2.1 3ロール権限制御マトリクス
* **`admin`（管理者／代表者）**: 全データの閲覧・作成・編集・削除・承認・年度末繰越・ロック解除・メンバー管理・設定変更のフル権限。
* **`accountant`（経理・税理士）**: 全メンバーの勤怠・経費・販売・給与・会計・納税・年末調整の閲覧・承認・確定・帳票出力・仕訳処理が可能（メンバー権限変更・全データ初期化は不可）。
* **`member`（一般メンバー・従業員）**: 自身の勤怠打刻・自身の経費申請・自身の年末調整申告の閲覧・編集・提出のみ可能（他メンバーの給与・売上・会計・納税・設定は閲覧・編集不可）。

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
* 一般メンバー（`member`）に対しては `user_id = auth.uid()` の行のみ SELECT / INSERT / UPDATE を許可する。
* **監査ログのDBレベル改ざん防止**: `audit_logs` テーブルには `SELECT` と `INSERT` ポリシーのみを付与し、`UPDATE` / `DELETE` ポリシーを一切定義しない（DBレベルで不可逆性を保証）。

---

## 4. オフラインファースト同期エンジン（Outboxキュー ＆ 競合解決）

1. **Outboxパターン (`SyncOutboxQueue`)**:
   * ローカルでの作成・更新・論理削除は即座にローカルVaultへ反映したうえで、差分ペイロードを `sync_outbox` キューへ積む。オンライン検知時にバックグラウンドで順次サーバーへ Push し、サーバー変更は Delta Pull（`updated_at > last_synced_at`）で取得する。
2. **楽観的ロック ＆ 競合解決 (`version` / `updatedAt`)**:
   * 更新時は `version` 番号を照合し、同一レコードの同時編集競合を検知した場合は原則 **Last-Write-Wins (`updatedAt` 優先)** で自動マージしつつ、確定済みステータス（`approved` / `paid` / `completed`）や会計ロック（`closedFiscalYears`）に対する上書き衝突はサーバー側トリガーで拒否しクライアントへ競合通知を返す。

---

## 5. 全6ステップ段階的移行ロードマップ

* **Step 1（ローカル疑似マルチユーザー検証）**: 既存ローカルVault上で複数 `TenantMember` 登録・メンバー切替ピル・RBAC権限ガード・UID完全非表示・承認ワークフローのE2E動作を検証する。
* **Step 2（リポジトリ抽象化層導入）**: 各Featureの直接Vault読み書きを `Repository` インターフェース配下へ整理し、ローカル実装とクラウド実装をDI切替可能にする。
* **Step 3（Supabase プロジェクト構築・Auth/RLS・Storage整備）**: 本仕様書第3章のテーブル・RLSポリシー・プライベートバケット・招待コード参加フローを実装する。
* **Step 4（Outbox同期エンジン・初回データ移行ツール）**: ローカルJSONバックアップからクラウドテナントへのワンクリック初期インポート機能および差分双方向同期エンジンを実装する。
* **Step 5（競合解決UI・リアルタイム通知連携）**: 承認依頼・差戻しのプッシュ通知および同期ステータスインジケーターを実装する。
* **Step 6（本番セキュリティ監査・負荷テスト）**: ペネトレーションテスト（他テナント/他メンバーデータ遮断検証）・監査ログ不可逆性検証・大規模明細件数でのパフォーマンス最適化を実施する。
