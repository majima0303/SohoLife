##### SOHO LIFE 仕様書 03：経費モジュール OCR・電帳法自動判定 確定仕様書 (spec_expense-v8.md 抜粋統合版)
* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ AppThemePalette、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ、共通ヘルパー BusinessDayHelper / TaxRoundingHelper / RecordHelper、ユーザー識別表示統制）は `spec_core-v5.md` および `spec_responsive-v1.md` を参照のこと。

---

###### 1. プラットフォーム統一 OCR アーキテクチャ（Gemini API 採用）
開発機（Windows）と本番実機（iOS / Android / macOS）での動作確認および抽出精度を完全に一致させるため、全プラットフォーム共通のクラウドOCRエンジンを採用する。

* **OCRエンジン統一 (`GeminiReceiptOcrEngine`)**:
  * 抽象インターフェース `ReceiptOcrEngine` の標準実装として **Gemini API (`gemini-2.5-flash`)** を全OS共通で採用する（OSごとの条件分岐や正規表現パーサーの二重管理を排除）。
* **構造化出力 (Structured Outputs)**:
  * リクエスト時に `responseMimeType: "application/json"` と `responseSchema` を指定し、アプリの `ExpenseRecord` へ直接マッピング可能な型安全なJSONレスポンスを取得する。
* **マルチモーダル直接解析（画像 ＆ PDF対応）**:
  * JPEG / PNG / WEBP / HEIC 等の画像ファイルに加え、**PDFファイル**も画像変換なしで `inlineData` として直接Gemini APIへ送信・解析する。
* **APIキー管理（第3階層 `LocalDeviceSettings` 独立保持）**:
  * 設定画面（`ExpenseSettingsSection`）に「Gemini APIキー」入力欄（マスク表示・接続テストボタン付き）を配置し、端末ローカルストレージ（`SharedPreferences` / `flutter_secure_storage`）に保存する。
  * セキュリティ保護のため、統合JSONバックアップ（`DataManagementSection`）のエクスポートデータにはAPIキーを含めない。

---

###### 2. プラットフォーム別の取り込み導線 ＆ 電帳法保存区分（`ExpenseStorageType`）自動判定

###### 2.1 一括取り込み導線の統一（アップロード標準 ＋ スマホ撮影拡張）
すべてのOSで複数枚一括アップロード（ファイル選択・ドラッグ＆ドロップ）を標準とし、カメラ搭載モバイル端末では連続撮影も利用できるハイブリッド一括取り込みモーダル（`ReceiptBatchImportSheet`）を提供する。

| 対象OS              | ホームカード アクション表示 | 一括取り込みモーダル内の入力手段                                                               | 共通の動作仕様                                                          |
| :------------------ | :-------------------------- | :--------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------- |
| **iOS / Android**   | **[ 📷 連続撮影・取込 ]**    | ・カメラ連続シャッター撮影<br>・写真ライブラリから複数枚選択<br>・ファイル（PDF/画像）複数選択 | カメラ撮影とライブラリ選択を1つの送信キューに混在させて一括仮登録可能。 |
| **Windows / macOS** | **[ 🖼️ 証憑アップロード ]**  | ・ファイルダイアログから複数枚選択<br>・画面への**ドラッグ＆ドロップ**複数投入                 | 撮影した写真データやダウンロードしたPDF領収書を一括投入可能。           |

###### 2.2 電帳法保存区分（`ExpenseStorageType`）の自動判定ルール
ファイルの取り込みルートおよび拡張子・MIMEタイプから、電子帳簿保存法の保存区分を自動セットする（登録・編集モーダル `ExpenseQuickSheet` 上でのセグメント手動切替も許容）。

| 取り込みルート / ファイル種別                                                       | 自動判定される区分 (`storageType`) | 判断基準・対象例                                   |
| :---------------------------------------------------------------------------------- | :--------------------------------- | :------------------------------------------------- |
| **カメラ撮影** ／ **画像ファイル**<br>（`.jpg`, `.jpeg`, `.png`, `.webp`, `.heic`） | **`scanner`**（スキャナ保存/撮影） | 紙の領収書をカメラやスキャナで撮影・画像化した証憑 |
| **電子ファイル**<br>（`.pdf` 等）                                                   | **`electronic`**（電子取引データ） | Web領収書・メール添付PDF・クラウド明細データ       |

