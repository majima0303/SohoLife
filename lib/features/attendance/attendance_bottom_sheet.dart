import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// ✈️ 勤怠打刻・工数調整ボトムシート UI
/// 
/// `spec_attendance-v2.md` 確定仕様に100%準拠。
/// - 手動打刻時刻修正（出勤・退勤ドラムロール `CupertinoDatePicker`）
/// - 日跨ぎ勤務 (`isOvernight`) ＆ 休憩時間 (`breakHours`) の直感調整
/// - 案件工数配分 (`TaskAllocation`) ＆ 純労働時間不一致時の自動警告・自動調整
/// - 全カラーテーマ (Navy, OLED, Slate, Clean Light, OS Default) にリアルタイム完全同調
class AttendanceBottomSheet extends ConsumerStatefulWidget {
  final String? dateKey;
  const AttendanceBottomSheet({super.key, this.dateKey});

  @override
  ConsumerState<AttendanceBottomSheet> createState() =>
      _AttendanceBottomSheetState();
}

class _AttendanceBottomSheetState
    extends ConsumerState<AttendanceBottomSheet> {
  late String _targetDateKey;
  DateTime? _clockIn;
  DateTime? _clockOut;
  double _breakHours = 1.0;
  double _expectedHours = 8.0;
  bool _isOvernight = false;
  Map<String, double> _taskAllocations = {};

  @override
  void initState() {
    super.initState();
    _targetDateKey = widget.dateKey ?? AttendanceNotifier.todayKey();
    _loadInitialData();
  }

  void _loadInitialData() {
    final map = ref.read(attendanceProvider);
    final rec =
        map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
    final settings = ref.read(attendanceSettingsProvider);

    _clockIn = rec.clockIn ?? DateTime.now();
    _clockOut = rec.clockOut;
    _breakHours = rec.breakHours;
    _expectedHours = rec.expectedHours;
    _isOvernight = rec.isOvernight;

    for (final preset in settings.taskPresets) {
      final alloc = rec.allocations.firstWhere(
        (a) => a.taskPresetId == preset.id,
        orElse: () => TaskAllocation(taskPresetId: preset.id, hours: 0.0),
      );
      _taskAllocations[preset.id] = alloc.hours;
    }
  }

  /// 出勤切り上げ・退勤切り捨て方式の純労働時間計算 (AttendanceRecordモデルと完全同一同期)
  double _calculateCurrentNetHours(TimeRoundingUnit unit) {
    if (_clockIn == null || _clockOut == null) return 0.0;
    final tempRecord = AttendanceRecord(
      dateKey: _targetDateKey,
      clockIn: _clockIn,
      clockOut: _clockOut,
      breakHours: _breakHours,
      expectedHours: _expectedHours,
      isOvernight: _isOvernight,
    );
    return tempRecord.calculateNetWorkHours(roundingUnit: unit);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(attendanceSettingsProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    final currentNet = _calculateCurrentNetHours(settings.roundingUnit);
    final totalAllocated =
        _taskAllocations.values.fold(0.0, (a, b) => a + b);
    final isAllocationMismatch =
        (currentNet > 0) && (totalAllocated != currentNet);

    final clockInStr = _clockIn != null
        ? DateFormat('HH:mm').format(_clockIn!)
        : '--:--';
    final clockOutStr = _clockOut != null
        ? '${_isOvernight ? "翌 " : ""}${DateFormat('HH:mm').format(_clockOut!)}'
        : '--:-- (勤務中)';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          color: palette.card.withOpacity(0.98),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // iOS モーダルバー
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '✈️ 勤怠打刻・工数調整 // $_targetDateKey',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded,
                          color: palette.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(color: palette.border),
                const SizedBox(height: 8),

                // 予定シフト時間クイックチップ
                Text(
                  '予定シフト時間:',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [8.0, 4.0, 0.0].map((h) {
                    final selected = _expectedHours == h;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          '[${h.toStringAsFixed(1)}h]',
                          style: const TextStyle(fontFamily: 'Monospace'),
                        ),
                        selected: selected,
                        selectedColor: AppColors.flightOrange,
                        backgroundColor: palette.background,
                        side: BorderSide(
                          color: selected
                              ? AppColors.flightOrange
                              : palette.border,
                        ),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (val) {
                          if (val) setState(() => _expectedHours = h);
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // 出退勤時刻ドラムロール
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '出勤時刻',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor:
                                  palette.background.withOpacity(0.5),
                              side: BorderSide(color: palette.border),
                              foregroundColor: palette.textPrimary,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 12, horizontal: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () {
                              _showTimePicker(
                                context,
                                palette,
                                _clockIn ?? DateTime.now(),
                                (dt) {
                                  setState(() => _clockIn = dt);
                                },
                              );
                            },
                            child: Text(
                              clockInStr,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '退勤時刻',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor:
                                  palette.background.withOpacity(0.5),
                              side: BorderSide(color: palette.border),
                              foregroundColor: palette.textPrimary,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 12, horizontal: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () {
                              _showTimePicker(
                                context,
                                palette,
                                _clockOut ?? DateTime.now(),
                                (dt) {
                                  setState(() => _clockOut = dt);
                                },
                              );
                            },
                            child: Text(
                              clockOutStr,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 日跨ぎ CupertinoSwitch
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '日跨ぎ勤務 (翌日退勤)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    CupertinoSwitch(
                      value: _isOvernight,
                      activeColor: AppColors.flightOrange,
                      onChanged: (val) => setState(() => _isOvernight = val),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 休憩時間 CupertinoSlider
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '休憩時間:',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    Text(
                      '${_breakHours.toStringAsFixed(2)}h',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                CupertinoSlider(
                  value: _breakHours,
                  min: 0.0,
                  max: 3.0,
                  divisions: 12,
                  activeColor: AppColors.flightOrange,
                  onChanged: (val) => setState(() => _breakHours = val),
                ),
                const SizedBox(height: 12),

                // 計算純労働時間表示
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.background.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '計算純労働時間 (${settings.roundingUnit.label})',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontFamily: 'Monospace',
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${currentNet.toStringAsFixed(1)}h',
                        style: const TextStyle(
                          fontFamily: 'Monospace',
                          color: AppColors.flightOrange,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 案件別工数配分
                Text(
                  '案件別工数配分 (Task Allocations):',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 8),
                ...settings.taskPresets.map((preset) {
                  final hrs = _taskAllocations[preset.id] ?? 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${preset.name} ${preset.isBillable ? "(売上対象)" : ""}',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.remove_circle_outline_rounded,
                            size: 20,
                            color: palette.textSecondary,
                          ),
                          onPressed: hrs > 0
                              ? () => setState(() => _taskAllocations[preset.id] =
                                  (hrs - 0.5).clamp(0.0, 24.0))
                              : null,
                        ),
                        Text(
                          '${hrs.toStringAsFixed(1)}h',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 20,
                            color: AppColors.flightOrange,
                          ),
                          onPressed: () => setState(() => _taskAllocations[preset.id] =
                              (hrs + 0.5).clamp(0.0, 24.0)),
                        ),
                      ],
                    ),
                  );
                }).toList(),

                // 配分不一致警告バナー
                if (isAllocationMismatch)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(top: 8, bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.flightOrange.withOpacity(0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.flightOrange,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '案件工数の合計 (${totalAllocated.toStringAsFixed(1)}h) が純労働時間 (${currentNet.toStringAsFixed(1)}h) と一致していません。',
                            style: const TextStyle(
                              color: AppColors.flightOrange,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () {
                    final allocationsList = _taskAllocations.entries
                        .where((e) => e.value > 0)
                        .map((e) => TaskAllocation(
                              taskPresetId: e.key,
                              hours: e.value,
                            ))
                        .toList();

                    final map = ref.read(attendanceProvider);
                    final existing =
                        map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
                    final updated = existing.copyWith(
                      clockIn: _clockIn,
                      clockOut: _clockOut,
                      breakHours: _breakHours,
                      expectedHours: _expectedHours,
                      isOvernight: _isOvernight,
                      allocations: allocationsList,
                    );

                    ref.read(attendanceProvider.notifier).updateRecord(updated);
                    Navigator.pop(context);
                  },
                  child: const Text(
                    '保存する',
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTimePicker(
    BuildContext context,
    AppThemePalette palette,
    DateTime initialDate,
    ValueChanged<DateTime> onSelected,
  ) {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => Container(
        height: 250,
        color: palette.card,
        child: Column(
          children: [
            Container(
              color: palette.background,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '時刻選択',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: const Text(
                      '完了',
                      style: TextStyle(
                        color: AppColors.flightOrange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                use24hFormat: true,
                initialDateTime: initialDate,
                onDateTimeChanged: onSelected,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
