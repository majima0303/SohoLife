// ==========================================
// FILE: lib/features/attendance/attendance_detail_page.dart (1/9)
// ==========================================
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/utils/soho_domain_guard.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../../core/widgets/soho_target_user_selector_pill.dart';
import '../../core/widgets/soho_view_mode_toggle.dart';
import '../settings/settings_provider.dart';
import 'attendance_batch_schedule_dialog.dart';
import 'attendance_edit_sheet.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// 📅 勤怠明細 ＆ 月次集計詳細画面 UI (個人 / チーム集計モード分離対応)
class AttendanceDetailPage extends ConsumerStatefulWidget {
  final bool initialTeamMode;

  const AttendanceDetailPage({super.key, this.initialTeamMode = false});

  @override
  ConsumerState<AttendanceDetailPage> createState() =>
      _AttendanceDetailPageState();
}

class _AttendanceDetailPageState extends ConsumerState<AttendanceDetailPage> {
  late DateTime _selectedMonth;
  String? _selectedDateKey;
  late bool _isTeamViewMode;
  String? _teamSelectedUserId; // null = 全員

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _selectedDateKey = DateFormat('yyyy-MM-dd').format(now);
    _isTeamViewMode = widget.initialTeamMode;
    _teamSelectedUserId = null;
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

  AttendanceRecord? _findRecordForDate({
    required Map<String, AttendanceRecord> rawAttendanceMap,
    required String targetUserId,
    required String dateKey,
  }) {
    return rawAttendanceMap[AttendanceNotifier.composeRecordKey(
      targetUserId,
      dateKey,
    )];
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_detail_page.dart (2/9)
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final rawAttendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}-';

    final isClosedYear = ref.watchIsDateClosed(DateTime(year, month, 15));

    final myUserId = appSettings.userId;
    final canSwitchTeam =
        appSettings.canSwitchTargetUser &&
        appSettings.activeMembers.length >= 2;
    final isTeamMode = canSwitchTeam && _isTeamViewMode;
    final activeIds = appSettings.activeMembers.map((m) => m.userId).toSet();

    // 個人モード：常に自分のみ / チーム集計モード：全員(null)または選択メンバー
    final String? filterUserId = isTeamMode ? _teamSelectedUserId : myUserId;
    final bool isAllTeamOverview = isTeamMode && filterUserId == null;

    final filteredMonthRecords = rawAttendanceMap.values.where((r) {
      if (r.isDeleted || !r.dateKey.startsWith(monthPrefix)) return false;
      if (filterUserId != null) {
        return r.userId == filterUserId;
      }
      return activeIds.contains(r.userId);
    }).toList();

    double totalExpectedHours = 0.0;
    double totalActualNetHours = 0.0;
    int totalWorkDays = 0;
    double totalPaidLeaveDays = 0.0;
    double totalBillableHours = 0.0;

