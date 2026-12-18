// ==========================================
// FILE: lib/features/attendance/attendance_home_card.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'attendance_detail_page.dart';
import 'attendance_edit_sheet.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// 📌 勤怠モジュール コックピットホームカード UI
class AttendanceHomeCard extends ConsumerWidget {
  const AttendanceHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final notifier = ref.read(attendanceProvider.notifier);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );

    // 自分自身のユーザーID（ホームカードの個人サマリー・打刻は常にログイン本人基準）
    final myUserId = appSettings.userId;

    final todayKey = AttendanceNotifier.todayKey();
    final todayCompositeKey = AttendanceNotifier.composeRecordKey(
      myUserId,
      todayKey,
    );
    final todayRecord = attendanceMap[todayCompositeKey];

    final hasClockIn = todayRecord?.clockIn != null;
    final hasClockOut = todayRecord?.clockOut != null;
    final isWorking = hasClockIn && !hasClockOut;
    final isCompleted = hasClockIn && hasClockOut;

    // ③ 個人向けアラート（自分の前日以前の退勤打刻漏れ）
    final hasPersonalWarning = attendanceMap.values.any(
      (r) =>
          !r.isDeleted &&
          r.userId == myUserId &&
          r.isClockedIn &&
          r.dateKey != todayKey,
    );

    final netHours =
        todayRecord?.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        ) ??
        0.0;

    final clockInStr = hasClockIn
        ? DateFormat('HH:mm').format(todayRecord!.clockIn!)
        : '--:--';
    final clockOutStr = hasClockOut
        ? DateFormat('HH:mm').format(todayRecord!.clockOut!)
        : '--:--';

    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    double weekExpected = 0.0;
    double weekActual = 0.0;

    for (int i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      final dateKey = DateFormat('yyyy-MM-dd').format(d);
      final compositeKey = AttendanceNotifier.composeRecordKey(
        myUserId,
        dateKey,
      );
      final rec = attendanceMap[compositeKey];
      if (rec != null && !rec.isDeleted) {
        weekExpected += rec.expectedHours;
        weekActual += rec.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        );
      }
    }
    final weekDiff = weekActual - weekExpected;

    // ①・② 管理者・担当者向けチーム集計（2名以上運用時）
    final isMultiTeam =
        appSettings.canSwitchTargetUser &&
        appSettings.activeMembers.length >= 2;
    final activeIds = appSettings.activeMembers.map((m) => m.userId).toSet();
    final monthPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}-';

    int teamForgotClockOutCount = 0;
    double teamMonthActualHours = 0.0;
    final Set<String> teamWorkingTodayUsers = {};

    if (isMultiTeam) {
      for (final rec in attendanceMap.values) {
        if (rec.isDeleted || !activeIds.contains(rec.userId)) continue;
        if (rec.isClockedIn && rec.dateKey != todayKey) {
          teamForgotClockOutCount++;
        }
        if (rec.dateKey == todayKey && rec.clockIn != null) {
          teamWorkingTodayUsers.add(rec.userId);
        }
        if (rec.dateKey.startsWith(monthPrefix)) {
          teamMonthActualHours += rec.calculateNetWorkHours(
            roundingUnit: settings.roundingUnit,
          );
        }
      }
    }

    final String? managerAlertMsg = (isMultiTeam && teamForgotClockOutCount > 0)
        ? 'チーム内で前日以前の退勤打刻漏れが $teamForgotClockOutCount件あります。'
        : null;

    final diffAccent = weekDiff >= 0 ? palette.success : palette.warning;
    final badgeBgAlpha = palette.isLight ? 0.14 : 0.22;
    // ==========================================
    // FILE: lib/features/attendance/attendance_home_card.dart (2/3)
    // ==========================================
    return CockpitModuleCard(
      title: '勤怠管理',
      summaryLabel: isMultiTeam ? '本日の稼働（自分）' : '本日の稼働',
      mainSummary: '${netHours.toStringAsFixed(1)}h',
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          ModuleType.attendance.icon,
          color: palette.primary,
          size: 18,
        ),
      ),
      // ① 管理者・担当者向けアラート
      managerAlertMessage: managerAlertMsg,
      isManagerCriticalAlert: teamForgotClockOutCount > 0,
      // ② チーム進捗画面へ
      teamProgressSummary: isMultiTeam
          ? '本日出勤 ${teamWorkingTodayUsers.length}/${appSettings.activeMembers.length}名・今月累計 ${teamMonthActualHours.toStringAsFixed(1)}h'
          : null,
      onTeamProgressTap: isMultiTeam
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      const AttendanceDetailPage(initialTeamMode: true),
                ),
              );
            }
          : null,
      // ③ 個人向けアラート
      hasPendingTask: hasPersonalWarning,
      isCriticalAlert: hasPersonalWarning,
      pendingTaskMessage: hasPersonalWarning
          ? '前日以前の退勤打刻漏れが検知されています。打刻内容をご確認ください。'
          : null,
      // ④ 詳細画面へ（個人モード）
      onDetailTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const AttendanceDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildTimeStatTile(
                  palette: palette,
                  typo: typo,
                  label: '出勤時刻',
                  timeText: clockInStr,
                  icon: Icons.login_rounded,
                  isHighlight: isWorking,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _buildTimeStatTile(
                  palette: palette,
                  typo: typo,
                  label: '退勤時刻',
                  timeText: clockOutStr,
                  icon: Icons.logout_rounded,
                  isHighlight: hasClockOut,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 1,
                child: _buildTimeStatTile(
                  palette: palette,
                  typo: typo,
                  label: '休憩',
                  timeText:
                      '${todayRecord?.breakHours.toStringAsFixed(1) ?? "1.0"}h',
                  icon: Icons.coffee_rounded,
                  isHighlight: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border, width: 0.8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '今週の予実',
                  style: typo.caption.copyWith(
                    color: palette.textSecondary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '予 ${weekExpected.toStringAsFixed(1)}h',
                      style: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '/',
                        style: typo.bodySmall.copyWith(color: palette.border),
                      ),
                    ),
                    Text(
                      '実 ${weekActual.toStringAsFixed(1)}h',
                      style: typo.bodySmall.copyWith(
                        color: palette.primary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: diffAccent.withValues(alpha: badgeBgAlpha),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${weekDiff >= 0 ? "+" : ""}${weekDiff.toStringAsFixed(1)}h',
                        style: typo.caption.copyWith(
                          color: diffAccent,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      alwaysActions: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: hasClockIn ? palette.border : palette.primary,
              foregroundColor: hasClockIn
                  ? palette.textSecondary
                  : palette.onPrimary,
              elevation: hasClockIn ? 0 : 2,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: !hasClockIn
                ? () => notifier.clockIn(targetUserId: myUserId)
                : null,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(
              hasClockIn ? '出勤済み' : '出勤打刻',
              style: typo.bodyMedium.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: hasClockIn ? palette.textSecondary : palette.onPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isWorking ? palette.success : palette.border,
              foregroundColor: isWorking ? Colors.white : palette.textSecondary,
              elevation: isWorking ? 2 : 0,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isWorking
                ? () => notifier.clockOut(targetUserId: myUserId)
                : null,
            icon: const Icon(Icons.stop_rounded, size: 18),
            label: Text(
              isCompleted ? '退勤完了' : '退勤打刻',
              style: typo.bodyMedium.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: isWorking ? Colors.white : palette.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: Icon(Icons.tune_rounded, color: palette.primary),
          tooltip: '自分の予実・工数調整シートを開く',
          style: IconButton.styleFrom(
            backgroundColor: palette.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: palette.border),
            ),
          ),
          onPressed: () {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (context) => AttendanceEditSheet(targetUserId: myUserId),
            );
          },
        ),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_home_card.dart (3/3)
  // ==========================================
  Widget _buildTimeStatTile({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String label,
    required String timeText,
    required IconData icon,
    required bool isHighlight,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isHighlight ? palette.primary : palette.border,
          width: isHighlight ? 1.2 : 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 12,
                color: isHighlight ? palette.primary : palette.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: typo.caption.copyWith(
                    color: palette.textSecondary,
                    fontFamily: 'Monospace',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            timeText,
            style: typo.bodyMedium.copyWith(
              color: isHighlight ? palette.primary : palette.textPrimary,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
