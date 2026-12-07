# SOHO LIFE 仕様書 02：共通基盤設定画面確定仕様書 (`spec_settings-v2.md`)
* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、`BaseRecord V3` メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、ユーザー識別表示統制）は `spec_core-v5.md` を参照のこと。

---

## 1. 画面コンセプトとアーキテクチャ構成 (`SettingsPage`)

設定画面（`SettingsPage`）は、アプリ全体の「単一の真実（Single Source of Truth）」となる組織・発行者・通知・データ統合基盤を管理する **グループA（事業者・共通基盤設定）** と、各業務モジュールの有効化スイッチおよび個別マスタを統括する **グループB（機能モジュール管理）** の2階層アコーディオン構造を採用する。

* **ヘッダー（AppBar）**: 半透明すりガラス調（`BackdropFilter` `sigmaX: 10, sigmaY: 10`）＋タイトル `⚙️ システム・機能モジュール設定`。
* **プラグイン的セクション分割**: `SettingsPage` 本体の肥大化を防ぐため、グループAの各機能ブロックは `lib/features/settings/sections/` 配下の独立ウィジェットへ分割配置し、`SettingsPage` はアコーディオンメニューの統括とレンダリングのみを担う。
* **排他アコーディオン制御**: グループAおよびグループBの全アコーディオン項目は、1つのセクションを展開すると他が自動的に閉じる排他制御（`expandedSectionKey` 管理）とし、縦長スクロールの煩雑化を防ぐ。

---

## 2. グループA：事業者・共通基盤設定（4セクション構成）

### 2.1 事業者基本設定 ＆ テーマ・メンバー管理 (`GeneralTenantSection` / `sections/general_tenant_section.dart`)
アプリ全体の組織属性、UIテーマ、メンバー表示名・権限を一元管理する。

1. **事業者名 / 屋号 (`companyName`)**:
   * 全帳票PDF（見積書・適格請求書・給与明細・源泉徴収票・決算書）およびホーム画面ヘッダーバッジに反映される単一の真実。
2. **運営形態モード切替 (`businessMode`: `SegmentedButton<BusinessMode>`)**:
   * **1人法人 (`BusinessMode.corporate`)** ／ **個人事業主 (`BusinessMode.soleProprietor`)** を切り替え。
   * 個人事業主モード選択時は、設定画面（グループB）およびホーム画面から給与モジュール・年末調整モジュールが即座に完全非表示となり、関連通知も自動停止する。
3. **事業年度 決算月設定 (`fiscalEndMonth` / `effectiveFiscalEndMonth`)**:
   * 運営形態モード切替の直下に配置する。
   * **`BusinessMode.corporate`（1人法人モード）選択時**: 1月〜12月のドロップダウン選択 UI を表示し、`notifier.updateFiscalEndMonth(month)` で保存する（全モジュールの `FiscalPeriodSelector` / `SohoSingleMonthBar` / 過年度ロック判定に即時連動）。
   * **`BusinessMode.soleProprietor`（個人事業主モード）選択時**: ドロップダウンを非表示とし、「12月決算（個人事業主は12月固定）」の読み取り専用表示に切り替える。
4. **UIテーマカラー選択 (`themeMode`: 5パターン)**:
   * OSデフォルト (`system`) / ディープネイビー (`navy`) / OLEDブラック (`oled`) / スレートグレー (`slate`) / クリーンライト (`light`) を切り替え。
5. **通貨記号設定 (`currencySymbol`)**:
   * 既定値 `'¥'`。
6. **メンバー表示名・権限管理 (`members`: `List<TenantMember>`)**:
   * 画面および帳票上で認証基盤UIDを一切表示しない原則（`spec_core-v5.md` 2.2）に基づき、各メンバーの表示名・受給者氏名（`displayName` / `employeeName`）、権限ロール（`UserRole.admin` 管理者 / `UserRole.accountant` 経理 / `UserRole.member` メンバー）、扶養親族等の数（`dependentsCount`）を管理する。

---

### 2.2 帳票発行者情報 ＆ 自社印影設定 (`IssuerSealSection` / `sections/issuer_seal_section.dart`)
見積書・適格請求書・給与明細・源泉徴収票・決算書類等の全帳票ヘッダーに共通使用される発行者情報と自社印影を一元管理する（販売モジュール等の個別設定側には重複入力欄を持たせない）。

1. **インボイス登録番号 (`invoiceNumber`)**:
   * 適格請求書発行事業者登録番号（形式: `T` + 半角数字13桁）の入力・バリデーション。
2. **事業所連絡先・振込先口座情報**:
   * 郵便番号（`postalCode`）、所在地（`address`）、電話番号（`phoneNumber`）、振込先口座情報（`bankAccountInfo`: 銀行名・支店名・口座種別・口座番号・口座名義）。
3. **自社印影画像登録 (`companySealId` ＆ `ReceiptStorageRepository`)**:
   * 透過PNG画像（角印・丸印）を選択・登録すると、実体バイナリを分離ストレージ（`ReceiptStorageRepository`）へ保存し、参照ID（`companySealId`）のみを `AppSettings` へ記録する。
   * 登録済み印影のサムネイルプレビュー表示および削除（確認ダイアログ付き）が可能。

---