    for (final record in filteredMonthRecords) {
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

    final diffHours = totalActualNetHours - totalExpectedHours;
    final billableRatio = totalActualNetHours > 0
        ? (totalBillableHours / totalActualNetHours * 100)
        : 0.0;

    final effectiveDateKey =
        (!isAllTeamOverview &&
            _selectedDateKey != null &&
            _selectedDateKey!.startsWith(monthPrefix))
        ? _selectedDateKey
        : null;

    final targetUserIdForDetail = filterUserId ?? myUserId;

    final masterPane = _buildMasterPane(
      context: context,
      palette: palette,
      typo: typo,
      appSettings: appSettings,
      rawAttendanceMap: rawAttendanceMap,
      canSwitchTeam: canSwitchTeam,
      isTeamMode: isTeamMode,
      isAllTeamOverview: isAllTeamOverview,
      effectiveTargetUserId: targetUserIdForDetail,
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

    final selectedRecord = effectiveDateKey != null
        ? _findRecordForDate(
            rawAttendanceMap: rawAttendanceMap,
            targetUserId: targetUserIdForDetail,
            dateKey: effectiveDateKey,
          )
        : null;

    final detailPane = _buildDetailPane(
      context: context,
      palette: palette,
      typo: typo,
      fontScaleFactor: appSettings.fontScale.factor,
      dateKey: effectiveDateKey,
      record: selectedRecord,
      settings: settings,
      isClosedYear: isClosedYear,
      isAllTeamOverview: isAllTeamOverview,
      targetUserId: targetUserIdForDetail,
    );

    final filteredAttendanceMap = <String, AttendanceRecord>{
      for (final r in filteredMonthRecords)
        if (!isAllTeamOverview || r.userId == myUserId) r.dateKey: r,
    };

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.attendance,
        title: isTeamMode ? '勤怠詳細（チーム集計）' : '勤怠詳細',
        actions: [
          if (!isAllTeamOverview)
            IconButton(
              icon: Icon(
                Icons.picture_as_pdf_rounded,
                color: palette.primary,
                size: 22,
              ),
              tooltip: '月次勤務表・作業報告書PDF',
              onPressed: () => _showPdfReportDialog(
                context: context,
                palette: palette,
                typo: typo,
                attendanceMap: filteredAttendanceMap,
                settings: settings,
              ),
            ),
          if (!isClosedYear && !isAllTeamOverview)
            IconButton(
              icon: Icon(
                Icons.flash_on_rounded,
                color: palette.primary,
                size: 22,
              ),
              tooltip: '平日予定一括セット',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => AttendanceBatchScheduleDialog(
                    targetMonth: _selectedMonth,
                  ),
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

  // ==========================================
  // FILE: lib/features/attendance/attendance_detail_page.dart (3/9)
  // ==========================================
  Widget _buildMasterPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings appSettings,
    required Map<String, AttendanceRecord> rawAttendanceMap,
    required bool canSwitchTeam,
    required bool isTeamMode,
    required bool isAllTeamOverview,
    required String effectiveTargetUserId,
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
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}-';

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        if (canSwitchTeam) ...[
          SohoViewModeToggle(
            palette: palette,
            isTeamMode: isTeamMode,
            onChanged: (val) {
              setState(() {
                _isTeamViewMode = val;
                if (!val) {
                  _teamSelectedUserId = null;
                }
              });
            },
          ),
          const SizedBox(height: 10),
        ],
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
                onTap: () => _showMonthPicker(context, palette, typo),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        color: palette.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('yyyy年 MM月度').format(_selectedMonth),
                        style: typo.titleMedium.copyWith(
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
        if (isTeamMode) ...[
          const SizedBox(height: 8),
          SohoTargetUserSelectorPill(
            key: ValueKey(
              'att_team_target_${_teamSelectedUserId}_${appSettings.activeMembers.length}',
            ),
            palette: palette,
            includeAllOption: true,
            allOptionLabel: '全員',
            selectedUserId: _teamSelectedUserId,
            memberStatusBuilder: (member) {
              final forgotCount = rawAttendanceMap.values
                  .where(
                    (r) =>
                        !r.isDeleted &&
                        r.userId == member.userId &&
                        r.dateKey.startsWith(monthPrefix) &&
                        r.isClockedIn &&
                        r.dateKey != todayKey,
                  )
                  .length;
              if (forgotCount > 0) {
                return MemberSelectorStatusInfo(
                  dotColor: palette.critical,
                  statusLabel: '未打刻$forgotCount',
                );
              }
              return MemberSelectorStatusInfo(dotColor: palette.success);
            },
            onSelected: (String? newUserId) {
              setState(() {
                _teamSelectedUserId = newUserId;
                if (newUserId == null) {
                  _selectedDateKey = null;
                }
              });
            },
          ),
        ],
        if (isClosedYear) ...[
          const SizedBox(height: 10),
          SohoLockBanner(
            palette: palette,
            message: '会計モジュールで年度末繰越が確定済みの過年度のため、勤怠の編集・一括予定セット・削除はロックされています。',
          ),
        ],
        // ==========================================
        // FILE: lib/features/attendance/attendance_detail_page.dart (4/9)
        // ==========================================
        const SizedBox(height: 14),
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
                  Flexible(
                    child: Text(
                      isAllTeamOverview
                          ? 'チーム全体 月次サマリー (全員合算)'
                          : '月次サマリー (出勤切上・退勤切捨試算)',
                      overflow: TextOverflow.ellipsis,
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '丸め: ${settings.roundingUnit.label}',
                    style: typo.caption.copyWith(
                      color: palette.primary,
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
                          ? palette.success
                          : palette.warning,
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
                      label: isAllTeamOverview ? '延べ出勤日数' : '出勤日数',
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
        // ==========================================
        // FILE: lib/features/attendance/attendance_detail_page.dart (5/9)
        // ==========================================
        if (isAllTeamOverview) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.groups_outlined, size: 16, color: palette.primary),
                  const SizedBox(width: 6),
                  Text(
                    'メンバー別 月次勤怠サマリー',
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
              Text(
                '${appSettings.activeMembers.length}名',
                style: typo.bodySmall.copyWith(
                  color: palette.textSecondary,
                  fontFamily: 'Monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...appSettings.activeMembers.map((member) {
            final memberRecs = rawAttendanceMap.values
                .where(
                  (r) =>
                      !r.isDeleted &&
                      r.userId == member.userId &&
                      r.dateKey.startsWith(monthPrefix),
                )
                .toList();
            double mExp = 0.0;
            double mAct = 0.0;
            int mDays = 0;
            int mForgot = 0;
            for (final r in memberRecs) {
              mExp += r.expectedHours;
              final net = r.calculateNetWorkHours(
                roundingUnit: settings.roundingUnit,
              );
              if (net > 0) {
                mAct += net;
                mDays++;
              }
              if (r.isClockedIn && r.dateKey != todayKey) {
                mForgot++;
              }
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: palette.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: mForgot > 0
                        ? palette.critical.withValues(alpha: 0.7)
                        : palette.border,
                    width: mForgot > 0 ? 1.4 : 1.0,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: palette.primaryContainer,
                    child: Text(
                      member.displayName.isNotEmpty
                          ? member.displayName.substring(0, 1)
                          : '?',
                      style: typo.bodyMedium.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          member.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: typo.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      if (mForgot > 0)
                        SohoStatusBadge(
                          label: '退勤未打刻 $mForgot件',
                          color: palette.critical,
                        )
                      else
                        SohoStatusBadge(
                          label: '出勤 $mDays日',
                          color: palette.success,
                        ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '予定: ${mExp.toStringAsFixed(1)}h / 実績: ${mAct.toStringAsFixed(1)}h',
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: palette.textSecondary,
                  ),
                  onTap: () {
                    setState(() {
                      _teamSelectedUserId = member.userId;
                      _selectedDateKey = DateFormat('yyyy-MM-dd')
                          .format(_selectedMonth);
                    });
                  },
                ),
              ),
            );
          }),
        ] else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_month_rounded,
                    size: 16,
                    color: palette.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '日別勤怠明細一覧',
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
              Text(
                '全 $daysInMonth 日間',
                style: typo.bodySmall.copyWith(
                  color: palette.textSecondary,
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

            final record = _findRecordForDate(
              rawAttendanceMap: rawAttendanceMap,
              targetUserId: effectiveTargetUserId,
              dateKey: dateKey,
            );
            if (record != null && record.isDeleted) {
              return const SizedBox.shrink();
            }

            return _buildDailyAttendanceTile(
              context: context,
              palette: palette,
              typo: typo,
              settings: settings,
              dateObj: dateObj,
              dateKey: dateKey,
              record: record,
              isTwoPane: isTwoPane,
              isSelected: isTwoPane && selectedDateKey == dateKey,
              targetUserId: effectiveTargetUserId,
            );
          }),
        ],
        const SizedBox(height: 40),
      ],
    );
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_detail_page.dart (6/9)
  // ==========================================
  Widget _buildDailyAttendanceTile({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AttendanceSettings settings,
    required DateTime dateObj,
    required String dateKey,
    required AttendanceRecord? record,
    required bool isTwoPane,
    required bool isSelected,
    required String targetUserId,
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

    final borderColor = isSelected
        ? palette.primary
        : (isForgotClockOut
              ? palette.critical.withValues(alpha: 0.75)
              : (isWeekend
                    ? palette.border.withValues(alpha: 0.5)
                    : palette.border));

    final cardColor = isSelected
        ? palette.primaryContainer
        : (isForgotClockOut
              ? palette.critical.withValues(alpha: 0.06)
              : palette.card);

    final dayColor = isToday
        ? palette.info
        : (dateObj.weekday == DateTime.sunday
              ? palette.critical
              : (dateObj.weekday == DateTime.saturday
                    ? palette.info
                    : palette.textPrimary));

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: borderColor,
            width: (isSelected || isForgotClockOut) ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isToday
                  ? palette.info.withValues(alpha: 0.12)
                  : (isWeekend ? palette.background : palette.card),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isToday
                    ? palette.info
                    : (dateObj.weekday == DateTime.sunday
                          ? palette.critical.withValues(alpha: 0.5)
                          : (dateObj.weekday == DateTime.saturday
                                ? palette.info.withValues(alpha: 0.5)
                                : palette.border)),
                width: isToday ? 1.4 : 1.0,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${dateObj.day}',
                  style: typo.bodyMedium.copyWith(
                    color: dayColor,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Monospace',
                  ),
                ),
                Text(
                  isToday ? '今日' : weekdayStr,
                  style: typo.caption.copyWith(
                    color:
                        isToday ||
                            dateObj.weekday == DateTime.sunday ||
                            dateObj.weekday == DateTime.saturday
                        ? dayColor
                        : palette.textSecondary,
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
                        style: typo.bodySmall.copyWith(
                          color: record?.clockIn != null
                              ? palette.textPrimary
                              : palette.textSecondary,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (isClockedIn) ...[
                      const SizedBox(width: 6),
                      SohoStatusBadge(
                        label: isToday ? '勤務中' : '退勤未打刻',
                        color: isToday ? palette.success : palette.critical,
                      ),
                    ],
                    if (record?.isAutoClockedIn ?? false) ...[
                      const SizedBox(width: 4),
                      SohoTagBadge(label: 'GPS', color: palette.success),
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
                Flexible(
                  child: Text(
                    '${dayType.label} | 予定:${expectedH > 0 ? "${expectedH.toStringAsFixed(1)}h" : "-"}',
                    overflow: TextOverflow.ellipsis,
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ),
                if (record != null && record.allocations.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    '工数:${record.allocations.length}件',
                    style: typo.caption.copyWith(
                      color: palette.primary,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${exactNet.toStringAsFixed(1)}h',
                style: typo.bodyMedium.copyWith(
                  color: exactNet > 0 ? palette.primary : palette.textSecondary,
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
                _selectedDateKey = (_selectedDateKey == dateKey)
                    ? null
                    : dateKey;
              });
            } else {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => AttendanceEditSheet(
                  dateKey: dateKey,
                  targetUserId: targetUserId,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_detail_page.dart (7/9)
  // ==========================================
  Widget _buildDetailPane({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required double fontScaleFactor,
    required String? dateKey,
    required AttendanceRecord? record,
    required AttendanceSettings settings,
    required bool isClosedYear,
    required bool isAllTeamOverview,
    required String targetUserId,
  }) {
    if (isAllTeamOverview) {
      return Center(
        child: Text(
          '左の一覧からメンバーを選択すると日別勤怠明細を確認できます',
          style: typo.bodyMedium.copyWith(color: palette.textSecondary),
        ),
      );
    }
    if (dateKey == null) {
      return Center(
        child: Text(
          '左の一覧から日付を選択してください',
          style: typo.bodyMedium.copyWith(color: palette.textSecondary),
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
                    ? palette.info
                    : palette.success,
              ),
              if (record?.isClockedIn ?? false)
                SohoStatusBadge(label: '勤務中', color: palette.primary),
              if (record?.isAutoClockedIn ?? false)
                SohoTagBadge(label: 'GPS打刻', color: palette.success),
            ],
            actions: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                ),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => AttendanceEditSheet(
                      dateKey: dateKey,
                      targetUserId: targetUserId,
                    ),
                  );
                },
                icon: Icon(
                  isClosedYear ? Icons.visibility_rounded : Icons.edit_rounded,
                  size: 16,
                ),
                label: Text(
                  isClosedYear ? '詳細閲覧' : '打刻・工数を編集',
                  style: typo.bodySmall.copyWith(
                    color: palette.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          // ==========================================
          // FILE: lib/features/attendance/attendance_detail_page.dart (8/9)
          // ==========================================
          const SizedBox(height: 16),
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
                      style: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    Text(
                      '予定工数: ${expectedHours.toStringAsFixed(1)}h',
                      style: typo.bodySmall.copyWith(
                        color: palette.textSecondary,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${netHours.toStringAsFixed(1)} 時間',
                  style: typo.titleLarge.copyWith(
                    fontFamily: 'Monospace',
                    fontSize: 26 * fontScaleFactor,
                    fontWeight: FontWeight.bold,
                    color: palette.primary,
                  ),
                ),
                Divider(height: 24, color: palette.border),
                _buildDetailRow(
                  palette,
                  typo,
                  '丸め後 出退勤時刻',
                  '$roundedIn 〜 ${record?.isOvernight == true ? "翌" : ""}$roundedOut',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  typo,
                  '打刻生ログ (出勤 / 退勤)',
                  '$rawIn / $rawOut',
                ),
                const SizedBox(height: 8),
                _buildDetailRow(
                  palette,
                  typo,
                  '休憩控除時間',
                  '${(record?.breakHours ?? 0.0).toStringAsFixed(1)} 時間',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _GpsGeofenceRadarCard(
            palette: palette,
            typo: typo,
            gpsPreset: settings.gpsLocation,
            record: record,
          ),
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
                  Row(
                    children: [
                      Icon(
                        Icons.pie_chart_outline_rounded,
                        size: 18,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '案件別工数配分 (${record.allocations.length}件)',
                          style: typo.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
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
                              style: typo.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          SohoTagBadge(
                            label: isBillable ? '課金対象' : '社内・非課金',
                            color: isBillable
                                ? palette.success
                                : palette.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${alloc.hours.toStringAsFixed(1)}h',
                            style: typo.bodyMedium.copyWith(
                              color: palette.primary,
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
                    style: typo.caption.copyWith(
                      color: palette.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.memo!,
                    style: typo.bodyMedium.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/attendance/attendance_detail_page.dart (9/9)
  // ==========================================
  Widget _buildDetailRow(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: typo.bodySmall.copyWith(color: palette.textSecondary),
        ),
        Text(
          value,
          style: typo.bodyMedium.copyWith(
            color: valueColor ?? palette.textPrimary,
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
    return SohoSummaryMetricCard(
      palette: palette,
      label: label,
      value: value,
      valueColor: customColor,
      isHighlighted: isPrimary,
    );
  }

  void _showMonthPicker(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
  ) {
    showSohoAdaptiveSheet(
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
                    Text('対象月を選択', style: typo.titleMedium),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        '完了',
                        style: typo.bodyMedium.copyWith(
                          color: palette.primary,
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
    required SohoTypography typo,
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
            fileName:
                'ATT_${year}${month.toString().padLeft(2, '0')}$suffix.pdf',
            buildPdf: () => ref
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

    showSohoAdaptiveSheet(
      context: context,
      palette: palette,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 18,
                  color: palette.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '月次勤務表・作業報告書PDF ($ymLabel)',
                    style: typo.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '出力する対象を選択してください（取引先提出用は案件別抽出が便利です）。',
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
              ),
              onPressed: () => openPreview(),
              icon: const Icon(Icons.calendar_view_month_rounded, size: 16),
              label: Text(
                '全稼働（月次勤務表）を出力',
                style: typo.bodyMedium.copyWith(
                  color: palette.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (availableTasks.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                '案件別に絞り込んで作業報告書を出力:',
                style: typo.caption.copyWith(
                  color: palette.textSecondary,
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
                    label: Text('${e.value} の作業報告書', style: typo.bodySmall),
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
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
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
  final SohoTypography typo;
  final GpsPreset? gpsPreset;
  final AttendanceRecord? record;
  const _GpsGeofenceRadarCard({
    required this.palette,
    required this.typo,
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
        ? palette.success
        : (hasGpsSite ? palette.info : palette.textSecondary);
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
              Icon(Icons.radar_rounded, size: 18, color: palette.primary),
              const SizedBox(width: 6),
              Text(
                'GPSジオフェンス稼働マップ',
                style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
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
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
              ),
              Text(
                siteName,
                style: typo.bodySmall.copyWith(fontWeight: FontWeight.bold),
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
                  style: typo.bodySmall.copyWith(color: palette.textSecondary),
                ),
                Text(
                  '${gpsPreset!.latitude.toStringAsFixed(4)}, ${gpsPreset!.longitude.toStringAsFixed(4)} (半径 ${gpsPreset!.radiusMeters.round()}m)',
                  style: typo.caption.copyWith(
                    color: palette.textSecondary,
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
    final zoneColor = isAutoGps
        ? palette.success
        : (hasGpsSite ? palette.primary : palette.textSecondary);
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
    final sitePinPaint = Paint()..color = palette.primary;
    canvas.drawCircle(center, 6, sitePinPaint);
    if (hasClockIn) {
      final pointOffset = isAutoGps
          ? center + const Offset(14, -10)
          : center + Offset(maxR * 0.78, -maxR * 0.35);
      final dotColor = isAutoGps ? palette.success : palette.info;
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
