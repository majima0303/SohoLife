import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/base_record.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/business_day_helper.dart';
import '../accounting/accounting_provider.dart';
import '../payroll/payroll_model.dart';
import '../payroll/payroll_provider.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_calculator.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_repository.dart';

class YearEndTaxState {
  final List<YearEndTaxRecord> records;
  final int selectedYear;
  final String selectedUserId;

  const YearEndTaxState({
    required this.records,
    required this.selectedYear,
    required this.selectedUserId,
  });

  YearEndTaxRecord? get activeRecord {
    final key = selectedYear.toString();
    for (final r in records) {
      if (!r.isDeleted && r.yearKey == key && r.userId == selectedUserId) {
        return r;
      }
    }
    return null;
  }

  YearEndTaxState copyWith({
    List<YearEndTaxRecord>? records,
    int? selectedYear,
    String? selectedUserId,
  }) {
    return YearEndTaxState(
      records: records ?? this.records,
      selectedYear: selectedYear ?? this.selectedYear,
      selectedUserId: selectedUserId ?? this.selectedUserId,
    );
  }
}

class YearEndTaxNotifier extends StateNotifier<YearEndTaxState> {
  final YearEndTaxRepository _repo;
  final Ref _ref;

  YearEndTaxNotifier(this._repo, this._ref)
    : super(
        YearEndTaxState(
          records: const [],
          selectedYear: DateTime.now().year,
          selectedUserId: _ref.read(settingsProvider).userId,
        ),
      ) {
    _initLoad();
  }

  bool _isYearClosed(int year) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: DateTime(year, 12, 31),
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  Future<void> _initLoad() async {
    final loaded = await _repo.loadAllRecords();
    final currentUserId = _ref.read(settingsProvider).userId;
    state = state.copyWith(
      records: loaded,
      selectedUserId: currentUserId.isNotEmpty
          ? currentUserId
          : state.selectedUserId,
    );
    await syncCurrentYearWithPayroll();
  }

  void selectYear(int year) {
    state = state.copyWith(selectedYear: year);
    syncCurrentYearWithPayroll();
  }

  void selectUser(String userId) {
    if (userId.isEmpty) return;
    state = state.copyWith(selectedUserId: userId);
    syncCurrentYearWithPayroll();
  }

  /// 該当年の給与実績（vault_payroll）と設定（AppSettings）を自動集計・再計算
  /// - 自動ロード/閲覧時（isUserTriggered == false）は `updatedAt` を進めない
  /// - ユーザーが手動同期ボタンを押した時（isUserTriggered == true）のみ `updatedAt = DateTime.now()` を更新
  Future<void> syncCurrentYearWithPayroll({
    bool isUserTriggered = false,
  }) async {
    final year = state.selectedYear;
    final settings = _ref.read(settingsProvider);

    // 一般メンバー権限の場合は常に自分自身のユーザーIDに強制固定
    final effectiveUserId = settings.canApproveAndManagePayroll
        ? state.selectedUserId
        : settings.userId;
    if (effectiveUserId != state.selectedUserId) {
      state = state.copyWith(selectedUserId: effectiveUserId);
    }

    final yearKey = year.toString();
    final payrollState = _ref.read(payrollProvider);
    final payrollRecords = List<PayrollRecord>.from(payrollState.records);

    final yearlyPayrolls = _getYearlyPayrolls(
      year,
      effectiveUserId,
      payrollRecords,
    );

    final grossSum = yearlyPayrolls.fold<double>(0.0, (s, p) => s + p.grossPay);
    final socialSum = yearlyPayrolls.fold<double>(
      0.0,
      (s, p) => s + p.totalSocialInsurance,
    );
    final taxSum = yearlyPayrolls.fold<double>(0.0, (s, p) => s + p.incomeTax);
    final existing = state.activeRecord;
    if (existing != null && existing.isCompleted) {
      return;
    }

    final targetMember = settings.members
        .where((m) => m.userId == effectiveUserId)
        .firstOrNull;
    final resolvedEmployeeName =
        (targetMember != null && targetMember.displayName.isNotEmpty)
        ? targetMember.displayName
        : (effectiveUserId == settings.userId ? settings.employeeName : '');
    final resolvedDependentsCount =
        targetMember?.dependentsCount ??
        (effectiveUserId == settings.userId ? settings.dependentsCount : 0);

    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final baseRecord =
        existing ??
        YearEndTaxRecord(
          tenantId: settings.tenantId,
          yearKey: yearKey,
          userId: effectiveUserId,
          createdBy: settings.userId,
          updatedBy: settings.userId,
          createdAt: epoch,
          updatedAt: epoch,
          employeeName: resolvedEmployeeName,
          generalDependentsCount: resolvedDependentsCount,
        );

    final preservedUpdatedAt = isUserTriggered
        ? DateTime.now()
        : (existing?.updatedAt ?? epoch);

    final updated = YearEndTaxCalculator.calculate(
      baseRecord.copyWith(
        employeeName: baseRecord.employeeName.isNotEmpty
            ? baseRecord.employeeName
            : resolvedEmployeeName,
        totalGrossIncome: grossSum,
        totalSocialInsurance: socialSum,
        totalWithheldTax: taxSum,
        updatedAt: preservedUpdatedAt,
      ),
    );

    if (_isYearClosed(year) && existing != null) {
      return;
    }

    // 既存レコードと内容・updatedAt が完全一致する場合は不要な書き込みを行わない
    if (existing != null &&
        !isUserTriggered &&
        jsonEncode(existing.toJson()) == jsonEncode(updated.toJson())) {
      await _syncNotificationsForRecord(updated, yearlyPayrolls);
      return;
    }

    await _upsertRecord(updated);
    await _syncNotificationsForRecord(updated, yearlyPayrolls);
  }