---

###### 3. 一括仮登録 ➔ バックグラウンドOCR解析 ➔ 本登録合流フロー

###### 3.1 一括送信時の即時仮登録（UI非ブロック原則）
`ReceiptBatchImportSheet` でサムネイル確認・個別除外後、**[ ○件を一括登録（仮登録） ]** を押下すると通信完了を待たずにローカル保存を完結させる。

1. **バイナリ分離保存 (`ReceiptStorageRepository`)**:
   * 証憑画像・PDFの実体は分離ストレージ（`receipt_blobs_tenant_{tenantId}`）へ保存し、`ExpenseRecord` 本体のJSONには参照ID（`receiptIds`）のみを保持する。
2. **仮登録レコード（`status: ApprovalStatus.draft`）の初期値**:
   * `id`: `RecordHelper.generateRecordId('exp')`
   * `displayCode`: `RecordHelper.generateDailyDisplayCode('EXP', today)` を即時採番
   * `status`: `ApprovalStatus.draft`（仮登録）
   * `ocrStatus`: オンラインかつAPIキー設定済時は `OcrStatus.analyzing`（解析中）、オフラインまたはAPIキー未設定時は `OcrStatus.unprocessed`（未読取・待機中）
   * `category`: 仮初期値として `'雑費'`（Gemini解析成功時に推測勘定科目で自動上書き）
   * `isReimbursable`: 1人法人モード時は `true`（立替ON）、個人事業主モード時は `false`（立替OFF）
3. **集計・仕訳・監査からの完全除外ガード**:
   * `status == ApprovalStatus.draft` の明細は、「今月の経費合計」「会計仕訳」「個別精算・給与紐づけ候補」「重複検知事後チェック」「電帳法監査ログ（`auditLogs`）」のすべてから完全に除外する。

###### 3.2 Gemini 構造化出力（JSON Schema）抽出項目 ＆ バリデーション
バックグラウンドキュー（`ReceiptOcrQueueNotifier`）はレート制限（429）を回避するため直列実行（リトライ制御付き）でGemini APIへリクエストを送信し、以下のJSONスキーマで項目を抽出する。

```json
{
  "date": "2026-12-08",
  "vendor": "株式会社サンプルストア",
  "title": "事務用品・コピー用紙購入",
  "amount": 3300,
  "taxRate": 0.10,
  "taxAmount": 300,
  "invoiceNumber": "T1234567890123",
  "suggestedCategory": "消耗品費",
  "isReceiptValid": true,
  "errorReason": null
}
```
* **抽出項目の自動反映ルール**:
  * **取引年月日 (`date`)**: 抽出された日付をセット。ただし会計モジュールの確定済み過年度（`BusinessDayHelper.isClosedFiscalYear`）に該当する場合は、編集・削除ロックによるデッドロックを防ぐため **`date` はアップロード当日のまま保持** し、`ocrStatus = OcrStatus.error` および `ocrErrorMessage` に過年度検知警告をセットする。
  * **勘定科目 (`category`)**: テナントの有効勘定科目マスタ（`isActive == true`）に一致する推測科目（`suggestedCategory`）が返却された場合は自動セットし、該当しない場合は `'雑費'` を維持する。
  * **消費税額 (`taxAmount`)**: 抽出された税込金額と税率をもとに `TaxRoundingHelper.calcConsumptionTax(amount: amount, rate: taxRate, isTaxIncluded: true)` で再検証・端数統一する。
  * **インボイス登録番号 (`invoiceNumber`)**: `RegExp(r'^T\d{13}$')` で形式検証を行い、不一致の場合は `OcrStatus.error` として警告表示する。

---

###### 4. OCRステータス管理（未読取・読み取りエラー） ＆ OCRリトライ機能

