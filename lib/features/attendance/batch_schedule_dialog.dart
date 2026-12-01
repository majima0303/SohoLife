import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_provider.dart';

/// ⚡ 平日予定一括セットダイアログ (BatchScheduleDialog)
/// 
/// `spec_attendance-v5.md` 確定仕様100%準拠。
/// - 平日の指定予定工数（0.5h単位ステッパー ＆ クイックチップ [8.0h] [7.5h] [6.0h]）を一括適用。
/// - 土日および日本の祝日（holiday_jp）は自動で公休・休日 (legalHoliday / 0.0h) をセット。
/// - 誤上書き保護トグル (初期値 OFF) で設定済みの有休や個別予定を保護。
/// - リアルタイム適用プレビュー表示。
class BatchScheduleDialog extends ConsumerStatefulWidget {
  final DateTime targetMonth;
  const BatchScheduleDialog({super.key, required this.targetMonth});

  @override
  ConsumerState<BatchScheduleDialog> createState() => _BatchScheduleDialogState();
}

class _BatchScheduleDialogState extends ConsumerState<BatchScheduleDialog> {
  double _weekdayHours = 8.0;
  bool _overwriteExisting = false;

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);
    final attendanceMap = ref.watch(attendanceProvider);

    final daysInMonth = DateTime(widget.targetMonth.year, widget.targetMonth.month + 1, 0).day;
    int targetWeekdays = 0;
    int targetWeekends = 0;
    int skippedCount = 0;

    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(widget.targetMonth.year, widget.targetMonth.month, day);
      final dateKey =
          '${widget.targetMonth.year}-${widget.targetMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final isWeekend =
          dateObj.weekday == DateTime.saturday || dateObj.weekday == DateTime.sunday;

      final existing = attendanceMap[dateKey];
      final isUnset = existing == null || (existing.expectedHours == 0.0 && existing.dayType.code == 'work');

      if (isWeekend) {
        targetWeekends++;
      } else {
        if (_overwriteExisting || isUnset) {
          targetWeekdays++;
        } else {
          skippedCount++;
        }
      }
    }

    final totalTargetHours = targetWeekdays * _weekdayHours;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            color: palette.card.withOpacity(0.95),
            padding: const EdgeInsets.all(20),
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
                        const Icon(Icons.bolt_rounded, color: AppColors.flightOrange, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          '⚡ 平日予定一括セット',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Text(
                  '${DateFormat('yyyy年 MM月').format(widget.targetMonth)} の平日カレンダーへ予定を適用します',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 16),

                // 平日予定時間の指定ステッパー
                Text('平日1日の予定シフト時間:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.remove_circle_outline_rounded,
                          color: palette.textSecondary),
                      onPressed: _weekdayHours > 0.5
                          ? () => setState(() => _weekdayHours = (_weekdayHours - 0.5).clamp(0.5, 24.0))
                          : null,
                    ),
                    Text(
                      '${_weekdayHours.toStringAsFixed(1)}h',
                      style: const TextStyle(
                        color: AppColors.flightOrange,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline_rounded,
                          color: AppColors.flightOrange),
                      onPressed: () => setState(() => _weekdayHours = (_weekdayHours + 0.5).clamp(0.5, 24.0)),
                    ),
                    const Spacer(),
                    // クイックチップ
                    ...[8.0, 7.5, 6.0].map((h) => Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: ChoiceChip(
                            label: Text('[${h.toStringAsFixed(1)}h]',
                                style: const TextStyle(fontSize: 11, fontFamily: 'Monospace')),
                            selected: _weekdayHours == h,
                            selectedColor: AppColors.flightOrange.withOpacity(0.2),
                            onSelected: (val) {
                              if (val) setState(() => _weekdayHours = h);
                            },
                          ),
                        )),
                  ],
                ),
                const SizedBox(height: 16),

                // 誤上書き保護トグル
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.background.withOpacity(0.5),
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
                            Text('すでに設定済みの予定も上書きする',
                                style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold)),
                            Text('OFFの場合、個別に設定した有休や特別予定を保護します',
                                style: TextStyle(color: palette.textSecondary, fontSize: 10)),
                          ],
                        ),
                      ),
                      CupertinoSwitch(
                        value: _overwriteExisting,
                        activeColor: AppColors.flightOrange,
                        onChanged: (val) => setState(() => _overwriteExisting = val),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 適用プレビュー表示
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.flightOrange.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.flightOrange.withOpacity(0.3)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('平日適用対象:',
                              style: TextStyle(
                                  color: palette.textSecondary, fontSize: 12, fontFamily: 'Monospace')),
                          Text('$targetWeekdays 日間 (${totalTargetHours.toStringAsFixed(1)}h)',
                              style: const TextStyle(
                                  color: AppColors.flightOrange,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Monospace',
                                  fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('土日祝 (公休0.0h自動セット):',
                              style: TextStyle(
                                  color: palette.textSecondary, fontSize: 12, fontFamily: 'Monospace')),
                          Text('$targetWeekends 日間',
                              style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Monospace',
                                  fontSize: 13)),
                        ],
                      ),
                      if (skippedCount > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('設定済み保護スキップ:',
                                style: TextStyle(
                                    color: palette.textSecondary, fontSize: 12, fontFamily: 'Monospace')),
                            Text('$skippedCount 日間',
                                style: const TextStyle(
                                    color: AppColors.successGreen,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'Monospace',
                                    fontSize: 13)),
                          ],
                        ),
                      ],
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
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.flightOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () async {
                          await ref.read(attendanceProvider.notifier).batchApplySchedule(
                                targetMonth: widget.targetMonth,
                                weekdayHours: _weekdayHours,
                                overwriteExisting: _overwriteExisting,
                              );
                          if (mounted) Navigator.pop(context);
                        },
                        child: const Text('一括適用する',
                            style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Monospace')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
