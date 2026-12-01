import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// 🔔 SOHO LIFE OSローカル通知コアサービス (Local Notifications)
/// 
/// `spec_core-v2.md` 確定仕様に100%準拠。
/// 完全スタンドアロン（オフライン完結）。
/// Notification ID 衝突防止帯域管理:
/// - 勤怠打刻漏れ通知: 1001 固定ID
/// - 売上入金予定日リマインド: 2000 + (salesRecordId.hashCode.abs() % 1000)
/// - 給与5日前未精算立替経費リマインド: 3001 固定ID
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  /// 初期化（OS通知チャネル設定 ＆ タイムゾーン初期化）
  Future<void> initialize() async {
    if (_isInitialized) return;

    tz.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    // 💡 Windows / Linux デスクトップ環境用の初期化設定を追加
    const linuxInit = LinuxInitializationSettings(
      defaultActionName: 'Open notification',
    );
      

    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
      macOS: iosInit,
      linux: linuxInit,
    );

    try {
      await _plugin.initialize(
        settings: initSettings,
      );
     } catch (e) {
      // デスクトップ環境等で通知プラットフォーム未対応の場合はキャッチしてアプリ起動を優先
      debugPrint('NotificationService initialize warning: $e');
    }
    _isInitialized = true;
  }

  /// 指定日時にローカル通知をスケジュール予約
  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    await initialize();

    // 過去日時の場合はスケジュール不可
    if (scheduledDate.isBefore(DateTime.now())) return;

    final tzScheduled = tz.TZDateTime.from(scheduledDate, tz.local);

    const androidDetails = AndroidNotificationDetails(
      'soho_life_alerts',
      'SOHO LIFE コックピットアラート',
      channelDescription: '勤怠打刻漏れ・売上入金・経費精算のリマインド通知',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tzScheduled,
      notificationDetails: notificationDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  /// 指定IDの通知予約を取り消し（キャンセル）
  Future<void> cancelNotification(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }

  /// すべての通知予約を一括取り消し
  Future<void> cancelAllNotifications() async {
    await initialize();
    await _plugin.cancelAll();
  }
}

/// NotificationService Riverpod Provider
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});
