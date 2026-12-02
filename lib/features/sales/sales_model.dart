import 'package:intl/intl.dart';

/// 🏢 全データモデル共通基底インターフェース (spec_core-v4.md BaseRecord 準拠)
enum ApprovalStatus {
  draft('draft', '下書き'),
  pending('pending', '申請中'),
  approved('approved', '承認済'),
  rejected('rejected', '差戻し');

  const ApprovalStatus(this.code, this.label);
  final String code;
  final String label;

  factory ApprovalStatus.fromCode(String? code) {
    return ApprovalStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ApprovalStatus.approved,
    );
  }
}

abstract class BaseRecord {
  String get id; // 内部主キー (UUID v4 等)
  String get displayCode; // 画面表示用シリアル (例: INV-20261201-01)
  String get tenantId; // 組織・会社ID
  String get userId; // 対象ユーザーID
  ApprovalStatus get status; // 承認状態
  String get createdBy; // 作成者ID
  String get updatedBy; // 最終更新者ID
  DateTime get createdAt; // 作成日時 (ISO8601)
  DateTime get updatedAt; // 更新日時 (ISO8601)
  int get version; // 楽観的ロック用バージョン
  bool get isDeleted; // 論理削除フラグ
}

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

  factory SalesStatus.fromCode(String? code) {
    return SalesStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => SalesStatus.estimated,
    );
  }

  /// 取消ボタン（赤伝・取消仕訳作成）を表示可能なポジションか
  bool get isCancellable => this == SalesStatus.billed || this == SalesStatus.received;

  /// 会計仕訳が起票されているステータスか
  bool get hasAccountingEntry =>
      this == SalesStatus.billed ||
      this == SalesStatus.received ||
      this == SalesStatus.cancelled ||
      this == SalesStatus.badDebt;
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

  factory SalesTaxCategory.fromCode(String? code) {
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

  factory TaxCalculationMode.fromCode(String? code) {
    return TaxCalculationMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxCalculationMode.taxExcluded,
    );
  }
}

/// 💰 通貨 Enum (将来外貨拡張対応枠組み)
enum CurrencyType {
  jpy('JPY', '¥'),
  usd('USD', r'$');

  const CurrencyType(this.code, this.symbol);
  final String code;
  final String symbol;

  factory CurrencyType.fromCode(String? code) {
    return CurrencyType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => CurrencyType.jpy,
    );
  }
}

/// 💳 振込手数料負担区分
enum TransferFeeBearType {
  buyer('buyer', '当方負担 (先方振込額から差引)'),
  seller('seller', '先方負担 (満額着金想定)');

  const TransferFeeBearType(this.code, this.label);
  final String code;
  final String label;

  factory TransferFeeBearType.fromCode(String? code) {
    return TransferFeeBearType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TransferFeeBearType.buyer,
    );
  }
}

/// 📄 販売明細行モデル (複数案件合算・出精値引き行・源泉徴収対応)
class SalesItem {
  final String id; // 行UUID
  final String? taskPresetId; // 勤怠案件プリセットID (採算分析リンク用)
  final String itemName; // 品目・作業内容
  final double quantity; // 数量・工数
  final String unit; // 単位 (式, 時間, 件, 月 等)
  final double unitPrice; // 単価 (値引き時はマイナス値)
  final SalesTaxCategory taxCategory; // 消費税区分 (10% / 8% / 0%)
  final bool isWithholdingTarget; // 源泉徴収対象行フラグ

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

  /// 行金額 (端数切り捨て)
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

/// 🏢 発行者情報スナップショット (帳票PDF自社欄再現用テキスト凍結データ)
class IssuerSnapshot {
  final String companyName; // 当時の会社名 / 屋号
  final String postalCode; // 郵便番号
  final String address; // 所在地
  final String phoneNumber; // 電話番号
  final String invoiceNumber; // 適格請求書発行事業者登録番号 (T+13桁)
  final String bankAccountInfo; // 振込先口座情報テキスト
  final String? companySealId; // 当時の印影画像参照ID (null時は印影枠非表示)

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

/// 🏢 取引先情報スナップショット (帳票PDF宛先欄再現用テキスト凍結データ)
class ClientSnapshot {
  final String clientId; // 元の取引先マスタID (スポット宛先時は 'spot' または '')
  final String clientName; // 当時の会社名 / 屋号・個人名
  final String departmentName; // 部署名・役職名
  final String contactPerson; // 担当者名
  final String honorific; // 敬称 ('御中' / '様')
  final String postalCode; // 当時の郵便番号
  final String address; // 当時の所在地
  final String email; // 送信先メールアドレス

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

