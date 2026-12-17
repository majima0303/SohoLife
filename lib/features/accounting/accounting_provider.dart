import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/base_record.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../expense/expense_provider.dart';
import '../payroll/payroll_provider.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_provider.dart';
import '../tax_payment/tax_payment_provider.dart';
import 'accounting_model.dart';
import 'accounting_repository.dart';
import 'services/accounting_pdf_service.dart';
import 'services/ledger_synthesis_service.dart';

/// 📒 仕訳合成サービス Provider
final ledgerSynthesisServiceProvider = Provider<LedgerSynthesisService>((ref) {
  return const LedgerSynthesisService();
});

/// 📄 会計帳票 PDF 生成サービス Provider
final accountingPdfServiceProvider = Provider<AccountingPdfService>((ref) {
  return const AccountingPdfService();
});

/// 📒 詳細画面：選択中の対象年度 Provider
final selectedAccountingFiscalYearProvider = StateProvider<int>((ref) {
  final endMonth = ref.watch(
    settingsProvider.select((s) => s.effectiveFiscalEndMonth),
  );
  return FiscalYearHelper.getCurrentFiscalYear(
    now: DateTime.now(),
    fiscalEndMonth: endMonth,
  );
});

/// 📒 会計決算設定 StateNotifier
class AccountingSettingsNotifier extends StateNotifier<AccountingSettings> {
  final AccountingRepository _repo;

  AccountingSettingsNotifier(this._repo) : super(AccountingSettings()) {
    load();
  }

  Future<void> load() async {
    final loaded = await _repo.loadSettings();
    state = loaded;
  }

  Future<void> save(AccountingSettings updated) async {
    await _repo.saveSettings(updated);
    state = updated;
  }

  /// 課税区分・経理方式の更新
  Future<void> updateTaxMode({
    TaxableBusinessType? taxableType,
    TaxAccountingMethod? taxAccountingMethod,
  }) async {
    final updated = state.copyWith(
      taxableType: taxableType ?? state.taxableType,
      taxAccountingMethod: taxAccountingMethod ?? state.taxAccountingMethod,
      updatedAt: DateTime.now(),
    );
    await save(updated);
  }

  /// 現在の実口座残高（通帳照合用）を保存
  Future<void> updateActualBankBalance(double? balance) async {
    final updated = balance == null
        ? state.copyWith(
            clearActualBankBalance: true,
            updatedAt: DateTime.now(),
          )
        : state.copyWith(
            lastRecordedActualBankBalance: balance,
            updatedAt: DateTime.now(),
          );
    await save(updated);
  }

  /// 指定年度の期首残高を手動保存（自動繰越ロック時は拒否）
  Future<bool> saveOpeningBalance(FiscalYearOpeningBalance balance) async {
    final existing = state.openingBalancesByYear[balance.fiscalYear];
    if (existing != null && existing.isAutoCarriedOver) {
      return false;
    }
    final nextMap = Map<int, FiscalYearOpeningBalance>.from(
      state.openingBalancesByYear,
    );
    nextMap[balance.fiscalYear] = balance.copyWith(isAutoCarriedOver: false);
    await save(
      state.copyWith(openingBalancesByYear: nextMap, updatedAt: DateTime.now()),
    );
    return true;
  }

