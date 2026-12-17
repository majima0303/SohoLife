import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/module_type.dart';
import '../../core/models/base_record.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../accounting/accounting_provider.dart';
import '../expense/expense_model.dart';
import '../expense/expense_provider.dart';
import '../settings/settings_provider.dart';
import 'payroll_calculator.dart';
import 'payroll_model.dart';
import 'payroll_repository.dart';

/// 👔 給与管理画面で選択中の対象ユーザーID（マルチユーザー切替ピル用）
final selectedPayrollTargetUserIdProvider = StateProvider<String?>(
  (ref) => null,
);

/// 👔 権限・マルチユーザーを考慮した実効対象ユーザーIDプロバイダ
/// ・admin / accountant かつ有効メンバー2名以上の場合のみ切替ピルの選択値を採用
/// ・それ以外（1人法人・一般メンバー）は常にログイン中ユーザーIDを返す
final effectivePayrollTargetUserIdProvider = Provider<String>((ref) {
  final appSettings = ref.watch(settingsProvider);
  final selectedId = ref.watch(selectedPayrollTargetUserIdProvider);
  final activeMembers = appSettings.members.where((m) => m.isActive).toList();

  final canSwitch =
      (appSettings.userRole == UserRole.admin ||
          appSettings.userRole == UserRole.accountant) &&
      activeMembers.length >= 2;

  if (!canSwitch || selectedId == null) {
    return appSettings.userId;
  }

  final exists = activeMembers.any((m) => m.userId == selectedId);
  return exists ? selectedId : appSettings.userId;
});

/// 👔 給与モジュール統合ステート (`PayrollState`)
class PayrollState {
  final bool isLoading;
  final PayrollSettings settings;
  final Map<String, UserPayrollMaster> masters; // key: targetUserId
  final List<PayrollRecord> records;

  const PayrollState({
    this.isLoading = true,
    this.settings = const PayrollSettings(),
    this.masters = const <String, UserPayrollMaster>{},
    this.records = const <PayrollRecord>[],
  });

  PayrollState copyWith({
    bool? isLoading,
    PayrollSettings? settings,
    Map<String, UserPayrollMaster>? masters,
    List<PayrollRecord>? records,
  }) {
    return PayrollState(
      isLoading: isLoading ?? this.isLoading,
      settings: settings ?? this.settings,
      masters: masters ?? this.masters,
      records: records ?? this.records,
    );
  }

  /// 指定ユーザー・指定年月 (YYYY-MM) の月次給与明細を取得 (未作成時は null)
  PayrollRecord? findRecord(String targetUserId, String monthKey) {
    for (final r in records) {
      if (!r.isDeleted &&
          !r.isBonus &&
          r.userId == targetUserId &&
          r.monthKey == monthKey) {
        return r;
      }
    }
    return null;
  }

  /// 指定ユーザー・指定年月 (YYYY-MM) の賞与明細一覧を取得
  List<PayrollRecord> findBonusRecords(String targetUserId, String monthKey) {
    return records
        .where(
          (r) =>
              !r.isDeleted &&
              r.isBonus &&
              r.userId == targetUserId &&
              r.monthKey == monthKey,
        )
        .toList()
      ..sort((a, b) => a.scheduledPayDate.compareTo(b.scheduledPayDate));
  }