###### 4.1 5段階 OCRステータス (`OcrStatus`) と画面バッジ表示
オフライン撮影時の未読取状態と、APIエラー・不鮮明等による読み取り失敗状態を明確に区別し、いずれもリトライ可能とする。

| ステータス (`OcrStatus`) | 画面表示バッジ                                            | 発生条件                                                                           | リトライ対象 |
| :----------------------- | :-------------------------------------------------------- | :--------------------------------------------------------------------------------- | :----------: |
| **`none`**               | （バッジなし）                                            | 手動入力で作成した明細                                                             |      －      |
| **`analyzing`**          | スレートグレー / スピナー<br>`OCR解析中...`               | バックグラウンドキューでGemini APIへ送信・解析中                                   |      －      |
| **`unprocessed`**        | **フライトオレンジ (`0xFFF18F01`)**<br>`未読取（待機中）` | オフライン環境での撮影・取込、またはAPIキー未設定で未解析の状態                    |    **○**     |
| **`error`**              | **警告レッド (`Colors.redAccent`)**<br>`読み取りエラー`   | 通信エラー・タイムアウト、金額0円・認識不能、T番号形式不備、確定済み過年度日付検知 |    **○**     |
| **`completed`**          | **フライトオレンジ (`0xFFF18F01`)**<br>`仮登録・要確認`   | 主要項目（日付・1円以上の金額・支払先）の抽出完了・形式エラーなし                  | 任意再読取可 |

###### 4.2 オフライン復帰自動再開 ＆ 「OCRリトライ」ボタンによる再読取処理
1. **バックグラウンドキューの自動再開 (`ReceiptOcrQueueNotifier`)**:
   * アプリ起動時、フォアグラウンド復帰時（`AppLifecycleState.resumed`）、ネットワークのオンライン復帰検知時、および経費詳細画面（`ExpenseDetailPage`）表示時に、`status == ApprovalStatus.draft` かつ `ocrStatus == OcrStatus.analyzing`（中断分）または `OcrStatus.unprocessed`（オンライン復帰＋APIキー設定済時）のレコードを検知して自動解析を再開する。
2. **一括 OCRリトライボタン (`ExpenseDetailPage` 上部バナー)**:
   * 一覧内に `ocrStatus == OcrStatus.unprocessed` または `OcrStatus.error` の仮登録明細が1件以上存在する場合、明細リスト上部にフライトオレンジの通知バナーを表示する。
   * バナー内の **[ 🔄 未読取・エラー（○件）をOCRリトライ ]** ボタン押下により、対象全件の `ocrStatus` を `analyzing` へ戻して直列解析キューへ一括再投入する。
3. **個別 OCRリトライボタン (`ExpenseQuickSheet` プレビュー部)**:
   * 編集・確認モーダルの証憑プレビュー領域のヘッダー（およびエラーバナー横）に **[ 🔄 OCR再読取 ]** ボタンを常時配置する。
   * 押下すると該当レコード1件のみを即座に `analyzing` へ更新して Gemini API で再解析し、抽出結果でフォーム入力欄を最新化する。
   * ※APIキー未設定のままリトライボタンを押下した場合は、設定画面への誘導ダイアログを表示する。

---

###### 5. プレビュー照合UI ＆ 本登録への合流（`ExpenseQuickSheet`）
* **マルチフォームファクタ照合UI (`spec_responsive-v1.md` 準拠)**:
  * **モバイル縦画面 (`width < 760pt`)**: 上部（日付タイムラインバー直下・高さ `180pt`）にピンチズーム・スクロール対応の証憑プレビュー領域を固定表示し、下部入力フォームのみを縦スクロールさせる（タップで全画面拡大ビューア表示）。
  * **タブレット・PC横画面 (`width >= 760pt`)**: 左ペインにレシート・PDF全体プレビュー、右ペインに入力フォームを並べる**左右2ペイン表示**へ自動切替する。