  /// 年度末繰越を実行（当期ロック ＋ 翌年度期首残高の自動生成・引き継ぎ ＋ 監査ログ記録）
  Future<void> executeFiscalYearRollover({
    required int fiscalYear,
    required FiscalYearOpeningBalance nextYearOpening,
    String operatorUserId = 'owner',
  }) async {
    final nextClosed = List<int>.from(state.closedFiscalYears);
    if (!nextClosed.contains(fiscalYear)) {
      nextClosed.add(fiscalYear);
      nextClosed.sort();
    }

    final nextBalances = Map<int, FiscalYearOpeningBalance>.from(
      state.openingBalancesByYear,
    );
    nextBalances[fiscalYear + 1] = nextYearOpening.copyWith(
      fiscalYear: fiscalYear + 1,
      isAutoCarriedOver: true,
    );

    final auditLog = FiscalLockAuditLog(
      id: RecordHelper.generateRecordId('lock'),
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId,
      fiscalYear: fiscalYear,
      action: 'close',
      reason: '$fiscalYear年度 決算確定・翌期繰越実行',
    );
    final nextLogs = List<FiscalLockAuditLog>.from(state.lockAuditLogs)
      ..add(auditLog);

    await save(
      state.copyWith(
        closedFiscalYears: nextClosed,
        openingBalancesByYear: nextBalances,
        lockAuditLogs: nextLogs,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// 管理者による年度ロック解除（再オープン）＋ 必須理由の監査ログ記録
  Future<void> reopenFiscalYear({
    required int fiscalYear,
    required String reason,
    String operatorUserId = 'owner',
  }) async {
    if (reason.trim().isEmpty) return;

    final nextClosed = List<int>.from(state.closedFiscalYears)
      ..remove(fiscalYear);

    final nextBalances = Map<int, FiscalYearOpeningBalance>.from(
      state.openingBalancesByYear,
    );
    final nextYearBal = nextBalances[fiscalYear + 1];
    if (nextYearBal != null && nextYearBal.isAutoCarriedOver) {
      nextBalances[fiscalYear + 1] = nextYearBal.copyWith(
        isAutoCarriedOver: false,
      );
    }

    final auditLog = FiscalLockAuditLog(
      id: RecordHelper.generateRecordId('unlock'),
      timestamp: DateTime.now(),
      operatorUserId: operatorUserId,
      fiscalYear: fiscalYear,
      action: 'reopen',
      reason: reason.trim(),
    );
    final nextLogs = List<FiscalLockAuditLog>.from(state.lockAuditLogs)
      ..add(auditLog);

    await save(
      state.copyWith(
        closedFiscalYears: nextClosed,
        openingBalancesByYear: nextBalances,
        lockAuditLogs: nextLogs,
        updatedAt: DateTime.now(),
      ),
    );
  }
}

/// 会計設定 Provider
final accountingSettingsProvider =
    StateNotifierProvider<AccountingSettingsNotifier, AccountingSettings>((
      ref,
    ) {
      final repo = ref.watch(accountingRepositoryProvider);
      return AccountingSettingsNotifier(repo);
    });

/// 📒 特例ダイレクト仕訳 StateNotifier (過年度ロックガード付き)
class ManualJournalListNotifier
    extends StateNotifier<List<ManualJournalEntry>> {
  final AccountingRepository _repo;
  final Ref _ref;

  ManualJournalListNotifier(this._repo, this._ref) : super([]) {
    load();
  }

  bool _isClosedDate(DateTime date) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: date,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  Future<void> load() async {
    final list = await _repo.loadAllRecords();
    state = list;
  }

  Future<void> saveEntry(ManualJournalEntry entry) async {
    if (_isClosedDate(entry.date)) return;
    final idx = state.indexWhere((e) => e.id == entry.id);
    if (idx != -1 && _isClosedDate(state[idx].date)) return;

    await _repo.saveRecord(entry);
    await load();
  }

  Future<void> deleteEntry(String id) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx != -1 && _isClosedDate(state[idx].date)) return;

    await _repo.deleteRecord(id);
    await load();
  }
}

/// 特例ダイレクト仕訳リスト Provider
final manualJournalListProvider =
    StateNotifierProvider<ManualJournalListNotifier, List<ManualJournalEntry>>((
      ref,
    ) {
      final repo = ref.watch(accountingRepositoryProvider);
      return ManualJournalListNotifier(repo, ref);
    });

/// 📒 実効消費税経理方式 Provider（案A：共通設定 invoiceNumber × 会計設定）
final effectiveIsTaxExcludedProvider = Provider<bool>((ref) {
  final invoiceNumber = ref.watch(
    settingsProvider.select((s) => s.invoiceNumber),
  );
  final accSettings = ref.watch(accountingSettingsProvider);
  return accSettings.isEffectiveTaxExcluded(invoiceNumber);
});

/// 📒 実効課税事業者判定 Provider（納税モジュール消費税試算連動用）
final effectiveIsTaxableBusinessProvider = Provider<bool>((ref) {
  final invoiceNumber = ref.watch(
    settingsProvider.select((s) => s.invoiceNumber),
  );
  final accSettings = ref.watch(accountingSettingsProvider);
  return accSettings.isEffectiveTaxable(invoiceNumber);
});

/// 📒 法人モード判定 Provider
final isCorporateBusinessModeProvider = Provider<bool>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.businessMode));
  return mode.name == 'corporate';
});

