import '../../core/models/base_record.dart';

/// 📒 消費税課税区分 Enum（共通設定 AppSettings.invoiceNumber 連動・案A）
enum TaxableBusinessType {
  auto('auto', '自動判定（登録番号に連動）'),
  exempt('exempt', '免税事業者'),
  standard('standard', '課税事業者（本則課税）'),
  twentyPercentSpecial('twentyPercentSpecial', '課税事業者（2割特例）'),
  simplified('simplified', '課税事業者（簡易課税）');

  const TaxableBusinessType(this.code, this.label);
  final String code;
  final String label;

  static TaxableBusinessType fromCode(String? code) {
    return TaxableBusinessType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxableBusinessType.auto,
    );
  }
}

/// 📒 消費税経理方式 Enum（案A：免税＝自動税込 / 課税＝自動税抜）
enum TaxAccountingMethod {
  auto('auto', '自動切替（免税:税込 / 課税:税抜）'),
  taxExcluded('taxExcluded', '税抜経理（仮受・仮払消費税を分離）'),
  taxIncluded('taxIncluded', '税込経理（消費税を本勘定に合算）');

  const TaxAccountingMethod(this.code, this.label);
  final String code;
  final String label;

  static TaxAccountingMethod fromCode(String? code) {
    return TaxAccountingMethod.values.firstWhere(
      (e) => e.code == code,
      orElse: () => TaxAccountingMethod.auto,
    );
  }
}

/// 📒 外部会計ソフト互換 CSV フォーマット種別
enum AccountingExportFormat {
  generic('generic', '汎用仕訳 CSV (SOHO LIFE 標準)'),
  yayoi('yayoi', '弥生会計 仕訳インポート形式'),
  freee('freee', 'freee会計 仕訳インポート形式'),
  moneyForward('moneyForward', 'マネーフォワード クラウド仕訳形式');

  const AccountingExportFormat(this.code, this.label);
  final String code;
  final String label;
}

/// 📒 年度別・主要BS科目期首残高モデル (FiscalYearOpeningBalance)
class FiscalYearOpeningBalance {
  final int fiscalYear; // 対象会計年度 (例: 2026)
  final double bankOpeningBalance; // 普通預金・現金 期首残高
  final double accountsReceivable; // 売掛金 期首残高
  final double prepaidTax; // 仮払税金 期首残高
  final double accountsPayable; // 未払金 期首残高
  final double officerLoan; // 役員借入金 期首残高 (未精算立替繰越)
  final double unearnedRevenue; // 前受金 期首残高
  final double depositsReceived; // 預り金 期首残高 (社保・源泉税・住民税未納分)
  final double capitalStock; // 資本金 (1人法人時)
  final bool isAutoCarriedOver; // 前年度繰越処理により自動生成されたか (true時は編集ロック)

  const FiscalYearOpeningBalance({
    required this.fiscalYear,
    this.bankOpeningBalance = 0.0,
    this.accountsReceivable = 0.0,
    this.prepaidTax = 0.0,
    this.accountsPayable = 0.0,
    this.officerLoan = 0.0,
    this.unearnedRevenue = 0.0,
    this.depositsReceived = 0.0,
    this.capitalStock = 0.0,
    this.isAutoCarriedOver = false,
  });

  /// 貸借差額から自動算出される「繰越利益剰余金（法人）」または「元入金（個人）」
  double get retainedEarningsOrProprietorCapital {
    final totalAssets = bankOpeningBalance + accountsReceivable + prepaidTax;
    final totalLiabilitiesAndCapital =
        accountsPayable +
        officerLoan +
        unearnedRevenue +
        depositsReceived +
        capitalStock;
    return totalAssets - totalLiabilitiesAndCapital;
  }