  /// 賞与源泉税計算用の「前月給与（社保控除後）」と参照根拠を解決する
  ({double prevNetSalary, String sourceLabel}) resolveBonusTaxReference({
    required String targetUserId,
    required DateTime scheduledPayDate,
    required String tenantId,
  }) {
    final prevDate = DateTime(
      scheduledPayDate.year,
      scheduledPayDate.month - 1,
      1,
    );
    final prevMonthKey =
        '${prevDate.year}-${prevDate.month.toString().padLeft(2, '0')}';
    final prevRec = findRecord(targetUserId, prevMonthKey);

    if (prevRec != null &&
        (prevRec.payrollStatus == PayrollStatus.paid ||
            prevRec.payrollStatus == PayrollStatus.reserved) &&
        prevRec.grossPay > 0) {
      final afterSocial = (prevRec.grossPay - prevRec.totalSocialInsurance)
          .clamp(0.0, double.infinity);
      return (
        prevNetSalary: afterSocial,
        sourceLabel: '前月給与実績（${prevMonthKey.replaceAll('-', '/')}）より自動算出',
      );
    }

    final master = getMasterOrDefault(targetUserId, tenantId);
    final masterGross = master.defaultBaseSalary + master.defaultAllowances;
    final masterAfterSocial = (masterGross - master.totalSocialInsurance).clamp(
      0.0,
      double.infinity,
    );
    return (
      prevNetSalary: masterAfterSocial,
      sourceLabel: '前月給与実績なしのため給与マスタ基本給より自動算出（手動修正可）',
    );
  }

  /// 指定ユーザーのマスタを取得 (未作成時はデフォルトインスタンスを返す)
  UserPayrollMaster getMasterOrDefault(String targetUserId, String tenantId) {
    return masters[targetUserId] ??
        UserPayrollMaster(
          id: RecordHelper.generateRecordId('pmst'),
          displayCode: RecordHelper.generateMasterDisplayCode(
            prefix: 'PMST-',
            sequenceNumber: masters.length + 1,
          ),
          tenantId: tenantId,
          userId: targetUserId,
          targetUserId: targetUserId,
        );
  }
}

/// 👔 給与モジュール状態管理 Notifier (`PayrollNotifier`)
class PayrollNotifier extends StateNotifier<PayrollState> {
  final PayrollRepository _repository;
  final Ref _ref;

  PayrollNotifier(this._repository, this._ref) : super(const PayrollState()) {
    loadAll();
  }