  /// マスタ紐付け済みか（スポット宛先でないか）の判定（再取得ボタン活性制御用）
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
        clientId: json['clientId'] as String? ?? 'spot',
        clientName: json['clientName'] as String? ?? '',
        departmentName: json['departmentName'] as String? ?? '',
        contactPerson: json['contactPerson'] as String? ?? '',
        honorific: json['honorific'] as String? ?? '御中',
        postalCode: json['postalCode'] as String? ?? '',
        address: json['address'] as String? ?? '',
        email: json['email'] as String? ?? '',
      );
}

/// 🏢 取引先マスタモデル (ClientPreset)
class ClientPreset {
  final String id;
  final String name;
  final String departmentName;
  final String contactPerson;
  final String honorific;
  final String postalCode;
  final String address;
  final String email;
  final String defaultPaymentTerm; // 例: '当月末締め翌月末払い'
  final TransferFeeBearType transferFeeBearType;
  final bool defaultWithholdingTax; // 初期源泉徴収フラグ
  final bool isDeleted;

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
    this.transferFeeBearType = TransferFeeBearType.buyer,
    this.defaultWithholdingTax = false,
    this.isDeleted = false,
  });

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
    TransferFeeBearType? transferFeeBearType,
    bool? defaultWithholdingTax,
    bool? isDeleted,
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
      transferFeeBearType: transferFeeBearType ?? this.transferFeeBearType,
      defaultWithholdingTax: defaultWithholdingTax ?? this.defaultWithholdingTax,
      isDeleted: isDeleted ?? this.isDeleted,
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
        'transferFeeBearType': transferFeeBearType.code,
        'defaultWithholdingTax': defaultWithholdingTax,
        'isDeleted': isDeleted,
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
        defaultPaymentTerm: json['defaultPaymentTerm'] as String? ?? '当月末締め翌月末払い',
        transferFeeBearType: TransferFeeBearType.fromCode(json['transferFeeBearType'] as String?),
        defaultWithholdingTax: json['defaultWithholdingTax'] as bool? ?? false,
        isDeleted: json['isDeleted'] as bool? ?? false,
      );
}

/// 📅 複数月契約（月またぎ展開）の紐付け情報
class ContractGroupInfo {
  final String contractGroupId; // 親契約グループUUID（全月共通）
  final int installmentIndex; // 第何回（例: 1, 2, 3）
  final int totalInstallments; // 総回数（例: 3）
  final double totalContractAmount; // 契約全体の総額（参考表示用）

  ContractGroupInfo({
    required this.contractGroupId,
    required this.installmentIndex,
    required this.totalInstallments,
    required this.totalContractAmount,
  });

  String get progressLabel => '$installmentIndex/$totalInstallments回目';

  Map<String, dynamic> toJson() => {
        'contractGroupId': contractGroupId,
        'installmentIndex': installmentIndex,
        'totalInstallments': totalInstallments,
        'totalContractAmount': totalContractAmount,
      };

  factory ContractGroupInfo.fromJson(Map<String, dynamic> json) => ContractGroupInfo(
        contractGroupId: json['contractGroupId'] as String? ?? '',
        installmentIndex: json['installmentIndex'] as int? ?? 1,
        totalInstallments: json['totalInstallments'] as int? ?? 1,
        totalContractAmount: (json['totalContractAmount'] as num?)?.toDouble() ?? 0.0,
      );
}

