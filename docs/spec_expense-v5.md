# SOHO LIFE 仕様書 03：経費モジュール確定仕様書 (spec_expense-v5.md)

* ※前提となる共通基盤規則（3軸カラー統治、5パターン動的テーマ `AppThemePalette`、iOS風UI・Inset Grouped・すりガラス規則、9領域Vault仕様、BaseRecord V3メタデータ規約、論理削除、OSローカル通知基盤、先祖返り防止バックアップ）は `spec_core-v4.md` を参照のこと。

#### 📸 経費モジュール (features/expense/) 【Phase 2 確定仕様】

カレンダー基準（毎月1日〜末日）の日次経費登録、定額固定費マスタの自動起票、4段階精算ステータス管理、電子帳簿保存法（電帳法）完全準拠の監査履歴・証憑ストレージ分離、および会計モジュール連動型自動仕訳制御を備えた完全独立モジュール。

---

##### 1. 共通基盤・アーキテクチャ準拠 ＆ マルチユーザー書き込み原則

###### 1.1 共通基盤規則への同調
* **3軸カラー統治**: ディープフライトネイビー (`0xFF102A43`)、フライトオレンジ (`0xFFF18F01`)、成功グリーン (`0xFF2E7D32`) を基本配色とし、未処理タスクや要確認エラーをフライトオレンジで強調する。
* **5パターン動的テーマガバナンス**: `AppThemePalette.fromMode(settings.themeMode)` を通じ、ディープネイビー、OLEDブラック、スレートグレー、クリーンライト、OSシステム自動追従の全テーマで即座に表示反転・視認性を保護する。
* **等幅フォント (Monospace) 徹底**: 税込金額、消費税額、インボイスT番号、管理コード (`displayCode`)、発生日付、精算バッチID (`settlementId`) などの数値・識別記号はすべて等幅フォントで表記する。
* **BaseRecord V3 メタデータ規約**: すべての経費明細および固定費マスタは、内部主キー (`id`)、画面表示用コード (`displayCode` / 例: `EXP-20261201-01`), 組織識別子 (`tenantId`), 対象ユーザー (`userId`), 承認状態 (`status`), 作成・更新日時 (`createdAt`, `updatedAt`), バージョン (`version`), 論理削除フラグ (`isDeleted`) を保持する。

###### 1.2 マルチユーザー書き込みスコープ原則 ＆ 権限管理 (RBAC)
* **自己所有レコード限定の自動書き込み**: 定額固定費のさかのぼり自動起票 (`rollInFixedCosts`) および支払日到来時の自動消込確定 (`autoSettleOnArrival`) 処理は、**現在ログイン中のユーザー自身のレコード (`userId == currentUser.id`) のみが直接の自動書き込み対象**となる。他ユーザーのデータを裏側で自動変更しない。
* **テナント統合参照**: 会計モジュールや管理者（`admin` / `accountant`）画面からは、同一 `tenantId` 内の全ユーザーの経費・仕訳データを安全に横断集計・閲覧できる構造とする。
* **RBAC インターフェース適用**: 画面上のボタン制御・マスタ編集権限は `PermissionProvider`（`admin` / `accountant` / `member`）を経由する。

---

##### 2. カード表示項目 (ExpenseHomeCard / CockpitModuleCard 準拠)

コックピットメイン画面に配置される経費ホームカードの表示および操作仕様は以下の通りである。

* **外観・テーマ規則**: 角丸14ptカード（Inset Groupedスタイル）。未完了タスクあり（`hasPendingTask == true`: 未精算の個人立替経費が存在、またはT番号の形式不備あり）時は枠線をフライトオレンジ (`0xFFF18F01`, 1.5pt) へ変更し、アプリ起動時に最上部へ固定・自動強制展開する。
* **タイトル**: `📸 経費管理 // 今月の経費`
* **メイン数値**: 今月の確定経費合計額（例: `¥99,999` 等幅 Monospace）
* **アコーディオン部**:
  * 未精算・T番号不備警告バナー（すりガラス `BackdropFilter` 適用、フライトオレンジ強調）
  * バッジサマリー行: 未精算立替件数バッジ（1人法人モード時）、T番号形式不備件数バッジ
  * 直近の経費登録明細リスト（今月分・最大3件・Inset Groupedサブカード内）
  * 右下詳細リンク: `[ 経費詳細画面へ ＞ ]` (`CupertinoPageRoute` で遷移)