  bool _isClosedPayDate(DateTime payDate) {
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: payDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// 対象ユーザーIDから受給者氏名・扶養親族数を解決する（UID非表示・表示名統一）
  ({String employeeName, int dependentsCount}) _resolveTargetProfile(
    String targetUserId,
  ) {
    final appSettings = _ref.read(settingsProvider);
    for (final m in appSettings.members) {
      if (m.userId == targetUserId) {
        final name = m.employeeName.trim().isNotEmpty
            ? m.employeeName.trim()
            : m.displayName.trim();
        return (
          employeeName: name.isNotEmpty ? name : appSettings.employeeName,
          dependentsCount: m.dependentsCount,
        );
      }
    }
    return (
      employeeName: appSettings.employeeName,
      dependentsCount: appSettings.dependentsCount,
    );
  }

  Future<void> loadAll() async {
    final loaded = await _repository.loadAll();
    state = state.copyWith(
      isLoading: false,
      settings: loaded.settings,
      masters: loaded.masters,
      records: loaded.records,
    );
    await syncReminderNotification();
  }

  Future<void> _persist() async {
    await _repository.saveAll((
      settings: state.settings,
      masters: state.masters,
      records: state.records,
    ));
    await syncReminderNotification();
  }

  /// 会社単位の給与共通設定（採番・支払日ルール・源泉所得税自動計算トグル）の更新
  Future<void> updateSettings(PayrollSettings newSettings) async {
    state = state.copyWith(settings: newSettings);
    await _persist();
  }

  /// 個人単位の給与・固定控除・住民税マスタの保存・更新
  Future<void> saveMaster(UserPayrollMaster master) async {
    final appSettings = _ref.read(settingsProvider);
    final updatedMaster = master.copyWith(updatedBy: appSettings.userId);
    final newMasters = Map<String, UserPayrollMaster>.from(state.masters)
      ..[master.targetUserId] = updatedMaster;
    state = state.copyWith(masters: newMasters);
    await _persist();
  }

  /// 賞与（ボーナス）明細の新規作成（個別作成 or 全有効メンバー一括作成）
  Future<List<PayrollRecord>> createBonusRecords({
    required List<String> targetUserIds,
    required String bonusTitle,
    required DateTime rawPayDate,
    double initialGrossAmount = 0.0,
  }) async {
    if (targetUserIds.isEmpty) return const <PayrollRecord>[];

    final appSettings = _ref.read(settingsProvider);
    final resolvedPayDate = state.settings.autoShiftWeekend
        ? BusinessDayHelper.adjustBackward(rawPayDate)
        : DateTime(rawPayDate.year, rawPayDate.month, rawPayDate.day);

    if (_isClosedPayDate(resolvedPayDate)) return const <PayrollRecord>[];

    final monthKey =
        '${resolvedPayDate.year}-${resolvedPayDate.month.toString().padLeft(2, '0')}';
    final ymCompact =
        '${resolvedPayDate.year}${resolvedPayDate.month.toString().padLeft(2, '0')}';
    final codeHead = '${state.settings.bonusPrefix}$ymCompact-';

    final updatedRecords = List<PayrollRecord>.from(state.records);
    final createdList = <PayrollRecord>[];

    for (final uid in targetUserIds) {
      final profile = _resolveTargetProfile(uid);
      final existingCodes = updatedRecords.map((r) => r.displayCode);
      final nextSeq = RecordHelper.getNextSequenceNumber(
        existingDisplayCodes: existingCodes,
        codeHead: codeHead,
      );
      final displayCode = '$codeHead${nextSeq.toString().padLeft(4, '0')}';

      double autoTax = 0.0;
      if (initialGrossAmount > 0 && state.settings.useAutoIncomeTax) {
        final refInfo = state.resolveBonusTaxReference(
          targetUserId: uid,
          scheduledPayDate: resolvedPayDate,
          tenantId: appSettings.tenantId,
        );
        autoTax = PayrollCalculator.calculateBonusWithholdingIncomeTax(
          bonusGrossPay: initialGrossAmount,
          bonusSocialInsuranceTotal: 0.0,
          prevMonthAfterSocialIns: refInfo.prevNetSalary,
          dependentsCount: profile.dependentsCount,
        ).taxAmount;
      }

      final bonusRec = PayrollRecord(
        id: RecordHelper.generateRecordId('bon'),
        displayCode: displayCode,
        tenantId: appSettings.tenantId,
        userId: uid,
        createdBy: appSettings.userId,
        updatedBy: appSettings.userId,
        recordType: PayrollRecordType.bonus,
        bonusTitle: bonusTitle.trim().isEmpty ? '賞与' : bonusTitle.trim(),
        employeeName: profile.employeeName,
        dependentsCountSnapshot: profile.dependentsCount,
        monthKey: monthKey,
        baseSalary: initialGrossAmount,
        incomeTax: autoTax,
        scheduledPayDate: resolvedPayDate,
      );

      updatedRecords.add(bonusRec);
      createdList.add(bonusRec);
    }

    if (createdList.isNotEmpty) {
      updatedRecords.sort(
        (a, b) => a.scheduledPayDate.compareTo(b.scheduledPayDate),
      );
      state = state.copyWith(records: updatedRecords);
      await _persist();
    }
    return createdList;
  }

  /// 指定年度の12ヶ月分の給与明細枠 (`planned`) をマスタから一括生成する
  /// ※すでにレコードが存在する月は上書きせず保護する
  Future<int> generateFiscalYearRecords({
    required int fiscalYear,
    required int fiscalEndMonth,
    required String targetUserId,
  }) async {
    final appSettings = _ref.read(settingsProvider);
    final master = state.getMasterOrDefault(targetUserId, appSettings.tenantId);
    final months = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );

    final updatedRecords = List<PayrollRecord>.from(state.records);
    int createdCount = 0;

    for (final mDate in months) {
      final monthKey =
          '${mDate.year}-${mDate.month.toString().padLeft(2, '0')}';
      if (state.findRecord(targetUserId, monthKey) != null) continue;

      final record = _buildInitialRecordFromMaster(
        targetUserId: targetUserId,
        monthKey: monthKey,
        master: master,
        appSettings: appSettings,
      );
      if (_isClosedPayDate(record.scheduledPayDate)) continue;
      updatedRecords.add(record);
      createdCount++;
    }

    if (createdCount > 0) {
      updatedRecords.sort((a, b) => a.monthKey.compareTo(b.monthKey));
      state = state.copyWith(records: updatedRecords);
      await _persist();
    }
    return createdCount;
  }

