### SOHO LIFE 仕様書 03：経費モジュール確定仕様書 (spec_expense-v4.md)

* ※前提となる共通基盤規則（3軸カラー統治、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、OSローカル通知基盤）は `spec_core-v3.md` を参照のこと。

#### 📸 経費モジュール (features/expense/) 【Phase 2 確定仕様】

カレンダー基準（毎月1日〜末日）の日次経費登録、証憑領収書Base64管理、定額固定費マスタの自動起票、BaseRecord V3規約（論理削除・管理コード）同調、および運営形態に応じた個人立替精算を行う完全独立モジュール。

---

##### 1. カード表示項目 (ExpenseHomeCard / CockpitModuleCard 準拠)

コックピットメイン画面に配置される経費ホームカードの表示および操作仕様は以下の通りである。

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスクあり（`hasPendingTask == true`：未精算の個人立替経費が存在、またはT番号の形式不備あり）時は枠線をフライトオレンジ（`0xFFF18F01`, 1.5pt）へ変更し、起動時に最上部へ固定・自動強制展開する。
* **タイトル**: `📸 経費管理 // 今月の経費`
* **メイン数値**: 今月の経費合計額（`¥99,999` 等幅 Monospace表記）
* **アコーディオン部**:
  * 未精算・不備警告バナー（すりガラス `BackdropFilter` 適用、フライトオレンジ強調）
  * 未精算の個人立替経費バッジ（未精算 X件 / 1人法人モード時）、インボイス番号形式不備バッジ（T番号不備 X件）
  * 直近の経費明細リスト（Inset Grouped サブカード内、最大3件表示、論理削除データ除外）
  * 右下詳細リンク: `[ 経費詳細画面へ ＞ ]`（`CupertinoPageRoute` で遷移）
* **常時アクションバー（下部固定）**: `[ ＋ 経費登録 ]` クイックシート起動ボタン

---

##### 2. 経費計上・固定費自動起票・検証ロジック

###### 2.1 運営形態（1人法人 vs 個人事業主）に応じた挙動
* **1人法人モード**:
  * 個人立替（要精算）フラグ（`isReimbursable`）を有効化し、給与同時一括消込または個別単独精算による精算管理を行う。
* **個人事業主モード**:
  * 立替精算の概念（`isReimbursable` / 精算ステータス管理）を非表示・無効化し、入力即確定とする。
  * **家事按分の扱い**: アプリ側での自動按分計算ロジックは持たず、入力モーダルおよび固定費マスタ画面に **「※家事按分が必要な経費は、事業割合を計算した後の金額を入力してください」** の注記コメントを表示してユーザー判断に委ねる。

###### 2.2 定額固定費のさかのぼり自動起票 (rollInFixedCosts)
* **実行タイミング**: アプリ起動時および経費画面表示時に自動判定（`WidgetsBinding.instance.addPostFrameCallback` 経由）を実行する。
* **さかのぼり一括生成**: 前回起票済み月から当月までの間に未起票の月が存在する場合（年跨ぎ・翌年1月以降を含む）、**過去の未起票月分もすべてさかのぼって一括生成** する。
* **起票時の初期状態**:
  * 支払日（`payDay` または `isMonthEnd` 末日）が土日にあたる場合は、**自動的に翌営業日（月曜日）へ後ろ倒し補正** した日付で起票する。
  * 起票された明細は初期状態で**「未精算（isSettled: false）」**とし、1人法人モード時は固定費マスタ側の立替設定（`defaultIsReimbursable`）を引き継いで精算対象・ホームカード警告へ計上する。

###### 2.3 インボイス登録番号（T番号）の検証ロジック
* **空欄許容ルール**: インボイス登録番号（`invoiceNumber`）が **空欄（未入力）の場合は正常扱いとし、不備警告を出さない**（少額特例・公共交通機関・免税事業者等への配慮）。
* **形式バリデーション**: 何か文字列が入力されている場合のみ正規表現 `RegExp(r'^T\d{13}$')` で判定し、桁数不足や先頭 T 抜け等の不備がある場合のみ「T番号不備」として警告表示する。
* **将来拡張用メソッド予約**: 将来的な国税庁適格請求書発行事業者公表システムAPI等との照合に備え、`Future<bool> verifyInvoiceExistence(String invoiceNumber)` メソッドを定義する（現段階では形式チェック結果のみを返すスタブ実装として保留）。