* **常時アクションバー（下部固定）**: `[ ＋ 経費登録 ]` クイックシート起動ボタン

---

##### 3. 業務要件・マスタ管理・自動起票ロジック

###### 3.1 通貨・金額入力の前提条件
* **日本円 (JPY) 確定金額運用**: 外貨での直接入力・動的レート変換は経費モジュール内では行わず、**日本円（JPY）換算後の確定税込金額**を入力・保持する運用に統一する。

###### 3.2 勘定科目マスタ管理 (テナント共通マスタ × ユーザー別表示フィルタ)
* **テナント共通マスタ (`tenantId` 単位)**: 会社全体で共有される勘定科目マスタ（旅費交通費、通信費、地代家賃、会議費、消耗品費、新聞図書費、支払手数料、雑費等）として管理する。
* **デフォルト科目の保護**: システム初期設定のデフォルト科目は物理削除不可とし、テナント単位での有効/無効 (`isActive`) 切替のみを許容する。
* **ユーザー追加科目の削除制限 (参照整合性ガード)**:
  * **未使用科目（利用実績 0件）**: 物理削除が可能。
  * **使用済み科目（利用明細 1件以上あり）**: 過去の集計データ整合性を保持するため物理削除をロックし、テナント無効化 (`isActive: false`) または論理削除 (`isDeleted: true`) のみを適用する。
* **ユーザー別表示フィルタ (`UserSettings.hiddenCategoryIds`)**: 各ユーザーは自身の個人設定として、入力モーダル (`ExpenseQuickSheet`) のドロップダウンに表示する勘定科目の非表示リスト (`hiddenCategoryIds`) を個別に設定できる。

###### 3.3 定額固定費マスタ管理 (`FixedCostRecord` / `vault_fixed_costs`)
* **テナント共通マスタ管理**: 地代家賃、通信費、定期サブスクリプション等の固定費マスタを `tenantId` 単位で管理し、追加・編集・削除権限は RBAC で制御する。
* **UI ＆ バリデーション連動**: 「当月末日 (`isMonthEnd`)」スイッチを **ON** に切り替えた瞬間、引き落とし日入力欄 (`payDay`) を**即座にクリア (空欄・非活性)** にする。
* **安全な削除ダイアログ**: 固定費マスタの削除ボタン押下時は直接削除せず、「来月以降の自動起票が停止し、過去の起票済み明細は保持されます」旨を記載した確認アラートダイアログを表示した上で論理削除 (`isDeleted: true`) を行う。
* **さかのぼり自動起票 (`rollInFixedCosts`)**:
  * アプリ起動時および経費画面表示時に自動実行する。前回起票済み月から当月までの間に未起票月が存在する場合（年跨ぎ含む）、**過去の未起票月分をさかのぼって一括生成**する。
  * 発生日（引落日）が土日および日本の祝日 (`holiday_jp`) にあたる場合は、**自動的に翌営業日（平日）へ後ろ倒し補正**した日付で起票する。
  * 自動起票された明細は初期状態の精算ステータスを `unsettled` とし、1人法人モード時は固定費マスタの立替初期値 (`defaultIsReimbursable`) を引き継ぐ。

---

##### 4. 登録・編集モーダル (`ExpenseQuickSheet`) 仕様

###### 4.1 UI 構造 ＆ 発生日ピッカー (`easy_date_timeline` ハイブリッド構成)
* **モーダル外観**: iOS風角丸16ptすりガラスブラー (`BackdropFilter`) モーダル。
* **`easy_date_timeline` カレンダーバー**: モーダル上部に横スクロール可能な日付タイムラインバー（日本語 `ja` ロケール、等幅フォント、選択日フライトオレンジ強調）を常駐配置。
* **クイックジャンプチップ ＆ カレンダーボタン**:
  * タイムライン上部に **`[ 今日 ]` `[ 昨日 ]` `[ 先月末 ]`** のワンタップ移動チップを配置。
  * 過去月・長距離の日付選択用に **`[ 📅 カレンダー ]`** ボタンを併設し、タップで `CupertinoDatePicker` ドラムロールを起動する。

