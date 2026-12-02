import 'package:intl/intl.dart';

/// 📸 経費明細モデル (ExpenseRecord)
/// 
/// `spec_expense-v3.md` 確定仕様 ＆ `spec_core-v3.md` BaseRecord 共通メタデータ規約に完全準拠。
/// 日次経費登録、領収書Base64管理、T番号検証、個人立替精算管理、論理削除に対応。
class ExpenseRecord {
  // --- BaseRecord 共通メタデータフィールド (spec_core-v3.md) ---
  final String id; // システム一意ID（例: EXP-20261201-01 または UUID）
  final String displayCode; // 人間視認用管理コード（例: EXP-20261201-01）
  final String tenantId; // テナント識別子（既定: default-tenant）
  final String userId; // 所有ユーザー識別子（既定: owner）
  final DateTime createdAt; // レコード作成日時
  final DateTime updatedAt; // 最終更新日時
  final int version; // リビジョン番号
  final bool isDeleted; // 論理削除（ソフトディリート）フラグ

  // --- ドメイン固有フィールド ---
  final DateTime date; // 発生日
  final String title; // 件名・摘要
  final double amount; // 金額（税込）
  final String category; // 勘定科目（例: 旅費交通費, 通信費, 消耗品費, 会議費, 地代家賃, 雑費）
  final String vendor; // 支払先
  final String invoiceNumber; // インボイス登録番号（空欄許容 / T+13桁）
  final double taxRate; // 消費税率（0.10 または 0.08）
  final double taxAmount; // 消費税額（自動算出・手動修正可）
  final bool isReimbursable; // 個人立替（要精算）フラグ（1人法人モード時有効）
  final bool isSettled; // 精算・消込済みフラグ
  final String settlementMethod; // 精算方式 ('payroll': 給与同時 / 'individual': 個別 / 'direct': 直払)
  final DateTime? settlementDate; // 精算日
  final String? linkedSalaryId; // 給与振込連携ID / 精算リファレンスID
  final String? fixedCostMasterId; // 固定費マスタ参照ID（自動起票元識別用）
  final String? memo; // メモ
  final String? receiptBase64; // 証憑領収書画像Base64データ（圧縮済）

  ExpenseRecord({
    required this.id,
    String? displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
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
    this.isSettled = false,
    this.settlementMethod = 'payroll',
    this.settlementDate,
    this.linkedSalaryId,
    this.fixedCostMasterId,
    this.memo,
    this.receiptBase64,
  })  : displayCode = displayCode ?? id,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        taxAmount = taxAmount ?? calculateDefaultTaxAmount(amount, taxRate);

  /// 税込金額と税率から標準消費税額（内税・小数点以下切り捨て）を自動算出
  static double calculateDefaultTaxAmount(double amount, double taxRate) {
    if (amount <= 0 || taxRate <= 0) return 0.0;
    final rawTax = amount - (amount / (1.0 + taxRate));
    return rawTax.floorToDouble();
  }

