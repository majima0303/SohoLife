import 'package:intl/intl.dart';

import '../../core/models/base_record.dart';
import '../../core/utils/tax_rounding_helper.dart';

/// 4段階精算ステータス (spec_expense-v5.md 準拠)
enum SettlementStatus {
  unsettled('unsettled', '未精算'),
  scheduled('scheduled', '支払予定'),
  payrollLinked('payrollLinked', '給与紐づけ済'),
  settled('settled', '精算済');

  final String code;
  final String label;
  const SettlementStatus(this.code, this.label);

  factory SettlementStatus.fromCode(String? code) {
    return SettlementStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SettlementStatus.unsettled,
    );
  }
}

/// 電帳法 保存区分
enum ExpenseStorageType {
  scanner('scanner', 'スキャナ保存/撮影'),
  electronic('electronic', '電子取引データ');

  final String code;
  final String label;
  const ExpenseStorageType(this.code, this.label);

  factory ExpenseStorageType.fromCode(String? code) {
    return ExpenseStorageType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ExpenseStorageType.scanner,
    );
  }

  /// ファイル名（拡張子）やMIMEタイプから電帳法保存区分を自動判定
  /// - PDF / 電子帳票ファイル -> electronic（電子取引データ）
  /// - 画像ファイル / カメラ撮影 -> scanner（スキャナ保存/撮影）
  static ExpenseStorageType detectFromFile({
    required String fileName,
    String? mimeType,
    bool isFromCamera = false,
  }) {
    if (isFromCamera) return ExpenseStorageType.scanner;

    final lowerName = fileName.trim().toLowerCase();
    final lowerMime = (mimeType ?? '').trim().toLowerCase();

    if (lowerName.endsWith('.pdf') || lowerMime == 'application/pdf') {
      return ExpenseStorageType.electronic;
    }
    return ExpenseStorageType.scanner;
  }
}

/// 📸 OCR解析ステータス（仮登録 draft 明細用・リトライ対応）
enum OcrStatus {
  none('none', '手入力'),
  unprocessed('unprocessed', '未読取（待機中）'),
  analyzing('analyzing', 'OCR解析中'),
  completed('completed', '仮登録・要確認'),
  error('error', '読み取りエラー');

  final String code;
  final String label;
  const OcrStatus(this.code, this.label);

  factory OcrStatus.fromCode(String? code) {
    return OcrStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => OcrStatus.none,
    );
  }

  /// 一括・個別OCRリトライの対象となる未完了・失敗状態か
  bool get isRetryable =>
      this == OcrStatus.unprocessed || this == OcrStatus.error;
}

/// 電帳法 監査操作種別
enum AuditActionType {
  create('create', '新規作成'),
  update('update', '内容訂正'),
  softDelete('softDelete', '論理削除'),
  receiptSwap('receiptSwap', '証憑差し替え'),
  receiptRemove('receiptRemove', '証憑削除');

  final String code;
  final String label;
  const AuditActionType(this.code, this.label);

  factory AuditActionType.fromCode(String? code) {
    return AuditActionType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AuditActionType.create,
    );
  }
}

/// 電帳法 改ざん不可 監査ログ
class ExpenseAuditLog {
  final String id;
  final DateTime timestamp;
  final String operatorUserId;
  final AuditActionType action;
  final Map<String, dynamic> snapshotBefore;
  final String? reason;

  ExpenseAuditLog({
    required this.id,
    required this.timestamp,
    required this.operatorUserId,
    required this.action,
    required this.snapshotBefore,
    this.reason,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'operatorUserId': operatorUserId,
    'action': action.code,
    'snapshotBefore': snapshotBefore,
    'reason': reason,
  };

  factory ExpenseAuditLog.fromJson(Map<String, dynamic> json) =>
      ExpenseAuditLog(
        id: json['id'] as String? ?? '',
        timestamp: json['timestamp'] != null
            ? DateTime.tryParse(json['timestamp'] as String) ?? DateTime.now()
            : DateTime.now(),
        operatorUserId: json['operatorUserId'] as String? ?? 'owner',
        action: AuditActionType.fromCode(json['action'] as String?),
        snapshotBefore: (json['snapshotBefore'] as Map<String, dynamic>?) ?? {},
        reason: json['reason'] as String?,
      );
}

/// 📸 経費明細モデル (ExpenseRecord - BaseRecord V3 & spec_expense-v8.md 準拠)
class ExpenseRecord implements BaseRecord {
  @override
  final String id;
  @override
  final String displayCode;
  @override
  final String tenantId;
  @override
  final String userId;
  @override
  final ApprovalStatus status;
  @override
  final String createdBy;
  @override
  final String updatedBy;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final int version;
  @override
  final bool isDeleted;

