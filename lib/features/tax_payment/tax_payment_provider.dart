import 'dart:convert';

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

  Future<void> _persist(TaxPaymentState nextState) async {
    state = nextState;
    await _repo.saveAll((
      settings: nextState.settings,
      records: nextState.records,
    ));
  }

  Future<void> updateSettings(TaxPaymentSettings settings) async {
    await _persist(state.copyWith(settings: settings));
    await syncYearSchedules(_ref.read(selectedTaxFiscalYearProvider));
  }

  /// 指定年度のスケジュールを生成・最新会計・給与・年調データと同期
  /// - 閲覧や自動再計算では `updatedAt` を現在時刻で上書きしない
  /// - 実質的な内容差分がない場合はストレージ書き込みをスキップする
  Future<void> syncYearSchedules(int fiscalYear) async {
    if (!_isLoaded) return;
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

    final prevById = {for (final r in state.records) r.id: r};
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);

    final rawSynced = calc.generateOrSyncSchedulesForYear(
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

    // 自動同期時は既存の updatedAt を維持（新規自動生成レコードはエポック基準日時）
    final synced = rawSynced.map((rec) {
      final prev = prevById[rec.id];
      return rec.copyWith(
        updatedAt: prev?.updatedAt ?? epoch,
        version: prev?.version ?? 1,
      );
    }).toList();

    final others = state.records
        .where((r) => r.isDeleted || r.targetFiscalYear != fiscalYear)
        .toList();
    final nextRecords = [...others, ...synced];

    // 変更前と全件 JSON が完全一致する場合はストレージ保存・state更新を行わない
    final prevJson = jsonEncode(state.records.map((e) => e.toJson()).toList());
    final nextJson = jsonEncode(nextRecords.map((e) => e.toJson()).toList());
    if (prevJson == nextJson) {
      return;
    }

    await _persist(state.copyWith(records: nextRecords));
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