  /// 指定年月のレコードを取得、未生成の場合はマスタから自動生成して保存する
  Future<PayrollRecord> ensureRecordForMonth({
    required String targetUserId,
    required String monthKey,
  }) async {
    final existing = state.findRecord(targetUserId, monthKey);
    if (existing != null) return existing;

    final appSettings = _ref.read(settingsProvider);
    final master = state.getMasterOrDefault(targetUserId, appSettings.tenantId);
    final created = _buildInitialRecordFromMaster(
      targetUserId: targetUserId,
      monthKey: monthKey,
      master: master,
      appSettings: appSettings,
    );

    if (_isClosedPayDate(created.scheduledPayDate)) {
      return created;
    }

    final updatedRecords = List<PayrollRecord>.from(state.records)
      ..add(created);
    updatedRecords.sort((a, b) => a.monthKey.compareTo(b.monthKey));
    state = state.copyWith(records: updatedRecords);
    await _persist();
    return created;
  }

  /// 給与・賞与明細の保存・更新（月次給与のみ任意で未来の未支払月 `planned` への固定項目一括反映も実行）
  Future<void> saveRecord(
    PayrollRecord record, {
    bool applyToFuturePlannedMonths = false,
  }) async {
    if (_isClosedPayDate(record.scheduledPayDate)) return;

    final appSettings = _ref.read(settingsProvider);
    final profile = _resolveTargetProfile(record.userId);
    final canCascade = applyToFuturePlannedMonths && !record.isBonus;

    final updatedRecords = state.records.map((r) {
      if (r.id == record.id) {
        return record.copyWith(
          updatedBy: appSettings.userId,
          employeeName: profile.employeeName,
          dependentsCountSnapshot: profile.dependentsCount,
        );
      }
      if (canCascade &&
          !r.isDeleted &&
          !r.isBonus &&
          r.userId == record.userId &&
          r.monthKey.compareTo(record.monthKey) > 0 &&
          r.payrollStatus == PayrollStatus.planned &&
          !_isClosedPayDate(r.scheduledPayDate)) {
        // 未来の planned 月には固定項目のみ反映（残業代・立替経費・年調・賞与は保護）
        return r.copyWith(
          updatedBy: appSettings.userId,
          employeeName: profile.employeeName,
          dependentsCountSnapshot: profile.dependentsCount,
          baseSalary: record.baseSalary,
          allowances: record.allowances,
          healthInsurance: record.healthInsurance,
          nursingCareInsurance: record.nursingCareInsurance,
          welfarePension: record.welfarePension,
          employmentInsurance: record.employmentInsurance,
          incomeTax: record.incomeTax,
          residentTax: record.residentTax,
          otherDeductions: record.otherDeductions,
        );
      }
      return r;
    }).toList();

    state = state.copyWith(records: updatedRecords);
    await _persist();
  }