###### 2.4 重複登録検知・消費税計算ルール
* **重複登録検知**: 同一日付・同一金額・同一支払先（または同一件名）の既存明細が存在する場合、保存前に確認ワーニングダイアログを表示して二重計上を防止する。
* **消費税自動計算**: 選択された税率（10% / 8%）に基づき内税額を自動算出（`amount - (amount / (1 + taxRate))` の小数点以下切り捨て）し、端数調整が必要な場合は手動での金額上書きを許容する。

---

##### 3. 明細データモデル設計 ＆ 共通基盤 V3 同調 (expense_model.dart / vault_expenses, vault_fixed_costs)

###### 3.1 経費明細モデル (`ExpenseRecord`)

```dart
class ExpenseRecord {
  final String id;                  // 自動採番シリアル（例: EXP-20261201-01）
  final String displayCode;         // 共通基盤V3表記コード（例: EXP-20261201-01）
  final DateTime date;              // 発生日
  final String title;               // 件名・摘要
  final double amount;              // 金額（税込・Monospace表示）
  final String category;            // 勘定科目（旅費交通費, 通信費, 消耗品費, 会議費等）
  final String vendor;              // 支払先
  final String invoiceNumber;       // インボイス登録番号（空欄許容 / T+13桁）
  final double taxRate;             // 消費税率（0.10 または 0.08）
  final double taxAmount;           // 消費税額（自動算出・手動修正可）
  final bool isReimbursable;        // 個人立替（要精算）フラグ（1人法人モード時有効）
  final bool isSettled;             // 精算・消込済みフラグ
  final String settlementMethod;    // 精算方式 ('payroll': 給与同時 / 'individual': 個別 / 'direct': 直払)
  final DateTime? settlementDate;   // 精算日
  final String? linkedSalaryId;     // 給与振込連携ID / 精算リファレンスID
  final String? fixedCostMasterId;  // 固定費マスタ参照ID（自動起票元識別用）
  final String? memo;               // メモ
  final String? receiptBase64;      // 証憑領収書画像Base64データ（小サイズ圧縮済）

  // BaseRecord V3 共通メタデータ
  final String tenantId;            // テナントID ('default-tenant')
  final String userId;              // ユーザーID ('owner')
  final DateTime createdAt;         // レコード作成日時
  final DateTime updatedAt;         // 最終更新日時
  final int version;                // リビジョン番号 (1, 2, 3...)
  final bool isDeleted;             // 論理削除フラグ (true時UIおよび集計から除外)

  /// 空欄は正常（true）、入力がある場合のみ T+13桁形式を検証
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }
}
```

###### 3.2 定額固定費マスタモデル (`FixedCostRecord`)

```dart
class FixedCostRecord {
  final String id;                  // 固定費マスタID（例: FIX-01）
  final String displayCode;         // 共通基盤V3表記コード（例: FIX-01）
  final String title;               // 件名・摘要
  final double amount;              // 金額（税込）
  final String category;            // 勘定科目
  final String vendor;              // 支払先
  final String invoiceNumber;       // インボイス登録番号（空欄許容 / T+13桁）
  final double taxRate;             // 消費税率（0.10 または 0.08）
  final double taxAmount;           // 消費税額
  final int payDay;                 // 毎月の支払・引き落とし日（1〜31）
  final bool isMonthEnd;            // 当月末日フラグ（true時はpayDayに関わらず末日扱い）
  final bool defaultIsReimbursable; // 自動起票時の個人立替初期値（1人法人モード用）
  final String? memo;               // メモ

  // BaseRecord V3 共通メタデータ
  final String tenantId;
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;
}
```

---

##### 4. UIコンポーネント構成 (features/expense/presentation/)