  FiscalYearOpeningBalance copyWith({
    int? fiscalYear,
    double? bankOpeningBalance,
    double? accountsReceivable,
    double? prepaidTax,
    double? accountsPayable,
    double? officerLoan,
    double? unearnedRevenue,
    double? depositsReceived,
    double? capitalStock,
    bool? isAutoCarriedOver,
  }) {
    return FiscalYearOpeningBalance(
      fiscalYear: fiscalYear ?? this.fiscalYear,
      bankOpeningBalance: bankOpeningBalance ?? this.bankOpeningBalance,
      accountsReceivable: accountsReceivable ?? this.accountsReceivable,
      prepaidTax: prepaidTax ?? this.prepaidTax,
      accountsPayable: accountsPayable ?? this.accountsPayable,
      officerLoan: officerLoan ?? this.officerLoan,
      unearnedRevenue: unearnedRevenue ?? this.unearnedRevenue,
      depositsReceived: depositsReceived ?? this.depositsReceived,
      capitalStock: capitalStock ?? this.capitalStock,
      isAutoCarriedOver: isAutoCarriedOver ?? this.isAutoCarriedOver,
    );
  }

  Map<String, dynamic> toJson() => {
    'fiscalYear': fiscalYear,
    'bankOpeningBalance': bankOpeningBalance,
    'accountsReceivable': accountsReceivable,
    'prepaidTax': prepaidTax,
    'accountsPayable': accountsPayable,
    'officerLoan': officerLoan,
    'unearnedRevenue': unearnedRevenue,
    'depositsReceived': depositsReceived,
    'capitalStock': capitalStock,
    'isAutoCarriedOver': isAutoCarriedOver,
  };

  factory FiscalYearOpeningBalance.fromJson(Map<String, dynamic> json) {
    return FiscalYearOpeningBalance(
      fiscalYear: (json['fiscalYear'] as num?)?.toInt() ?? DateTime.now().year,
      bankOpeningBalance:
          (json['bankOpeningBalance'] as num?)?.toDouble() ?? 0.0,
      accountsReceivable:
          (json['accountsReceivable'] as num?)?.toDouble() ?? 0.0,
      prepaidTax: (json['prepaidTax'] as num?)?.toDouble() ?? 0.0,
      accountsPayable: (json['accountsPayable'] as num?)?.toDouble() ?? 0.0,
      officerLoan: (json['officerLoan'] as num?)?.toDouble() ?? 0.0,
      unearnedRevenue: (json['unearnedRevenue'] as num?)?.toDouble() ?? 0.0,
      depositsReceived: (json['depositsReceived'] as num?)?.toDouble() ?? 0.0,
      capitalStock: (json['capitalStock'] as num?)?.toDouble() ?? 0.0,
      isAutoCarriedOver: json['isAutoCarriedOver'] as bool? ?? false,
    );
  }
}

/// 🔒 年度繰越ロック・再オープン監査ログ (FiscalLockAuditLog)
class FiscalLockAuditLog {
  final String id;
  final DateTime timestamp;
  final String operatorUserId;
  final int fiscalYear;
  final String action; // 'close' (繰越確定) / 'reopen' (ロック解除)
  final String reason;

  const FiscalLockAuditLog({
    required this.id,
    required this.timestamp,
    required this.operatorUserId,
    required this.fiscalYear,
    required this.action,
    required this.reason,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'operatorUserId': operatorUserId,
    'fiscalYear': fiscalYear,
    'action': action,
    'reason': reason,
  };

  factory FiscalLockAuditLog.fromJson(Map<String, dynamic> json) {
    return FiscalLockAuditLog(
      id: json['id'] as String? ?? '',
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      operatorUserId: json['operatorUserId'] as String? ?? 'owner',
      fiscalYear: (json['fiscalYear'] as num?)?.toInt() ?? DateTime.now().year,
      action: json['action'] as String? ?? 'close',
      reason: json['reason'] as String? ?? '',
    );
  }
}

/// 📒 会計決算設定モデル (AccountingSettings - BaseRecord V3 準拠)
class AccountingSettings implements BaseRecord {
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

