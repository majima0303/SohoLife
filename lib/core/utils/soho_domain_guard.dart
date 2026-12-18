import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/accounting/accounting_provider.dart';
import '../../features/settings/settings_provider.dart';
import 'business_day_helper.dart';

/// 🛡️ 業務ロジック・過年度繰越ロック・RBAC権限判定の共通ガード拡張 (Ref用：Provider/Notifier内部向け)
extension SohoRefDomainGuard on Ref {
  /// 指定日が繰越確定済み会計年度に属するかを判定（単発読み取り）
  bool isDateClosed(DateTime? targetDate) {
    if (targetDate == null) return false;
    final appSettings = read(settingsProvider);
    final accSettings = read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// 指定年度が繰越確定済みかを判定（単発読み取り）
  bool isFiscalYearClosed(int fiscalYear) {
    final accSettings = read(accountingSettingsProvider);
    return accSettings.closedFiscalYears.contains(fiscalYear);
  }

  /// 管理者または経理担当権限を持つか（単発読み取り）
  bool get canManageRecords => read(settingsProvider).canManageRecords;

  /// 指定ユーザーのレコードを操作・編集可能か（単発読み取り）
  bool canEditUserRecord(String recordUserId) =>
      read(settingsProvider).canEditUserRecord(recordUserId);
}

/// 🛡️ 業務ロジック・過年度繰越ロック・RBAC権限判定の共通ガード拡張 (WidgetRef用：UI/Sheet向け)
extension SohoWidgetRefDomainGuard on WidgetRef {
  /// 指定日が繰越確定済み会計年度に属するかを監視判定（UIリアクティブ更新用）
  bool watchIsDateClosed(DateTime? targetDate) {
    if (targetDate == null) return false;
    final appSettings = watch(settingsProvider);
    final accSettings = watch(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// 指定日が繰越確定済み会計年度に属するかを判定（イベントハンドラ内の単発読み取り用）
  bool isDateClosed(DateTime? targetDate) {
    if (targetDate == null) return false;
    final appSettings = read(settingsProvider);
    final accSettings = read(accountingSettingsProvider);
    return BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
  }

  /// 指定年度が繰越確定済みかを監視判定（UIリアクティブ更新用）
  bool watchIsFiscalYearClosed(int fiscalYear) {
    final accSettings = watch(accountingSettingsProvider);
    return accSettings.closedFiscalYears.contains(fiscalYear);
  }

  /// 指定年度が繰越確定済みかを判定（単発読み取り用）
  bool isFiscalYearClosed(int fiscalYear) {
    final accSettings = read(accountingSettingsProvider);
    return accSettings.closedFiscalYears.contains(fiscalYear);
  }

  /// 管理者または経理担当権限を持つかを監視判定
  bool get watchCanManageRecords => watch(settingsProvider).canManageRecords;

  /// 管理者または経理担当権限を持つかを単発読み取り
  bool get canManageRecords => read(settingsProvider).canManageRecords;

  /// 指定ユーザーのレコードを操作・編集可能かを監視判定
  bool watchCanEditUserRecord(String recordUserId) =>
      watch(settingsProvider).canEditUserRecord(recordUserId);

  /// 指定ユーザーのレコードを操作・編集可能かを単発読み取り
  bool canEditUserRecord(String recordUserId) =>
      read(settingsProvider).canEditUserRecord(recordUserId);
}