  final DateTime date;
  final String title;
  final double amount;
  final String category;
  final String vendor;
  final String invoiceNumber;
  final double taxRate;
  final double taxAmount;
  final bool isReimbursable;
  final SettlementStatus settlementStatus;
  final String? settlementId;
  final String? settlementMethod;
  final DateTime? settlementDate;
  final String? linkedSalaryId;
  final String? fixedCostMasterId;
  final ExpenseStorageType storageType;
  final OcrStatus ocrStatus;
  final String? ocrErrorMessage;
  final List<String> receiptIds;
  final String? receiptBase64;
  final List<ExpenseAuditLog> auditLogs;
  final String? memo;

  ExpenseRecord({
    required this.id,
    String? displayCode,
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
    this.ocrStatus = OcrStatus.none,
    this.ocrErrorMessage,
    List<String>? receiptIds,
    this.receiptBase64,
    List<ExpenseAuditLog>? auditLogs,
    this.memo,
  }) : displayCode = displayCode ?? id,
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       taxAmount = taxAmount ?? calculateDefaultTaxAmount(amount, taxRate),
       receiptIds = receiptIds ?? [],
       auditLogs = auditLogs ?? [];

  /// 互換性ゲッター: 旧コード参照用
  bool get isSettled => settlementStatus == SettlementStatus.settled;

  /// OCR仮登録（未確認・未読取・エラー含む）状態か
  bool get isOcrDraft => status == ApprovalStatus.draft;

  /// 証憑が添付されているか（分離ストレージIDまたはBase64のどちらかを保持）
  bool get hasReceipt =>
      receiptIds.isNotEmpty ||
      (receiptBase64 != null && receiptBase64!.trim().isNotEmpty);

  /// T+13桁 インボイス番号の形式検証 (空欄は正常扱い)
  bool get isValidInvoiceNumber {
    final trimmed = invoiceNumber.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^T\d{13}$').hasMatch(trimmed);
  }

  /// 税込金額と税率から標準内税額を自動計算 (TaxRoundingHelper 共通基盤利用)
  static double calculateDefaultTaxAmount(double amount, double taxRate) {
    return TaxRoundingHelper.calcConsumptionTax(
      amount: amount,
      rate: taxRate,
      isTaxIncluded: true,
    );
  }