###### 4.2 連続入力アクション (「保存して次を入力」) 項目保持ルール
* **効率化項目保持仕様**: 同一店舗・出張先での複数レシートを高速入力するため、`[ 保存して次を入力 ]` 押下時は **「証憑ファイル参照 (`receiptIds`)」および「自動採番ID/表示コード」のみをクリア** し、以下のすべての入力項目を完全保持したまま次の入力状態へ移行する：
  * **保持対象項目**: 発生日 (`date`)、支払先 (`vendor`)、件名・摘要 (`title`)、勘定科目 (`category`)、税込金額 (`amount`)、消費税率 (`taxRate`)、消費税額 (`taxAmount`)、インボイス登録番号 (`invoiceNumber`)、個人立替フラグ (`isReimbursable`)、保存区分 (`storageType`)、メモ (`memo`)。
* **重複登録防止ダイアログ**: 同一日付・同一金額・同一支払先（または同一件名）の既存明細が存在する場合、二重保存確認ワーニングを表示する。

---

##### 5. 精算ステータス・個別精算 ＆ 会計自動仕訳タイミング

###### 5.1 精算ステータス Enum (`SettlementStatus`) ＆ フィルタリング
1人法人モード時、経費明細は以下の 4 段階の精算ステータスを持ち、`ExpenseDetailPage` 上部のフィルタチップで即座に絞り込める（個人事業主モード時は精算概念を非表示とし、入力即確定扱いとする）。

| ステータスコード | 表示ラベル | 概要 ＆ 操作権限 |
| ------ | ------ | ------ |
| `unsettled` | 未精算 | 登録直後の未精算状態。金額・日付の編集、削除、個別精算・給与紐づけの対象選択が可能。 |
| `scheduled` | 支払予定 | 個別精算にて未来の支払日 (`settlementDate`) が設定され、支払日到来を待っている状態。 |
| `payrollLinked` | 給与紐づけ済 | 給与モジュールにて次回給与支給へ紐づけられた状態。金額編集はロック（給与側で紐づけ解除すれば `unsettled` に復帰）。 |
| `settled` | 精算済 | 支払日が到来し、精算完了および会計仕訳の自動起票が確定した状態（編集ロック）。 |

###### 5.2 個別精算フロー (一括選択 ＆ 支払日設定)
* `ExpenseDetailPage` にて `未精算` をフィルタ表示し、チェックボックスで複数の個人立替経費を選択して「精算実行」をタップする。
* ダイアログにて「支払日 (`settlementDate`)」および「精算方式 (`individual`)」を指定すると、一意の精算バッチID (`settlementId`) が全対象明細に刻印され、支払日が未来の場合は `scheduled` へ遷移する。

###### 5.3 会計モジュール (銀行出金・役員借入金) への自動仕訳起票タイミング
* **会社直接払い経費 (`isReimbursable == false`)**:
  * 登録確定時および固定費自動起票時に、**即座に会計仕訳（借方: 各勘定科目 / 貸方: 預金・現金等）を自動起票**する。
* **個人立替経費 (`isReimbursable == true`)**:
  * **支払日到来「前」 (`scheduled` / `payrollLinked`)**: 会計仕訳は**一切起票しない**（支払日前の金額変更や取消による相殺仕訳の乱立を防ぐ）。
  * **支払日到来「時」 (`settlementDate <= currentDate`)**: 支払日当日以降にユーザーがアプリを起動または画面表示したタイミングで、システムが自動的に `settled` へステータスを更新し、**会計仕訳（借方: 各勘定科目 / 貸方: 役員借入金・預金等）を1バッチとして自動起票**する（過去日を指定して精算した場合は即時確定・起票）。
  * **二重起票防止機構**: 明細ID (`id`) および精算バッチID (`settlementId`) を冪等性キーとして照合し、既に仕訳起票済みの明細の重複起票を完全にブロックする。

###### 5.4 OS ローカル通知連携 (`ExpenseNotificationHandler`)
* **精算確定促進リマインド (Notification ID: 3002)**: 個別精算で支払日 (`settlementDate`) が設定された際、**支払日当日の朝 08:30** に「本日が立替経費の精算支払日です。アプリを起動して精算を確定してください」というローカル通知を自動予約する。
* **既存給与連動通知 (Notification ID: 3001)**: 給与支払日の 5 日前朝 08:00 に未精算の立替経費が存在する場合の精算促進リマインドも並行して運用する。