/// 💳 一部入金・着金履歴モデル (分割入金消込・各回実発生ベース仕訳対応)
class SalesPaymentEntry {
  final String id; // 入金履歴UUID
  final DateTime paidDate; // 着金日
  final double receivedAmount; // 口座着金額
  final double withholdingTaxAmount; // この着金時に天引きされた源泉徴収税額
  final double transferFee; // この着金時に差し引かれた振込手数料
  final double discountAdjustment; // 出精値引き・雑損失調整額
  final String? memo; // メモ

  SalesPaymentEntry({
    required this.id,
    required this.paidDate,
    required this.receivedAmount,
    this.withholdingTaxAmount = 0.0,
    this.transferFee = 0.0,
    this.discountAdjustment = 0.0,
    this.memo,
  });

  /// この着金回で消し込まれた売掛金総額 (元本ベース)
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

  factory SalesPaymentEntry.fromJson(Map<String, dynamic> json) => SalesPaymentEntry(
        id: json['id'] as String? ?? '',
        paidDate: json['paidDate'] != null
            ? DateTime.tryParse(json['paidDate'] as String) ?? DateTime.now()
            : DateTime.now(),
        receivedAmount: (json['receivedAmount'] as num?)?.toDouble() ?? 0.0,
        withholdingTaxAmount: (json['withholdingTaxAmount'] as num?)?.toDouble() ?? 0.0,
        transferFee: (json['transferFee'] as num?)?.toDouble() ?? 0.0,
        discountAdjustment: (json['discountAdjustment'] as num?)?.toDouble() ?? 0.0,
        memo: json['memo'] as String?,
      );
}

/// 🔒 販売監査ログ (電帳法・billed以降確定後の不可逆スナップショット)
class SalesAuditLog {
  final String id; // ログUUID
  final DateTime timestamp; // 操作日時
  final String operatorUserId; // 操作者ユーザーID
  final String action; // 'confirmBill' / 'update' / 'statusChange' / 'cancel' / 'badDebt' / 'softDelete'
  final Map<String, dynamic> snapshotBefore; // 変更前レコード全体JSON (明細・発行者・取引先情報含む)
  final String? reason; // 訂正・取消・貸倒理由メモ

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
        action: json['action'] as String? ?? 'update',
        snapshotBefore: Map<String, dynamic>.from(json['snapshotBefore'] as Map? ?? {}),
        reason: json['reason'] as String?,
      );
}

/// 💰 販売・売上明細モデル (SalesRecord - BaseRecord V3 準拠)
class SalesRecord implements BaseRecord {
  @override
  final String id; // 内部UUID
  @override
  final String displayCode; // 管理コード (例: INV-20261201-01)
  @override
  final String tenantId; // 組織ID
  @override
  final String userId; // 所有ユーザーID
  @override
  final ApprovalStatus status; // 承認ステータス
  @override
  final String createdBy; // 作成者ID
  @override
  final String updatedBy; // 最終更新者ID
  @override
  final DateTime createdAt; // 作成日時
  @override
  final DateTime updatedAt; // 最終更新日時
  @override
  final int version; // バージョン番号
  @override
  final bool isDeleted; // 論理削除フラグ

  final String clientId; // 取引先ID (集計インデックス用、スポット時は 'spot')
  final ClientSnapshot clientSnapshot; // 取引先情報スナップショット (帳票宛先再現用)
  final String title; // 件名・案件タイトル
  final List<SalesItem> items; // 複数明細行リスト
  final TaxCalculationMode taxMode; // 外税 / 内税モード

  // 契約紐付け情報 (単発時は null)
  final ContractGroupInfo? contractGroupInfo; // 複数月分割契約グループ情報
  final String? recurringMasterId; // 定期売上マスタID (毎月同額自動起票時)

  // 集計スナップショット金額
  final double subtotalAmount; // 税抜合計金額
  final double taxAmount; // 消費税合計金額 (税率別集計端数処理済)
  final double withholdingTaxAmount; // 源泉徴収税予定額 (純税抜小計ベース自動天引き計算)
  final double totalClaimAmount; // 最終差引請求額 (税抜 + 消費税 - 源泉徴収予定額)