### 2.3 通知・リマインド設定 (`NotificationSettingsSection` / `sections/notification_settings_section.dart`)
OSローカル通知サービス（`NotificationService`）と連動する機能別リマインド通知ルール（`NotificationRuleConfig`）を一元管理する。

1. **対象モジュール一覧（運営形態連動）**:
   * `1001`: 勤怠管理（月次締め・退勤漏れ／初期値: 3営業日前）
   * `200000`: 販売・売上管理（入金予定日リマインド／初期値: 3営業日前）
   * `3001`: 給与・立替経費精算（初期値: 7営業日前 ※個人事業主モード時は自動非表示）
   * `4001`: 年末調整リマインド（初期値: 7営業日前 ※個人事業主モード時は自動非表示）
   * `5001`: 納税スケジュールリマインド（初期値: 10営業日前）
2. **カスタマイズ項目 ＆ 即時同期**:
   * **通知ON/OFFスイッチ (`isEnabled`)**: OFF に切り替えた瞬間、`NotificationService.cancelSegment` を呼び出して該当ID帯域の予約通知を即時キャンセルする。
   * **開始タイミング入力 (`businessDaysBefore`)**: 基準日付の何営業日前（`holiday_jp` 除く）から毎日通知を開始するかを数値入力（`0`＝当日のみ）。
   * **通知時刻設定 (`notifyHour` / `notifyMinute`)**: 毎日通知する時刻（初期値 `08:00`）を設定し、変更時に `SettingsNotifier.updateNotificationRule` を通じて即時永続化する。
---

### 2.4 データ統合管理・バックアップ・リストア・ゴミ箱 (`DataManagementSection` / `sections/data_management_section.dart`)
全9Vault領域および分離バイナリ（領収書画像・印影画像）の保全・復元・論理削除データの管理を行う。

1. **統合JSONバックアップ出力（エクスポート）**:
   * 管理者（`UserRole.admin`）権限で実行可能。
   * 全9Vault領域（`vault_settings`, `vault_attendance`, `vault_expenses`, `vault_fixed_costs`, `vault_sales`, `vault_payroll`, `vault_accounting`, `vault_year_end_tax`, `vault_tax_payment`）と `ReceiptStorageRepository` 内の全バイナリ（Base64変換同梱）を、`schemaVersion: "5.0"` および `exportedAt` 付きの単一構造化JSONとして出力・共有する。
2. **バックアップリストア（復元）＆ 先祖返り（Degradation）防止ガード**:
   * 「バックアップ」ボタンと並べて「リストア（復元）」ボタンを配置する（管理者 `UserRole.admin` のみ活性）。
   * JSONファイル選択またはJSONテキスト貼付後、`SettingsNotifier.checkBackupDegradation` によりバックアップ内の `vault_settings.lastUpdatedAt` と端末内の現行 `lastUpdatedAt` を比較検証する。
   * バックアップデータが現行より古い場合（先祖返り検知時）は、すりガラス背景（`BackdropFilter`）の警告確認ダイアログを表示し、ユーザーの明示的承認を得た場合のみ `importBackupData` を実行する。
3. **論理削除ゴミ箱管理（復元 / 完全物理消去）**:
   * 全モジュールの論理削除済みレコード（`isDeleted == true`）件数を集計表示し、一括復元または確認ダイアログ（`SohoConfirmDeleteDialog`）を経た完全物理消去（`purgeTrash`）を実行できる。
4. **全データ初期化**:
   * 確認アラートダイアログを経た全Vaultデータおよびバイナリストレージの初期状態リセット。

---

## 3. グループB：機能モジュール管理（プラグインDI連動）

### 3.1 モジュール一覧の表示順序 ＆ 運営形態モード連動フィルタ
* **表示順序**: `ModuleType.values` の定義順（`勤怠管理 -> 経費管理 -> 販売・売上管理 -> 給与・役員報酬 -> 会計・決算 -> 年末調整 -> 納税管理`）で描画し、ホーム画面（`HomePage`）のカード表示順と完全一致させる。
* **運営形態モード連動フィルタ**:
  * `settings.businessMode == BusinessMode.soleProprietor`（個人事業主モード）の場合は、設定値に関わらず **`ModuleType.payroll`（給与・役員報酬）および `ModuleType.yearEndTax`（年末調整）をリストから除外して完全非表示** とする。

### 3.2 各モジュール項目のUI構成 ＆ アコーディオン展開ルール
* **ヘッダー構成**:
  * 左アイコン: ホーム画面（`CockpitModuleCard`）と同一の角丸フライトオレンジ背景コンテナ＋マテリアルアイコン。
  * 中央テキスト: モジュール名および機能概要サブタイトル。
  * 右スイッチ: モジュール有効化トグル（`Switch`）。初期状態はすべて `OFF`。
* **アコーディオン展開条件**:
  * モジュールスイッチが `ON` の場合のみタップ展開が可能となり、各モジュールの `buildSettingsSection(context)`（例：勤怠の勤務時間・案件プリセット、経費の科目・定額固定費、販売の採番プレフィックス・取引先マスタ、会計の決算仕訳設定・期首残高など）をインライン表示する。
  * スイッチが `OFF` の間はアコーディオンを展開不可とし、ホーム画面からも該当モジュールカードが非表示となる。