  /// 3ステップ状態遷移 (`planned` -> `reserved` -> `paid`) および管理者ロールバック
  /// 戻り値: 成功時は null、ガードブロック時は理由メッセージ文字列
  Future<String?> transitionStatus({
    required String recordId,
    required PayrollStatus nextStatus,
    List<int> closedFiscalYears = const <int>[],
    int fiscalEndMonth = 3,
  }) async {
    final index = state.records.indexWhere((r) => r.id == recordId);
    if (index == -1) return '対象の明細が見つかりません';
    final target = state.records[index];
    final appSettings = _ref.read(settingsProvider);
    final accSettings = _ref.read(accountingSettingsProvider);
    final effectiveClosedYears = closedFiscalYears.isNotEmpty
        ? closedFiscalYears
        : accSettings.closedFiscalYears;
    final effectiveFiscalEnd = appSettings.effectiveFiscalEndMonth;

    // 1. 過年度ロックガード
    if (BusinessDayHelper.isClosedFiscalYear(
      targetDate: target.scheduledPayDate,
      fiscalEndMonth: effectiveFiscalEnd,
      closedFiscalYears: effectiveClosedYears,
    )) {
      return '年度末繰越済みの確定年度のため変更できません';
    }

    // 2. planned -> reserved 遷移時の安全ガード
    if (target.payrollStatus == PayrollStatus.planned &&
        nextStatus == PayrollStatus.reserved) {
      if (target.netPay < 0) {
        return '差引手取支給額がマイナスになっているため振込予約へ進めません';
      }
      if (!target.isBonus && appSettings.isModuleEnabled(ModuleType.expense)) {
        final expenses = _ref.read(expenseProvider);
        final hasPendingExpense = expenses.values.any(
          (e) =>
              !e.isDeleted &&
              e.linkedSalaryId == target.id &&
              e.status == ApprovalStatus.pending,
        );
        if (hasPendingExpense) {
          return '承認待ちの立替経費が残っているため振込予約へ進めません';
        }
      }
    }

    // 3. paid（支払完了）確定時 -> 月次給与に紐づく立替経費を一斉消込 (settled)
    String? newSettlementId = target.settlementId;
    bool clearSettlementId = false;
    if (nextStatus == PayrollStatus.paid &&
        target.payrollStatus != PayrollStatus.paid) {
      if (!target.isBonus) {
        newSettlementId = RecordHelper.generateRecordId('stl');
        if (appSettings.isModuleEnabled(ModuleType.expense)) {
          await _ref
              .read(expenseProvider.notifier)
              .completePayrollExpenseSettlement(
                payrollId: target.id,
                settlementId: newSettlementId,
                paidDate: target.scheduledPayDate,
                operatorUserId: appSettings.userId,
              );
        }
      }
    } else if (target.payrollStatus == PayrollStatus.paid &&
        nextStatus == PayrollStatus.planned) {
      // 4. 当期内の管理者確定解除（ロールバック）-> 経費の消込を一括解除
      clearSettlementId = true;
      if (!target.isBonus && appSettings.isModuleEnabled(ModuleType.expense)) {
        await _ref
            .read(expenseProvider.notifier)
            .revertPayrollExpenseSettlement(
              payrollId: target.id,
              operatorUserId: appSettings.userId,
            );
      }
    }

    final updated = target.copyWith(
      updatedBy: appSettings.userId,
      payrollStatus: nextStatus,
      settlementId: newSettlementId,
      clearSettlementId: clearSettlementId,
    );
    final updatedRecords = List<PayrollRecord>.from(state.records)
      ..[index] = updated;
    state = state.copyWith(records: updatedRecords);
    await _persist();
    return null;
  }

