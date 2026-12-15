import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/notification_service.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../accounting/accounting_provider.dart';
import '../payroll/payroll_provider.dart';
import '../settings/settings_provider.dart';
import '../year_end_tax/year_end_tax_provider.dart';
import 'tax_payment_calculator_service.dart';
import 'tax_payment_model.dart';
import 'tax_payment_notification_service.dart';
import 'tax_payment_repository.dart';

final taxCalculationServiceProvider = Provider<TaxCalculationService>((ref) {
  return const TaxCalculationService();
});

final taxPaymentNotificationHandlerProvider =
    Provider<TaxPaymentNotificationHandler>((ref) {
      final service = ref.watch(notificationServiceProvider);
      return TaxPaymentNotificationHandler(service);
    });

/// 🏛️ 選択中の納税対象年度 Provider
final selectedTaxFiscalYearProvider = StateProvider<int>((ref) {
  final endMonth = ref.watch(
    settingsProvider.select((s) => s.effectiveFiscalEndMonth),
  );
  return FiscalYearHelper.getCurrentFiscalYear(
    now: DateTime.now(),
    fiscalEndMonth: endMonth,
  );
});

class TaxPaymentState {
  final TaxPaymentSettings settings;
  final List<TaxPaymentRecord> records;

  const TaxPaymentState({
    this.settings = const TaxPaymentSettings(),
    this.records = const [],
  });

  TaxPaymentState copyWith({
    TaxPaymentSettings? settings,
    List<TaxPaymentRecord>? records,
  }) {
    return TaxPaymentState(
      settings: settings ?? this.settings,
      records: records ?? this.records,
    );
  }
}

class TaxPaymentNotifier extends StateNotifier<TaxPaymentState> {
  final TaxPaymentRepository _repo;
  final Ref _ref;
  bool _isLoaded = false;

  TaxPaymentNotifier(this._repo, this._ref) : super(const TaxPaymentState()) {
    load();
  }

  Future<void> load() async {
    final loaded = await _repo.loadAll();
    state = TaxPaymentState(settings: loaded.settings, records: loaded.records);
    _isLoaded = true;
    await syncYearSchedules(_ref.read(selectedTaxFiscalYearProvider));
  }

  Future<void> _persist(TaxPaymentState next) async {
    state = next;
    await _repo.saveAll(settings: next.settings, records: next.records);
    try {
      final taxRule = _ref.read(settingsProvider).getNotificationRule('5001');
      await _ref
          .read(taxPaymentNotificationHandlerProvider)
          .syncReminders(records: next.records, rule: taxRule);
    } catch (_) {
      // デスクトップ実行時などローカル通知未初期化時は例外を吸収
    }
  }

  Future<void> updateSettings(TaxPaymentSettings settings) async {
    await _persist(state.copyWith(settings: settings));
    await syncYearSchedules(_ref.read(selectedTaxFiscalYearProvider));
  }

  /// 指定年度のスケジュールを生成・最新会計・給与・年調データと同期
  Future<void> syncYearSchedules(int fiscalYear) async {
    if (!_isLoaded) return;
    try {
      final calc = _ref.read(taxCalculationServiceProvider);
      final isCorporate = _ref.read(isCorporateBusinessModeProvider);
      final endMonth = _ref.read(settingsProvider).effectiveFiscalEndMonth;
      final statements = _ref.read(
        preTaxFinancialStatementsByYearProvider(fiscalYear),
      );
      final accSettings = _ref.read(accountingSettingsProvider);
      final isEffectiveTaxable = _ref.read(effectiveIsTaxableBusinessProvider);
      final payrolls = _ref.read(payrollProvider).records;
      final yearEndTaxes = _ref.read(yearEndTaxProvider).records;

      final synced = calc.generateOrSyncSchedulesForYear(
        fiscalYear: fiscalYear,
        isCorporate: isCorporate,
        fiscalEndMonth: endMonth,
        settings: state.settings,
        existingRecords: state.records,
        statements: statements,
        taxableType: accSettings.taxableType,
        isEffectiveTaxable: isEffectiveTaxable,
        payrollRecords: payrolls,
        yearEndTaxRecords: yearEndTaxes,
      );

      final others = state.records
          .where((r) => r.isDeleted || r.targetFiscalYear != fiscalYear)
          .toList();
      await _persist(state.copyWith(records: [...others, ...synced]));
    } catch (_) {}
  }

