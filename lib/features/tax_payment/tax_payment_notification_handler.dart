import '../../core/services/notification_service.dart';
import '../../core/utils/business_day_helper.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_model.dart';

/// 🔔 納税リマインド OS ローカル通知ハンドラ (`Notification ID: 5001` 系統)
class TaxPaymentNotificationHandler {
  final NotificationService _notificationService;

  const TaxPaymentNotificationHandler(this._notificationService);

  static const int baseNotificationId = 5001;

  /// 有効・未納付の納税スケジュールに対して期限前営業日リマインドを同期
  Future<void> syncReminders({
    required List<TaxPaymentRecord> records,
    required NotificationRuleConfig rule,
  }) async {
    // 既存予約スロット（最大24件分）をクリアして再計算
    for (int i = 0; i < 24; i++) {
      await _notificationService.cancelNotification(baseNotificationId + i);
    }

    if (!rule.isEnabled) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final pending = records.where((r) {
      if (r.isDeleted || !r.isApplicable || r.isPaid) return false;
      final dueDay = DateTime(r.dueDate.year, r.dueDate.month, r.dueDate.day);
      if (dueDay.isBefore(today)) return false;

      final notifyStart = BusinessDayHelper.subtractBusinessDays(
        dueDay,
        rule.daysBefore,
      );
      return !today.isBefore(notifyStart);
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    for (int i = 0; i < pending.length && i < 24; i++) {
      final target = pending[i];
      final triggerDate = DateTime(
        now.year,
        now.month,
        now.day,
        rule.notifyHour,
        rule.notifyMinute,
      );
      final scheduledAt = triggerDate.isAfter(now)
          ? triggerDate
          : triggerDate.add(const Duration(days: 1));

      await _notificationService.scheduleNotification(
        id: baseNotificationId + i,
        title: '🏛️ 納税期限のお知らせ',
        body:
            '${target.taxCategory.label}（${target.targetPeriod}）の納付期限（${target.dueDate.month}/${target.dueDate.day}）が近づいています。',
        scheduledDate: scheduledAt,
      );
    }
  }
}
