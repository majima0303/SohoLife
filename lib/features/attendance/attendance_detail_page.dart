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
import 'batch_schedule_dialog.dart';
import '../../core/presentation/soho_document_preview_page.dart';

/// 📅 勤怠明細 ＆ 月次集計詳細画面 UI (AttendanceDetailPage)
///
/// `spec_attendance-v6.md` 確定仕様 ＆ 共通仕様 V3 (`spec_core-v3.md`) に100%準拠。
/// - 出勤切り上げ (Ceil: 0.1h/0.5h) ＆ 退勤切り捨て (Floor: 0.1h/0.5h) に基づく正確な純労働時間集計
/// - 論理削除 (`isDeleted == true`) レコードの完全フィルタ除外
/// - 管理識別コード (`displayCode` / `id`) のフライトオレンジバッジ表示
/// - 月選択ピッカー (前月/次月切替 ＆ CupertinoDatePicker ドラムロール)
/// - 予実差異 (予定 vs 実績) ＆ 月次 KPI メトリクスカード (Monospace)
/// - `[ ⚡ 予定一括 ]` ダイアログ (`BatchScheduleDialog`) 起動アクション
/// - 5パターン ＋ OS自動追従の動的カラーテーマガバナンス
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
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - 1,
        1,
      );
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final attendanceMap = ref.watch(attendanceProvider);
    final settings = ref.watch(attendanceSettingsProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.fromMode(themeMode);

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;

    // 月間有効レコードの抽出 ＆ 正確な集計計算 (isDeleted == true は完全除外)
    final List<AttendanceRecord> monthlyRecords = [];
    double totalExpectedHours = 0.0;
    double totalActualNetHours = 0.0;
    int totalWorkDays = 0;
    int totalPaidLeaveDays = 0;
    double totalBillableHours = 0.0;

    for (int day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final record = attendanceMap[dateKey];

      if (record != null && !record.isDeleted) {
        monthlyRecords.add(record);
        totalExpectedHours += record.expectedHours;

        final net = record.calculateNetWorkHours(
          roundingUnit: settings.roundingUnit,
        );
        if (net > 0) {
          totalActualNetHours += net;
          totalWorkDays++;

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

        if (record.dayType == AttendanceDayType.paidLeave ||
            record.dayType == AttendanceDayType.halfPaidLeave) {
          totalPaidLeaveDays +=
              (record.dayType == AttendanceDayType.halfPaidLeave)
              ? 0.5.toInt()
              : 1;
        }
      }
    }

    final diffHours = totalActualNetHours - totalExpectedHours;
    final avgHoursPerDay = totalWorkDays > 0
        ? totalActualNetHours / totalWorkDays
        : 0.0;
    final billableRatio = totalActualNetHours > 0
        ? (totalBillableHours / totalActualNetHours * 100)
        : 0.0;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(
          '📌 勤怠詳細 // ${year}年${month.toString().padLeft(2, '0')}月度',
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 17,
            fontFamily: 'Monospace',
          ),
        ),
        backgroundColor: palette.card.withOpacity(0.85),
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.transparent),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.picture_as_pdf_rounded,
              color: AppColors.flightOrange,
              size: 22,
            ),
            tooltip: '📄 月次勤務表・作業報告書PDF',
            onPressed: () => _showPdfReportDialog(
              context: context,
              palette: palette,
              attendanceMap: attendanceMap,
              settings: settings,
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.flash_on_rounded,
              color: AppColors.flightOrange,
              size: 22,
            ),
            tooltip: '⚡ 平日予定一括セット',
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
          const SizedBox(height: 16),

          // ==========================================
          // 2. 月次統計 KPI 集計カード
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
                      '月次サマリー (出勤切上・退勤切捨試算)',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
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
                const SizedBox(height: 12),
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
                const SizedBox(height: 10),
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
          const SizedBox(height: 20),

          // ==========================================
          // 3. 日別予実統合明細リスト (1日〜末日)
          // ==========================================
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '📅 日別勤怠明細一覧',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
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
            // 論理削除済みデータの除外ガード
            if (record != null && record.isDeleted) {
              return const SizedBox.shrink();
            }

            final exactNet =
                record?.calculateNetWorkHours(
                  roundingUnit: settings.roundingUnit,
                ) ??
                0.0;
            final isWeekend =
                dateObj.weekday == DateTime.saturday ||
                dateObj.weekday == DateTime.sunday;
            final isToday =
                DateFormat('yyyy-MM-dd').format(DateTime.now()) == dateKey;
            final weekdayStr = [
              '月',
              '火',
              '水',
              '木',
              '金',
              '土',
              '日',
            ][dateObj.weekday - 1];

            // 出退勤の丸め後時刻文字列生成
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
                timeRangeStr =
                    '$inStr 〜 ${record.isOvernight ? "翌" : ""}$outStr';
              } else {
                timeRangeStr = '$inStr 〜 勤務中';
              }
            }
            final dayType =
                record?.dayType ??
                (isWeekend
                    ? AttendanceDayType.legalHoliday
                    : AttendanceDayType.work);
            final expectedH = record?.expectedHours ?? 0.0;
            final displayCode =
                record?.displayCode ??
                record?.id ??
                'ATT-${dateKey.replaceAll("-", "")}';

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
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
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
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          timeRangeStr,
                          style: TextStyle(
                            color: record?.clockIn != null
                                ? palette.textPrimary
                                : palette.textSecondary,
                            fontSize: 13,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (record?.isClockedIn ?? false) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.flightOrange,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              '勤務中',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    // 管理コードバッジ
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.flightOrange.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.flightOrange.withOpacity(0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        displayCode,
                        style: const TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 9,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '区分: ${dayType.label} | 予定: ${expectedH > 0 ? "${expectedH.toStringAsFixed(1)}h" : "未設定"}',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                          fontFamily: 'Monospace',
                        ),
                      ),
                      if (record != null && record.allocations.isNotEmpty)
                        Text(
                          '📊 工数配分:${record.allocations.length}件',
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
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: palette.textSecondary,
                      size: 18,
                    ),
                  ],
                ),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) =>
                        AttendanceBottomSheet(dateKey: dateKey),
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
    Color? customColor,
  }) {
    final color =
        customColor ??
        (isPrimary ? AppColors.flightOrange : palette.textPrimary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              fontSize: 10,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 15,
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

  void _showPdfReportDialog({
    required BuildContext context,
    required AppThemePalette palette,
    required Map<String, AttendanceRecord> attendanceMap,
    required AttendanceSettings settings,
  }) {
    final year = _selectedMonth.year;
    final month = _selectedMonth.month;
    final ymLabel = '${year}年${month.toString().padLeft(2, '0')}月度';

    // 当月に工数記録がある案件ID・名称を収集（プリセット＋売上連動案件）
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

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '📄 月次勤務表・作業報告書PDF ($ymLabel)',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '出力する対象を選択してください（取引先提出用は案件別抽出が便利です）。',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 12),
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
                const SizedBox(height: 12),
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
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'キャンセル',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