/// 📒 選択年度の全統合仕訳元帳 Provider（動的合成 ＋ 特例ダイレクト仕訳）
final fiscalYearLedgerEntriesProvider = Provider<List<LedgerEntry>>((ref) {
  final service = ref.watch(ledgerSynthesisServiceProvider);
  final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
  final appSettings = ref.watch(settingsProvider);
  final endMonth = appSettings.effectiveFiscalEndMonth;
  final bounds = FiscalYearHelper.getRangeBounds(
    fiscalYear: fiscalYear,
    fiscalEndMonth: endMonth,
    startIndex: 0,
    endIndex: 11,
  );

  final sales = ref.watch(salesRecordListProvider);
  final expenses = ref.watch(expenseProvider).values.toList();
  final payrolls = ref.watch(payrollProvider).records;
  final taxes = ref.watch(taxPaymentProvider).records;
  final manuals = ref.watch(manualJournalListProvider);
  final isTaxExcluded = ref.watch(effectiveIsTaxExcludedProvider);
  final isCorporate = ref.watch(isCorporateBusinessModeProvider);
  final officerIds = appSettings.members
      .where((m) => m.role == UserRole.admin)
      .map((m) => m.userId)
      .toSet();

  return service.synthesizeEntries(
    salesRecords: sales,
    expenseRecords: expenses,
    payrollRecords: payrolls,
    taxRecords: taxes,
    manualJournals: manuals,
    isTaxExcluded: isTaxExcluded,
    isCorporate: isCorporate,
    officerUserIds: officerIds,
    periodStart: bounds.start,
    periodEnd: bounds.end,
  );
});

/// 📒 選択年度の損益計算書 (PL) ＆ 貸借対照表 (BS) Provider
final fiscalYearFinancialStatementsProvider = Provider<FinancialStatements>((
  ref,
) {
  final service = ref.watch(ledgerSynthesisServiceProvider);
  final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
  final accSettings = ref.watch(accountingSettingsProvider);
  final entries = ref.watch(fiscalYearLedgerEntriesProvider);
  final isCorporate = ref.watch(isCorporateBusinessModeProvider);

  final opening = accSettings.getOpeningBalanceForYear(fiscalYear);

  return service.buildFinancialStatements(
    fiscalYear: fiscalYear,
    opening: opening,
    periodEntries: entries,
    isCorporate: isCorporate,
  );
});

