# 01. UIテーマ・レスポンシブ・共通UI仕様書 (v1)

* **対象ディレクトリ**: `lib/core/theme/`, `lib/core/utils/responsive_helper.dart`, `lib/core/widgets/`, `lib/core/presentation/`, `lib/core/services/notification_service.dart`
* **関連参照仕様書**:
  * `00_architecture_and_data_rules_v1.md`（共通基盤・データ・連携仕様書 v1）
  * `02_home_and_settings_spec_v1.md`（ホーム・設定画面仕様書 v1）

---

## 1. デザインシステム（Airline Modern / Cockpit UI）

### 1.1 3軸カラー統治 (`lib/core/theme/app_colors.dart`)
* **ディープフライトネイビー (`0xFF102A43`)**: 基調ヘッダー・信頼・業務基盤カラー
* **フライトオレンジ (`0xFFF18F01`)**: 要対応タスク・未処理アラート・選択枠線・強調アクセント
* **成功グリーン (`0xFF2E7D32`)**: 完了・確定・正常ステータス・一致バッジ

### 1.2 5パターン動的テーマ (`lib/core/theme/app_theme.dart`)
`AppThemePalette.of(context, settings.themeMode)` によりOSのシステムライト/ダーク切替（`MediaQuery.platformBrightnessOf(context)`）を監視し、全画面で動的切り替えに対応する。
1. OSシステム自動追従 (`system`)
2. ディープネイビー (`navy` / 標準ダーク)
3. OLEDブラック (`oled`)
4. スレートグレー (`slate`)
5. クリーンライト (`light`)

### 1.3 タイポグラフィ・表記ルール
* **等幅フォント（Monospace）必須対象**: 金額、税額、残高、労働時間、日付、時刻、管理コード（`displayCode`）、インボイスT番号、版数バッジ、KPI数値
* **時間・日付表記ルール**:
  * 労働時間は小文字 `h` を使用（例: `8.0h`, `9.9h`）。
  * 未退勤時は `--:-- (勤務中)`、日跨ぎ退勤（翌日0時以降）は先頭に「翌」を付与（例: `翌03:00`）。
  * 日本式日付表記（`yyyy年 M月 d日`）を基調とする。
* **基本UIスタイル**:
  * Inset Grouped カード（角丸 `14pt`〜`16pt`）
  * すりガラス効果（`BackdropFilter` / `sigmaX: 10〜16, sigmaY: 10〜16`）
  * 画面遷移は `CupertinoPageRoute` を基本とする。

---

## 2. レスポンシブ・マルチフォームファクタ仕様 (`responsive_helper.dart` / `soho_responsive_widgets.dart`)

### 2.1 ブレイクポイント定義 (`SohoBreakpoint`)
* **`compact`**: `width < 600pt`（スマートフォン縦持ち・折り畳み閉・狭幅分割ウィンドウ）
* **`medium`**: `600pt <= width < 900pt`（タブレット縦・大型スマホ横・折り畳み開）
* **`expanded`**: `width >= 900pt`（タブレット横・PCデスクトップ大画面）

### 2.2 レイアウト適応パターン（パターンA / B / C）
* **パターンA：Master-Detail 2ペイン分割 (`SohoMasterDetailLayout`)**
  * **適用画面**: 経費詳細・販売詳細・給与詳細・会計詳細・納税詳細
  * **`width >= 760pt`**:
    * 左ペイン（固定幅 `360pt`〜`420pt`）：期間セレクター・検索/フィルタ・一覧リスト（選択中のカードはフライトオレンジ `1.5pt` 枠線強調）。
    * 右ペイン（残り幅・上寄せ `Alignment.topCenter`・最大幅 `720pt`〜`760pt`）：`SohoDetailPaneHeader` 3段ヘッダー ＋ 選択アイテムの詳細内訳・証憑プレビュー・編集・帳票出力アクション。
  * **`width < 760pt`**: 1カラム縦スクロールとし、行タップで `showSohoAdaptiveSheet` を起動する。
* **パターンB：勤怠2ペイン分割 (`SohoMasterDetailLayout`)**
  * **適用画面**: 勤怠詳細（`AttendanceDetailPage`）
  * **`width >= 760pt`**: 左ペイン（`360pt`〜`400pt`：月度切替・月次KPI・日別勤怠リスト）＋ 右ペイン（`SohoDetailPaneHeader` ＋ GPS稼働マップ＆タイムラインビュー）。
* **パターンC：中央コンテナ制限 (`SohoResponsiveContainer`)**
  * **適用画面**: 年末調整詳細画面・設定画面の各セクション・通帳ビュー単体表示
  * 大画面でも横間延びしないよう `maxWidth: 840pt` で中央配置する。

### 2.3 共通レスポンシブ部品の統一規格
* **右ペイン共通3段ヘッダー (`SohoDetailPaneHeader`)**:
  * 1段目：`SohoStatusBadge` ＋ 重要属性タグ（`Wrap` 折り返し）
  * 2段目：タイトル（`20pt` 太字）＋ 補足情報・控えめな管理コード（`displayCode`・タップコピー対応、UIDは非表示）
  * 3段目：左寄せ `Wrap` 配置の操作ボタン群（主操作オレンジ塗り ➔ 副操作・PDF枠線 ➔ 削除赤枠）