  final int fiscalEndMonth; // 決算月 (1〜12, 個人事業主は12固定)
  final TaxableBusinessType taxableType; // 消費税課税区分 (初期値: auto)
  final TaxAccountingMethod taxAccountingMethod; // 消費税経理方式 (初期値: auto)
  final double? lastRecordedActualBankBalance; // 直近入力された実際の銀行口座残高
  final Map<int, FiscalYearOpeningBalance> openingBalancesByYear;
  final List<int> closedFiscalYears;
  final List<FiscalLockAuditLog> lockAuditLogs;

  AccountingSettings({
    this.id = 'ACC-SETTINGS-01',
    this.displayCode = 'ACC-SET',
    this.tenantId = 'default-tenant',
    this.userId = 'owner',
    this.status = ApprovalStatus.approved,
    this.createdBy = 'owner',
    this.updatedBy = 'owner',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.version = 1,
    this.isDeleted = false,
    this.fiscalEndMonth = 12,
    this.taxableType = TaxableBusinessType.auto,
    this.taxAccountingMethod = TaxAccountingMethod.auto,
    this.lastRecordedActualBankBalance,
    Map<int, FiscalYearOpeningBalance>? openingBalancesByYear,
    List<int>? closedFiscalYears,
    List<FiscalLockAuditLog>? lockAuditLogs,
  }) : createdAt = createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
       updatedAt = updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
       openingBalancesByYear = Map<int, FiscalYearOpeningBalance>.unmodifiable(
         openingBalancesByYear ?? const {},
       ),
       closedFiscalYears = List<int>.unmodifiable(
         closedFiscalYears ?? const [],
       ),
       lockAuditLogs = List<FiscalLockAuditLog>.unmodifiable(
         lockAuditLogs ?? const [],
       );

  /// 共通設定のインボイス登録番号（invoiceNumber）と組み合わせて「実効課税事業者か」を判定
  bool isEffectiveTaxable(String invoiceNumber) {
    if (taxableType == TaxableBusinessType.exempt) return false;
    if (taxableType != TaxableBusinessType.auto) return true;
    return invoiceNumber.trim().isNotEmpty;
  }

  /// 共通設定のインボイス登録番号（invoiceNumber）と組み合わせて「実効税抜経理か」を判定
  bool isEffectiveTaxExcluded(String invoiceNumber) {
    if (taxAccountingMethod == TaxAccountingMethod.taxExcluded) return true;
    if (taxAccountingMethod == TaxAccountingMethod.taxIncluded) return false;
    return isEffectiveTaxable(invoiceNumber);
  }

  /// 指定年度の期首残高を取得（未設定時は0円デフォルトを返却）
  FiscalYearOpeningBalance getOpeningBalanceForYear(int fiscalYear) {
    return openingBalancesByYear[fiscalYear] ??
        FiscalYearOpeningBalance(fiscalYear: fiscalYear);
  }

  /// 指定年度が繰越確定ロック済みか
  bool isFiscalYearClosed(int fiscalYear) =>
      closedFiscalYears.contains(fiscalYear);
  AccountingSettings copyWith({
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
    int? fiscalEndMonth,
    TaxableBusinessType? taxableType,
    TaxAccountingMethod? taxAccountingMethod,
    double? lastRecordedActualBankBalance,
    bool clearActualBankBalance = false,
    Map<int, FiscalYearOpeningBalance>? openingBalancesByYear,
    List<int>? closedFiscalYears,
    List<FiscalLockAuditLog>? lockAuditLogs,
  }) {
    return AccountingSettings(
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
      fiscalEndMonth: fiscalEndMonth ?? this.fiscalEndMonth,
      taxableType: taxableType ?? this.taxableType,
      taxAccountingMethod: taxAccountingMethod ?? this.taxAccountingMethod,
      lastRecordedActualBankBalance: clearActualBankBalance
          ? null
          : (lastRecordedActualBankBalance ??
                this.lastRecordedActualBankBalance),
      openingBalancesByYear:
          openingBalancesByYear ?? this.openingBalancesByYear,
      closedFiscalYears: closedFiscalYears ?? this.closedFiscalYears,
      lockAuditLogs: lockAuditLogs ?? this.lockAuditLogs,
    );
  }