###### 4.1 経費詳細画面 (`ExpenseDetailPage`)
* **ナビゲーションバー**: すりガラスブラー（`BackdropFilter`）、右上に `[ ＋ 経費登録 ]` ボタン配置。
* **月度切替・月次サマリー (KPI)**: カレンダー月（前月 / 次月）スライド切替、Inset Groupedカード内に今月経費合計・未精算立替合計・消費税内訳（10%/8%別）を等幅（Monospace）表示。
* **日別経費明細リスト**: Inset Groupedカード内に発生日順で一覧表示。各行に勘定科目バッジ、支払先・件名、税込金額、証憑添付アイコン、未精算/T番号不備バッジを表示。論理削除データは完全除外。
* **一括精算消込**: `batchSettleReimbursableExpenses(settlementMethod: 'individual')` により未精算立替を一括消込。

###### 4.2 入力・編集モーダル (`ExpenseQuickSheet` - iOS風すりガラスモーダル)
* **モーダル構造**: 角丸16pt、すりガラスブラー（`BackdropFilter`）、内部をInset Groupedカードに分割配置。
* **発生日ピッカー**: タップで `CupertinoDatePicker`（日本式 yyyy年 M月 d日 ドラムロール）起動。
* **支払先 ＆ 件名 ＆ 勘定科目**: テキスト入力および勘定科目ピッカー。個人事業主モード時は家事按分に関する注記コメントをカード下部に表示。
* **金額・税率・消費税額**: 税込金額入力（Monospace）、10% / 8% の `SegmentedButton` 切替、自動計算された消費税額フィールド（手動微調整可）。
* **インボイス登録番号**: T番号入力欄（空欄時は警告なし、入力不備時のみフライトオレンジ警告表示）。
* **個人立替トグル（1人法人モード時のみ）**: `CupertinoSwitch` による個人立替（要精算）ON/OFF。
* **証憑領収書登録**: カメラ撮影 / ギャラリー選択 ➔ 自動リサイズ圧縮して Base64 保存（登録済画像のサムネイルプレビュー・削除対応）。
* **連続入力アクション**: `[ 保存して閉じる ]` および、直前の発生日・支払先・勘定科目を保持したまま次の明細を入力できる `[ 保存して次を入力 ]` ボタンを実装。

###### 4.3 設定画面セクション (`ExpenseSettingsSection` - `vault_expenses`, `vault_fixed_costs`)
* **自動採番キープレフィックス**: テキスト入力（`autoPrefix`: 初期値 `EXP-`）。
* **定額固定費マスタ管理**: 地代家賃・通信費・サブスク等の登録リスト（追加・編集・削除、支払日・末日設定、立替初期値設定）。個人事業主モード時は家事按分注記を表示。
* **精算モード優先設定（1人法人モード時）**: 「給与同時一括消込」vs「個別の単独精算」の `SegmentedButton` 選択。
* **勘定科目マスタ管理**: 経費入力時に選択する勘定科目リストの追加・削除管理。

---

##### 5. 4パターン ＋ OSシステム連動 テーマガバナンス

アプリ全体のカラーテーマ統一規則に従い、経費モジュールのすべてのUIコンポーネントは **`AppThemePalette.fromMode(themeMode)`** から動的カラーパレットを取得して描画を行う。

---

##### 6. 機能間連携 ＆ OSローカル通知仕様

###### 6.1 機能間連携
* ➔ **給与モジュール**: 未精算の個人立替経費（`isReimbursable && !isSettled`）を給与確定時に一括参照し、`linkedSalaryId` および `settlementDate` を刻印して自動消込を行う。
* ➔ **会計モジュール**: 年間元帳（通帳ビュー）へ出金レコードをリアルタイム反映。未精算の役員立替分は貸借対照表（BS）の「役員借入金」へ自動マッピングする。

###### 6.2 OSローカル通知仕様 (`ExpenseNotificationHandler`)
* **未精算立替経費促進リマインド (Notification ID: 3001 - 給与モジュール連動)**:
  * **発火タイミング**: 次回給与支払日の「5日前の朝 8:00」（1人法人モードかつ給与モジュール有効時）。
  * **予約・判定挙動**: 給与確定・次回支給日設定時に5日前朝8:00へ自動予約。発火判定時に未精算の個人立替経費が存在する場合のみ通知を表示し、全額精算完了時に予約を即時キャンセルする。
