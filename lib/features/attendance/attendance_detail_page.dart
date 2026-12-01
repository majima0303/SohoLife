import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_bottom_sheet.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';
import 'batch_schedule_dialog.dart';

/// 📅 勤怠明細 ＆ 月次集計詳細画面 UI (spec_attendance-v5.md 確定仕様100%準拠)
/// 
/// - UIテーマへ完全動的同調。
/// - 月選択ヘッダー ＆ 前月・次月切り替えドラムロールモーダル。
/// - 月次KPIサマリー（予定合計, 実績合計, 予実差異, 実出勤日数, 有休消化日数）。
/// - 事前カレンダー枠（1日〜末日）日別予実統合リスト。
/// - 勤務区分（AttendanceDayType）別カラフルバッジ表示。
/// - 右上 [ ⚡ 予定一括 ] ボタンによる BatchScheduleDialog 起動。
/// - Riverpod post-frame callback による安全なカレンダー枠自動補完。
class AttendanceDetailPage extends ConsumerStatefulWidget {
  const AttendanceDetailPage({super.key});

  @override
  ConsumerState<AttendanceDetailPage> createState() =>
      _AttendanceDetailPageState();
}

class _AttendanceDetailPageState extends ConsumerState<AttendanceDetailPage> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureMonthRecords();
    });
  }

  void _ensureMonthRecords() {
    if (!mounted) return;
    ref
        .read(attendanceProvider.notifier)
        .ensureMonthRecordsExist(_selectedMonth);
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureMonthRecords();
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureMonthRecords();
    });
  }

  @override
  Widget build(BuildContext context) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    final daysInMonth =
        DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0).day;

    // 月間レコードの抽出 ＆ 集計計算
    double totalExpectedHours = 0.0;
    double totalNetHours = 0.0;
    int workDaysCount = 0;
    double paidLeaveDaysCount = 0.0;

    for (int day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final record = attendanceMap[dateKey];
      if (record != null) {
        totalExpectedHours += record.expectedHours;
        final net =
            record.calculateNetWorkHours(roundingUnit: settings.roundingUnit);
        if (net > 0) {
          totalNetHours += net;
          workDaysCount++;
        }
        if (record.dayType == AttendanceDayType.paidLeave) {
          paidLeaveDaysCount += 1.0;
        } else if (record.dayType == AttendanceDayType.halfPaidLeave) {
          paidLeaveDaysCount += 0.5;
        }
      }
    }

    final varianceHours = totalNetHours - totalExpectedHours;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(
          '📌 勤怠月次集計・明細一覧',
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        iconTheme: IconThemeData(color: palette.textPrimary),
        backgroundColor: palette.card.withOpacity(0.85),
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => BatchScheduleDialog(targetMonth: _selectedMonth),
                );
              },
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: const Text(
                '予定一括',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // 1. 月選択ヘッダーバー
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border, width: 1.0),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  color: palette.textPrimary,
                  onPressed: _previousMonth,
                  tooltip: '前月へ',
                ),
                InkWell(
                  onTap: () => _showMonthPicker(context, palette),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: AppColors.flightOrange,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          DateFormat('yyyy年 MM月').format(_selectedMonth),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_drop_down_rounded,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  color: palette.textPrimary,
                  onPressed: _nextMonth,
                  tooltip: '次月へ',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. 月次統計 KPI グリッドカード
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border, width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '今月の勤務成績サマリー',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${_selectedMonth.year}/${_selectedMonth.month.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '予定合計',
                        value: '${totalExpectedHours.toStringAsFixed(1)}h',
                        isPrimary: false,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '実績合計',
                        value: '${totalNetHours.toStringAsFixed(1)}h',
                        isPrimary: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '予実差異',
                        value:
                            '${varianceHours >= 0 ? "+" : ""}${varianceHours.toStringAsFixed(1)}h',
                        isPrimary: false,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '出勤 / 有休',
                        value: '$workDaysCount日 / ${paidLeaveDaysCount.toStringAsFixed(1)}日',
                        isPrimary: false,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 3. 日別予実統合リスト
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '日別予実統合明細',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '全 $daysInMonth 日間',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          ...List.generate(daysInMonth, (index) {
            final day = index + 1;
            final dateObj = DateTime(_selectedMonth.year, _selectedMonth.month, day);
            final dateKey =
                '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

            final record = attendanceMap[dateKey];
            final netHours =
                record?.calculateNetWorkHours(roundingUnit: settings.roundingUnit) ?? 0.0;
            final expectedHours = record?.expectedHours ?? 0.0;
            final dayType = record?.dayType ?? AttendanceDayType.work;
            final isWeekend =
                dateObj.weekday == DateTime.saturday || dateObj.weekday == DateTime.sunday;
            final isToday =
                DateFormat('yyyy-MM-dd').format(DateTime.now()) == dateKey;

            final weekdayStr = ['月', '火', '水', '木', '金', '土', '日'][dateObj.weekday - 1];

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isToday
                    ? AppColors.flightOrange.withOpacity(0.08)
                    : palette.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isToday
                      ? AppColors.flightOrange
                      : (isWeekend
                          ? palette.border.withOpacity(0.5)
                          : palette.border),
                  width: isToday ? 1.5 : 1.0,
                ),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isWeekend ? palette.background : palette.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: dateObj.weekday == DateTime.sunday
                          ? AppColors.errorRed.withOpacity(0.5)
                          : (dateObj.weekday == DateTime.saturday
                              ? AppColors.infoBlue.withOpacity(0.5)
                              : palette.border),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: dateObj.weekday == DateTime.sunday
                              ? AppColors.errorRed
                              : (dateObj.weekday == DateTime.saturday
                                  ? AppColors.infoBlue
                                  : palette.textPrimary),
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      Text(
                        weekdayStr,
                        style: TextStyle(
                          color: dateObj.weekday == DateTime.sunday
                              ? AppColors.errorRed
                              : (dateObj.weekday == DateTime.saturday
                                  ? AppColors.infoBlue
                                  : palette.textSecondary),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                title: Row(
                  children: [
                    _buildDayTypeBadge(dayType, palette),
                    const SizedBox(width: 8),
                    Text(
                      expectedHours > 0.0
                          ? '予定: ${expectedHours.toStringAsFixed(1)}h'
                          : '予定: 未設定',
                      style: TextStyle(
                        color: expectedHours > 0.0
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    record?.clockIn != null
                        ? '打刻: ${DateFormat('HH:mm').format(record!.clockIn!)} ~ ${record.clockOut != null ? DateFormat('HH:mm').format(record.clockOut!) : "--:--"}'
                        : '未打刻',
                    style: TextStyle(
                      color: record?.clockIn != null
                          ? palette.textPrimary
                          : palette.textSecondary,
                      fontSize: 12,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${netHours.toStringAsFixed(1)}h',
                      style: TextStyle(
                        color: netHours > 0
                            ? AppColors.flightOrange
                            : palette.textSecondary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.edit_note_rounded,
                      color: palette.textSecondary,
                      size: 20,
                    ),
                  ],
                ),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => AttendanceBottomSheet(dateKey: dateKey),
                  );
                },
              ),
            );
          }),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required String value,
    required bool isPrimary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isPrimary
            ? AppColors.flightOrange.withOpacity(0.12)
            : palette.background.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isPrimary ? AppColors.flightOrange : palette.border,
          width: isPrimary ? 1.2 : 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isPrimary ? AppColors.flightOrange : palette.textSecondary,
              fontSize: 11,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: isPrimary ? AppColors.flightOrange : palette.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              fontFamily: 'Monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayTypeBadge(AttendanceDayType type, AppThemePalette palette) {
    Color bg;
    Color fg;

    switch (type) {
      case AttendanceDayType.paidLeave:
        bg = AppColors.successGreen.withOpacity(0.15);
        fg = AppColors.successGreen;
        break;
      case AttendanceDayType.halfPaidLeave:
        bg = AppColors.infoBlue.withOpacity(0.15);
        fg = AppColors.infoBlue;
        break;
      case AttendanceDayType.specialLeave:
        bg = AppColors.flightOrange.withOpacity(0.15);
        fg = AppColors.flightOrange;
        break;
      case AttendanceDayType.legalHoliday:
        bg = palette.border.withOpacity(0.5);
        fg = palette.textSecondary;
        break;
      case AttendanceDayType.absent:
        bg = AppColors.errorRed.withOpacity(0.15);
        fg = AppColors.errorRed;
        break;
      case AttendanceDayType.work:
      default:
        bg = palette.border.withOpacity(0.3);
        fg = palette.textSecondary;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        type.label,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  void _showMonthPicker(BuildContext context, AppThemePalette palette) {
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SizedBox(
          height: 250,
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: palette.border)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '対象月を選択',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text(
                        '完了',
                        style: TextStyle(
                          color: AppColors.flightOrange,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.monthYear ,
                  initialDateTime: _selectedMonth,
                  maximumDate: DateTime.now().add(const Duration(days: 365)),
                  minimumDate: DateTime(2020, 1, 1),
                  onDateTimeChanged: (newDate) {
                    setState(() {
                      _selectedMonth =
                          DateTime(newDate.year, newDate.month, 1);
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _ensureMonthRecords();
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
