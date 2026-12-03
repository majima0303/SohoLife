import 'package:flutter/foundation.dart';
import '../../core/models/base_record.dart';

/// 💰 販売6ステータス
enum SalesStatus {
  estimated('estimated', '見積中'),
  ordered('ordered', '受注済'),
  billed('billed', '請求済'),
  received('received', '入金完了'),
  cancelled('cancelled', '取消済'),
  badDebt('badDebt', '貸倒済');

  const SalesStatus(this.code, this.label);
  final String code;
  final String label;

  bool get isCancellable => this == SalesStatus.billed || this == SalesStatus.received;

  bool get hasAccountingEntry =>
      this == SalesStatus.billed ||
      this == SalesStatus.received ||
      this == SalesStatus.cancelled ||
      this == SalesStatus.badDebt;

  static SalesStatus fromCode(String? code) {
    return SalesStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SalesStatus.estimated,
    );
  }
}

/// 💰 消費税区分
enum SalesTaxCategory {
  standard10('standard10', '課税 10%', 0.10),
  reduced8('reduced8', '軽減 8%', 0.08),
  exempt0('exempt0', '免税・対象外 0%', 0.0);

  const SalesTaxCategory(this.code, this.label, this.rate);
  final String code;
  final String label;
  final double rate;

  static SalesTaxCategory fromCode(String? code) {
    return SalesTaxCategory.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SalesTaxCategory.standard10,
    );
  }
}

/// 💰 税込・税抜入力モード
enum TaxCalculationMode {
  taxExcluded('taxExcluded', '税抜入力（外税）'),
  taxIncluded('taxIncluded', '税込入力（内税）');

  const TaxCalculationMode(this.code, this.label);
  final String code;
  final String label;

  static TaxCalculationMode fromCode(String? code) {
    return TaxCalculationMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxCalculationMode.taxExcluded,
    );
  }
}

/// 💰 通貨 Enum
enum CurrencyType {
  jpy('JPY', '¥'),
  usd('USD', r'$');

  const CurrencyType(this.code, this.symbol);
  final String code;
  final String symbol;

  static CurrencyType fromCode(String? code) {
    return CurrencyType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => CurrencyType.jpy,
    );
  }
}

/// 📄 販売明細行モデル
class SalesItem {
  final String id;
  final String? taskPresetId;
  final String itemName;
  final double quantity;
  final String unit;
  final double unitPrice;
  final SalesTaxCategory taxCategory;
  final bool isWithholdingTarget;

  SalesItem({
    required this.id,
    this.taskPresetId,
    required this.itemName,
    this.quantity = 1.0,
    this.unit = '式',
    required this.unitPrice,
    this.taxCategory = SalesTaxCategory.standard10,
    this.isWithholdingTarget = false,
  });

  double get lineAmount => (quantity * unitPrice).floorToDouble();