  // 外貨対応枠組み (初期は JPY / 1.0 固定)
  final CurrencyType currency; // 通貨 (JPY / USD)
  final double exchangeRate; // 請求時為替レート
  final double amountInBaseCurrency; // 円換算確定額 (JPY)
  final double exchangeGainLoss; // 着金時為替差損益 (JPY)

  // 日付・消込・ステータス
  final String billingMonth; // 計上対象月 (YYYY-MM)
  final DateTime issueDate; // 見積日 / 請求書発行日
  final DateTime expectedPayDate; // 後ろ倒し補正後入金予定日
  final List<SalesPaymentEntry> paymentHistory; // 入金履歴 (一部入金・分割消込対応)
  final DateTime? actualPayDate; // 最終着金日
  final double actualReceivedAmount; // 累計口座着金額
  final double transferFee; // 累計振込手数料
  final SalesStatus salesStatus; // 6ステップステータス
  final DateTime? cancelledAt; // 取消日 / 貸倒日 (赤伝・貸倒仕訳起票日・操作日原則・過年度ロック対象)

  // 帳票再現・監査履歴
  final IssuerSnapshot? issuerSnapshot; // 発行時点の自社情報・印影参照スナップショット
  final List<SalesAuditLog> auditLogs; // billed以降確定後の不可逆監査履歴
  final String? memo; // 備考・帳票記載メモ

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
    this.contractGroupInfo,
    this.recurringMasterId,
    double? subtotalAmount,
    double? taxAmount,
    double? withholdingTaxAmount,
    double? totalClaimAmount,
    this.currency = CurrencyType.jpy,
    this.exchangeRate = 1.0,
    double? amountInBaseCurrency,
    this.exchangeGainLoss = 0.0,
    required this.billingMonth,
    required this.issueDate,
    required this.expectedPayDate,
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
        paymentHistory = paymentHistory ?? [],
        auditLogs = auditLogs ?? [],
        subtotalAmount = subtotalAmount ?? calculateSubtotal(items, taxMode),
        taxAmount = taxAmount ?? calculateTaxAmount(items, taxMode),
        withholdingTaxAmount = withholdingTaxAmount ?? calculateWithholdingTaxAmount(items, taxMode),
        totalClaimAmount = totalClaimAmount ??
            calculateTotalClaim(items, taxMode),
        amountInBaseCurrency = amountInBaseCurrency ??
            ((currency == CurrencyType.usd)
                ? (totalClaimAmount ?? calculateTotalClaim(items, taxMode)) * exchangeRate
                : (totalClaimAmount ?? calculateTotalClaim(items, taxMode)));

  /// 累計消込済み売掛金総額 (元本ベース)
  double get totalSettledReceivableAmount {
    double total = 0.0;
    for (final p in paymentHistory) {
      total += p.totalSettledReceivable;
    }
    return total;
  }

  /// 残売掛金 (未回収残高)
  double get remainingReceivableBalance => (totalClaimAmount - totalSettledReceivableAmount).clamp(0.0, double.infinity);

  /// 完済しているか
  bool get isFullyPaid => remainingReceivableBalance <= 0 && paymentHistory.isNotEmpty;

  /// 税抜小計計算 (内税時は税率で割り戻し)
  static double calculateSubtotal(List<SalesItem> items, TaxCalculationMode mode) {
    double sum = 0.0;
    for (final item in items) {
      final lineRaw = item.lineAmount;
      if (mode == TaxCalculationMode.taxIncluded && item.taxCategory.rate > 0) {
        sum += (lineRaw / (1.0 + item.taxCategory.rate)).floorToDouble();
      } else {
        sum += lineRaw;
      }
    }
    return sum;
  }