---

##### 6. 電子帳簿保存法 (電帳法) 完全対応仕様

###### 6.1 検索要件の確保 (必須項目 ＆ 複合検索機能)
* **法定必須要件の確保**: 取引年月日 (`date`)、取引金額 (`amount`)、取引先 (`vendor`) を必須入力項目としてバリデーションを適用する。
* **複合検索・フィルタ UI (`ExpenseDetailPage`)**:
  * **キーワード検索**: 支払先・件名・メモに対するテキスト検索
  * **日付範囲検索**: 開始日〜終了日の範囲指定フィルタ
  * **金額範囲検索**: 最小金額〜最大金額の範囲指定フィルタ
  * **精算ステータス絞り込み**: `unsettled` / `scheduled` / `payrollLinked` / `settled` / `all` の切り替え

###### 6.2 真実性の確保 (訂正・削除・証憑差替の不可逆監査履歴 `auditLogs`)
* **監査履歴追記規約**: 確定済み明細（または保存済み明細）に対して「内容訂正」「論理削除 (`isDeleted: true`)」「証憑ファイルの差し替え・削除」を行った際、旧データを上書き消去せず、以下の監査ログ構造をレコード内の `auditLogs` リストへ不可逆で追記保持する。

```dart
enum AuditActionType {
  create('create', '新規作成'),
  update('update', '内容訂正'),
  softDelete('softDelete', '論理削除'),
  receiptSwap('receiptSwap', '証憑差し替え'),
  receiptRemove('receiptRemove', '証憑削除');

  const AuditActionType(this.code, this.label);
  final String code;
  final String label;
}

class ExpenseAuditLog {
  final String id;                  // ログUUID
  final DateTime timestamp;         // 操作日時
  final String operatorUserId;      // 操作者ユーザーID
  final AuditActionType action;     // 操作種別
  final Map<String, dynamic> snapshotBefore; // 変更前データスナップショット
  final String? reason;             // 訂正・削除理由メモ

  ExpenseAuditLog({
    required this.id,
    required this.timestamp,
    required this.operatorUserId,
    required this.action,
    required this.snapshotBefore,
    this.reason,
  });
}
```

* **保存区分記録 (`storageType`)**: 証憑の入手ルートに応じて `'scanner'`（紙領収書のスキャン/撮影）または `'electronic'`（電子取引データ/PDF/Web明細）の保存区分コードを明細内に記録する。

###### 6.3 見読性の確保 ＆ 証憑ストレージ分離構造 (`ReceiptStorageRepository`)
* **PDF 添付・マルチフォーマット対応**: 画像ファイル (JPEG/PNG) に加え、電子取引の **PDF ファイル** の添付・インアプリ拡大表示ビューアに対応する。
* **データベース肥大化防止（バイナリ分離）**: `ExpenseRecord` 本体の JSON には証憑参照IDリスト (`receiptIds: List<String>`) のみを保持し、画像・PDFの実体バイナリ（Base64またはファイルパス）は独立した証憑ストレージ領域 (`receipt_blobs_tenant_{tenantId}`) へ分離保存する。
* **統合バックアップ連携**: 統合 JSON バックアップ出力時は、「軽量テキストのみ」または「証憑バイナリ含む完全バックアップ」をユーザーが選択可能とする。

---

##### 7. 明細データモデル設計 (expense_model.dart / vault_expenses)