  SalesItem copyWith({
    String? id,
    String? taskPresetId,
    String? itemName,
    double? quantity,
    String? unit,
    double? unitPrice,
    SalesTaxCategory? taxCategory,
    bool? isWithholdingTarget,
  }) {
    return SalesItem(
      id: id ?? this.id,
      taskPresetId: taskPresetId ?? this.taskPresetId,
      itemName: itemName ?? this.itemName,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      unitPrice: unitPrice ?? this.unitPrice,
      taxCategory: taxCategory ?? this.taxCategory,
      isWithholdingTarget: isWithholdingTarget ?? this.isWithholdingTarget,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'taskPresetId': taskPresetId,
        'itemName': itemName,
        'quantity': quantity,
        'unit': unit,
        'unitPrice': unitPrice,
        'taxCategory': taxCategory.code,
        'isWithholdingTarget': isWithholdingTarget,
      };

  factory SalesItem.fromJson(Map<String, dynamic> json) => SalesItem(
        id: json['id'] as String? ?? '',
        taskPresetId: json['taskPresetId'] as String?,
        itemName: json['itemName'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
        unit: json['unit'] as String? ?? '式',
        unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0.0,
        taxCategory: SalesTaxCategory.fromCode(json['taxCategory'] as String?),
        isWithholdingTarget: json['isWithholdingTarget'] as bool? ?? false,
      );
}

/// 🏢 発行者情報スナップショット
class IssuerSnapshot {
  final String companyName;
  final String postalCode;
  final String address;
  final String phoneNumber;
  final String invoiceNumber;
  final String bankAccountInfo;
  final String? companySealId;

  IssuerSnapshot({
    required this.companyName,
    this.postalCode = '',
    this.address = '',
    this.phoneNumber = '',
    this.invoiceNumber = '',
    this.bankAccountInfo = '',
    this.companySealId,
  });

  Map<String, dynamic> toJson() => {
        'companyName': companyName,
        'postalCode': postalCode,
        'address': address,
        'phoneNumber': phoneNumber,
        'invoiceNumber': invoiceNumber,
        'bankAccountInfo': bankAccountInfo,
        'companySealId': companySealId,
      };

  factory IssuerSnapshot.fromJson(Map<String, dynamic> json) => IssuerSnapshot(
        companyName: json['companyName'] as String? ?? '',
        postalCode: json['postalCode'] as String? ?? '',
        address: json['address'] as String? ?? '',
        phoneNumber: json['phoneNumber'] as String? ?? '',
        invoiceNumber: json['invoiceNumber'] as String? ?? '',
        bankAccountInfo: json['bankAccountInfo'] as String? ?? '',
        companySealId: json['companySealId'] as String?,
      );
}

/// 🏢 取引先情報スナップショット
class ClientSnapshot {
  final String clientId;
  final String clientName;
  final String departmentName;
  final String contactPerson;
  final String honorific;
  final String postalCode;
  final String address;
  final String email;

  ClientSnapshot({
    required this.clientId,
    required this.clientName,
    this.departmentName = '',
    this.contactPerson = '',
    this.honorific = '御中',
    this.postalCode = '',
    this.address = '',
    this.email = '',
  });

  bool get hasLinkedMaster => clientId.trim().isNotEmpty && clientId != 'spot';

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'clientName': clientName,
        'departmentName': departmentName,
        'contactPerson': contactPerson,
        'honorific': honorific,
        'postalCode': postalCode,
        'address': address,
        'email': email,
      };

  factory ClientSnapshot.fromJson(Map<String, dynamic> json) => ClientSnapshot(
        clientId: json['clientId'] as String? ?? '',
        clientName: json['clientName'] as String? ?? '',
        departmentName: json['departmentName'] as String? ?? '',
        contactPerson: json['contactPerson'] as String? ?? '',
        honorific: json['honorific'] as String? ?? '御中',
        postalCode: json['postalCode'] as String? ?? '',
        address: json['address'] as String? ?? '',
        email: json['email'] as String? ?? '',
      );
}

/// 💳 一部入金・着金履歴モデル
class SalesPaymentEntry {
  final String id;
  final DateTime paidDate;
  final double receivedAmount;
  final double withholdingTaxAmount;
  final double transferFee;
  final double discountAdjustment;
  final String? memo;

  SalesPaymentEntry({
    required this.id,
    required this.paidDate,
    required this.receivedAmount,
    this.withholdingTaxAmount = 0.0,
    this.transferFee = 0.0,
    this.discountAdjustment = 0.0,
    this.memo,
  });

  double get totalSettledReceivable =>
      receivedAmount + withholdingTaxAmount + transferFee + discountAdjustment;

  Map<String, dynamic> toJson() => {
        'id': id,
        'paidDate': paidDate.toIso8601String(),
        'receivedAmount': receivedAmount,
        'withholdingTaxAmount': withholdingTaxAmount,
        'transferFee': transferFee,
        'discountAdjustment': discountAdjustment,
        'memo': memo,
      };