  /// ① 下書き保存（入力中）
  Future<void> saveDraft(YearEndTaxRecord draftInput) async {
    final year = int.tryParse(draftInput.yearKey) ?? DateTime.now().year;
    if (_isYearClosed(year)) return;

    final appSettings = _ref.read(settingsProvider);
    final calculated = YearEndTaxCalculator.calculate(
      draftInput.copyWith(
        updatedBy: appSettings.userId,
        workflowStatus: YearEndTaxStatus.draft,
        status: ApprovalStatus.draft,
        clearRejectionReason: true,
        updatedAt: DateTime.now(),
        version: draftInput.version + 1,
      ),
    );
    await _upsertRecord(calculated);
  }

  /// ② 入力完了・提出（pendingApproval へ遷移し担当者へ通知）
  Future<void> submitForApproval(YearEndTaxRecord input) async {
    final parsedYear =
        int.tryParse(input.yearKey.replaceAll(RegExp(r'[^0-9]'), '')) ??
        state.selectedYear;
    if (_isYearClosed(parsedYear)) return;

    final appSettings = _ref.read(settingsProvider);
    final calculated = YearEndTaxCalculator.calculate(
      input.copyWith(
        tenantId: appSettings.tenantId,
        yearKey: parsedYear.toString(),
        updatedBy: appSettings.userId,
        workflowStatus: YearEndTaxStatus.pendingApproval,
        status: ApprovalStatus.pending,
        clearRejectionReason: true,
        updatedAt: DateTime.now(),
        version: input.version + 1,
      ),
    );
    await _upsertRecord(calculated);
    try {
      final payrolls = _getYearlyPayrolls(parsedYear, calculated.userId);
      await _syncNotificationsForRecord(calculated, payrolls);
    } catch (_) {}
  }

  /// ③ 承認して完了 ＆ 12月または翌年1月給与の源泉徴収還付へ自動反映（管理者・経理権限のみ）
  Future<void> approveAndReflectToPayroll(
    YearEndTaxRecord input, {
    String? approverUserId,
  }) async {
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.canApproveAndManagePayroll) return;

    final year =
        int.tryParse(input.yearKey.replaceAll(RegExp(r'[^0-9]'), '')) ??
        state.selectedYear;
    if (_isYearClosed(year)) return;

    final effectiveApproverId =
        (approverUserId != null && approverUserId.isNotEmpty)
        ? approverUserId
        : appSettings.userId;

    final payrollState = _ref.read(payrollProvider);
    final payrollRecords = List<PayrollRecord>.from(payrollState.records);
    final payrollNotifier = _ref.read(payrollProvider.notifier);

    final decemberPayDate = _resolveDecemberPayDate(
      year,
      input.userId,
      payrollRecords,
    );
    final cutoffDate = BusinessDayHelper.subtractBusinessDays(
      decemberPayDate,
      5,
    );
    final now = DateTime.now();

    final decPayroll = _findPayrollByMonthKey(
      payrollRecords,
      '$year-12',
      input.userId,
    );

    final isWithinDecemberDeadline =
        !now.isAfter(cutoffDate) &&
        (decPayroll == null ||
            decPayroll.payrollStatus == PayrollStatus.planned) &&
        input.alreadyReflectedAmount == 0.0;

    final targetMonthKey = isWithinDecemberDeadline
        ? '$year-12'
        : '${year + 1}-01';
    final targetMonth = isWithinDecemberDeadline
        ? TaxAdjustmentTargetMonth.decemberPayroll
        : TaxAdjustmentTargetMonth.nextJanuaryPayroll;

    final calculated = YearEndTaxCalculator.calculate(input);
    final deltaToReflect = calculated.pendingReflectionDelta;

    await payrollNotifier.applyYearEndTaxAdjustment(
      targetUserId: input.userId,
      monthKey: targetMonthKey,
      adjustmentDelta: deltaToReflect,
    );

