# 02. ホーム・設定画面仕様書 (v1)

* **対象ディレクトリ**: `lib/features/home/`, `lib/features/settings/`, `lib/features/settings/sections/`
* **永続化領域**: `vault_settings`
* **関連参照仕様書**:
  * `00_architecture_and_data_rules_v1.md`（共通基盤・データ・連携仕様書 v1）
  * `01_ui_theme_and_responsive_spec_v1.md`（UIテーマ・レスポンシブ・共通UI仕様書 v1）

---

## 1. ホーム画面 (`HomePage` / `CockpitModuleCard`)

### 1.1 画面構成・レイアウト
* **ヘッダー (`BackdropFilter`)**: タイトル `✈️ SOHO LIFE`（右向き飛行機アイコン）、事業者バッジ（`AppSettings.companyName`、未設定時は運営形態表示）、設定画面（`SettingsPage`）への遷移ボタン。
* **最上部・要対応タスクサマリーバナー**:
  * 有効化モジュールのうち要対応タスクが **1件以上ある場合のみ** 最上部に全幅カード表示し、0件時は完全非表示とする。行タップで対象機能の詳細画面へ直接ジャンプする。
* **モジュールカード群 (`CockpitModuleCard`)**:
  * `activeModulesProvider` に登録され、かつ設定画面で ON になっているモジュールのみを描画する（0件時はエンプティステートと設定画面誘導ボタンを表示）。
  * **運営形態連動**: 個人事業主モード（`BusinessMode.soleProprietor`）時は、給与・年末調整カードを完全非表示とする。
  * **レスポンシブ列数**: `width < 600pt` は1カラム縦並び、`width >= 600pt` はメイソンリー風2カラムグリッド（全体最大幅 `1080pt`）。

### 1.2 カード並び順・自動展開・デュアルアクション仕様
* **並び順の空間認知維持と強調制御**:
  * 要対応タスク（`hasPendingTask == true`）があっても、ユーザーの空間認知（定位置の記憶）を維持するため**カードの並び順は移動（ピン留め）せず `ModuleType.values` の定義順で固定**する（緊急ジャンプは最上部の要対応タスクサマリーバナーが担う）。
  * `hasPendingTask == true` のカードは、**アコーディオンを強制展開**し、カード枠線を**フライトオレンジ（`0xFFF18F01`, `1.5pt`）**で強調する。正常時は初期状態でアコーディオンを閉鎖する。
* **デュアルアクション構造**:
  * **カードヘッダータップ**: 画面遷移せずにアコーディオンを展開・収納し、当月/当期のサマリーや直近明細を表示。
  * **常時アクションバー（下部固定）**: アコーディオンの開閉状態に関わらず、即時打刻ボタンやクイック入力シート起動ボタンを常時表示し、1タップで実務操作を開始可能。
  * **詳細画面リンク**: アコーディオン展開部右下の `[ 〇〇詳細画面へ ＞ ]` から `CupertinoPageRoute` で各詳細画面へ遷移。

---

## 2. 設定画面 (`SettingsPage`)

### 2.1 画面構成と排他アコーディオン制御
* 大画面時は `SohoResponsiveContainer(maxWidth: 840pt)` で中央配置する。
* **グループA（共通基盤設定）** と **グループB（機能モジュール管理）** の2ブロックで構成し、1つのセクションを展開すると他が自動的に閉じる排他アコーディオン制御を採用する。

### 2.2 グループA：共通基盤設定（`lib/features/settings/sections/` 分割配置）
1. **一般・テナント・メンバー設定 (`GeneralTenantSection` / `general_tenant_section.dart`)**:
   * 事業者名 / 屋号（全帳票PDF・ホームバッジの単一ソース）
   * 運営形態モード切替（`1人法人` / `個人事業主` ※切替時は確認ダイアログを表示）
   * 事業年度決算月（`1人法人`時は 1月〜12月 選択可、`個人事業主`時は `12月` 固定ロック）
   * テーマカラー選択（5パターン：`AppThemePalette`）
   * 基準通貨設定（既定値 `'¥'`）
   * メンバー表示名・権限管理（表示名・受給者氏名 `displayName` / `employeeName`、権限 `admin` / `accountant` / `member`、扶養親族数 `dependentsCount` ※UIDは非表示）
2. **帳票発行者・自社印影設定 (`IssuerSealSection` / `issuer_seal_section.dart`)**:
   * 適格請求書発行事業者登録番号（`T` + 13桁バリデーション）
   * 郵便番号、所在地、電話番号、振込先口座情報テキスト
   * 自社印影（透過PNG画像の登録・サムネイルプレビュー・確認ダイアログ付き削除／`ReceiptStorageRepository` 連携）
3. **通知・リマインド設定 (`NotificationSettingsSection` / `notification_settings_section.dart`)**:
   * 機能別のOSローカル通知ルール（`NotificationRuleConfig`）を一元管理（通知ON/OFF［OFF時即時キャンセル］、基準日の何営業日前から開始するか、通知時刻）。
   * 個人事業主モード時は給与・年末調整関連（`3001`・`4001`・`4002`）の通知設定項目を自動非表示とする。
4. **データ管理・バックアップ (`DataManagementSection` / `data_management_section.dart`)**:
   * 統合JSONバックアップ出力（全9領域Vault ＋ `ReceiptStorageRepository` バイナリBase64同梱 ※Gemini APIキー等の端末ローカル設定は除外）
   * バックアップ復元（`lastUpdatedAt` による先祖返り検知警告ダイアログ＋強制上書き救済オプション）
   * 論理削除ゴミ箱管理（`isDeleted == true` レコードの一括復元・確認ダイアログ付き完全物理消去 `purgeTrash`）
   * 全データ初期化（二重確認ダイアログ付き）

### 2.3 グループB：機能モジュール管理（プラグインDI連動）
* **表示順序**: `ModuleType.values` の定義順（勤怠管理 → 経費管理 → 販売・売上管理 → 給与・役員報酬 → 会計・決算 → 年末調整 → 納税管理）で描画。
* **運営形態フィルタ**: 個人事業主モード時は「給与・役員報酬」および「年末調整」をリストから自動除外する。
* **動的設定埋め込み**:
  * 各モジュールのトグルスイッチ（初期値 OFF）を配置し、ON かつ展開時のみ各モジュール自身の設定ウィジェット（`buildSettingsSection`）をインライン描画する。
