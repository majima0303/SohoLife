# 01. UIテーマ・レスポンシブ・共通UI仕様書 (v1)

## 1. デザインシステム（Airline Modern / Cockpit UI）

### 1.1 3軸カラー統治 (`lib/core/theme/app_colors.dart`)
* **ディープフライトネイビー (`0xFF102A43`)**: 基調ヘッダー・信頼・業務基盤カラー
* **フライトオレンジ (`0xFFF18F01`)**: 要対応タスク・未処理アラート・選択枠線・強調アクセント
* **成功グリーン (`0xFF2E7D32`)**: 完了・確定・正常ステータス・一致バッジ

### 1.2 5パターン動的テーマ (`lib/core/theme/app_theme.dart`)
`AppThemePalette.fromMode(settings.themeMode)` により全画面で動的切り替えに対応する。
1. ディープネイビー（標準ダーク）
2. OLEDブラック
3. スレートグレー
4. クリーンライト
5. OSシステム自動追従

### 1.3 タイポグラフィ・表記ルール
* **等幅フォント（Monospace）必須対象**:
  * 金額、税額、残高、労働時間、日付、時刻、管理コード（`displayCode`）、インボイスT番号、KPI数値
* **時間・日付表記ルール**:
  * 労働時間は小文字 `h` を使用（例: `8.0h`, `9.9h`）。
  * 未退勤時の表示は `--:-- (勤務中)` とする。
  * 日跨ぎ退勤（出勤日の翌日0時以降に退勤）は先頭に「翌」を付与（例: `翌03:00`）。
  * 日本式日付表記（`yyyy年 M月 d日`）を基調とする。
* **基本UIスタイル**:
  * Inset Grouped カード（角丸 `14pt`）
  * すりガラス効果（`BackdropFilter` / `sigmaX: 10〜16, sigmaY: 10〜16`）
  * 画面遷移は `CupertinoPageRoute` を基本とする。

---

## 2. レスポンシブ・マルチフォームファクタ仕様 (`lib/core/utils/responsive_helper.dart` / `lib/core/widgets/soho_responsive_widgets.dart`)

### 2.1 ブレイクポイント定義
* **`compact`**: `width < 600pt`（スマートフォン縦持ち・折り畳み閉・狭幅分割ウィンドウ）
* **`medium`**: `600pt <= width < 900pt`（タブレット縦・大型スマホ横・折り畳み開）
* **`expanded`**: `width >= 900pt`（タブレット横・PCデスクトップ大画面）

### 2.2 レイアウト適応パターン（パターンA / B / C）
* **パターンA：Master-Detail 2ペイン分割 (`SohoMasterDetailLayout`)**
  * **適用画面**: 勤怠詳細・販売詳細・会計詳細・納税詳細
  * **`width >= 760pt`**:
    * 左ペイン（固定幅 `360pt`〜`420pt`）：期間セレクター・検索/フィルタ・一覧リスト（選択中のカードはフライトオレンジ `1.5pt` 枠線強調）。
    * 右ペイン（残り幅・上寄せ `Alignment.topCenter`・最大幅 `720pt`〜`760pt`）：`SohoDetailPaneHeader` 3段ヘッダー ＋ 選択アイテムの詳細・インライン編集・GPSマップ等。
  * **`width < 760pt`**: 1カラム縦スクロールとし、行タップで `showSohoAdaptiveSheet` を起動する。
* **パターンB：給与マスター・ディテール ＆ ワイド2カラム編集**
  * 給与詳細画面は左ペイン `420pt` 固定・右ペイン最大 `760pt`。
  * 給与編集シート（`PayrollEditSheet`）や年末調整編集シート（`YearEndTaxEditSheet`）は `width >= 720pt` 時に `maxWidth: 860pt` の左右2カラムモーダルへ自動変形する。
* **パターンC：中央コンテナ制限 (`SohoResponsiveContainer`)**
  * **適用画面**: 年末調整詳細画面・設定画面の各セクション・通帳ビュー単体表示
  * 大画面でも間延びしないよう `maxWidth: 840pt` で中央配置する。

### 2.3 共通レスポンシブ部品の統一規格
* **右ペイン共通3段ヘッダー (`SohoDetailPaneHeader`)**:
  * 1段目：統一ステータスバッジ（`SohoStatusBadge`）＋補助タグ
  * 2段目：タイトル ＋ 控えめな管理IDコピーボタン（UIDではなく `displayCode`）
  * 3段目：左寄せ `Wrap` 配置の操作アクションボタン群
