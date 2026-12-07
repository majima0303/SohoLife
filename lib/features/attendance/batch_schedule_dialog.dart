import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// ⚡ 平日予定一括セットモーダルダイアログ (BatchScheduleDialog)
///
/// `spec_attendance-v7.md` & `spec_core-v5.md` 確定仕様に100%準拠。
/// - 対象月の全日程 (1日〜末日) に対し、平日の予定工数を一括設定。
/// - 土日祝日は自動的に「公休・休日 (legalHoliday / 0.0h)」を割り当て。
/// - 誤上書き保護スイッチ (初期値 OFF) により、個別に設定した有休・特別休暇・特別予定を保護。
/// - 実行前に「平日対象日数・合計時間」「休日数」「スキップ数」のリアルタイムプレビューを表示。
class BatchScheduleDialog extends ConsumerStatefulWidget {
  final DateTime targetMonth;
  const BatchScheduleDialog({super.key, required this.targetMonth});

  @override
  ConsumerState<BatchScheduleDialog> createState() =>
      _BatchScheduleDialogState();
}

class _BatchScheduleDialogState extends ConsumerState<BatchScheduleDialog> {
  double _weekdayHours = 8.0;
  bool _overwriteExisting = false;

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);
    final map = ref.watch(attendanceProvider);

    // 月間全日数の算出 (1日〜末日)
    final year = widget.targetMonth.year;
    final month = widget.targetMonth.month;
    final daysInMonth = DateUtils.getDaysInMonth(year, month);

    int targetWeekdayCount = 0;
    int targetHolidayCount = 0;
    int skippedCount = 0;

    for (int day = 1; day <= daysInMonth; day++) {
      final date = DateTime(year, month, day);
      final dateKey = DateFormat('yyyy-MM-dd').format(date);
      final isWeekend =
          date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
      final existingRecord = map[dateKey];

      if (isWeekend) {
        targetHolidayCount++;
      } else {
        if (!_overwriteExisting &&
            existingRecord != null &&
            (existingRecord.expectedHours > 0.0 ||
                existingRecord.dayType != AttendanceDayType.work)) {
          // 個別に有休・特別休暇や予定が設定済みで上書き保護OFFの場合はスキップ
          skippedCount++;
        } else {
          targetWeekdayCount++;
        }
      }
    }

    final totalWeekdayScheduledHours = targetWeekdayCount * _weekdayHours;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ヘッダー
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.flash_on_rounded,
                            color: AppColors.flightOrange,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '⚡ 平日予定一括セット',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textSecondary,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  // 対象月表示
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '対象月度',
                          style: TextStyle(
                            fontSize: 13,
                            fontFamily: 'Monospace',
                          ),
                        ),
                        Text(
                          '${year}年${month.toString().padLeft(2, '0')}月 (全$daysInMonth日間)',
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: AppColors.flightOrange,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 平日指定予定工数
                  Text(
                    '平日1日あたりの予定工数:',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                      fontFamily: 'Monospace',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.remove_circle_outline,
                          color: AppColors.flightOrange,
                        ),
                        onPressed: _weekdayHours > 0.5
                            ? () => setState(() => _weekdayHours -= 0.5)
                            : null,
                      ),
                      Text(
                        '${_weekdayHours.toStringAsFixed(1)}h',
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: AppColors.flightOrange,
                        ),
                        onPressed: _weekdayHours < 16.0
                            ? () => setState(() => _weekdayHours += 0.5)
                            : null,
                      ),
                      const Spacer(),
                      // クイック選択チップ
                      ...[8.0, 7.5, 6.0].map((h) {
                        final isSelected = _weekdayHours == h;
                        return Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: ChoiceChip(
                            label: Text(
                              '${h.toStringAsFixed(1)}h',
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 11,
                                color: isSelected
                                    ? Colors.white
                                    : palette.textPrimary,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.flightOrange,
                            backgroundColor: palette.background,
                            onSelected: (val) {
                              if (val) setState(() => _weekdayHours = h);
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 既存予定の上書き保護スイッチ
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'すでに設定済みの予定も上書き',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'OFFの場合、個別に設定した有休や特別予定を保護します',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: _overwriteExisting,
                          activeColor: AppColors.flightOrange,
                          onChanged: (val) =>
                              setState(() => _overwriteExisting = val),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // 適用プレビュー表示
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.flightOrange.withOpacity(0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.analytics_outlined,
                              color: AppColors.flightOrange,
                              size: 16,
                            ),
                            SizedBox(width: 6),
                            Text(
                              '適用結果プレビュー (リアルタイム試算)',
                              style: TextStyle(
                                color: AppColors.flightOrange,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                fontFamily: 'Monospace',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '・平日対象:',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            Text(
                              '$targetWeekdayCount 日間 (${totalWeekdayScheduledHours.toStringAsFixed(1)}h)',
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                color: AppColors.flightOrange,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '・土日祝公休:',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12,
                                fontFamily: 'Monospace',
                              ),
                            ),
                            Text(
                              '$targetHolidayCount 日間 (0.0h)',
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (skippedCount > 0)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '・保護スキップ:',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 12,
                                  fontFamily: 'Monospace',
                                ),
                              ),
                              Text(
                                '$skippedCount 日間 (既存有休等)',
                                style: const TextStyle(
                                  fontFamily: 'Monospace',
                                  color: AppColors.warningOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // アクションボタン
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: palette.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: Text(
                            'キャンセル',
                            style: TextStyle(color: palette.textSecondary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.flightOrange,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () async {
                            await ref
                                .read(attendanceProvider.notifier)
                                .batchApplySchedule(
                                  targetMonth: widget.targetMonth,
                                  weekdayHours: _weekdayHours,
                                  overwriteExisting: _overwriteExisting,
                                );
                            if (mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${widget.targetMonth.month}月度の平日予定 ($targetWeekdayCount 日間) を一括適用しました',
                                    style: const TextStyle(
                                      fontFamily: 'Monospace',
                                    ),
                                  ),
                                  backgroundColor: AppColors.successGreen,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.flash_on_rounded, size: 18),
                          label: const Text(
                            '一括適用する',
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