  /// 空欄は正常（true）、入力がある場合のみ T+13桁形式を検証
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\\d{13}$').hasMatch(trimmed);
  }

  /// 将来的な国税庁API照合用予約スタブメソッド
  Future<bool> verifyInvoiceExistence(String invoiceNumber) async {
    return isValidInvoiceNumber;
  }

  ExpenseRecord copyWith({
    String? id,
    String? displayCode,
    String? tenantId,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    DateTime? date,
    String? title,
    double? amount,
    String? category,
    String? vendor,
    String? invoiceNumber,
    double? taxRate,
    double? taxAmount,
    bool? isReimbursable,
    bool? isSettled,
    String? settlementMethod,
    DateTime? settlementDate,
    String? linkedSalaryId,
    String? fixedCostMasterId,
    String? memo,
    String? receiptBase64,
  }) {
    return ExpenseRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      date: date ?? this.date,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      vendor: vendor ?? this.vendor,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      isReimbursable: isReimbursable ?? this.isReimbursable,
      isSettled: isSettled ?? this.isSettled,
      settlementMethod: settlementMethod ?? this.settlementMethod,
      settlementDate: settlementDate ?? this.settlementDate,
      linkedSalaryId: linkedSalaryId ?? this.linkedSalaryId,
      fixedCostMasterId: fixedCostMasterId ?? this.fixedCostMasterId,
      memo: memo ?? this.memo,
      receiptBase64: receiptBase64 ?? this.receiptBase64,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayCode': displayCode,
        'tenantId': tenantId,
        'userId': userId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'version': version,
        'isDeleted': isDeleted,
        'date': date.toIso8601String(),
        'title': title,
        'amount': amount,
        'category': category,
        'vendor': vendor,
        'invoiceNumber': invoiceNumber,
        'taxRate': taxRate,
        'taxAmount': taxAmount,
        'isReimbursable': isReimbursable,
        'isSettled': isSettled,
        'settlementMethod': settlementMethod,
        'settlementDate': settlementDate?.toIso8601String(),
        'linkedSalaryId': linkedSalaryId,
        'fixedCostMasterId': fixedCostMasterId,
        'memo': memo,
        'receiptBase64': receiptBase64,
      };

  factory ExpenseRecord.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] as String? ?? '';
    final createdAtStr = json['createdAt'] as String?;
    final updatedAtStr = json['updatedAt'] as String?;

    return ExpenseRecord(
      id: rawId,
      displayCode: json['displayCode'] as String? ?? rawId,
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      createdAt: createdAtStr != null
          ? DateTime.tryParse(createdAtStr) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: updatedAtStr != null
          ? DateTime.tryParse(updatedAtStr) ?? DateTime.now()
          : DateTime.now(),
      version: json['version'] as int? ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      date: json['date'] != null
          ? DateTime.parse(json['date'] as String)
          : DateTime.now(),
      title: json['title'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      category: json['category'] as String? ?? '雑費',
      vendor: json['vendor'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      taxRate: (json['taxRate'] as num?)?.toDouble() ?? 0.10,
      taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? 0.0,
      isReimbursable: json['isReimbursable'] as bool? ?? false,
      isSettled: json['isSettled'] as bool? ?? false,
      settlementMethod: json['settlementMethod'] as String? ?? 'payroll',
      settlementDate: json['settlementDate'] != null
          ? DateTime.tryParse(json['settlementDate'] as String)
          : null,
      linkedSalaryId: json['linkedSalaryId'] as String?,
      fixedCostMasterId: json['fixedCostMasterId'] as String?,
      memo: json['memo'] as String?,
      receiptBase64: json['receiptBase64'] as String?,
    );
  }
}

/// 🏢 定額固定費マスタモデル (FixedCostRecord)
class FixedCostRecord {
  // --- BaseRecord 共通メタデータフィールド (spec_core-v3.md) ---
  final String id; // 固定費マスタID（例: FIX-01）
  final String displayCode; // 人間視認用管理コード
  final String tenantId;
  final String userId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isDeleted;

  // --- ドメイン固有フィールド ---
  final String title; // 件名・摘要
  final double amount; // 金額（税込）
  final String category; // 勘定科目
  final String vendor; // 支払先
  final String invoiceNumber; // インボイス登録番号（空欄許容 / T+13桁）
  final double taxRate; // 消費税率（0.10 または 0.08）
  final double taxAmount; // 消費税額
  final int payDay; // 毎月の支払・引き落とし日（1〜31）
  final bool isMonthEnd; // 当月末日フラグ（true時はpayDayに関わらず末日扱い）
  final bool defaultIsReimbursable; // 自動起票時の個人立替初期値（1人法人モード用）
  final String? memo; // メモ

  FixedCostRecord({
    required this.id,
    String? displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    required this.title,
    required this.amount,
    required this.category,
    required this.vendor,
    this.invoiceNumber = '',
    this.taxRate = 0.10,
    double? taxAmount,
    this.payDay = 25,
    this.isMonthEnd = false,
    this.defaultIsReimbursable = false,
    this.memo,
  })  : displayCode = displayCode ?? id,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        taxAmount = taxAmount ?? ExpenseRecord.calculateDefaultTaxAmount(amount, taxRate);

