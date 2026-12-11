import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'attendance_edit_sheet.dart';
import 'attendance_detail_page.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';
import '../../core/widgets/cockpit_module_card.dart';

/// 📌 勤怠モジュール コックピットホームカード UI
///
/// `spec_attendance-v6.md` 確定仕様に100%準拠。
/// - スタート画面（HomePage）のアコーディオンモジュールとして配置。
/// - ワンタップ出勤/退勤打刻アクションバー（常時表示、退勤完了時は全ボタン不活性）
/// - 出勤時刻・退勤時刻・休憩時間の横幅比率 (2 : 2 : 1) レイアウト最適化
/// - 前日以前の退勤漏れ警告自動検知 ＆ 強制アコーディオン展開
/// - 本日純労働時間（0.1h / 0.5h 出勤切り上げ・退勤切り捨て適用）および標準シフト進捗バー
class AttendanceHomeCard extends ConsumerWidget {
  const AttendanceHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final notifier = ref.read(attendanceProvider.notifier);
    final appThemeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.fromMode(appThemeMode);

    final todayKey = AttendanceNotifier.todayKey();
    final todayRecord = attendanceMap[todayKey];

    final hasClockIn = todayRecord?.clockIn != null;
    final hasClockOut = todayRecord?.clockOut != null;
    final isWorking = hasClockIn && !hasClockOut; // 出勤中（退勤未完了）
    final isCompleted = hasClockIn && hasClockOut; // 本日の打刻完了

    final hasWarning = notifier.hasOvernightClockOutWarning();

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

    // 今週（月曜〜日曜）の予実集計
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
      final key = DateFormat('yyyy-MM-dd').format(d);
      final rec = attendanceMap[key];
      if (rec != null && !rec.isDeleted) {
        weekExpected += rec.expectedHours;
        weekActual += rec.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        );
      }
    }
    final weekDiff = weekActual - weekExpected;
    final hasOvernightWarning = ref
        .read(attendanceProvider.notifier)
        .hasOvernightClockOutWarning();

    return CockpitModuleCard(
      title: '勤怠管理',
      summaryLabel: '本日の稼働',
      mainSummary: '${netHours.toStringAsFixed(1)}h',
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.flightOrange.withOpacity(0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.access_time_filled_rounded,
          color: AppColors.flightOrange,
          size: 18,
        ),
      ),
      hasPendingTask: hasWarning,
      isCriticalAlert: hasOvernightWarning,
      pendingTaskMessage: hasWarning
          ? '前日以前の退勤打刻漏れが検知されています。打刻内容をご確認ください。'
          : null,
      onDetailTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const AttendanceDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 出退勤時刻サマリー行 (比率 2 : 2 : 1)
          Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildTimeStatTile(
                  palette: palette,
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
                  label: '休憩',
                  timeText:
                      '${todayRecord?.breakHours.toStringAsFixed(1) ?? "1.0"}h',
                  icon: Icons.coffee_rounded,
                  isHighlight: false,
                ),
              ),
            ],
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.background.withOpacity(0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border, width: 0.8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '今週の予実',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '予 ${weekExpected.toStringAsFixed(1)}h',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '/',
                        style: TextStyle(color: palette.border, fontSize: 12),
                      ),
                    ),
                    Text(
                      '実 ${weekActual.toStringAsFixed(1)}h',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 12,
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
                        color:
                            (weekDiff >= 0
                                    ? AppColors.successGreen
                                    : AppColors.flightOrange)
                                .withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${weekDiff >= 0 ? "+" : ""}${weekDiff.toStringAsFixed(1)}h',
                        style: TextStyle(
                          color: weekDiff >= 0
                              ? AppColors.successGreen
                              : AppColors.flightOrange,
                          fontSize: 11,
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
        // 出勤打刻ボタン（未出勤のときのみ活性、出勤中および退勤完了時は非活性）
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: hasClockIn
                  ? palette.border
                  : AppColors.flightOrange,
              foregroundColor: hasClockIn
                  ? palette.textSecondary
                  : Colors.white,
              elevation: hasClockIn ? 0 : 2,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: !hasClockIn ? () => notifier.clockIn() : null,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(
              hasClockIn ? '出勤済み' : '出勤打刻',
              style: const TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // 退勤打刻ボタン（出勤中のときのみ活性、未出勤および退勤完了時は非活性）
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isWorking
                  ? AppColors.successGreen
                  : palette.border,
              foregroundColor: isWorking ? Colors.white : palette.textSecondary,
              elevation: isWorking ? 2 : 0,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isWorking ? () => notifier.clockOut() : null,
            icon: const Icon(Icons.stop_rounded, size: 18),
            label: Text(
              isCompleted ? '退勤完了' : '退勤打刻',
              style: const TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // 打刻調整・工数入力ボトムシート起動ボタン
        IconButton(
          icon: const Icon(Icons.tune_rounded, color: AppColors.flightOrange),
          tooltip: '予実・工数調整シートを開く',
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
              builder: (context) => const AttendanceBottomSheet(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTimeStatTile({
    required AppThemePalette palette,
    required String label,
    required String timeText,
    required IconData icon,
    required bool isHighlight,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: palette.background.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isHighlight ? AppColors.flightOrange : palette.border,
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
                color: isHighlight
                    ? AppColors.flightOrange
                    : palette.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10,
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
            style: TextStyle(
              color: isHighlight ? AppColors.flightOrange : palette.textPrimary,
              fontSize: 13,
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