  /// 経費モジュールとの双方向紐づけ実行（ケース2・ケース3共通・月次給与専用）
  Future<void> linkExpensesToMonth({
    required String targetUserId,
    required String monthKey,
    required List<String> expenseIds,
    bool? isSingleUserCorp,
  }) async {
    if (expenseIds.isEmpty) return;
    final record = await ensureRecordForMonth(
      targetUserId: targetUserId,
      monthKey: monthKey,
    );
    if (record.isBonus) return;
    if (_isClosedPayDate(record.scheduledPayDate)) return;
    if (record.payrollStatus != PayrollStatus.planned) return;
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.isModuleEnabled(ModuleType.expense)) return;
    final activeMembers = appSettings.members.where((m) => m.isActive).toList();
    final canManage =
        appSettings.userRole == UserRole.admin ||
        appSettings.userRole == UserRole.accountant;
    final autoApprove =
        isSingleUserCorp ?? (activeMembers.length <= 1 || canManage);
    await _ref
        .read(expenseProvider.notifier)
        .linkExpensesToPayroll(
          expenseIds: expenseIds,
          payrollId: record.id,
          autoApprove: autoApprove,
          operatorUserId: appSettings.userId,
        );
    await _ref.read(expenseProvider.notifier).loadExpenses();
    await syncLinkedExpenses(record.id);
  }

  /// 紐づき立替経費の解除（またはマルチユーザー時の個別差し戻し）
  Future<void> unlinkExpenseFromMonth({
    required String payrollRecordId,
    required String expenseId,
    bool isRejected = false,
  }) async {
    final index = state.records.indexWhere((r) => r.id == payrollRecordId);
    if (index != -1 &&
        _isClosedPayDate(state.records[index].scheduledPayDate)) {
      return;
    }
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.isModuleEnabled(ModuleType.expense)) return;
    await _ref
        .read(expenseProvider.notifier)
        .unlinkExpenseFromPayroll(
          expenseId: expenseId,
          isRejected: isRejected,
          operatorUserId: appSettings.userId,
        );
    await _ref.read(expenseProvider.notifier).loadExpenses();
    await syncLinkedExpenses(payrollRecordId);
  }

  /// マルチユーザー時：申請中（pending）の立替経費を承認する
  Future<void> approveLinkedExpenses({
    required String payrollRecordId,
    required List<String> expenseIds,
  }) async {
    if (expenseIds.isEmpty) return;
    final index = state.records.indexWhere((r) => r.id == payrollRecordId);
    if (index == -1) return;
    final record = state.records[index];
    if (record.isBonus) return;
    if (_isClosedPayDate(record.scheduledPayDate)) return;
    if (record.payrollStatus != PayrollStatus.planned) return;
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.isModuleEnabled(ModuleType.expense)) return;
    await _ref
        .read(expenseProvider.notifier)
        .linkExpensesToPayroll(
          expenseIds: expenseIds,
          payrollId: record.id,
          autoApprove: true,
          operatorUserId: appSettings.userId,
        );
    await _ref.read(expenseProvider.notifier).loadExpenses();
    await syncLinkedExpenses(record.id);
  }

  /// 当該給与明細に紐づく経費のうち「承認済 (approved)」のみを再集計し、reimbursedExpenseTotal へ正式反映する
  Future<void> syncLinkedExpenses(String payrollRecordId) async {
    final index = state.records.indexWhere((r) => r.id == payrollRecordId);
    if (index == -1) return;
    final target = state.records[index];
    if (target.isBonus) return;
    if (_isClosedPayDate(target.scheduledPayDate)) return;
    final appSettings = _ref.read(settingsProvider);
    if (!appSettings.isModuleEnabled(ModuleType.expense)) return;
    final expenses = _ref.read(expenseProvider);
    final List<String> approvedIds = <String>[];
    double approvedSum = 0.0;
    for (final exp in expenses.values) {
      if (!exp.isDeleted &&
          exp.linkedSalaryId == target.id &&
          exp.status == ApprovalStatus.approved) {
        approvedIds.add(exp.id);
        approvedSum += exp.amount;
      }
    }
    final updated = target.copyWith(
      settledExpenseIds: approvedIds,
      reimbursedExpenseTotal: approvedSum,
    );
    final updatedRecords = List<PayrollRecord>.from(state.records)
      ..[index] = updated;
    state = state.copyWith(records: updatedRecords);
    await _persist();
  }

  /// 計画中（planned）明細の論理削除（SohoConfirmDeleteDialog 承認後に呼び出し）
  Future<bool> deleteRecord(String payrollRecordId) async {
    final index = state.records.indexWhere((r) => r.id == payrollRecordId);
    if (index == -1) return false;
    final target = state.records[index];
    if (_isClosedPayDate(target.scheduledPayDate)) return false;
    if (target.payrollStatus != PayrollStatus.planned) return false;
    final appSettings = _ref.read(settingsProvider);
    if (!target.isBonus && appSettings.isModuleEnabled(ModuleType.expense)) {
      for (final expId in target.settledExpenseIds) {
        await _ref
            .read(expenseProvider.notifier)
            .unlinkExpenseFromPayroll(
              expenseId: expId,
              isRejected: false,
              operatorUserId: appSettings.userId,
            );
      }
      await _ref.read(expenseProvider.notifier).loadExpenses();
    }
    final deleted = target.copyWith(
      updatedBy: appSettings.userId,
      isDeleted: true,
      settledExpenseIds: const <String>[],
      reimbursedExpenseTotal: 0.0,
    );
    final updatedRecords = List<PayrollRecord>.from(state.records)
      ..[index] = deleted;
    state = state.copyWith(records: updatedRecords);
    await _persist();
    return true;
  }

  /// マスタから単月分の初期 PayrollRecord を構築する内部ヘルパー
  PayrollRecord _buildInitialRecordFromMaster({
    required String targetUserId,
    required String monthKey,
    required UserPayrollMaster master,
    required AppSettings appSettings,
  }) {
    final profile = _resolveTargetProfile(targetUserId);
    final residentTax = master.getResidentTaxForYearMonth(monthKey);
    final gross = master.defaultBaseSalary + master.defaultAllowances;
    final incomeTax = state.settings.useAutoIncomeTax
        ? PayrollCalculator.calculateWithholdingIncomeTax(
            monthKey: monthKey,
            grossPay: gross,
            socialInsuranceTotal: master.totalSocialInsurance,
            dependentsCount: profile.dependentsCount,
          )
        : master.defaultIncomeTax;
    final scheduledPayDate = PayrollCalculator.calculateScheduledPayDate(
      monthKey: monthKey,
      settings: state.settings,
    );
    return PayrollRecord(
      id: RecordHelper.generateRecordId('pay'),
      displayCode: RecordHelper.generateMonthlyDisplayCode(
        prefix: state.settings.autoPrefix,
        monthKey: monthKey,
      ),
      tenantId: appSettings.tenantId,
      userId: targetUserId,
      createdBy: appSettings.userId,
      updatedBy: appSettings.userId,
      employeeName: profile.employeeName,
      dependentsCountSnapshot: profile.dependentsCount,
      monthKey: monthKey,
      baseSalary: master.defaultBaseSalary,
      allowances: master.defaultAllowances,
      healthInsurance: master.healthInsurance,
      nursingCareInsurance: master.nursingCareInsurance,
      welfarePension: master.welfarePension,
      employmentInsurance: master.employmentInsurance,
      incomeTax: incomeTax,
      residentTax: residentTax,
      scheduledPayDate: scheduledPayDate,
    );
  }

  /// 年末調整モジュールからの源泉徴収過不足額（+還付 / -徴収）を自動反映する
  Future<void> applyYearEndTaxAdjustment({
    required String targetUserId,
    required String monthKey,
    required double adjustmentDelta,
  }) async {
    final record = await ensureRecordForMonth(
      targetUserId: targetUserId,
      monthKey: monthKey,
    );
    if (_isClosedPayDate(record.scheduledPayDate)) return;
    if (record.payrollStatus != PayrollStatus.planned) return;
    final appSettings = _ref.read(settingsProvider);
    final updated = record.copyWith(
      updatedBy: appSettings.userId,
      yearEndTaxAdjustment: record.yearEndTaxAdjustment + adjustmentDelta,
    );
    await saveRecord(updated);
  }

  /// OSローカル通知（ID: 3001 立替経費精算期限 ＆ ID: 3003 支給日超過アラート※月次・賞与共通）の自動同期
  Future<void> syncReminderNotification() async {
    try {
      final appSettings = _ref.read(settingsProvider);
      final notificationService = NotificationService();
      final canManagePayroll =
          appSettings.userRole == UserRole.admin ||
          appSettings.userRole == UserRole.accountant;

      if (appSettings.businessMode != BusinessMode.corporate ||
          !appSettings.isModuleEnabled(ModuleType.payroll)) {
        await notificationService.cancelNotification(3001);
        await notificationService.cancelNotification(3003);
        return;
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      // ── 1. Notification ID: 3003（管理者・経理担当者のみ：支給予定日超過アラート ※月次・賞与対象） ──
      final rule3003 = appSettings.getNotificationRule('3003');
      if (!canManagePayroll || !rule3003.isEnabled) {
        await notificationService.cancelNotification(3003);
      } else {
        final activeUserIds =
            appSettings.members
                .where((m) => m.isActive)
                .map((m) => m.userId)
                .toSet()
              ..add(appSettings.userId);

        final unpaidRecords =
            state.records.where((r) {
              if (r.isDeleted) return false;
              if (!activeUserIds.contains(r.userId)) return false;
              return r.payrollStatus != PayrollStatus.paid;
            }).toList()..sort(
              (a, b) => a.scheduledPayDate.compareTo(b.scheduledPayDate),
            );

        if (unpaidRecords.isEmpty) {
          await notificationService.cancelNotification(3003);
        } else {
          final earliest = unpaidRecords.first;
          final payDay = DateTime(
            earliest.scheduledPayDate.year,
            earliest.scheduledPayDate.month,
            earliest.scheduledPayDate.day,
          );
          final overdueNotifyTime = DateTime(
            payDay.year,
            payDay.month,
            payDay.day + 1,
            9,
            0,
          );
          final overdueCount = unpaidRecords.where((r) {
            final d = DateTime(
              r.scheduledPayDate.year,
              r.scheduledPayDate.month,
              r.scheduledPayDate.day,
            );
            return today.isAfter(d);
          }).length;

          await notificationService.scheduleNotification(
            id: 3003,
            title: '【給与・賞与未払アラート】支給予定日を超過しています',
            body: overdueCount > 0
                ? '支給予定日を過ぎても支払完了になっていない給与・賞与明細が $overdueCount件 あります。確認してください。'
                : '支給予定日までに支払完了登録が行われない場合、翌朝に通知されます。',
            scheduledDate: overdueNotifyTime,
          );
        }
      }

      // ── 2. Notification ID: 3001（未精算立替経費の7営業日前リマインド） ──
      if (!appSettings.isModuleEnabled(ModuleType.expense)) {
        await notificationService.cancelNotification(3001);
        return;
      }

      final expenses = _ref.read(expenseProvider);
      final hasUnsettledExpense = expenses.values.any(
        (e) =>
            !e.isDeleted &&
            e.status == ApprovalStatus.approved &&
            e.isReimbursable &&
            e.settlementStatus == SettlementStatus.unsettled,
      );

      final currentMonthKey =
          '${now.year}-${now.month.toString().padLeft(2, '0')}';
      final currentRec = state.findRecord(appSettings.userId, currentMonthKey);

      if (hasUnsettledExpense &&
          currentRec != null &&
          currentRec.payrollStatus == PayrollStatus.planned) {
        final remindDateTime = PayrollCalculator.calculateExpenseRemindDateTime(
          currentRec.scheduledPayDate,
        );
        if (remindDateTime.isAfter(now)) {
          await notificationService.scheduleNotification(
            id: 3001,
            title: '【未精算経費のお知らせ】',
            body: '給与支払日の7営業日前です。未精算の経費明細が存在します。振込予約の締め切り前に給与合算の対象を選択してください。',
            scheduledDate: remindDateTime,
          );
          return;
        }
      }

      await notificationService.cancelNotification(3001);
    } catch (_) {
      // デスクトップ環境等でローカル通知未初期化時は安全に握りつぶす
    }
  }
}

/// 👔 給与モジュール Riverpod プロバイダ
final payrollProvider = StateNotifierProvider<PayrollNotifier, PayrollState>((
  ref,
) {
  final repo = ref.watch(payrollRepositoryProvider);
  return PayrollNotifier(repo, ref);
});
