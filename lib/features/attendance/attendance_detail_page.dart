import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'attendance_bottom_sheet.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// 📅 勤怠明細 ＆ 月次集計詳細画面 UI
/// 
/// `spec_attendance-v2.md` 確定仕様に100%準拠。
/// - 月選択ピッカー（前月 / 次月切り替え ＆ ドラムロールダイアログ）
/// - 月次統計サマリー（総純労働時間、総稼働日数、平均労働時間、総休憩時間、課金対象工数率）
/// - 月間全日付のリストビュー / カレンダー明細表示
/// - 日付タップによる `AttendanceBottomSheet`（打刻修正・工数調整）の起動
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
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.fromMode(themeMode);

    final daysInMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0).day;

    // 月間レコードの抽出 ＆ 集計計算
    final List<AttendanceRecord> monthlyRecords = [];
    double totalNetHours = 0.0;
    double totalBreakHours = 0.0;
    int workDaysCount = 0;
    double totalBillableHours = 0.0;

    for (int day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final record = attendanceMap[dateKey];
      if (record != null) {
        monthlyRecords.add(record);
        final net = record.calculateNetWorkHours(roundingUnit: settings.roundingUnit);
        if (net > 0) {
          totalNetHours += net;
          workDaysCount++;
          totalBreakHours += record.breakHours;

          // 課金対象工数の集計
          for (final alloc in record.allocations) {
            final preset = settings.taskPresets.firstWhere(
              (p) => p.id == alloc.taskPresetId,
              orElse: () => TaskPreset(id: '', name: '', isBillable: false),
            );
            if (preset.isBillable) {
              totalBillableHours += alloc.hours;
            }
          }
        }
      }
    }

    final avgHoursPerDay = workDaysCount > 0 ? totalNetHours / workDaysCount : 0.0;
    final billableRatio = totalNetHours > 0 ? (totalBillableHours / totalNetHours * 100) : 0.0;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text(
          '📌 勤怠月次集計・明細一覧',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: palette.card.withOpacity(0.85),
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // ==========================================
          // 1. 月選択ヘッダーバー
          // ==========================================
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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

          // ==========================================
          // 2. 月次統計 KPI グリッドカード
          // ==========================================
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
                      '月次サマリーメトリクス',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${settings.roundingUnit.label} 適用中',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 11,
                        fontFamily: 'Monospace',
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
                        label: '総実労働時間',
                        value: '${totalNetHours.toStringAsFixed(1)}h',
                        isPrimary: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '稼働日数',
                        value: '$workDaysCount日',
                        isPrimary: false,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '日平均労働時間',
                        value: '${avgHoursPerDay.toStringAsFixed(1)}h',
                        isPrimary: false,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildKpiTile(
                        palette: palette,
                        label: '課金工数比率',
                        value: '${billableRatio.toStringAsFixed(0)}%',
                        isPrimary: false,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ==========================================
          // 3. 日別明細リスト（全暦日表示）
          // ==========================================
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '📅 日別打刻明細リスト',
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
            final netHours = record?.calculateNetWorkHours(roundingUnit: settings.roundingUnit) ?? 0.0;
            final isWeekend = dateObj.weekday == DateTime.saturday || dateObj.weekday == DateTime.sunday;
            final isToday = DateFormat('yyyy-MM-dd').format(DateTime.now()) == dateKey;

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
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isWeekend
                        ? palette.background
                        : palette.card,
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
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                title: Row(
                  children: [
                    Text(
                      record?.clockIn != null
                          ? DateFormat('HH:mm').format(record!.clockIn!)
                          : '--:--',
                      style: TextStyle(
                        color: record?.clockIn != null
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 14,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      ' 〜 ',
                      style: TextStyle(color: palette.textSecondary, fontSize: 12),
                    ),
                    Text(
                      record?.clockOut != null
                          ? DateFormat('HH:mm').format(record!.clockOut!)
                          : '--:--',
                      style: TextStyle(
                        color: record?.clockOut != null
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 14,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (record?.isClockedIn ?? false) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.flightOrange,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '勤務中',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  record?.memo != null && record!.memo!.isNotEmpty
                      ? '📝 ${record.memo}'
                      : (record?.allocations.isNotEmpty ?? false
                          ? '📊 工数配分あり (${record!.allocations.length}件)'
                          : '休憩 ${record?.breakHours.toStringAsFixed(1) ?? "1.0"}h'),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: _selectedMonth,
                  maximumDate: DateTime.now().add(const Duration(days: 365)),
                  minimumDate: DateTime(2020, 1, 1),
                  onDateTimeChanged: (newDate) {
                    setState(() {
                      _selectedMonth = DateTime(newDate.year, newDate.month, 1);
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