* **本登録（`ApprovalStatus.approved`）への統一合流**:
  * ユーザーが内容を確認・手修正し、**[ 保存（登録完了） ]** を押下した瞬間に `status = ApprovalStatus.approved` へ遷移する。
  * この確定瞬間を起点として電帳法監査ログ（`AuditActionType.create`）の記録を開始し、手動入力明細とまったく同じ精算フロー（1人法人立替時は `unsettled`、会社払い・個人事業主時は即確定・会計自動仕訳）へ合流する。

---

###### 6. データモデル定義（OCR・電帳法関連フィールド抜粋 / `expense_model.dart`）
```dart
/// 電帳法 保存区分
enum ExpenseStorageType {
  scanner('scanner', 'スキャナ保存/撮影'),
  electronic('electronic', '電子取引データ');

  const ExpenseStorageType(this.code, this.label);
  final String code;
  final String label;
}

/// 📸 OCR解析ステータス（仮登録 draft 明細用）
enum OcrStatus {
  none('none', '手入力'),
  unprocessed('unprocessed', '未読取（待機中）'),
  analyzing('analyzing', 'OCR解析中'),
  completed('completed', '仮登録・要確認'),
  error('error', '読み取りエラー');

  const OcrStatus(this.code, this.label);
  final String code;
  final String label;
}
/// 📸 ExpenseRecord 内の OCR・電帳法関連フィールド抜粋
class ExpenseRecord implements BaseRecord {
  // ...（BaseRecord V3 共通メタデータおよび金額・税率・精算フィールド）...
  final ExpenseStorageType storageType; // 電帳法 保存区分 ('scanner' / 'electronic')
  final OcrStatus ocrStatus;            // OCR解析ステータス ('none' / 'unprocessed' / 'analyzing' / 'completed' / 'error')
  final String? ocrErrorMessage;        // 未読取・読み取りエラー・過年度検知の詳細メッセージ
  final List<String> receiptIds;        // 証憑分離ストレージ参照IDリスト (ReceiptStorageRepository)
}
```

---

###### 7. StateNotifier API 契約（`ReceiptOcrQueueNotifier` / `expense_provider.dart`）

| メソッド名 ＆ パラメータ                                  | 役割 ＆ 挙動仕様                                                                                                                                                                                           |
| :-------------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **`enqueueBatchImport(List<ImportedReceiptFile> files)`** | 取り込みファイル群を `ReceiptStorageRepository` へ分離保存し、拡張子から `storageType`（画像=`scanner` / PDF=`electronic`）を自動判定して `ApprovalStatus.draft` で一括仮登録後、直列OCRキューへ投入する。 |
| **`resumePendingQueue()`**                                | アプリ起動時・フォアグラウンド復帰時・オンライン復帰時に未完了（`analyzing` / `unprocessed`）の仮登録レコードを検知し、Gemini 2.5 Flash 解析を自動再開する。                                               |
| **`retryOcr({List<String>? targetRecordIds})`**           | 一括リトライ（未指定時は `unprocessed` / `error` の全件）または個別リトライ（ID指定）を実行。対象レコードを `analyzing` へリセットし、エラーメッセージをクリアした上で再解析キューへ投入する。             |

---

###### 8. 既存仕様書（`spec_expense-v7.md`）からの主な変更・確定ポイントまとめ
* **OCRエンジンの全OS統一**: ML Kit とローカルフォールバックの併用から、Windows / iOS / Android 共通の **Gemini API (`gemini-2.5-flash` 構造化出力)** へ統一（開発機と実機の挙動完全一致）。
* **一括アップロードの標準化**: Windows でのファイル選択・ドラッグ＆ドロップと、iOS / Android でのカメラ連続撮影・アルバム選択を共通モーダル（`ReceiptBatchImportSheet`）に統合。
* **電帳法保存区分の自動判定**: ファイル種別・取込経路から `scanner`（画像・カメラ）と `electronic`（PDF等）を自動判定。
* **未読取ステータス（`unprocessed`）とOCRリトライ導線**: オフライン撮影時や読み取りエラー時に `unprocessed` / `error` で保持し、一覧上部バナー（一括）とプレビューヘッダー（個別）の **「OCRリトライ」ボタン** からいつでも再読取を起動可能に拡張。