  /// 申告書確定税額・納付完了登録（過年度ロック時は拒否）
  Future<bool> saveTaxRecord(TaxPaymentRecord updated) async {
    if (_isLocked(updated)) return false;
    final idx = state.records.indexWhere((r) => r.id == updated.id);
    if (idx != -1 && _isLocked(state.records[idx])) return false;

    final nextRecords = List<TaxPaymentRecord>.from(state.records);
    final savedRecord = updated.copyWith(updatedAt: DateTime.now());
    if (idx == -1) {
      nextRecords.add(savedRecord);
    } else {
      nextRecords[idx] = savedRecord;
    }
    await _persist(state.copyWith(records: nextRecords));
    await syncYearSchedules(updated.targetFiscalYear);
    return true;
  }

  /// 「該当なし」スイッチ切替（過年度ロック時は拒否）
  Future<bool> toggleApplicable(String recordId, bool isApplicable) async {
    final idx = state.records.indexWhere((r) => r.id == recordId);
    if (idx == -1) return false;
    final target = state.records[idx];
    if (_isLocked(target)) return false;

    final nextRecords = List<TaxPaymentRecord>.from(state.records);
    nextRecords[idx] = target.copyWith(
      isApplicable: isApplicable,
      updatedAt: DateTime.now(),
    );
    await _persist(state.copyWith(records: nextRecords));
    return true;
  }

  bool _isLocked(TaxPaymentRecord record) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    final checkDate =
        record.paidDate ?? record.fiscalClosingDate ?? record.dueDate;
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: checkDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }
}

final taxPaymentProvider =
    StateNotifierProvider<TaxPaymentNotifier, TaxPaymentState>((ref) {
      final repo = ref.watch(taxPaymentRepositoryProvider);
      final notifier = TaxPaymentNotifier(repo, ref);

      ref.listen(
        settingsProvider.select(
          (s) => (s.businessMode, s.effectiveFiscalEndMonth),
        ),
        (_, _) =>
            notifier.syncYearSchedules(ref.read(selectedTaxFiscalYearProvider)),
      );
      ref.listen(payrollProvider, (_, _) {
        notifier.syncYearSchedules(ref.read(selectedTaxFiscalYearProvider));
      });
      ref.listen(yearEndTaxProvider, (_, _) {
        notifier.syncYearSchedules(ref.read(selectedTaxFiscalYearProvider));
      });
      ref.listen(accountingSettingsProvider, (_, _) {
        notifier.syncYearSchedules(ref.read(selectedTaxFiscalYearProvider));
      });

      return notifier;
    });

/// 🏛️ 選択年度の納税スケジュール一覧 Provider
final currentYearTaxRecordsProvider = Provider<List<TaxPaymentRecord>>((ref) {
  final fiscalYear = ref.watch(selectedTaxFiscalYearProvider);
  final records = ref.watch(taxPaymentProvider).records;
  return records
      .where((r) => !r.isDeleted && r.targetFiscalYear == fiscalYear)
      .toList()
    ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
});

/// 🚨 納税ホームカード未完了タスク判定 Provider
final taxPaymentPendingTaskProvider =
    Provider<({bool hasTask, TaxPaymentRecord? nextRecord})>((ref) {
      final records = ref.watch(taxPaymentProvider).records;
      final taxRule = ref.watch(settingsProvider).getNotificationRule('5001');

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final upcoming =
          records
              .where((r) => !r.isDeleted && r.isApplicable && !r.isPaid)
              .toList()
            ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

      if (upcoming.isEmpty) return (hasTask: false, nextRecord: null);

      final next = upcoming.first;
      final dueDay = DateTime(
        next.dueDate.year,
        next.dueDate.month,
        next.dueDate.day,
      );
      final alertStart = BusinessDayHelper.subtractBusinessDays(
        dueDay,
        taxRule.daysBefore,
      );
      final hasTask = !today.isBefore(alertStart);
      return (hasTask: hasTask, nextRecord: next);
    });