* **明細タイル自動変形 (`SohoAdaptiveRecordTile`)**:
  * コンテナ自身の描画幅（`maxWidth`）を基準に自動変形する。
  * **`maxWidth < 420pt`（3行表示）**: 1行目＝日付・タグ（左）／`SohoStatusBadge`（右）、2行目＝主要テキスト（最大2行）、3行目＝管理コード・補足（左）／主要金額 `17pt` 太字 Monospace（右）
  * **`maxWidth >= 420pt`（2行表示）**: 1行目＝主要テキスト（左）／主要金額 `18pt` 太字 Monospace（右）、2行目＝日付・管理コード・補足（左）／`SohoStatusBadge`（右）
* **統一ステータスバッジ (`SohoStatusBadge` / `SohoTagBadge`)**:
  * メインバッジ：**高さ `22pt` 固定、最小横幅 `68pt` 固定**。補助タグ・版数バッジ：高さ `20pt` 固定。
* **適応型モーダル (`showSohoAdaptiveSheet`)**:
  * `width < 600pt`: 下端すりガラスボトムシート（最大高さ `90%`）。
  * `width >= 600pt`: 中央すりガラスダイアログ（標準 `maxWidth: 520pt`、ワイド入力モーダル指定時 `maxWidth: 860pt` かつ `width >= 720pt` で左右2カラム化）。
* **アクセシビリティ・桁あふれ・操作保護**:
  * `MediaQuery.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.30)` 適用。
  * KPI数値や明細金額に `FittedBox(fit: BoxFit.scaleDown)` を適用。
  * 画面回転・折り畳み開閉時のフォーム入力・選択状態維持、デスクトップ環境での `Esc` キー閉じ・マウスホバー対応。

---

## 3. 共通UIコンポーネント ＆ 帳票・通知基盤

### 3.1 期間セレクター (`FiscalPeriodSelector` / `SohoSingleMonthBar`)
* **`FiscalPeriodSelector`**（販売・会計・納税共通）: 事業年度切替矢印（`AppSettings.effectiveFiscalEndMonth` 連動）＋ 12ヶ月均等フィット期間バー（単月・連続範囲・`[ 全月 (年度) ]` リセット）。
* **`SohoSingleMonthBar`**（給与・勤怠等）: 事業年度セレクター ＋ 12ヶ月均等フィット単月切替バー（狭幅 `width < 360pt` 時は「12月」→「12」へ自動短縮）。

### 3.2 共通帳票PDFプレビュー (`SohoDocumentPreviewPage`)
* 販売（見積書・適格請求書・過去版再現）、給与（給与支払明細書）、年末調整（源泉徴収票・源泉徴収簿）、会計（PL/BS・元帳）の全帳票PDFは `SohoDocumentPreviewPage` を経由してプレビュー・印刷・保存・共有を行う（※納税管理はPDF出力非搭載）。
* アセット同梱日本語フォント（`Noto Sans JP`）および共通設定の自社情報・自社印影（`companySealId` 未登録時は枠ごと非表示）を使用する。

### 3.3 OSローカル通知基盤 (`NotificationService` / `NotificationRuleConfig`)
* 完全オフライン動作のOSローカル通知。設定画面の通知ルール（ON/OFF、基準日の何営業日前から開始するか、通知時刻 初期値 `08:00`）と連動し、**未完了の対象イベントが存在する場合のみ開始日〜基準日まで毎日通知**し、完了・非該当・モジュールOFF時は即座に予約通知をキャンセルする（ノイズゼロ原則）。
* OS通知が OFF でも、アプリ起動時の画面通知（`hasPendingTask` 強調）はセーフティネットとして常時機能する。

| 通知ID         | 対象モジュール   | トリガー基準日・条件                                            | 開始初期値              | 自動停止条件                                                            |
| :------------- | :--------------- | :-------------------------------------------------------------- | :---------------------- | :---------------------------------------------------------------------- |
| **`1001`**     | 勤怠管理         | 月末最終営業日（未締め・打刻漏れ時）／ 出勤後12時間経過未退勤時 | `3` 営業日前 ／ 12h経過 | 月次締め確定・退勤完了・時刻クリア時                                    |
| **`200000`〜** | 販売・売上       | 入金予定日（`expectedPayDate`・土日祝後ろ倒し補正後）           | `3` 営業日前            | 入金完了（`received`）または取消（`cancelled`）時                       |
| **`3001`**     | 経費 / 給与      | 給与支払予定日（土日祝前倒し補正後）※未精算立替経費あり時       | `7` 営業日前            | 未精算経費0件、または給与 `reserved`/`paid` 遷移時                      |
| **`3002`**     | 経費管理         | 個別精算支払日（`settlementDate`）当日朝 `08:30`                | 当日                    | 精算完了（`settled`）遷移時                                             |
| **`4001`**     | 年末調整（本人） | 12月給与還流締切日（12月給与支払日の5営業日前）                 | `7` 営業日前            | 年調ステータスが `completed` になった時                                 |
| **`4002`**     | 年末調整（担当） | 提出実行（`pendingApproval`）イベント発生時                     | 即時（`0`日）           | 承認完了（`completed`）または差戻し（`rejected`）時                     |
| **`5001`**     | 納税管理         | 法定納付期限日（`dueDate`・土日祝後ろ倒し補正後）               | `10` 営業日前           | 納付完了（`isPaid == true`）または該当なし（`isApplicable == false`）時 |
