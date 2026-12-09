import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../accounting/accounting_provider.dart';
import '../settings/settings_provider.dart';
import 'attendance_bottom_sheet.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';
import 'batch_schedule_dialog.dart';

/// 📅 勤怠明細 ＆ 月次集計詳細画面 UI (1カラム / 2ペイン ＋ GPSジオフェンス稼働マップ対応)
class AttendanceDetailPage extends ConsumerStatefulWidget {
  const AttendanceDetailPage({super.key});

  @override
  ConsumerState<AttendanceDetailPage> createState() =>
      _AttendanceDetailPageState();
}

class _AttendanceDetailPageState extends ConsumerState<AttendanceDetailPage> {
  late DateTime _selectedMonth;
  String? _selectedDateKey;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _selectedDateKey = DateFormat('yyyy-MM-dd').format(now);
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - 1,
        1,
      );
      _selectedDateKey = DateFormat('yyyy-MM-dd').format(_selectedMonth);
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        1,
      );
      _selectedDateKey = DateFormat('yyyy-MM-dd').format(_selectedMonth);
    });
  }

  @override
  Widget build(BuildContext context) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;

    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: DateTime(year, month, 15),
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );

    // 月間有効レコードの抽出 ＆ 正確な集計計算 (isDeleted == true は完全除外)
    double totalExpectedHours = 0.0;
    double totalActualNetHours = 0.0;
    int totalWorkDays = 0;
    double totalPaidLeaveDays = 0.0;
    double totalBillableHours = 0.0;

    for (int day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final record = attendanceMap[dateKey];

      if (record != null && !record.isDeleted) {
        totalExpectedHours += record.expectedHours;
        final net = record.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        );
        if (net > 0) {
          totalActualNetHours += net;
          totalWorkDays++;

          for (final alloc in record.allocations) {
            final preset = settings.taskPresets.firstWhere(
              (p) => p.id == alloc.taskPresetId,
              orElse: () => TaskPreset(id: '', name: '', isBillable: false),
            );
            if (preset.isBillable || alloc.isBillable) {
              totalBillableHours += alloc.hours;
            }
          }
        }

        if (record.dayType == AttendanceDayType.paidLeave) {
          totalPaidLeaveDays += 1.0;
        } else if (record.dayType == AttendanceDayType.halfPaidLeave) {
          totalPaidLeaveDays += 0.5;
        }
      }
    }
    final diffHours = totalActualNetHours - totalExpectedHours;
    final billableRatio = totalActualNetHours > 0
        ? (totalBillableHours / totalActualNetHours * 100)
        : 0.0;

    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}-';
    final effectiveDateKey =
        (_selectedDateKey != null && _selectedDateKey!.startsWith(monthPrefix))
        ? _selectedDateKey
        : null;

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      attendanceMap: attendanceMap,
      settings: settings,
      year: year,
      month: month,
      daysInMonth: daysInMonth,
      isClosedYear: isClosedYear,
      totalExpectedHours: totalExpectedHours,
      totalActualNetHours: totalActualNetHours,
      diffHours: diffHours,
      totalWorkDays: totalWorkDays,
      totalPaidLeaveDays: totalPaidLeaveDays,
      billableRatio: billableRatio,
      isTwoPane: isTwoPane,
      selectedDateKey: effectiveDateKey,
    );

    final detailPane = _buildDetailPane(
      context: context,
      palette: palette,
      dateKey: effectiveDateKey,
      record: effectiveDateKey != null ? attendanceMap[effectiveDateKey] : null,
      settings: settings,
      isClosedYear: isClosedYear,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.attendance,
        title: '勤怠詳細',
        actions: [
          IconButton(
            icon: const Icon(
              Icons.picture_as_pdf_rounded,
              color: AppColors.flightOrange,
              size: 22,
            ),
            tooltip: '月次勤務表・作業報告書PDF',
            onPressed: () => _showPdfReportDialog(
              context: context,
              palette: palette,
              attendanceMap: attendanceMap,
              settings: settings,
            ),
          ),
          if (!isClosedYear)
            IconButton(
              icon: const Icon(
                Icons.flash_on_rounded,
                color: AppColors.flightOrange,
                size: 22,
              ),
              tooltip: '平日予定一括セット',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) =>
                      BatchScheduleDialog(targetMonth: _selectedMonth),
                );
              },
            ),
        ],
      ),
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 420.0,
        maxDetailWidth: 760.0,
        masterPane: masterPane,
        detailPane: detailPane,
      ),
    );
  }

  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required Map<String, AttendanceRecord> attendanceMap,
    required AttendanceSettings settings,
    required int year,
    required int month,
    required int daysInMonth,
    required bool isClosedYear,
    required double totalExpectedHours,
    required double totalActualNetHours,
    required double diffHours,
    required int totalWorkDays,
    required double totalPaidLeaveDays,
    required double billableRatio,
    required bool isTwoPane,
    required String? selectedDateKey,
  }) {
    return ListView(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_month_rounded,
                        color: AppColors.flightOrange,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('yyyy年 MM月度').format(_selectedMonth),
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
        if (isClosedYear) ...[
          const SizedBox(height: 10),
          const SohoLockBanner(
            message: '会計モジュールで年度末繰越が確定済みの過年度のため、勤怠の編集・一括予定セット・削除はロックされています。',
          ),
        ],
        const SizedBox(height: 14),

        // 2. 月次統計 KPI 集計カード
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border, width: 1.0),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '月次サマリー (出勤切上・退勤切捨試算)',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11.5,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '丸め: ${settings.roundingUnit.label}',
                    style: const TextStyle(
                      color: AppColors.flightOrange,
                      fontSize: 11,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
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
                      label: '予定工数合計',
                      value: '${totalExpectedHours.toStringAsFixed(1)}h',
                      isPrimary: false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: '実績純労働合計',
                      value: '${totalActualNetHours.toStringAsFixed(1)}h',
                      isPrimary: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: '予実差異',
                      value:
                          '${diffHours >= 0 ? "+" : ""}${diffHours.toStringAsFixed(1)}h',
                      isPrimary: false,
                      customColor: diffHours >= 0
                          ? AppColors.successGreen
                          : AppColors.flightOrange,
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
                      label: '出勤日数',
                      value: '$totalWorkDays 日',
                      isPrimary: false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiTile(
                      palette: palette,
                      label: '有休取得日数',
                      value: '$totalPaidLeaveDays 日',
                      isPrimary: false,
                    ),
                  ),
                  const SizedBox(width: 8),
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
        const SizedBox(height: 16),

        // 3. 日別予実統合明細リスト (1日〜末日)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '📅 日別勤怠明細一覧',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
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
          final dateObj = DateTime(year, month, day);
          final dateKey =
              '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

          final record = attendanceMap[dateKey];
          if (record != null && record.isDeleted) {
            return const SizedBox.shrink();
          }

          return _buildDailyAttendanceTile(
            context: context,
            palette: palette,
            settings: settings,
            dateObj: dateObj,
            dateKey: dateKey,
            record: record,
            isTwoPane: isTwoPane,
            isSelected: isTwoPane && selectedDateKey == dateKey,
          );
        }),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _buildDailyAttendanceTile({
    required BuildContext context,
    required AppThemePalette palette,
    required AttendanceSettings settings,
    required DateTime dateObj,
    required String dateKey,
    required AttendanceRecord? record,
    required bool isTwoPane,
    required bool isSelected,
  }) {
    final exactNet =
        record?.calculateNetWorkHours(roundingUnit: settings.roundingUnit) ??
        0.0;
    final isWeekend = !BusinessDayHelper.isBusinessDay(dateObj);
    final isToday = DateFormat('yyyy-MM-dd').format(DateTime.now()) == dateKey;
    final isClockedIn = record?.isClockedIn ?? false;
    final isForgotClockOut = isClockedIn && !isToday;
    final weekdayStr = ['月', '火', '水', '木', '金', '土', '日'][dateObj.weekday - 1];

    String timeRangeStr = '--:-- 〜 --:--';
    if (record?.clockIn != null) {
      final roundedIn = AttendanceRecord.roundClockIn(
        record!.clockIn!,
        settings.roundingUnit,
      );
      final inStr = DateFormat('HH:mm').format(roundedIn);
      if (record.clockOut != null) {
        final roundedOut = AttendanceRecord.roundClockOut(
          record.clockOut!,
          settings.roundingUnit,
          isOvernight: record.isOvernight,
        );
        final outStr = DateFormat('HH:mm').format(roundedOut);
        timeRangeStr = '$inStr 〜 ${record.isOvernight ? "翌" : ""}$outStr';
      } else {
        timeRangeStr = isToday ? '$inStr 〜 勤務中' : '$inStr 〜 退勤未打刻';
      }
    }

    final dayType =
        record?.dayType ??
        (isWeekend ? AttendanceDayType.legalHoliday : AttendanceDayType.work);
    final expectedH = record?.expectedHours ?? 0.0;
    final displayCode =
        record?.displayCode ??
        record?.id ??
        'ATT-${dateKey.replaceAll("-", "")}';

    // オレンジ枠線は「明細選択中」専用にし、退勤打刻忘れのみ赤枠で警告表示
    final borderColor = isSelected
        ? AppColors.flightOrange
        : (isForgotClockOut
              ? AppColors.errorRed.withValues(alpha: 0.75)
              : (isWeekend
                    ? palette.border.withValues(alpha: 0.5)
                    : palette.border));

    final cardColor = isSelected
        ? AppColors.flightOrange.withValues(alpha: 0.12)
        : (isForgotClockOut
              ? AppColors.errorRed.withValues(alpha: 0.05)
              : palette.card);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor,
          width: (isSelected || isForgotClockOut) ? 1.5 : 1.0,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: isToday
                ? AppColors.infoBlue.withValues(alpha: 0.12)
                : (isWeekend ? palette.background : palette.card),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isToday
                  ? AppColors.infoBlue
                  : (dateObj.weekday == DateTime.sunday
                        ? AppColors.errorRed.withValues(alpha: 0.5)
                        : (dateObj.weekday == DateTime.saturday
                              ? AppColors.infoBlue.withValues(alpha: 0.5)
                              : palette.border)),
              width: isToday ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${dateObj.day}',
                style: TextStyle(
                  color: isToday
                      ? AppColors.infoBlue
                      : (dateObj.weekday == DateTime.sunday
                            ? AppColors.errorRed
                            : (dateObj.weekday == DateTime.saturday
                                  ? AppColors.infoBlue
                                  : palette.textPrimary)),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Monospace',
                ),
              ),
              Text(
                isToday ? '今日' : weekdayStr,
                style: TextStyle(
                  color: isToday
                      ? AppColors.infoBlue
                      : (dateObj.weekday == DateTime.sunday
                            ? AppColors.errorRed
                            : (dateObj.weekday == DateTime.saturday
                                  ? AppColors.infoBlue
                                  : palette.textSecondary)),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      timeRangeStr,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: record?.clockIn != null
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 12.5,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (isClockedIn) ...[
                    const SizedBox(width: 6),
                    SohoStatusBadge(
                      label: isToday ? '勤務中' : '退勤未打刻',
                      color: isToday
                          ? AppColors.successGreen
                          : AppColors.errorRed,
                    ),
                  ],
                  if (record?.isAutoClockedIn ?? false) ...[
                    const SizedBox(width: 4),
                    const SohoTagBadge(
                      label: 'GPS',
                      color: AppColors.successGreen,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            SohoTagBadge(label: displayCode, color: palette.textSecondary),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${dayType.label} | 予定:${expectedH > 0 ? "${expectedH.toStringAsFixed(1)}h" : "-"}',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Monospace',
                ),
              ),
              if (record != null && record.allocations.isNotEmpty)
                Text(
                  '工数:${record.allocations.length}件',
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 10,
                    fontFamily: 'Monospace',
                  ),
                ),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${exactNet.toStringAsFixed(1)}h',
              style: TextStyle(
                color: exactNet > 0
                    ? AppColors.flightOrange
                    : palette.textSecondary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.textSecondary,
              size: 18,
            ),
          ],
        ),
        onTap: () {
          if (isTwoPane) {
            setState(() {
              _selectedDateKey = (_selectedDateKey == dateKey) ? null : dateKey;
            });
          } else {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (context) => AttendanceBottomSheet(dateKey: dateKey),
            );
          }
        },
      ),
    );
  }

  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required String? dateKey,
    required AttendanceRecord? record,
    required AttendanceSettings settings,
    required bool isClosedYear,
  }) {
    if (dateKey == null) {
      return Center(
        child: Text(
          '左の一覧から日付を選択してください',
          style: TextStyle(color: palette.textSecondary, fontSize: 13),
        ),
      );
    }

    final parsedDate = DateTime.tryParse(dateKey) ?? _selectedMonth;
    final isWeekend = !BusinessDayHelper.isBusinessDay(parsedDate);
    final dayType =
        record?.dayType ??
        (isWeekend ? AttendanceDayType.legalHoliday : AttendanceDayType.work);
    final displayCode =
        record?.displayCode ?? 'ATT-${dateKey.replaceAll("-", "")}';
    final netHours =
        record?.calculateNetWorkHours(roundingUnit: settings.roundingUnit) ??
        0.0;
    final expectedHours = record?.expectedHours ?? 0.0;

    final rawIn = record?.clockIn != null
        ? DateFormat('HH:mm:ss').format(record!.clockIn!)
        : '--:--:--';
    final rawOut = record?.clockOut != null
        ? DateFormat('HH:mm:ss').format(record!.clockOut!)
        : '--:--:--';
    final roundedIn = record?.clockIn != null
        ? DateFormat('HH:mm').format(
            AttendanceRecord.roundClockIn(
              record!.clockIn!,
              settings.roundingUnit,
            ),
          )
        : '--:--';
    final roundedOut = record?.clockOut != null
        ? DateFormat('HH:mm').format(
            AttendanceRecord.roundClockOut(
              record!.clockOut!,
              settings.roundingUnit,
              isOvernight: record.isOvernight,
            ),
          )
        : '--:--';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            displayCode: displayCode,
            title: DateFormat('yyyy年MM月dd日 (E)', 'ja_JP').format(parsedDate),
            subtitle: '予定工数: ${expectedHours.toStringAsFixed(1)}h',
            badges: [
              SohoStatusBadge(
                label: dayType.label,
                color: dayType == AttendanceDayType.work
                    ? AppColors.infoBlue
                    : AppColors.successGreen,
              ),
              if (record?.isClockedIn ?? false)
                const SohoStatusBadge(
                  label: '勤務中',
                  color: AppColors.flightOrange,
                ),
              if (record?.isAutoClockedIn ?? false)
                const SohoTagBadge(
                  label: 'GPS打刻',
                  color: AppColors.successGreen,
                ),
            ],
            actions: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.flightOrange,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) =>
                        AttendanceBottomSheet(dateKey: dateKey),
                  );
                },
                icon: Icon(
                  isClosedYear ? Icons.visibility_rounded : Icons.edit_rounded,
                  size: 16,
                ),
                label: Text(
                  isClosedYear ? '詳細閲覧' : '打刻・工数を編集',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 打刻実績・稼働時間サマリーカード
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '純労働時間（丸め適用後）',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      '予定工数: ${expectedHours.toStringAsFixed(1)}h',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${netHours.toStringAsFixed(1)} 時間',
                  style: const TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                _buildDetailRow(
                  palette,
                  '丸め後 出退勤時刻',
                  '$roundedIn 〜 ${record?.isOvernight == true ? "翌" : ""}$roundedOut',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(palette, '打刻生ログ (出勤 / 退勤)', '$rawIn / $rawOut'),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  '休憩控除時間',
                  '${(record?.breakHours ?? 0.0).toStringAsFixed(1)} 時間',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // GPSジオフェンス稼働マップカード
          _GpsGeofenceRadarCard(
            palette: palette,
            gpsPreset: settings.gpsLocation,
            record: record,
          ),
          // 案件別工数配分内訳
          if (record != null && record.allocations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '📊 案件別工数配分 (${record.allocations.length}件)',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Divider(height: 18, color: palette.border),
                  ...record.allocations.map((alloc) {
                    final preset = settings.taskPresets.firstWhere(
                      (p) => p.id == alloc.taskPresetId,
                      orElse: () => TaskPreset(
                        id: alloc.taskPresetId,
                        name: alloc.taskName,
                        isBillable: alloc.isBillable,
                      ),
                    );
                    final name = alloc.taskName.isNotEmpty
                        ? alloc.taskName
                        : preset.name;
                    final isBillable = preset.isBillable || alloc.isBillable;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          SohoTagBadge(
                            label: isBillable ? '課金対象' : '社内・非課金',
                            color: isBillable
                                ? AppColors.successGreen
                                : palette.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${alloc.hours.toStringAsFixed(1)}h',
                            style: const TextStyle(
                              color: AppColors.flightOrange,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Monospace',
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],

          if (record?.memo != null && record!.memo!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '業務メモ・備考',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.memo!,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    AppThemePalette palette,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? palette.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'Monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required String value,
    required bool isPrimary,
    Color? customColor,
  }) {
    final color =
        customColor ??
        (isPrimary ? AppColors.flightOrange : palette.textPrimary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isPrimary
            ? AppColors.flightOrange.withValues(alpha: 0.12)
            : palette.background.withValues(alpha: 0.5),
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
              fontSize: 10,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showMonthPicker(BuildContext context, AppThemePalette palette) {
    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (ctx) {
        return SizedBox(
          height: 260,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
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
                  maximumDate: DateTime(2035, 12, 31),
                  minimumDate: DateTime(2020, 1, 1),
                  onDateTimeChanged: (newDate) {
                    setState(() {
                      _selectedMonth = DateTime(newDate.year, newDate.month, 1);
                      _selectedDateKey = DateFormat('yyyy-MM-dd')
                          .format(_selectedMonth);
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

  void _showPdfReportDialog({
    required BuildContext context,
    required AppThemePalette palette,
    required Map<String, AttendanceRecord> attendanceMap,
    required AttendanceSettings settings,
  }) {
    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final ymLabel = '${year}年${month.toString().padLeft(2, '0')}月度';

    final Map<String, String> availableTasks = {
      for (final p in settings.taskPresets.where((p) => !p.isDeleted))
        p.id: p.name,
    };
    final prefix = '$year-${month.toString().padLeft(2, '0')}-';
    for (final entry in attendanceMap.entries) {
      if (!entry.key.startsWith(prefix) || entry.value.isDeleted) continue;
      for (final alloc in entry.value.allocations) {
        if (alloc.hours > 0 && alloc.taskPresetId.isNotEmpty) {
          availableTasks.putIfAbsent(
            alloc.taskPresetId,
            () =>
                alloc.taskName.isNotEmpty ? alloc.taskName : alloc.taskPresetId,
          );
        }
      }
    }

    void openPreview({String? taskId, String? taskName}) {
      Navigator.pop(context);
      final suffix = taskName != null ? '_$taskName' : '';
      Navigator.push(
        context,
        CupertinoPageRoute(
          builder: (_) => SohoDocumentPreviewPage(
            title: '月次勤務表・作業報告書 ($ymLabel)',
            pdfFileName:
                'ATT_${year}${month.toString().padLeft(2, '0')}$suffix.pdf',
            buildPdf: (_) => ref
                .read(attendancePdfGeneratorProvider)
                .generateMonthlyReportPdf(
                  targetMonth: _selectedMonth,
                  attendanceMap: attendanceMap,
                  attendanceSettings: settings,
                  appSettings: ref.read(settingsProvider),
                  filterTaskPresetId: taskId,
                  filterTaskName: taskName,
                ),
          ),
        ),
      );
    }

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '📄 月次勤務表・作業報告書PDF ($ymLabel)',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '出力する対象を選択してください（取引先提出用は案件別抽出が便利です）。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
              ),
              onPressed: () => openPreview(),
              icon: const Icon(Icons.calendar_view_month_rounded, size: 16),
              label: const Text('全稼働（月次勤務表）を出力'),
            ),
            if (availableTasks.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                '案件別に絞り込んで作業報告書を出力:',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              ...availableTasks.entries.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      side: BorderSide(color: palette.border),
                    ),
                    onPressed: () =>
                        openPreview(taskId: e.key, taskName: e.value),
                    icon: const Icon(Icons.work_outline_rounded, size: 15),
                    label: Text(
                      '${e.value} の作業報告書',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'キャンセル',
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 📡 GPSジオフェンス稼働レーダーマップカード（外部地図SDK不要・ネイティブCustomPaint描画）
class _GpsGeofenceRadarCard extends StatelessWidget {
  final AppThemePalette palette;
  final GpsPreset? gpsPreset;
  final AttendanceRecord? record;

  const _GpsGeofenceRadarCard({
    required this.palette,
    required this.gpsPreset,
    required this.record,
  });

  @override
  Widget build(BuildContext context) {
    final hasGpsSite = gpsPreset != null && gpsPreset!.isGpsEnabled;
    final isAutoGps = record?.isAutoClockedIn ?? false;
    final hasClockIn = record?.clockIn != null;
    final siteName =
        (record?.siteLabel != null && record!.siteLabel!.isNotEmpty)
        ? record!.siteLabel!
        : (gpsPreset?.name ?? '未登録（設定画面で拠点登録可）');

    final badgeColor = isAutoGps
        ? AppColors.successGreen
        : (hasGpsSite ? AppColors.infoBlue : palette.textSecondary);
    final badgeLabel = isAutoGps
        ? 'GPS自動ジオフェンス打刻'
        : (hasClockIn ? '手動打刻 / リモート稼働' : '打刻記録なし');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.radar_rounded,
                size: 18,
                color: AppColors.flightOrange,
              ),
              const SizedBox(width: 6),
              Text(
                'GPSジオフェンス稼働マップ',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              SohoStatusBadge(
                label: badgeLabel,
                color: badgeColor,
                isOutlined: !isAutoGps,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CustomPaint(
                painter: _GeofenceRadarPainter(
                  palette: palette,
                  hasGpsSite: hasGpsSite,
                  isAutoGps: isAutoGps,
                  hasClockIn: hasClockIn,
                  radiusMeters: gpsPreset?.radiusMeters ?? 100.0,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '登録・打刻拠点',
                style: TextStyle(color: palette.textSecondary, fontSize: 11.5),
              ),
              Text(
                siteName,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (gpsPreset != null) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '基準座標 / 判定半径',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  '${gpsPreset!.latitude.toStringAsFixed(4)}, ${gpsPreset!.longitude.toStringAsFixed(4)} (半径 ${gpsPreset!.radiusMeters.round()}m)',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontFamily: 'Monospace',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GeofenceRadarPainter extends CustomPainter {
  final AppThemePalette palette;
  final bool hasGpsSite;
  final bool isAutoGps;
  final bool hasClockIn;
  final double radiusMeters;

  _GeofenceRadarPainter({
    required this.palette,
    required this.hasGpsSite,
    required this.isAutoGps,
    required this.hasClockIn,
    required this.radiusMeters,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = palette.background;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final gridPaint = Paint()
      ..color = palette.border.withValues(alpha: 0.6)
      ..strokeWidth = 0.8;

    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.42;

    // ジオフェンス円
    final zoneColor = isAutoGps
        ? AppColors.successGreen
        : (hasGpsSite ? AppColors.flightOrange : palette.textSecondary);

    final fillPaint = Paint()..color = zoneColor.withValues(alpha: 0.14);
    final ringPaint = Paint()
      ..color = zoneColor.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, maxR, fillPaint);
    canvas.drawCircle(center, maxR, ringPaint);
    canvas.drawCircle(
      center,
      maxR * 0.55,
      ringPaint..color = zoneColor.withValues(alpha: 0.35),
    );
    // 中心拠点マーカー
    final sitePinPaint = Paint()..color = AppColors.flightOrange;
    canvas.drawCircle(center, 6, sitePinPaint);
    // 当日打刻ポイント
    if (hasClockIn) {
      final pointOffset = isAutoGps
          ? center + const Offset(14, -10)
          : center + Offset(maxR * 0.78, -maxR * 0.35);
      final dotColor = isAutoGps ? AppColors.successGreen : AppColors.infoBlue;
      canvas.drawCircle(
        pointOffset,
        9,
        Paint()..color = dotColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(pointOffset, 4.5, Paint()..color = dotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _GeofenceRadarPainter oldDelegate) {
    return oldDelegate.hasGpsSite != hasGpsSite ||
        oldDelegate.isAutoGps != isAutoGps ||
        oldDelegate.hasClockIn != hasClockIn ||
        oldDelegate.radiusMeters != radiusMeters ||
        oldDelegate.palette != palette;
  }
}