  FixedCostRecord copyWith({
    String? id,
    String? displayCode,
    String? tenantId,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    String? title,
    double? amount,
    String? category,
    String? vendor,
    String? invoiceNumber,
    double? taxRate,
    double? taxAmount,
    int? payDay,
    bool? isMonthEnd,
    bool? defaultIsReimbursable,
    String? memo,
  }) {
    return FixedCostRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      vendor: vendor ?? this.vendor,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      payDay: payDay ?? this.payDay,
      isMonthEnd: isMonthEnd ?? this.isMonthEnd,
      defaultIsReimbursable: defaultIsReimbursable ?? this.defaultIsReimbursable,
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayCode': displayCode,
        'tenantId': tenantId,
        'userId': userId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'version': version,
        'isDeleted': isDeleted,
        'title': title,
        'amount': amount,
        'category': category,
        'vendor': vendor,
        'invoiceNumber': invoiceNumber,
        'taxRate': taxRate,
        'taxAmount': taxAmount,
        'payDay': payDay,
        'isMonthEnd': isMonthEnd,
        'defaultIsReimbursable': defaultIsReimbursable,
        'memo': memo,
      };

  factory FixedCostRecord.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] as String? ?? '';
    final createdAtStr = json['createdAt'] as String?;
    final updatedAtStr = json['updatedAt'] as String?;

    return FixedCostRecord(
      id: rawId,
      displayCode: json['displayCode'] as String? ?? rawId,
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      createdAt: createdAtStr != null
          ? DateTime.tryParse(createdAtStr) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: updatedAtStr != null
          ? DateTime.tryParse(updatedAtStr) ?? DateTime.now()
          : DateTime.now(),
      version: json['version'] as int? ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      title: json['title'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      category: json['category'] as String? ?? '地代家賃',
      vendor: json['vendor'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      taxRate: (json['taxRate'] as num?)?.toDouble() ?? 0.10,
      taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? 0.0,
      payDay: json['payDay'] as int? ?? 25,
      isMonthEnd: json['isMonthEnd'] as bool? ?? false,
      defaultIsReimbursable: json['defaultIsReimbursable'] as bool? ?? false,
      memo: json['memo'] as String?,
    );
  }
}

/// ⚙️ 経費モジュール設定モデル (ExpenseSettings)
class ExpenseSettings {
  final String autoPrefix; // 自動採番キープレフィックス（初期値 EXP-）
  final String preferredSettlementMode; // 精算優先モード ('payroll': 給与同時 / 'individual': 個別)
  final List<String> categories; // 勘定科目マスタ選択肢
  final DateTime? lastRollInMonth; // 定額固定費の前回自動起票最終月

  ExpenseSettings({
    this.autoPrefix = 'EXP-',
    this.preferredSettlementMode = 'payroll',
    List<String>? categories,
    this.lastRollInMonth,
  }) : categories = categories ?? [
          '旅費交通費',
          '通信費',
          '地代家賃',
          '会議費',
          '消耗品費',
          '新聞図書費',
          '支払手数料',
          '雑費',
        ];

  ExpenseSettings copyWith({
    String? autoPrefix,
    String? preferredSettlementMode,
    List<String>? categories,
    DateTime? lastRollInMonth,
  }) {
    return ExpenseSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      preferredSettlementMode:
          preferredSettlementMode ?? this.preferredSettlementMode,
      categories: categories ?? List.from(this.categories),
      lastRollInMonth: lastRollInMonth ?? this.lastRollInMonth,
    );
  }

  Map<String, dynamic> toJson() => {
        'autoPrefix': autoPrefix,
        'preferredSettlementMode': preferredSettlementMode,
        'categories': categories,
        'lastRollInMonth': lastRollInMonth?.toIso8601String(),
      };

  factory ExpenseSettings.fromJson(Map<String, dynamic> json) => ExpenseSettings(
        autoPrefix: json['autoPrefix'] as String? ?? 'EXP-',
        preferredSettlementMode:
            json['preferredSettlementMode'] as String? ?? 'payroll',
        categories: (json['categories'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [
              '旅費交通費',
              '通信費',
              '地代家賃',
              '会議費',
              '消耗品費',
              '新聞図書費',
              '支払手数料',
              '雑費',
            ],
        lastRollInMonth: json['lastRollInMonth'] != null
            ? DateTime.tryParse(json['lastRollInMonth'] as String)
            : null,
      );
}