```dart
/// 電帳法 保存区分
enum ExpenseStorageType {
  scanner('scanner', 'スキャナ保存/撮影'),
  electronic('electronic', '電子取引データ');

  const ExpenseStorageType(this.code, this.label);
  final String code;
  final String label;
}

/// 📸 経費明細モデル (ExpenseRecord - BaseRecord V3 準拠)
class ExpenseRecord implements BaseRecord {
  @override
  final String id;                  // 内部UUID
  @override
  final String displayCode;         // 表示用管理コード (例: EXP-20261201-01)
  @override
  final String tenantId;            // 組織ID
  @override
  final String userId;              // 所有ユーザーID
  @override
  final ApprovalStatus status;      // 承認ステータス
  @override
  final String createdBy;           // 作成者ID
  @override
  final String updatedBy;           // 最終更新者ID
  @override
  final DateTime createdAt;         // 作成日時
  @override
  final DateTime updatedAt;         // 最終更新日時
  @override
  final int version;                // バージョン番号
  @override
  final bool isDeleted;             // 論理削除フラグ

  final DateTime date;              // 発生日 (取引年月日)
  final String title;               // 件名・摘要
  final double amount;              // 金額 (確定税込・JPY)
  final String category;            // 勘定科目
  final String vendor;              // 支払先 (取引先)
  final String invoiceNumber;       // インボイス登録番号 (T+13桁 / 空欄許容)
  final double taxRate;             // 消費税率 (0.10 または 0.08)
  final double taxAmount;           // 消費税額
  final bool isReimbursable;        // 個人立替フラグ
  final SettlementStatus settlementStatus; // 4段階精算ステータス
  final String? settlementId;       // 精算バッチID
  final String? settlementMethod;   // 精算方式 ('payroll' / 'individual')
  final DateTime? settlementDate;   // 精算・支払予定日
  final String? linkedSalaryId;     // 給与振込連携ID
  final String? fixedCostMasterId;  // 固定費マスタ参照ID
  final ExpenseStorageType storageType; // 電帳法 保存区分
  final List<String> receiptIds;    // 証憑分離ストレージ参照IDキーリスト
  final List<ExpenseAuditLog> auditLogs; // 不可逆監査履歴
  final String? memo;               // メモ

  ExpenseRecord({
    required this.id,
    required this.displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    required this.date,
    required this.title,
    required this.amount,
    required this.category,
    required this.vendor,
    this.invoiceNumber = '',
    this.taxRate = 0.10,
    double? taxAmount,
    this.isReimbursable = false,
    this.settlementStatus = SettlementStatus.unsettled,
    this.settlementId,
    this.settlementMethod,
    this.settlementDate,
    this.linkedSalaryId,
    this.fixedCostMasterId,
    this.storageType = ExpenseStorageType.scanner,
    List<String>? receiptIds,
    List<ExpenseAuditLog>? auditLogs,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        taxAmount = taxAmount ?? calculateDefaultTaxAmount(amount, taxRate),
        receiptIds = receiptIds ?? [],
        auditLogs = auditLogs ?? [];

  /// T+13桁 インボイス番号の形式検証 (空欄は正常扱い)
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  /// 税込金額と税率から標準内税額を自動計算 (切り捨て)
  static double calculateDefaultTaxAmount(double amount, double taxRate) {
    if (amount <= 0 || taxRate <= 0) return 0.0;
    final rawTax = amount - (amount / (1.0 + taxRate));
    return rawTax.floorToDouble();
  }
}
```

---

##### 8. UIコンポーネント構成 (features/expense/presentation/)

* **8.1 経費詳細画面 (`ExpenseDetailPage`)**: すりガラス `BackdropFilter` ヘッダー、月度切替スライダー、今月経費合計・未精算立替・消費税内訳 KPI カード、`easy_date_timeline` ＋ 多角検索フィルタバー（キーワード・金額・日付・ステータス）、日別経費明細リスト、一括精算アクション。
* **8.2 入力・編集モーダル (`ExpenseQuickSheet`)**: すりガラスモーダル、`easy_date_timeline` ＋ クイックジャンプ (`[ 今日 ]` `[ 昨日 ]` `[ 先月末 ]` `[ 📅 カレンダー ]`)、税込金額 Monospace ＋ 10%/8% 切替、T番号バリデーション、個人立替 CupertinoSwitch / 家事按分注記、`[ 保存して次を入力 ]` （証憑・ID以外項目保持）連続入力、カメラ/ギャラリー/PDF 添付。
* **8.3 設定画面セクション (`ExpenseSettingsSection`)**: 自動採番キープレフィックス (`autoPrefix`)、定額固定費マスタ管理（当月末日スイッチ ON 時 `payDay` クリア・確認ダイアログ付き論理削除）、勘定科目マスタ管理（使用済み科目削除ロック・個人別非表示設定）、優先精算モード切替。
