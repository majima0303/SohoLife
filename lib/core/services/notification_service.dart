import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

/// 🔔 OSローカル通知サービス (`spec_core-v5.md` 第7.2項準拠)
///
/// 機能別ID帯域セグメント:
/// - `1001`: 勤怠管理（月次締め・打刻漏れ）
/// - `200000〜299999`: 販売・売上管理（入金予定日リマインド）
/// - '3001': 給与・立替経費精算期限（支給日の7営業日前）
/// - '3002': 経費支払予定日リマインド
/// - '3003': 給与支給予定日超過アラート（管理者・経理担当者のみ／支給日翌朝 09:00）
/// - `4001`: 年末調整（控除申告・提出期限リマインド）
/// - `4002`: 年末調整（承認待ち通知）
/// - `5001`: 納税管理（国税・地方税納付期限リマインド）
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, Timer> _fallbackTimers = {};
  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const linuxInit = LinuxInitializationSettings(
        defaultActionName: 'Open notification',
      );
      const windowsInit = WindowsInitializationSettings(
        appName: 'SOHO LIFE',
        appUserModelId: 'com.soholife.app',
        guid: 'd49b0314-ee7a-4626-bf79-97cdb8a991bb',
      );

      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
        linux: linuxInit,
        windows: windowsInit,
      );

      await _plugin.initialize(settings: initSettings);
      _isInitialized = true;
    } catch (_) {
      // デスクトップやテスト環境での初期化例外を吸収し、業務フローを阻害しない
    }
  }

  NotificationDetails _buildDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'soho_life_reminders',
        'SOHO LIFE 業務リマインダー',
        channelDescription: '勤怠・売上・経費・給与・年末調整・納税の期限通知',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );
  }

  /// 指定日時にローカル通知をスケジュール登録
  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    try {
      if (!_isInitialized) await initialize();
      _fallbackTimers[id]?.cancel();

      final now = DateTime.now();
      final effectiveDate = scheduledDate.isBefore(now)
          ? now.add(const Duration(seconds: 5))
          : scheduledDate;

      final tzDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
        tz.UTC,
        effectiveDate.toUtc().millisecondsSinceEpoch,
      );

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: _buildDetails(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      // Windowsデスクトップ等でzonedSchedule未サポート時はタイマーフォールバックを使用
      try {
        final delay = scheduledDate.difference(DateTime.now());
        if (delay <= Duration.zero) {
          await _plugin.show(
            id: id,
            title: title,
            body: body,
            notificationDetails: _buildDetails(),
          );
        } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
          _fallbackTimers[id] = Timer(delay, () async {
            try {
              await _plugin.show(
                id: id,
                title: title,
                body: body,
                notificationDetails: _buildDetails(),
              );
            } catch (_) {}
          });
        }
      } catch (_) {}
    }
  }

  /// 指定IDのスケジュール済み通知をキャンセル
  Future<void> cancelNotification(int id) async {
    try {
      _fallbackTimers[id]?.cancel();
      _fallbackTimers.remove(id);
      if (!_isInitialized) await initialize();
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  /// すべてのスケジュール済み通知をキャンセル
  Future<void> cancelAllNotifications() async {
    try {
      for (final timer in _fallbackTimers.values) {
        timer.cancel();
      }
      _fallbackTimers.clear();
      if (!_isInitialized) await initialize();
      await _plugin.cancelAll();
    } catch (_) {}
  }
}

/// NotificationService Riverpod プロバイダ
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});
