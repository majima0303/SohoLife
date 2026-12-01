import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_bottom_sheet.dart';
import 'attendance_detail_page.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';
import '../../core/widgets/cockpit_module_card.dart';

/// 📌 勤怠管理 コックピットホームカード UI
/// 
/// `spec_attendance-v2.md` 確定仕様に100%準拠。
/// - スタート画面（HomePage）のアコーディオンモジュールとして配置。
/// - ワンタップ出勤/退勤打刻アクションバー（常時表示）
/// - 前日以前の退勤漏れ警告自動検知 ＆ 強制アコーディオン展開
/// - 本日純労働時間（0.1h / 0.5h 丸め反映）および標準シフト進捗バー
/// - 全カラーテーマ (Navy, OLED, Slate, Clean Light, OS Default) にリアルタイム完全同調
class AttendanceHomeCard extends ConsumerWidget {
  const AttendanceHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final notifier = ref.read(attendanceProvider.notifier);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    final todayKey = AttendanceNotifier.todayKey();
    final todayRecord = map[todayKey];
    final isClockedIn = todayRecord?.isClockedIn ?? false;
    final hasWarning = notifier.hasOvernightClockOutWarning();

    final netHours = todayRecord?.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        ) ??
        0.0;

    return CockpitModuleCard(
      title: '📌 勤怠管理',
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
      pendingTaskMessage:
          hasWarning ? '前日の退勤打刻がされていません。打刻を確認してください。' : null,
      onDetailTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const AttendanceDetailPage(),
          ),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '本日純労働時間',
                style: TextStyle(
                  fontFamily: 'Monospace',
                  color: palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${netHours.toStringAsFixed(1)}h',
                style: const TextStyle(
                  fontFamily: 'Monospace',
                  color: AppColors.flightOrange,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (netHours / settings.defaultShiftHours).clamp(0.0, 1.0),
            backgroundColor: palette.border,
            color: AppColors.flightOrange,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
      alwaysActions: [
        // 出勤打刻ボタン
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isClockedIn ? palette.border : AppColors.flightOrange,
              foregroundColor:
                  isClockedIn ? palette.textSecondary : Colors.white,
              elevation: isClockedIn ? 0 : 2,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isClockedIn ? null : () => notifier.clockIn(),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text(
              '出勤打刻',
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // 退勤打刻ボタン
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isClockedIn ? AppColors.successGreen : palette.border,
              foregroundColor:
                  isClockedIn ? Colors.white : palette.textSecondary,
              elevation: isClockedIn ? 2 : 0,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isClockedIn ? () => notifier.clockOut() : null,
            icon: const Icon(Icons.stop_rounded, size: 18),
            label: const Text(
              '退勤打刻',
              style: TextStyle(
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
          tooltip: '予実・打刻シート起動',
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
}