  factory SalesPaymentEntry.fromJson(Map<String, dynamic> json) =>
      SalesPaymentEntry(
        id: json['id'] as String? ?? '',
        paidDate: json['paidDate'] != null
            ? DateTime.tryParse(json['paidDate'] as String) ?? DateTime.now()
            : DateTime.now(),
        receivedAmount: (json['receivedAmount'] as num?)?.toDouble() ?? 0.0,
        withholdingTaxAmount:
            (json['withholdingTaxAmount'] as num?)?.toDouble() ?? 0.0,
        transferFee: (json['transferFee'] as num?)?.toDouble() ?? 0.0,
        discountAdjustment:
            (json['discountAdjustment'] as num?)?.toDouble() ?? 0.0,
        memo: json['memo'] as String?,
      );
}

/// 🔒 販売監査ログ
class SalesAuditLog {
  final String id;
  final DateTime timestamp;
  final String operatorUserId;
  final String action;
  final Map<String, dynamic> snapshotBefore;
  final String? reason;

  SalesAuditLog({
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
        'action': action,
        'snapshotBefore': snapshotBefore,
        'reason': reason,
      };

  factory SalesAuditLog.fromJson(Map<String, dynamic> json) => SalesAuditLog(
        id: json['id'] as String? ?? '',
        timestamp: json['timestamp'] != null
            ? DateTime.tryParse(json['timestamp'] as String) ?? DateTime.now()
            : DateTime.now(),
        operatorUserId: json['operatorUserId'] as String? ?? 'owner',
        action: json['action'] as String? ?? '',
        snapshotBefore:
            Map<String, dynamic>.from(json['snapshotBefore'] as Map? ?? {}),
        reason: json['reason'] as String?,
      );
}

/// 💰 販売・売上明細モデル (SalesRecord - BaseRecord V3 準拠)
class SalesRecord implements BaseRecord {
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

  final String clientId;
  final ClientSnapshot clientSnapshot;
  final String title;
  final List<SalesItem> items;
  final TaxCalculationMode taxMode;

  final String? sourceEstimateId;
  final String? sourceEstimateDisplayCode;

  final double subtotalAmount;
  final double taxAmount;
  final double withholdingTaxAmount;
  final double totalClaimAmount;

  final CurrencyType currency;
  final double exchangeRate;
  final double amountInBaseCurrency;
  final double exchangeGainLoss;

  final String billingMonth;
  final DateTime? contractStartDate;
  final DateTime? contractEndDate;
  final DateTime? estimateDate;
  final DateTime? invoiceDate;
  final DateTime? expectedPayDate;
  final List<SalesPaymentEntry> paymentHistory;
  final DateTime? actualPayDate;
  final double actualReceivedAmount;
  final double transferFee;
  final SalesStatus salesStatus;
  final DateTime? cancelledAt;

  final IssuerSnapshot? issuerSnapshot;
  final List<SalesAuditLog> auditLogs;
  final String? memo;