  /// 税率別端数処理 (1回切り捨て) 消費税額計算
  static double calculateTaxAmount(List<SalesItem> items, TaxCalculationMode mode) {
    Map<SalesTaxCategory, double> rateSubtotals = {};
    for (final item in items) {
      final lineRaw = item.lineAmount;
      double netAmount = lineRaw;
      if (mode == TaxCalculationMode.taxIncluded && item.taxCategory.rate > 0) {
        netAmount = (lineRaw / (1.0 + item.taxCategory.rate)).floorToDouble();
      }
      rateSubtotals[item.taxCategory] = (rateSubtotals[item.taxCategory] ?? 0.0) + netAmount;
    }

    double totalTax = 0.0;
    rateSubtotals.forEach((cat, netSubtotal) {
      if (cat.rate > 0) {
        totalTax += (netSubtotal * cat.rate).floorToDouble();
      }
    });
    return totalTax;
  }

  /// 純税抜小計ベース 源泉徴収税額計算 (復興特別所得税含む)
  static double calculateWithholdingTaxAmount(List<SalesItem> items, TaxCalculationMode mode) {
    double withholdingNetSubtotal = 0.0;
    for (final item in items) {
      if (!item.isWithholdingTarget) continue;
      final lineRaw = item.lineAmount;
      double netAmount = lineRaw;
      if (mode == TaxCalculationMode.taxIncluded && item.taxCategory.rate > 0) {
        netAmount = (lineRaw / (1.0 + item.taxCategory.rate)).floorToDouble();
      }
      withholdingNetSubtotal += netAmount;
    }

    if (withholdingNetSubtotal <= 0) return 0.0;

    if (withholdingNetSubtotal <= 1000000) {
      return (withholdingNetSubtotal * 0.1021).floorToDouble();
    } else {
      final excess = withholdingNetSubtotal - 1000000;
      return ((excess * 0.2042) + 102100).floorToDouble();
    }
  }