* **明細タイル自動変形 (`SohoAdaptiveRecordTile`)**:
  * 描画領域幅（`maxWidth`）を基準に自動変形する（画面全体幅ではなくコンテナ幅で判定）。
  * **`maxWidth < 420pt`（3行表示）**:
    * 1行目：日付・補助タグ（左） ／ `SohoStatusBadge`（右）
    * 2行目：タイトル・取引先・科目など主要テキスト（最大2行）
    * 3行目：管理コード・補足情報（左） ／ 主要金額 `17pt` 太字 Monospace（右）
  * **`maxWidth >= 420pt`（2行表示）**:
    * 1行目：タイトル・主要テキスト（左） ／ 主要金額 `18pt` 太字 Monospace（右）
    * 2行目：日付・管理コード・補足情報（左） ／ `SohoStatusBadge`（右）
  * 最下部に任意スロット（`bottomWidget`）を配置可能。
* **統一ステータスバッジ (`SohoStatusBadge`)**:
  * 全画面共通寸法：**高さ `22pt`、最小横幅 `68pt`** に統一。
* **適応型モーダル (`showSohoAdaptiveSheet`)**:
  * `width < 600pt`: 画面下端から出現するすりガラスボトムシート（最大高さ `90%`）。
  * `width >= 600pt`: 画面中央に浮かぶすりガラスダイアログ（通常 `maxWidth: 520pt`、ワイド指定時 `maxWidth: 860pt`）。
* **アクセシビリティ・桁あふれ・操作保護**:
  * `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` によりOS文字サイズ変更に追従しつつレイアウト破綻を防ぐ。
  * KPI数値や明細金額には `FittedBox(fit: BoxFit.scaleDown)` を適用し、桁あふれを防止する。
  * 画面回転・折り畳み開閉時も入力フォームや選択状態を維持する。
  * デスクトップ・キーボード環境では `Esc` キーでモーダルを安全に閉じ、ホバーフィードバックを適用する。

---

## 3. 共通UIコンポーネント ＆ 帳票・通知基盤

### 3.1 期間セレクター (`lib/core/widgets/fiscal_period_selector.dart` / `soho_common_widgets.dart`)
* **`FiscalPeriodSelector`**（販売・会計・納税共通）:
  * 事業年度切替矢印（`AppSettings.effectiveFiscalEndMonth` 連動：個人事業主は1〜12月暦年、法人は決算月連動）＋ 12ヶ月均等フィット期間バー ＋ `[ 全月 (年度) ]` リセット。
  * 初期は全12ヶ月選択。1タップ目で単月選択、2タップ目で連続範囲選択、同月再タップまたはリセットボタンで全12ヶ月へ戻る。
* **`SohoSingleMonthBar`**（給与・勤怠等）:
  * 事業年度セレクター ＋ 12ヶ月均等フィット単月切替バー。狭幅（`width < 360pt`）時は「12月」→「12」のように月数字のみへ自動短縮して水平はみ出しを防ぐ。

### 3.2 共通帳票PDFプレビュー (`lib/core/presentation/soho_document_preview_page.dart`)
* 販売（見積書・適格請求書・過去版再現）、給与（給与支払明細書）、年末調整（源泉徴収票・源泉徴収簿）、会計（PL/BS・元帳）の全帳票PDFは `SohoDocumentPreviewPage` を経由してプレビュー・印刷・PDF保存・共有を行う。
* 帳票生成時はアセット同梱日本語フォント（Noto Sans JP）を使用し、自社情報（事業者名・郵便番号・所在地・電話番号・インボイス登録番号・振込口座・自社印影）を `AppSettings` および `ReceiptStorageRepository` から取得する（印影未登録時は印影枠自体を非表示とする）。

### 3.3 OSローカル通知基盤 (`lib/core/services/notification_service.dart`)
* 完全オフライン動作のOSローカル通知スケジューラーを使用。
* 設定画面の通知ルール（`NotificationRuleConfig`：通知ON/OFF、営業日前数、通知時刻）と連動し、対象モジュールが無効（OFF）または対象タスクが完了・非該当となった場合はスケジュール済み通知を即座にキャンセルする。

| 通知ID | 対象モジュール | トリガー条件・初期ルール |
| :--- | :--- | :--- |
| `1001` | 勤怠管理 | 出勤打刻後12時間経過して未退勤の場合、または月次勤怠未確定時 |
| `200000`〜 | 販売・売上 | 入金予定日（土日祝後ろ倒し補正後）の当日朝 `08:00`（デフォルト） |
| `3001` / `3002` | 経費 / 給与 | 未精算立替経費がある場合、給与支払日の `7` 営業日前（または個別精算支払日当日） |
| `5001` | 納税管理 | 納付期限（土日祝後ろ倒し補正後）の `10` 営業日前から当日まで毎日 `08:00`（`isPaid == true` または `isApplicable == false` でキャンセル） |