  Map<String, dynamic> toJson() {
    final balancesJson = <String, dynamic>{};
    openingBalancesByYear.forEach((year, bal) {
      balancesJson[year.toString()] = bal.toJson();
    });
    return {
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
      'fiscalEndMonth': fiscalEndMonth,
      'taxableType': taxableType.code,
      'taxAccountingMethod': taxAccountingMethod.code,
      'lastRecordedActualBankBalance': lastRecordedActualBankBalance,
      'openingBalancesByYear': balancesJson,
      'closedFiscalYears': closedFiscalYears,
      'lockAuditLogs': lockAuditLogs.map((l) => l.toJson()).toList(),
    };
  }

  factory AccountingSettings.fromJson(Map<String, dynamic> json) {
    final rawBalances =
        json['openingBalancesByYear'] as Map<String, dynamic>? ?? {};
    final parsedBalances = <int, FiscalYearOpeningBalance>{};
    rawBalances.forEach((key, value) {
      final y = int.tryParse(key);
      if (y != null && value is Map) {
        parsedBalances[y] = FiscalYearOpeningBalance.fromJson(
          Map<String, dynamic>.from(value),
        );
      }
    });

    return AccountingSettings(
      id: json['id'] as String? ?? 'ACC-SETTINGS-01',
      displayCode: json['displayCode'] as String? ?? 'ACC-SET',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      fiscalEndMonth: (json['fiscalEndMonth'] as num?)?.toInt() ?? 12,
      taxableType: TaxableBusinessType.fromCode(json['taxableType'] as String?),
      taxAccountingMethod: TaxAccountingMethod.fromCode(
        json['taxAccountingMethod'] as String?,
      ),
      lastRecordedActualBankBalance:
          (json['lastRecordedActualBankBalance'] as num?)?.toDouble(),
      openingBalancesByYear: parsedBalances,
      closedFiscalYears:
          (json['closedFiscalYears'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      lockAuditLogs:
          (json['lockAuditLogs'] as List<dynamic>?)
              ?.map(
                (e) => FiscalLockAuditLog.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList() ??
          const [],
    );
  }
}

/// 📒 特例ダイレクト仕訳・振替伝票モデル (ManualJournalEntry - BaseRecord V3 準拠)
class ManualJournalEntry implements BaseRecord {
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
  final String debitAccount;
  final double debitAmount;
  final String creditAccount;
  final double creditAmount;
  final String taxCategory; // '10%', '8%', '非課税', '対象外'
  final String description;
  final bool isClosingAdjustment;

  ManualJournalEntry({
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
    required this.debitAccount,
    required this.debitAmount,
    required this.creditAccount,
    required this.creditAmount,
    this.taxCategory = '対象外',
    required this.description,
    this.isClosingAdjustment = false,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  ManualJournalEntry copyWith({
    String? displayCode,
    ApprovalStatus? status,
    String? updatedBy,
    DateTime? updatedAt,
    int? version,
    bool? isDeleted,
    DateTime? date,
    String? debitAccount,
    double? debitAmount,
    String? creditAccount,
    double? creditAmount,
    String? taxCategory,
    String? description,
    bool? isClosingAdjustment,
  }) {
    return ManualJournalEntry(
      id: id,
      displayCode: displayCode ?? this.displayCode,
      tenantId: tenantId,
      userId: userId,
      status: status ?? this.status,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      version: version ?? (this.version + 1),
      isDeleted: isDeleted ?? this.isDeleted,
      date: date ?? this.date,
      debitAccount: debitAccount ?? this.debitAccount,
      debitAmount: debitAmount ?? this.debitAmount,
      creditAccount: creditAccount ?? this.creditAccount,
      creditAmount: creditAmount ?? this.creditAmount,
      taxCategory: taxCategory ?? this.taxCategory,
      description: description ?? this.description,
      isClosingAdjustment: isClosingAdjustment ?? this.isClosingAdjustment,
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
    'debitAccount': debitAccount,
    'debitAmount': debitAmount,
    'creditAccount': creditAccount,
    'creditAmount': creditAmount,
    'taxCategory': taxCategory,
    'description': description,
    'isClosingAdjustment': isClosingAdjustment,
  };

  factory ManualJournalEntry.fromJson(Map<String, dynamic> json) {
    return ManualJournalEntry(
      id: json['id'] as String? ?? '',
      displayCode: json['displayCode'] as String? ?? 'JRN-000000-01',
      tenantId: json['tenantId'] as String? ?? 'default-tenant',
      userId: json['userId'] as String? ?? 'owner',
      status: ApprovalStatus.fromCode(json['status'] as String?),
      createdBy: json['createdBy'] as String? ?? 'owner',
      updatedBy: json['updatedBy'] as String? ?? 'owner',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      version: (json['version'] as num?)?.toInt() ?? 1,
      isDeleted: json['isDeleted'] as bool? ?? false,
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      debitAccount: json['debitAccount'] as String? ?? '支払手数料',
      debitAmount: (json['debitAmount'] as num?)?.toDouble() ?? 0.0,
      creditAccount: json['creditAccount'] as String? ?? '普通預金',
      creditAmount: (json['creditAmount'] as num?)?.toDouble() ?? 0.0,
      taxCategory: json['taxCategory'] as String? ?? '対象外',
      description: json['description'] as String? ?? '',
      isClosingAdjustment: json['isClosingAdjustment'] as bool? ?? false,
    );
  }
}

/// 📒 統合仕訳アイテムモデル (LedgerEntry)
class LedgerEntry {
  final String id;
  final DateTime date;
  final String debitAccount;
  final double debitAmount;
  final String creditAccount;
  final double creditAmount;
  final String description;
  final String taxCategory;
  final String sourceModule; // 'sales', 'expense', 'payroll', 'tax', 'manual'
  final bool isReversal;

  const LedgerEntry({
    required this.id,
    required this.date,
    required this.debitAccount,
    required this.debitAmount,
    required this.creditAccount,
    required this.creditAmount,
    required this.description,
    required this.taxCategory,
    required this.sourceModule,
    this.isReversal = false,
  });
}

/// 📊 閲覧専用通帳ビュー 1ヶ月行モデル (MonthlyPassbookRow)
class MonthlyPassbookRow {
  final int year;
  final int month;
  final double openingBalance;
  final double depositTotal; // 入金合計（普通預金借方）
  final double withdrawalTotal; // 出金合計（普通預金貸方）
  final double closingBalance; // 月末残高

  const MonthlyPassbookRow({
    required this.year,
    required this.month,
    required this.openingBalance,
    required this.depositTotal,
    required this.withdrawalTotal,
    required this.closingBalance,
  });
}

/// 📊 決算書（PL/BS）集計結果モデル (FinancialStatements)
class FinancialStatements {
  final double totalSales;
  final double totalExpenses;
  final double totalPayroll;
  final double nonOperatingNet;
  final double corporateTaxes;
  final double netIncome; // 当期純利益
  final Map<String, double> plExpenseBreakdown; // 経費科目別内訳
  final Map<String, double> bsAssets; // 資産の部科目別期末残高
  final Map<String, double> bsLiabilities; // 負債の部科目別期末残高
  final Map<String, double> bsEquity; // 純資産の部科目別期末残高
  final double totalAssets;
  final double totalLiabilitiesAndEquity;
  final FiscalYearOpeningBalance nextYearOpeningBalance; // 翌期繰越用自動生成残高

  const FinancialStatements({
    required this.totalSales,
    required this.totalExpenses,
    required this.totalPayroll,
    required this.nonOperatingNet,
    required this.corporateTaxes,
    required this.netIncome,
    required this.plExpenseBreakdown,
    required this.bsAssets,
    required this.bsLiabilities,
    required this.bsEquity,
    required this.totalAssets,
    required this.totalLiabilitiesAndEquity,
    required this.nextYearOpeningBalance,
  });

  bool get isBalanced => (totalAssets - totalLiabilitiesAndEquity).abs() < 1.0;
}