  SalesRecord({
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
    required this.clientId,
    required this.clientSnapshot,
    required this.title,
    required this.items,
    this.taxMode = TaxCalculationMode.taxExcluded,
    this.sourceEstimateId,
    this.sourceEstimateDisplayCode,
    required this.subtotalAmount,
    required this.taxAmount,
    this.withholdingTaxAmount = 0.0,
    required this.totalClaimAmount,
    this.currency = CurrencyType.jpy,
    this.exchangeRate = 1.0,
    double? amountInBaseCurrency,
    this.exchangeGainLoss = 0.0,
    required this.billingMonth,
    this.contractStartDate,
    this.contractEndDate,
    this.estimateDate,
    this.invoiceDate,
    this.expectedPayDate,
    List<SalesPaymentEntry>? paymentHistory,
    this.actualPayDate,
    this.actualReceivedAmount = 0.0,
    this.transferFee = 0.0,
    this.salesStatus = SalesStatus.estimated,
    this.cancelledAt,
    this.issuerSnapshot,
    List<SalesAuditLog>? auditLogs,
    this.memo,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        amountInBaseCurrency = amountInBaseCurrency ??
            (currency == CurrencyType.usd
                ? totalClaimAmount * exchangeRate
                : totalClaimAmount),
        paymentHistory = paymentHistory ?? [],
        auditLogs = auditLogs ?? [];

  /// 見積レコード判定
  bool get isEstimateRecord =>
      sourceEstimateId == null &&
      (salesStatus == SalesStatus.estimated ||
          salesStatus == SalesStatus.ordered) &&
      invoiceDate == null;

  /// レコード種別に応じた画面表示用ステータスラベル
  String get displayStatusLabel {
    switch (salesStatus) {
      case SalesStatus.estimated:
        return '見積中';
      case SalesStatus.ordered:
        return isEstimateRecord ? '受注済' : '請求待ち';
      case SalesStatus.billed:
        return '請求済';
      case SalesStatus.received:
        return '入金完了';
      case SalesStatus.cancelled:
        return '取消済';
      case SalesStatus.badDebt:
        return '貸倒済';
    }
  }

  /// 残売掛金額 (一部入金時の未回収残高: 税込総額ベース)
  double get remainingReceivableBalance {
    final grossTotal = subtotalAmount + taxAmount;
    final settledTotal = paymentHistory.fold<double>(
      0.0,
      (sum, entry) => sum + entry.totalSettledReceivable,
    );
    return (grossTotal - settledTotal).clamp(0.0, double.infinity);
  }

  SalesRecord copyWith({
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
    String? clientId,
    ClientSnapshot? clientSnapshot,
    String? title,
    List<SalesItem>? items,
    TaxCalculationMode? taxMode,
    String? sourceEstimateId,
    String? sourceEstimateDisplayCode,
    double? subtotalAmount,
    double? taxAmount,
    double? withholdingTaxAmount,
    double? totalClaimAmount,
    CurrencyType? currency,
    double? exchangeRate,
    double? amountInBaseCurrency,
    double? exchangeGainLoss,
    String? billingMonth,
    DateTime? contractStartDate,
    DateTime? contractEndDate,
    DateTime? estimateDate,
    DateTime? invoiceDate,
    DateTime? expectedPayDate,
    List<SalesPaymentEntry>? paymentHistory,
    DateTime? actualPayDate,
    double? actualReceivedAmount,
    double? transferFee,
    SalesStatus? salesStatus,
    DateTime? cancelledAt,
    IssuerSnapshot? issuerSnapshot,
    List<SalesAuditLog>? auditLogs,
    String? memo,
  }) {
    return SalesRecord(
      id: id ?? this.id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      clientId: clientId ?? this.clientId,
      clientSnapshot: clientSnapshot ?? this.clientSnapshot,
      title: title ?? this.title,
      items: items ?? List.from(this.items),
      taxMode: taxMode ?? this.taxMode,
      sourceEstimateId: sourceEstimateId ?? this.sourceEstimateId,
      sourceEstimateDisplayCode:
          sourceEstimateDisplayCode ?? this.sourceEstimateDisplayCode,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      withholdingTaxAmount: withholdingTaxAmount ?? this.withholdingTaxAmount,
      totalClaimAmount: totalClaimAmount ?? this.totalClaimAmount,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      amountInBaseCurrency: amountInBaseCurrency ?? this.amountInBaseCurrency,
      exchangeGainLoss: exchangeGainLoss ?? this.exchangeGainLoss,
      billingMonth: billingMonth ?? this.billingMonth,
      contractStartDate: contractStartDate ?? this.contractStartDate,
      contractEndDate: contractEndDate ?? this.contractEndDate,
      estimateDate: estimateDate ?? this.estimateDate,
      invoiceDate: invoiceDate ?? this.invoiceDate,
      expectedPayDate: expectedPayDate ?? this.expectedPayDate,
      paymentHistory: paymentHistory ?? List.from(this.paymentHistory),
      actualPayDate: actualPayDate ?? this.actualPayDate,
      actualReceivedAmount: actualReceivedAmount ?? this.actualReceivedAmount,
      transferFee: transferFee ?? this.transferFee,
      salesStatus: salesStatus ?? this.salesStatus,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      issuerSnapshot: issuerSnapshot ?? this.issuerSnapshot,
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
        'clientId': clientId,
        'clientSnapshot': clientSnapshot.toJson(),
        'title': title,
        'items': items.map((i) => i.toJson()).toList(),
        'taxMode': taxMode.code,
        'sourceEstimateId': sourceEstimateId,
        'sourceEstimateDisplayCode': sourceEstimateDisplayCode,
        'subtotalAmount': subtotalAmount,
        'taxAmount': taxAmount,
        'withholdingTaxAmount': withholdingTaxAmount,
        'totalClaimAmount': totalClaimAmount,
        'currency': currency.code,
        'exchangeRate': exchangeRate,
        'amountInBaseCurrency': amountInBaseCurrency,
        'exchangeGainLoss': exchangeGainLoss,
        'billingMonth': billingMonth,
        'contractStartDate': contractStartDate?.toIso8601String(),
        'contractEndDate': contractEndDate?.toIso8601String(),
        'estimateDate': estimateDate?.toIso8601String(),
        'invoiceDate': invoiceDate?.toIso8601String(),
        'expectedPayDate': expectedPayDate?.toIso8601String(),
        'paymentHistory': paymentHistory.map((p) => p.toJson()).toList(),
        'actualPayDate': actualPayDate?.toIso8601String(),
        'actualReceivedAmount': actualReceivedAmount,
        'transferFee': transferFee,
        'salesStatus': salesStatus.code,
        'cancelledAt': cancelledAt?.toIso8601String(),
        'issuerSnapshot': issuerSnapshot?.toJson(),
        'auditLogs': auditLogs.map((a) => a.toJson()).toList(),
        'memo': memo,
      };

  factory SalesRecord.fromJson(Map<String, dynamic> json) => SalesRecord(
        id: json['id'] as String? ?? '',
        displayCode: json['displayCode'] as String? ?? '',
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
        clientId: json['clientId'] as String? ?? 'spot',
        clientSnapshot: ClientSnapshot.fromJson(
          Map<String, dynamic>.from(json['clientSnapshot'] as Map? ?? {}),
        ),
        title: json['title'] as String? ?? '',
        items: (json['items'] as List?)
                ?.map((i) => SalesItem.fromJson(Map<String, dynamic>.from(i as Map)))
                .toList() ??
            [],
        taxMode: TaxCalculationMode.fromCode(json['taxMode'] as String?),
        sourceEstimateId: json['sourceEstimateId'] as String?,
        sourceEstimateDisplayCode:
            json['sourceEstimateDisplayCode'] as String?,
        subtotalAmount: (json['subtotalAmount'] as num?)?.toDouble() ?? 0.0,
        taxAmount: (json['taxAmount'] as num?)?.toDouble() ?? 0.0,
        withholdingTaxAmount:
            (json['withholdingTaxAmount'] as num?)?.toDouble() ?? 0.0,
        totalClaimAmount:
            (json['totalClaimAmount'] as num?)?.toDouble() ?? 0.0,
        currency: CurrencyType.fromCode(json['currency'] as String?),
        exchangeRate: (json['exchangeRate'] as num?)?.toDouble() ?? 1.0,
        amountInBaseCurrency:
            (json['amountInBaseCurrency'] as num?)?.toDouble(),
        exchangeGainLoss:
            (json['exchangeGainLoss'] as num?)?.toDouble() ?? 0.0,
        billingMonth: json['billingMonth'] as String? ?? '',
        contractStartDate: json['contractStartDate'] != null
            ? DateTime.tryParse(json['contractStartDate'] as String)
            : null,
        contractEndDate: json['contractEndDate'] != null
            ? DateTime.tryParse(json['contractEndDate'] as String)
            : null,
        estimateDate: json['estimateDate'] != null
            ? DateTime.tryParse(json['estimateDate'] as String)
            : null,
        invoiceDate: json['invoiceDate'] != null
            ? DateTime.tryParse(json['invoiceDate'] as String)
            : null,
        expectedPayDate: json['expectedPayDate'] != null
            ? DateTime.tryParse(json['expectedPayDate'] as String)
            : null,
        paymentHistory: (json['paymentHistory'] as List?)
                ?.map((p) =>
                    SalesPaymentEntry.fromJson(Map<String, dynamic>.from(p as Map)))
                .toList() ??
            [],
        actualPayDate: json['actualPayDate'] != null
            ? DateTime.tryParse(json['actualPayDate'] as String)
            : null,
        actualReceivedAmount:
            (json['actualReceivedAmount'] as num?)?.toDouble() ?? 0.0,
        transferFee: (json['transferFee'] as num?)?.toDouble() ?? 0.0,
        salesStatus: SalesStatus.fromCode(json['salesStatus'] as String?),
        cancelledAt: json['cancelledAt'] != null
            ? DateTime.tryParse(json['cancelledAt'] as String)
            : null,
        issuerSnapshot: json['issuerSnapshot'] != null
            ? IssuerSnapshot.fromJson(
                Map<String, dynamic>.from(json['issuerSnapshot'] as Map))
            : null,
        auditLogs: (json['auditLogs'] as List?)
                ?.map((a) =>
                    SalesAuditLog.fromJson(Map<String, dynamic>.from(a as Map)))
                .toList() ??
            [],
        memo: json['memo'] as String?,
      );
}

/// 💰 取引先プリセット (ClientPreset)
class ClientPreset {
  final String id;
  final String name;
  final String departmentName;
  final String contactPerson;
  final String honorific;
  final String postalCode;
  final String address;
  final String email;
  final String defaultPaymentTerm;
  final bool defaultWithholdingTax;
  final bool isWithholdingTaxIncludedBase;

  ClientPreset({
    required this.id,
    required this.name,
    this.departmentName = '',
    this.contactPerson = '',
    this.honorific = '御中',
    this.postalCode = '',
    this.address = '',
    this.email = '',
    this.defaultPaymentTerm = '当月末締め翌月末払い',
    this.defaultWithholdingTax = true,
    this.isWithholdingTaxIncludedBase = false,
  });

  ClientSnapshot toSnapshot() {
    return ClientSnapshot(
      clientId: id,
      clientName: name,
      departmentName: departmentName,
      contactPerson: contactPerson,
      honorific: honorific,
      postalCode: postalCode,
      address: address,
      email: email,
    );
  }

  ClientPreset copyWith({
    String? id,
    String? name,
    String? departmentName,
    String? contactPerson,
    String? honorific,
    String? postalCode,
    String? address,
    String? email,
    String? defaultPaymentTerm,
    bool? defaultWithholdingTax,
    bool? isWithholdingTaxIncludedBase,
  }) {
    return ClientPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      departmentName: departmentName ?? this.departmentName,
      contactPerson: contactPerson ?? this.contactPerson,
      honorific: honorific ?? this.honorific,
      postalCode: postalCode ?? this.postalCode,
      address: address ?? this.address,
      email: email ?? this.email,
      defaultPaymentTerm: defaultPaymentTerm ?? this.defaultPaymentTerm,
      defaultWithholdingTax: defaultWithholdingTax ?? this.defaultWithholdingTax,
      isWithholdingTaxIncludedBase:
          isWithholdingTaxIncludedBase ?? this.isWithholdingTaxIncludedBase,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'departmentName': departmentName,
        'contactPerson': contactPerson,
        'honorific': honorific,
        'postalCode': postalCode,
        'address': address,
        'email': email,
        'defaultPaymentTerm': defaultPaymentTerm,
        'defaultWithholdingTax': defaultWithholdingTax,
        'isWithholdingTaxIncludedBase': isWithholdingTaxIncludedBase,
      };

  factory ClientPreset.fromJson(Map<String, dynamic> json) => ClientPreset(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        departmentName: json['departmentName'] as String? ?? '',
        contactPerson: json['contactPerson'] as String? ?? '',
        honorific: json['honorific'] as String? ?? '御中',
        postalCode: json['postalCode'] as String? ?? '',
        address: json['address'] as String? ?? '',
        email: json['email'] as String? ?? '',
        defaultPaymentTerm:
            json['defaultPaymentTerm'] as String? ?? '当月末締め翌月末払い',
        defaultWithholdingTax: json['defaultWithholdingTax'] as bool? ?? true,
        isWithholdingTaxIncludedBase:
            json['isWithholdingTaxIncludedBase'] as bool? ?? false,
      );
}

/// ⚙️ 売上管理設定モデル (SalesSettings)
class SalesSettings {
  final String tenantId;
  final String userId;
  final String autoPrefixEstimate;
  final String autoPrefixInvoice;
  final String companyName;
  final String postalCode;
  final String address;
  final String phoneNumber;
  final String invoiceNumber;
  final String bankAccountInfo;
  final String? companySealId;
  final List<ClientPreset> clientPresets;

  SalesSettings({
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.autoPrefixEstimate = 'EST-',
    this.autoPrefixInvoice = 'INV-',
    this.companyName = 'SOHO LIFE 事務所',
    this.postalCode = '100-0001',
    this.address = '東京都千代田区1-1-1',
    this.phoneNumber = '03-1234-5678',
    this.invoiceNumber = 'T1234567890123',
    this.bankAccountInfo = 'みずほ銀行 東京営業所 普通 1234567 カ) ソーホーライフ',
    this.companySealId,
    List<ClientPreset>? clientPresets,
  }) : clientPresets = clientPresets ??
            [
              ClientPreset(
                id: 'CLI-01',
                name: '株式会社テックソリューションズ',
                departmentName: '開発事業部',
                contactPerson: '山田 太郎',
                honorific: '御中',
                postalCode: '101-0021',
                address: '東京都千代田区外神田2-2-2',
                email: 'yamada@tech-sol.example.com',
                defaultPaymentTerm: '当月末締め翌月末払い',
                defaultWithholdingTax: true,
              ),
            ];

  IssuerSnapshot createIssuerSnapshot() {
    return IssuerSnapshot(
      companyName: companyName,
      postalCode: postalCode,
      address: address,
      phoneNumber: phoneNumber,
      invoiceNumber: invoiceNumber,
      bankAccountInfo: bankAccountInfo,
      companySealId: companySealId,
    );
  }

  SalesSettings copyWith({
    String? tenantId,
    String? userId,
    String? autoPrefixEstimate,
    String? autoPrefixInvoice,
    String? companyName,
    String? postalCode,
    String? address,
    String? phoneNumber,
    String? invoiceNumber,
    String? bankAccountInfo,
    String? companySealId,
    List<ClientPreset>? clientPresets,
  }) {
    return SalesSettings(
      tenantId: tenantId ?? this.tenantId,
      userId: userId ?? this.userId,
      autoPrefixEstimate: autoPrefixEstimate ?? this.autoPrefixEstimate,
      autoPrefixInvoice: autoPrefixInvoice ?? this.autoPrefixInvoice,
      companyName: companyName ?? this.companyName,
      postalCode: postalCode ?? this.postalCode,
      address: address ?? this.address,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      bankAccountInfo: bankAccountInfo ?? this.bankAccountInfo,
      companySealId: companySealId ?? this.companySealId,
      clientPresets: clientPresets ?? List.from(this.clientPresets),
    );
  }

  Map<String, dynamic> toJson() => {
        'tenantId': tenantId,
        'userId': userId,
        'autoPrefixEstimate': autoPrefixEstimate,
        'autoPrefixInvoice': autoPrefixInvoice,
        'companyName': companyName,
        'postalCode': postalCode,
        'address': address,
        'phoneNumber': phoneNumber,
        'invoiceNumber': invoiceNumber,
        'bankAccountInfo': bankAccountInfo,
        'companySealId': companySealId,
        'clientPresets': clientPresets.map((c) => c.toJson()).toList(),
      };

  factory SalesSettings.fromJson(Map<String, dynamic> json) => SalesSettings(
        tenantId: json['tenantId'] as String? ?? 'default-tenant',
        userId: json['userId'] as String? ?? 'owner',
        autoPrefixEstimate: json['autoPrefixEstimate'] as String? ?? 'EST-',
        autoPrefixInvoice: json['autoPrefixInvoice'] as String? ?? 'INV-',
        companyName: json['companyName'] as String? ?? 'SOHO LIFE 事務所',
        postalCode: json['postalCode'] as String? ?? '100-0001',
        address: json['address'] as String? ?? '東京都千代田区1-1-1',
        phoneNumber: json['phoneNumber'] as String? ?? '03-1234-5678',
        invoiceNumber: json['invoiceNumber'] as String? ?? 'T1234567890123',
        bankAccountInfo: json['bankAccountInfo'] as String? ??
            'みずほ銀行 東京営業所 普通 1234567 カ) ソーホーライフ',
        companySealId: json['companySealId'] as String?,
        clientPresets: (json['clientPresets'] as List?)
            ?.map((c) => ClientPreset.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList(),
      );
}

/// 💰 販売計算計算機クラス
class SalesCalculator {
  /// 税別・税率別金額集計結果
  static Map<SalesTaxCategory, double> calculateSubtotalsByTaxCategory(
    List<SalesItem> items,
    TaxCalculationMode taxMode,
  ) {
    final Map<SalesTaxCategory, double> result = {
      SalesTaxCategory.standard10: 0.0,
      SalesTaxCategory.reduced8: 0.0,
      SalesTaxCategory.exempt0: 0.0,
    };

    for (final item in items) {
      double lineTaxExcludedAmount = item.lineAmount;
      if (taxMode == TaxCalculationMode.taxIncluded && item.taxCategory.rate > 0) {
        lineTaxExcludedAmount = (item.lineAmount / (1.0 + item.taxCategory.rate)).floorToDouble();
      }
      result[item.taxCategory] = (result[item.taxCategory] ?? 0.0) + lineTaxExcludedAmount;
    }
    return result;
  }

  /// 税率別端数処理済みの消費税合計
  static double calculateTaxAmount(
    List<SalesItem> items,
    TaxCalculationMode taxMode,
  ) {
    final subtotals = calculateSubtotalsByTaxCategory(items, taxMode);
    double totalTax = 0.0;
    subtotals.forEach((category, subtotal) {
      if (category.rate > 0) {
        totalTax += (subtotal * category.rate).floorToDouble();
      }
    });
    return totalTax;
  }

  /// 税抜合計金額
  static double calculateSubtotalAmount(
    List<SalesItem> items,
    TaxCalculationMode taxMode,
  ) {
    final subtotals = calculateSubtotalsByTaxCategory(items, taxMode);
    return subtotals.values.fold(0.0, (sum, val) => sum + val);
  }

  /// 相殺後の純税抜小計ベース源泉徴収税額
  static double calculateWithholdingTax(
    List<SalesItem> items,
    TaxCalculationMode taxMode, {
    bool isTaxIncludedBase = false,
  }) {
    double netTargetAmount = 0.0;

    for (final item in items) {
      if (!item.isWithholdingTarget) continue;

      double baseAmount = item.lineAmount;
      if (!isTaxIncludedBase && taxMode == TaxCalculationMode.taxIncluded && item.taxCategory.rate > 0) {
        baseAmount = (item.lineAmount / (1.0 + item.taxCategory.rate)).floorToDouble();
      }
      netTargetAmount += baseAmount;
    }

    if (netTargetAmount <= 0) return 0.0;

    if (netTargetAmount <= 1000000.0) {
      return (netTargetAmount * 0.1021).floorToDouble();
    } else {
      return ((netTargetAmount - 1000000.0) * 0.2042 + 102100.0).floorToDouble();
    }
  }
}