  /// 最終差引請求額 (税抜 + 消費税 - 源泉徴収予定額)
  static double calculateTotalClaim(List<SalesItem> items, TaxCalculationMode mode) {
    final sub = calculateSubtotal(items, mode);
    final tax = calculateTaxAmount(items, mode);
    final withTax = calculateWithholdingTaxAmount(items, mode);
    return sub + tax - withTax;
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
    ContractGroupInfo? contractGroupInfo,
    String? recurringMasterId,
    double? subtotalAmount,
    double? taxAmount,
    double? withholdingTaxAmount,
    double? totalClaimAmount,
    CurrencyType? currency,
    double? exchangeRate,
    double? amountInBaseCurrency,
    double? exchangeGainLoss,
    String? billingMonth,
    DateTime? issueDate,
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
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      clientId: clientId ?? this.clientId,
      clientSnapshot: clientSnapshot ?? this.clientSnapshot,
      title: title ?? this.title,
      items: items ?? List.from(this.items),
      taxMode: taxMode ?? this.taxMode,
      contractGroupInfo: contractGroupInfo ?? this.contractGroupInfo,
      recurringMasterId: recurringMasterId ?? this.recurringMasterId,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      withholdingTaxAmount: withholdingTaxAmount ?? this.withholdingTaxAmount,
      totalClaimAmount: totalClaimAmount ?? this.totalClaimAmount,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      amountInBaseCurrency: amountInBaseCurrency ?? this.amountInBaseCurrency,
      exchangeGainLoss: exchangeGainLoss ?? this.exchangeGainLoss,
      billingMonth: billingMonth ?? this.billingMonth,
      issueDate: issueDate ?? this.issueDate,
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
        'contractGroupInfo': contractGroupInfo?.toJson(),
        'recurringMasterId': recurringMasterId,
        'subtotalAmount': subtotalAmount,
        'taxAmount': taxAmount,
        'withholdingTaxAmount': withholdingTaxAmount,
        'totalClaimAmount': totalClaimAmount,
        'currency': currency.code,
        'exchangeRate': exchangeRate,
        'amountInBaseCurrency': amountInBaseCurrency,
        'exchangeGainLoss': exchangeGainLoss,
        'billingMonth': billingMonth,
        'issueDate': issueDate.toIso8601String(),
        'expectedPayDate': expectedPayDate.toIso8601String(),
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

  factory SalesRecord.fromJson(Map<String, dynamic> json) {
    final itemsList = (json['items'] as List?)
            ?.map((i) => SalesItem.fromJson(Map<String, dynamic>.from(i as Map)))
            .toList() ??
        [];
    final taxMode = TaxCalculationMode.fromCode(json['taxMode'] as String?);

    return SalesRecord(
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
      items: itemsList,
      taxMode: taxMode,
      contractGroupInfo: json['contractGroupInfo'] != null
          ? ContractGroupInfo.fromJson(Map<String, dynamic>.from(json['contractGroupInfo'] as Map))
          : null,
      recurringMasterId: json['recurringMasterId'] as String?,
      subtotalAmount: (json['subtotalAmount'] as num?)?.toDouble(),
      taxAmount: (json['taxAmount'] as num?)?.toDouble(),
      withholdingTaxAmount: (json['withholdingTaxAmount'] as num?)?.toDouble(),
      totalClaimAmount: (json['totalClaimAmount'] as num?)?.toDouble(),
      currency: CurrencyType.fromCode(json['currency'] as String?),
      exchangeRate: (json['exchangeRate'] as num?)?.toDouble() ?? 1.0,
      amountInBaseCurrency: (json['amountInBaseCurrency'] as num?)?.toDouble(),
      exchangeGainLoss: (json['exchangeGainLoss'] as num?)?.toDouble() ?? 0.0,
      billingMonth: json['billingMonth'] as String? ?? DateFormat('yyyy-MM').format(DateTime.now()),
      issueDate: json['issueDate'] != null
          ? DateTime.tryParse(json['issueDate'] as String) ?? DateTime.now()
          : DateTime.now(),
      expectedPayDate: json['expectedPayDate'] != null
          ? DateTime.tryParse(json['expectedPayDate'] as String) ?? DateTime.now()
          : DateTime.now(),
      paymentHistory: (json['paymentHistory'] as List?)
              ?.map((p) => SalesPaymentEntry.fromJson(Map<String, dynamic>.from(p as Map)))
              .toList() ??
          [],
      actualPayDate: json['actualPayDate'] != null
          ? DateTime.tryParse(json['actualPayDate'] as String)
          : null,
      actualReceivedAmount: (json['actualReceivedAmount'] as num?)?.toDouble() ?? 0.0,
      transferFee: (json['transferFee'] as num?)?.toDouble() ?? 0.0,
      salesStatus: SalesStatus.fromCode(json['salesStatus'] as String?),
      cancelledAt: json['cancelledAt'] != null
          ? DateTime.tryParse(json['cancelledAt'] as String)
          : null,
      issuerSnapshot: json['issuerSnapshot'] != null
          ? IssuerSnapshot.fromJson(Map<String, dynamic>.from(json['issuerSnapshot'] as Map))
          : null,
      auditLogs: (json['auditLogs'] as List?)
              ?.map((a) => SalesAuditLog.fromJson(Map<String, dynamic>.from(a as Map)))
              .toList() ??
          [],
      memo: json['memo'] as String?,
    );
  }
}

/// 📅 定期売上マスタモデル (RecurringSalesMaster - 毎月同額自動起票用)
class RecurringSalesMaster implements BaseRecord {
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

  final String title; // 契約件名
  final String clientId; // 取引先ID
  final ClientSnapshot clientSnapshot; // 取引先スナップショット
  final List<SalesItem> items; // 明細行テンプレート
  final TaxCalculationMode taxMode; // 外税/内税
  final int issueDay; // 毎月起票日 (1〜28)
  final bool isMonthEnd; // 当月末日フラグ
  final SalesStatus initialStatus; // 起票時初期ステータス (ordered / billed)
  final bool isActive; // 有効スイッチ
  final DateTime? lastCreatedMonth; // 最終起票年月