    final completed = calculated.copyWith(
      tenantId: appSettings.tenantId,
      yearKey: year.toString(),
      updatedBy: effectiveApproverId,
      workflowStatus: YearEndTaxStatus.completed,
      status: ApprovalStatus.approved,
      alreadyReflectedAmount: calculated.adjustmentAmount,
      targetMonth: targetMonth,
      approvedByUserId: effectiveApproverId,
      approvedAt: now,
      updatedAt: now,
      version: calculated.version + 1,
    );
    await _upsertRecord(completed);
    try {
      await _syncNotificationsForRecord(completed, const <PayrollRecord>[]);
    } catch (_) {}
  }

  /// ④ 差し戻し（理由を添えて本人の入力中へ戻す・管理者・経理権限のみ）
  Future<void> rejectRecord(YearEndTaxRecord input, String reason) async {
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.canApproveAndManagePayroll) return;

    final year = int.tryParse(input.yearKey) ?? DateTime.now().year;
    if (_isYearClosed(year)) return;

    final rejected = input.copyWith(
      updatedBy: appSettings.userId,
      workflowStatus: YearEndTaxStatus.rejected,
      status: ApprovalStatus.rejected,
      rejectionReason: reason,
      updatedAt: DateTime.now(),
      version: input.version + 1,
    );
    await _upsertRecord(rejected);
  }

  /// ⑤ ロック解除・再年調（翌年1月31日まで・過年度ロック＆管理者・経理権限保護付き）
  Future<String?> unlockForReAdjustment(
    YearEndTaxRecord completedRecord,
  ) async {
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.canApproveAndManagePayroll) {
      return '年末調整のロック解除・再年調は管理者または経理担当者のみ実行できます。';
    }

    final year = int.tryParse(completedRecord.yearKey) ?? DateTime.now().year;
    if (_isYearClosed(year)) {
      return '会計モジュールで年度末繰越が確定済みの年度のため、ロック解除・再年調はできません。';
    }
    final unlocked = completedRecord.copyWith(
      updatedBy: appSettings.userId,
      workflowStatus: YearEndTaxStatus.draft,
      status: ApprovalStatus.draft,
      targetMonth: TaxAdjustmentTargetMonth.nextJanuaryPayroll,
      updatedAt: DateTime.now(),
      version: completedRecord.version + 1,
    );
    await _upsertRecord(unlocked);
    return null;
  }

  /// 【集計バグ修正】対象ユーザーID（p.userId == userId）と一致する給与明細のみ抽出
  /// 【集計バグ修正】対象ユーザーID（p.userId == userId）と一致する給与明細のみ抽出
  List<PayrollRecord> _getYearlyPayrolls(
    int year,
    String userId, [
    List<PayrollRecord>? overrideRecords,
  ]) {
    final source = overrideRecords ?? _ref.read(payrollProvider).records;
    return source
        .where(
          (p) =>
              !p.isDeleted &&
              p.userId == userId &&
              (p.monthKey.startsWith('$year-') ||
                  p.scheduledPayDate.year == year),
        )
        .toList();
  }

  PayrollRecord? _findPayrollByMonthKey(
    List<PayrollRecord> list,
    String monthKey,
    String userId,
  ) {
    for (final p in list) {
      if (!p.isDeleted && p.userId == userId && p.monthKey == monthKey) {
        return p;
      }
    }
    return null;
  }

  DateTime _resolveDecemberPayDate(
    int year,
    String userId,
    List<PayrollRecord> list,
  ) {
    final dec = _findPayrollByMonthKey(list, '$year-12', userId);
    if (dec != null) return dec.scheduledPayDate;
    return BusinessDayHelper.adjustBackward(DateTime(year, 12, 25));
  }

  Future<void> _syncNotificationsForRecord(
    YearEndTaxRecord record,
    List<PayrollRecord> yearlyPayrolls,
  ) async {
    try {
      final year = int.tryParse(record.yearKey) ?? DateTime.now().year;
      final decPayDate = _resolveDecemberPayDate(
        year,
        record.userId,
        yearlyPayrolls,
      );
      await YearEndTaxNotificationHandler.syncNotifications(
        notificationService: _ref.read(notificationServiceProvider),
        record: record,
        decemberPayDate: decPayDate,
      );
    } catch (e) {
      // Windowsデスクトップ実行時やローカル通知未初期化時は例外を吸収して処理を継続
    }
  }

  Future _upsertRecord(YearEndTaxRecord record) async {
    final current = [...state.records];
    final idx = current.indexWhere((r) => r.id == record.id);
    if (idx >= 0) {
      current[idx] = record;
    } else {
      current.add(record);
    }
    state = state.copyWith(records: current);
    await _repo.saveAllRecords(current);
  }
}

final yearEndTaxProvider =
    StateNotifierProvider<YearEndTaxNotifier, YearEndTaxState>((ref) {
      final notifier = YearEndTaxNotifier(
        ref.watch(yearEndTaxRepositoryProvider),
        ref,
      );
      ref.listen<PayrollState>(payrollProvider, (prev, next) {
        if (prev?.records != next.records) {
          notifier.syncCurrentYearWithPayroll();
        }
      });
      // ログインユーザー切替時に選択ユーザーも自動同期
      ref.listen<String>(settingsProvider.select((s) => s.userId), (
        prev,
        nextUserId,
      ) {
        if (prev != nextUserId && nextUserId.isNotEmpty) {
          notifier.selectUser(nextUserId);
        }
      });
      return notifier;
    });