/// 📒 納税モジュールの仮試算用（指定年度の税引前 PL/BS Provider・循環参照防止）
final preTaxFinancialStatementsByYearProvider =
    Provider.family<FinancialStatements, int>((ref, fiscalYear) {
      final service = ref.watch(ledgerSynthesisServiceProvider);
      final appSettings = ref.watch(settingsProvider);
      final endMonth = appSettings.effectiveFiscalEndMonth;
      final bounds = FiscalYearHelper.getRangeBounds(
        fiscalYear: fiscalYear,
        fiscalEndMonth: endMonth,
        startIndex: 0,
        endIndex: 11,
      );

      final sales = ref.watch(salesRecordListProvider);
      final expenses = ref.watch(expenseProvider).values.toList();
      final payrolls = ref.watch(payrollProvider).records;
      final manuals = ref.watch(manualJournalListProvider);
      final isTaxExcluded = ref.watch(effectiveIsTaxExcludedProvider);
      final isCorporate = ref.watch(isCorporateBusinessModeProvider);
      final accSettings = ref.watch(accountingSettingsProvider);
      final opening = accSettings.getOpeningBalanceForYear(fiscalYear);
      final officerIds = appSettings.members
          .where((m) => m.role == UserRole.admin)
          .map((m) => m.userId)
          .toSet();

      final preTaxEntries = service.synthesizeEntries(
        salesRecords: sales,
        expenseRecords: expenses,
        payrollRecords: payrolls,
        taxRecords: const [],
        manualJournals: manuals,
        isTaxExcluded: isTaxExcluded,
        isCorporate: isCorporate,
        officerUserIds: officerIds,
        periodStart: bounds.start,
        periodEnd: bounds.end,
      );

      return service.buildFinancialStatements(
        fiscalYear: fiscalYear,
        opening: opening,
        periodEntries: preTaxEntries,
        isCorporate: isCorporate,
      );
    });

/// 📊 閲覧専用 12ヶ月通帳ビュー Provider
final fiscalYearPassbookRowsProvider = Provider<List<MonthlyPassbookRow>>((
  ref,
) {
  final service = ref.watch(ledgerSynthesisServiceProvider);
  final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
  final endMonth = ref.watch(
    settingsProvider.select((s) => s.effectiveFiscalEndMonth),
  );
  final accSettings = ref.watch(accountingSettingsProvider);
  final entries = ref.watch(fiscalYearLedgerEntriesProvider);

  final opening = accSettings.getOpeningBalanceForYear(fiscalYear);

  return service.buildPassbookRows(
    fiscalYear: fiscalYear,
    fiscalEndMonth: endMonth,
    bankOpeningBalance: opening.bankOpeningBalance,
    allEntries: entries,
  );
});

/// 📒 実口座残高との差額検証 Provider（null = 実残高未入力, 0.0 = 完全一致）
final bankBalanceDiscrepancyProvider = Provider<double?>((ref) {
  final accSettings = ref.watch(accountingSettingsProvider);
  final actual = accSettings.lastRecordedActualBankBalance;
  if (actual == null) return null;

  final statements = ref.watch(fiscalYearFinancialStatementsProvider);
  final bookBank = statements.bsAssets['普通預金'] ?? 0.0;
  return actual - bookBank;
});

/// 🚨 会計モジュール未完了タスク・アラート判定 Provider
final accountingPendingTaskProvider =
    Provider<({bool hasTask, String? message})>((ref) {
      final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
      final accSettings = ref.watch(accountingSettingsProvider);
      final discrepancy = ref.watch(bankBalanceDiscrepancyProvider);

      if (discrepancy != null && discrepancy.abs() >= 1.0) {
        return (hasTask: true, message: '通帳の帳簿残高と実口座残高に差額があります（特例仕訳の確認が必要です）。');
      }

      if (!accSettings.openingBalancesByYear.containsKey(fiscalYear)) {
        return (
          hasTask: true,
          message: '$fiscalYear年度の期首残高が未設定です。設定画面から登録してください。',
        );
      }

      final now = DateTime.now();
      final endMonth = ref.watch(
        settingsProvider.select((s) => s.effectiveFiscalEndMonth),
      );
      if (now.month == endMonth &&
          !accSettings.isFiscalYearClosed(fiscalYear)) {
        return (hasTask: true, message: '決算月です。決算整理・実残高照合および年度末繰越を確認してください。');
      }

      return (hasTask: false, message: null);
    });