  RecurringSalesMaster({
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
    required this.title,
    required this.clientId,
    required this.clientSnapshot,
    required this.items,
    this.taxMode = TaxCalculationMode.taxExcluded,
    this.issueDay = 1,
    this.isMonthEnd = false,
    this.initialStatus = SalesStatus.ordered,
    this.isActive = true,
    this.lastCreatedMonth,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();


  RecurringSalesMaster copyWith({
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
    String? clientId,
    ClientSnapshot? clientSnapshot,
    List<SalesItem>? items,
    TaxCalculationMode? taxMode,
    int? issueDay,
    bool? isMonthEnd,
    SalesStatus? initialStatus,
    bool? isActive,
    DateTime? lastCreatedMonth,
  }) {
    return RecurringSalesMaster(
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
      title: title ?? this.title,
      clientId: clientId ?? this.clientId,
      clientSnapshot: clientSnapshot ?? this.clientSnapshot,
      items: items ?? List.from(this.items),
      taxMode: taxMode ?? this.taxMode,
      issueDay: issueDay ?? this.issueDay,
      isMonthEnd: isMonthEnd ?? this.isMonthEnd,
      initialStatus: initialStatus ?? this.initialStatus,
      isActive: isActive ?? this.isActive,
      lastCreatedMonth: lastCreatedMonth ?? this.lastCreatedMonth,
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
        'clientId': clientId,
        'clientSnapshot': clientSnapshot.toJson(),
        'items': items.map((i) => i.toJson()).toList(),
        'taxMode': taxMode.code,
        'issueDay': issueDay,
        'isMonthEnd': isMonthEnd,
        'initialStatus': initialStatus.code,
        'isActive': isActive,
        'lastCreatedMonth': lastCreatedMonth?.toIso8601String(),
      };

  factory RecurringSalesMaster.fromJson(Map<String, dynamic> json) => RecurringSalesMaster(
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
        title: json['title'] as String? ?? '',
        clientId: json['clientId'] as String? ?? 'spot',
        clientSnapshot: ClientSnapshot.fromJson(
          Map<String, dynamic>.from(json['clientSnapshot'] as Map? ?? {}),
        ),
        items: (json['items'] as List?)
                ?.map((i) => SalesItem.fromJson(Map<String, dynamic>.from(i as Map)))
                .toList() ??
            [],
        taxMode: TaxCalculationMode.fromCode(json['taxMode'] as String?),
        issueDay: json['issueDay'] as int? ?? 1,
        isMonthEnd: json['isMonthEnd'] as bool? ?? false,
        initialStatus: SalesStatus.fromCode(json['initialStatus'] as String?),
        isActive: json['isActive'] as bool? ?? true,
        lastCreatedMonth: json['lastCreatedMonth'] != null
            ? DateTime.tryParse(json['lastCreatedMonth'] as String)
            : null,
      );
}

/// ⚙️ 売上管理設定モデル (SalesSettings)
class SalesSettings {
  final String tenantId;
  final String userId;
  final String autoPrefix; // 管理コードプレフィックス (SAL-)
  final String companyName;
  final String postalCode;
  final String address;
  final String phoneNumber;
  final String invoiceNumber;
  final String bankAccountInfo;
  final String? companySealId; // 透過PNG印影参照ID
  final List<ClientPreset> clientPresets; // 取引先マスタ

  SalesSettings({
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.autoPrefix = 'SAL-',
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
    String? autoPrefix,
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
      autoPrefix: autoPrefix ?? this.autoPrefix,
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
        'autoPrefix': autoPrefix,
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
        autoPrefix: json['autoPrefix'] as String? ?? 'SAL-',
        companyName: json['companyName'] as String? ?? 'SOHO LIFE 事務所',
        postalCode: json['postalCode'] as String? ?? '100-0001',
        address: json['address'] as String? ?? '東京都千代田区1-1-1',
        phoneNumber: json['phoneNumber'] as String? ?? '03-1234-5678',
        invoiceNumber: json['invoiceNumber'] as String? ?? 'T1234567890123',
        bankAccountInfo: json['bankAccountInfo'] as String? ?? 'みずほ銀行 東京営業所 普通 1234567 カ) ソーホーライフ',
        companySealId: json['companySealId'] as String?,
        clientPresets: (json['clientPresets'] as List?)
            ?.map((c) => ClientPreset.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList(),
      );
}