  ExpenseRecord copyWith({
    String? id,
    String? displayCode,
    String? tenantId,
    String? userId,
    ApprovalStatus? status,
    String? createdBy,
    String? updatedBy,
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
    SettlementStatus? settlementStatus,
    String? settlementId,
    bool clearSettlementId = false,
    String? settlementMethod,
    DateTime? settlementDate,
    String? linkedSalaryId,
    bool clearLinkedSalaryId = false,
    String? fixedCostMasterId,
    ExpenseStorageType? storageType,
    OcrStatus? ocrStatus,
    String? ocrErrorMessage,
    bool clearOcrErrorMessage = false,
    List<String>? receiptIds,
    String? receiptBase64,
    bool clearReceiptBase64 = false,
    List<ExpenseAuditLog>? auditLogs,
    String? memo,
  }) {
    return ExpenseRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: (version ?? this.version) + 1,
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
      settlementStatus: settlementStatus ?? this.settlementStatus,
      settlementId: clearSettlementId
          ? null
          : (settlementId ?? this.settlementId),
      settlementMethod: settlementMethod ?? this.settlementMethod,
      settlementDate: settlementDate ?? this.settlementDate,
      linkedSalaryId: clearLinkedSalaryId
          ? null
          : (linkedSalaryId ?? this.linkedSalaryId),
      fixedCostMasterId: fixedCostMasterId ?? this.fixedCostMasterId,
      storageType: storageType ?? this.storageType,
      ocrStatus: ocrStatus ?? this.ocrStatus,
      ocrErrorMessage: clearOcrErrorMessage
          ? null
          : (ocrErrorMessage ?? this.ocrErrorMessage),
      receiptIds: receiptIds ?? List.from(this.receiptIds),
      receiptBase64: clearReceiptBase64
          ? null
          : (receiptBase64 ?? this.receiptBase64),
      auditLogs: auditLogs ?? List.from(this.auditLogs),
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'displayCode': displayCode,
    'tenantId': tenantId,
    'userId': userId,
    'status': status.code,
    'createdBy': createdBy,
    'updatedBy': updatedBy,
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
    'settlementStatus': settlementStatus.code,
    'settlementId': settlementId,
    'settlementMethod': settlementMethod,
    'settlementDate': settlementDate?.toIso8601String(),
    'linkedSalaryId': linkedSalaryId,
    'fixedCostMasterId': fixedCostMasterId,
    'storageType': storageType.code,
    'ocrStatus': ocrStatus.code,
    'ocrErrorMessage': ocrErrorMessage,
    'receiptIds': receiptIds,
    'receiptBase64': receiptBase64,
    'auditLogs': auditLogs.map((e) => e.toJson()).toList(),
    'memo': memo,
  };
  factory ExpenseRecord.fromJson(Map<String, dynamic> json) {
    final isSettledOld = json['isSettled'] as bool? ?? false;
    final settlementStatusStr = json['settlementStatus'] as String?;
    final settlementStatus = settlementStatusStr != null
        ? SettlementStatus.fromCode(settlementStatusStr)
        : (isSettledOld
              ? SettlementStatus.settled
              : SettlementStatus.unsettled);
    return ExpenseRecord(
      id: json['id'] as String? ?? '',
      displayCode:
          json['displayCode'] as String? ?? json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      version: json['version'] as int? ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      date: json['date'] != null
          ? DateTime.tryParse(json['date'] as String) ?? DateTime.now()
          : DateTime.now(),
      title: json['title'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      category: json['category'] as String? ?? '雑費',
      vendor: json['vendor'] as String? ?? '',
      invoiceNumber: json['invoiceNumber'] as String? ?? '',
      taxRate: (json['taxRate'] as num?)?.toDouble() ?? 0.10,
      taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? 0.0,
      isReimbursable: json['isReimbursable'] as bool? ?? false,
      settlementStatus: settlementStatus,
      settlementId: json['settlementId'] as String?,
      settlementMethod: json['settlementMethod'] as String? ?? 'payroll',
      settlementDate: json['settlementDate'] != null
          ? DateTime.tryParse(json['settlementDate'] as String)
          : null,
      linkedSalaryId: json['linkedSalaryId'] as String?,
      fixedCostMasterId: json['fixedCostMasterId'] as String?,
      storageType: ExpenseStorageType.fromCode(json['storageType'] as String?),
      ocrStatus: OcrStatus.fromCode(json['ocrStatus'] as String?),
      ocrErrorMessage: json['ocrErrorMessage'] as String?,
      receiptIds:
          (json['receiptIds'] as List?)?.map((e) => e.toString()).toList() ??
          [],
      receiptBase64: json['receiptBase64'] as String?,
      auditLogs:
          (json['auditLogs'] as List?)
              ?.map(
                (e) => ExpenseAuditLog.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList() ??
          [],
      memo: json['memo'] as String?,
    );
  }
}

/// 🏢 定額固定費マスタモデル (FixedCostRecord - BaseRecord V3 準拠)
class FixedCostRecord implements BaseRecord {
  @override
  final String id;
  @override
  final String displayCode;
  @override
  final String tenantId;
  @override
  final String userId;
  @override
  final ApprovalStatus status;
  @override
  final String createdBy;
  @override
  final String updatedBy;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final int version;
  @override
  final bool isDeleted;

  final String title;
  final double amount;
  final String category;
  final String vendor;
  final String invoiceNumber;
  final double taxRate;
  final double taxAmount;
  final int payDay;
  final bool isMonthEnd;
  final bool defaultIsReimbursable;
  final String? memo;

  FixedCostRecord({
    required this.id,
    String? displayCode,
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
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
  }) : displayCode = displayCode ?? id,
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       taxAmount =
           taxAmount ??
           ExpenseRecord.calculateDefaultTaxAmount(amount, taxRate);

  FixedCostRecord copyWith({
    String? id,
    String? displayCode,
    String? tenantId,
    String? userId,
    ApprovalStatus? status,
    String? createdBy,
    String? updatedBy,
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
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: (version ?? this.version) + 1,
      isDeleted: isDeleted ?? this.isDeleted,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      vendor: vendor ?? this.vendor,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      taxRate: taxRate ?? this.taxRate,
      taxAmount: taxAmount ?? this.taxAmount,
      payDay: (isMonthEnd ?? this.isMonthEnd) ? 1 : (payDay ?? this.payDay),
      isMonthEnd: isMonthEnd ?? this.isMonthEnd,
      defaultIsReimbursable:
          defaultIsReimbursable ?? this.defaultIsReimbursable,
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'displayCode': displayCode,
    'tenantId': tenantId,
    'userId': userId,
    'status': status.code,
    'createdBy': createdBy,
    'updatedBy': updatedBy,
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

  factory FixedCostRecord.fromJson(Map<String, dynamic> json) =>
      FixedCostRecord(
        id: json['id'] as String? ?? '',
        displayCode:
            json['displayCode'] as String? ?? json['id'] as String? ?? '',
        tenantId: json['tenantId'] as String? ?? 'default-tenant',
        userId: json['userId'] as String? ?? 'owner',
        status: ApprovalStatus.fromCode(json['status'] as String?),
        createdBy: json['createdBy'] as String? ?? 'owner',
        updatedBy: json['updatedBy'] as String? ?? 'owner',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
            : DateTime.now(),
        updatedAt: json['updatedAt'] != null
            ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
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

/// ⚙️ 経費モジュール設定モデル (ExpenseSettings)
class ExpenseSettings {
  final String autoPrefix;
  final String preferredSettlementMode;
  final List<String> categories;
  final List<String> hiddenCategoryIds;
  final DateTime? lastRollInMonth;

  ExpenseSettings({
    this.autoPrefix = 'EXP-',
    this.preferredSettlementMode = 'payroll',
    List<String>? categories,
    List<String>? hiddenCategoryIds,
    this.lastRollInMonth,
  }) : categories =
           categories ??
           ['旅費交通費', '通信費', '地代家賃', '会議費', '消耗品費', '新聞図書費', '支払手数料', '雑費'],
       hiddenCategoryIds = hiddenCategoryIds ?? [];

  ExpenseSettings copyWith({
    String? autoPrefix,
    String? preferredSettlementMode,
    List<String>? categories,
    List<String>? hiddenCategoryIds,
    DateTime? lastRollInMonth,
  }) {
    return ExpenseSettings(
      autoPrefix: autoPrefix ?? this.autoPrefix,
      preferredSettlementMode:
          preferredSettlementMode ?? this.preferredSettlementMode,
      categories: categories ?? List.from(this.categories),
      hiddenCategoryIds: hiddenCategoryIds ?? List.from(this.hiddenCategoryIds),
      lastRollInMonth: lastRollInMonth ?? this.lastRollInMonth,
    );
  }

  Map<String, dynamic> toJson() => {
    'autoPrefix': autoPrefix,
    'preferredSettlementMode': preferredSettlementMode,
    'categories': categories,
    'hiddenCategoryIds': hiddenCategoryIds,
    'lastRollInMonth': lastRollInMonth?.toIso8601String(),
  };

  factory ExpenseSettings.fromJson(Map<String, dynamic> json) =>
      ExpenseSettings(
        autoPrefix: json['autoPrefix'] as String? ?? 'EXP-',
        preferredSettlementMode:
            json['preferredSettlementMode'] as String? ?? 'payroll',
        categories:
            (json['categories'] as List?)?.map((e) => e.toString()).toList() ??
            ['旅費交通費', '通信費', '地代家賃', '会議費', '消耗品費', '新聞図書費', '支払手数料', '雑費'],
        hiddenCategoryIds:
            (json['hiddenCategoryIds'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        lastRollInMonth: json['lastRollInMonth'] != null
            ? DateTime.tryParse(json['lastRollInMonth'] as String)
            : null,
      );
}
