import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/accounting/accounting_provider.dart';
import '../../features/attendance/attendance_provider.dart';
import '../../features/expense/expense_provider.dart';
import '../../features/payroll/payroll_provider.dart';
import '../../features/sales/sales_provider.dart';
import '../../features/settings/settings_provider.dart';
import '../../features/tax_payment/tax_payment_provider.dart';
import '../../features/year_end_tax/year_end_tax_provider.dart';
import 'local_device_settings_storage.dart';

/// ☁️ 端末内の全モジュール最新更新日時をリアルタイム監視する共通プロバイダ
final latestLocalDataTimestampProvider = Provider<DateTime>((ref) {
  DateTime latest = ref.watch(settingsProvider.select((s) => s.lastUpdatedAt));

  void checkDate(DateTime? dt) {
    if (dt != null && dt.isAfter(latest)) {
      latest = dt;
    }
  }

  // 1. 勤怠・経費・固定費・販売・給与
  for (final r in ref.watch(attendanceProvider).values) {
    checkDate(r.updatedAt);
  }
  for (final r in ref.watch(expenseProvider).values) {
    checkDate(r.updatedAt);
  }
  for (final r in ref.watch(fixedCostsProvider).values) {
    checkDate(r.updatedAt);
  }
  for (final r in ref.watch(salesRecordListProvider)) {
    checkDate(r.updatedAt);
  }
  for (final r in ref.watch(payrollProvider).records) {
    checkDate(r.updatedAt);
  }

  // 2. 会計・年末調整・納税
  checkDate(ref.watch(accountingSettingsProvider).updatedAt);
  for (final r in ref.watch(manualJournalListProvider)) {
    checkDate(r.updatedAt);
  }
  final activeYearEnd = ref.watch(yearEndTaxProvider).activeRecord;
  if (activeYearEnd != null) {
    checkDate(activeYearEnd.updatedAt);
  }
  for (final r in ref.watch(taxPaymentProvider).records) {
    checkDate(r.updatedAt);
  }

  return latest;
});

/// ⚠️ クラウドへの未保存（アップロード忘れ）があるかを判定する共通プロバイダ
final hasUnsyncedCloudChangesProvider = Provider<bool>((ref) {
  final deviceConfig = ref.watch(localDeviceConfigProvider);
  final latestLocal = ref.watch(latestLocalDataTimestampProvider);
  return deviceConfig.hasUnsyncedLocalChanges(latestLocal);
});
