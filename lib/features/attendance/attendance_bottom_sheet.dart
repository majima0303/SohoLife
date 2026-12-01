import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// ✈️ 勤怠打刻・予実・工数調整ボトムシート UI (spec_attendance-v5.md 確定仕様準拠)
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
  AttendanceDayType _dayType = AttendanceDayType.work;
  double _expectedHours = 0.0;
  DateTime? _clockIn;
  DateTime? _clockOut;
  double _breakHours = 1.0;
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
    final rec = map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
    final settings = ref.read(attendanceSettingsProvider);

    _dayType = rec.dayType;
    _expectedHours = rec.expectedHours;
    _clockIn = rec.clockIn;
    _clockOut = rec.clockOut;
    _breakHours = rec.breakHours;
    _isOvernight = rec.isOvernight;

    for (final preset in settings.taskPresets) {
      final alloc = rec.allocations.firstWhere(
        (a) => a.taskId == preset.id,
        orElse: () => TaskAllocation(taskId: preset.id, hours: 0.0),
      );
      _taskAllocations[preset.id] = alloc.hours;
    }
  }

  double _calculateCurrentNetHours(TimeRoundingUnit unit) {
    if (_clockIn == null || _clockOut == null) return 0.0;
    final tempRecord = AttendanceRecord(
      dateKey: _targetDateKey,
      dayType: _dayType,
      clockIn: _clockIn,
      clockOut: _clockOut,
      breakHours: _breakHours,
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

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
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
                      '✈️ 勤怠打刻・予実調整 // $_targetDateKey',
                      style: TextStyle(
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(color: palette.border),
                const SizedBox(height: 8),

                // ① 勤務区分 ＆ 予定工数選択
                Text('① 勤務区分 ＆ 予定シフト時間:',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),

                // 勤務区分選択チップ
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: AttendanceDayType.values.map((type) {
                    final selected = _dayType == type;
                    return ChoiceChip(
                      label: Text(type.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'Monospace',
                            color: selected ? Colors.white : palette.textPrimary,
                          )),
                      selected: selected,
                      selectedColor: AppColors.flightOrange,
                      backgroundColor: palette.background,
                      onSelected: (val) {
                        if (val) {
                          setState(() {
                            _dayType = type;
                            _expectedHours = type.defaultHours;
                          });
                        }
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),

                // 予定時間ステッパー ＆ クイックチップ
                Row(
                  children: [
                    Text('予定時間:',
                        style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                            fontFamily: 'Monospace')),
                    const SizedBox(width: 8),
                    Text('${_expectedHours.toStringAsFixed(1)}h',
                        style: const TextStyle(
                            color: AppColors.flightOrange,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                            fontSize: 16)),
                    const Spacer(),
                    ...[8.0, 4.0, 0.0].map((h) => Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: ChoiceChip(
                            label: Text('[${h.toStringAsFixed(1)}h]',
                                style: const TextStyle(fontSize: 11, fontFamily: 'Monospace')),
                            selected: _expectedHours == h,
                            selectedColor: AppColors.flightOrange.withOpacity(0.2),
                            onSelected: (val) {
                              if (val) setState(() => _expectedHours = h);
                            },
                          ),
                        )),
                  ],
                ),
                const SizedBox(height: 16),

                // ② 実績出退勤打刻・消去
                Text('② 実績打刻 (出退勤時刻):',
                    style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('出勤時刻',
                              style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                  fontFamily: 'Monospace')),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: palette.border)),
                                  onPressed: () {
                                    _showTimePicker(context, palette, _clockIn ?? DateTime.now(),
                                        (dt) => setState(() => _clockIn = dt));
                                  },
                                  child: Text(
                                    _clockIn != null
                                        ? DateFormat('HH:mm').format(_clockIn!)
                                        : '--:--',
                                    style: TextStyle(
                                      fontFamily: 'Monospace',
                                      fontWeight: FontWeight.bold,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              if (_clockIn != null)
                                IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18, color: AppColors.errorRed),
                                  onPressed: () => setState(() => _clockIn = null),
                                  tooltip: '出勤を消去',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('退勤時刻',
                              style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                  fontFamily: 'Monospace')),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: palette.border)),
                                  onPressed: () {
                                    _showTimePicker(context, palette, _clockOut ?? DateTime.now(),
                                        (dt) => setState(() => _clockOut = dt));
                                  },
                                  child: Text(
                                    _clockOut != null
                                        ? '${_isOvernight ? "翌" : ""}${DateFormat('HH:mm').format(_clockOut!)}'
                                        : '--:-- (勤務中)',
                                    style: TextStyle(
                                      fontFamily: 'Monospace',
                                      fontWeight: FontWeight.bold,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              if (_clockOut != null)
                                IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18, color: AppColors.errorRed),
                                  onPressed: () => setState(() => _clockOut = null),
                                  tooltip: '退勤を消去',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 日跨ぎスイッチ ＆ 休憩スライダー
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('日跨ぎ勤務 (翌日退勤)',
                        style: TextStyle(
                            fontSize: 12, fontFamily: 'Monospace', color: palette.textPrimary)),
                    CupertinoSwitch(
                      value: _isOvernight,
                      activeColor: AppColors.flightOrange,
                      onChanged: (val) => setState(() => _isOvernight = val),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('休憩時間:',
                        style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                            fontFamily: 'Monospace')),
                    Text('${_breakHours.toStringAsFixed(2)}h',
                        style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary)),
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
                    color: palette.border.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '計算純労働時間 (${settings.roundingUnit.label})',
                        style: TextStyle(
                            fontFamily: 'Monospace',
                            fontSize: 12,
                            color: palette.textPrimary),
                      ),
                      Text(
                        '${currentNet.toStringAsFixed(1)}h',
                        style: const TextStyle(
                            fontFamily: 'Monospace',
                            color: AppColors.flightOrange,
                            fontWeight: FontWeight.bold,
                            fontSize: 16),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ③ 案件別実績工数配分
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('③ 案件別工数配分:',
                        style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold)),
                    if (currentNet > 0 && settings.taskPresets.isNotEmpty)
                      InkWell(
                        onTap: () {
                          setState(() {
                            final firstPreset = settings.taskPresets.first;
                            _taskAllocations.clear();
                            _taskAllocations[firstPreset.id] = currentNet;
                          });
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text('⚡ 100%全時間配分',
                              style: TextStyle(
                                  color: AppColors.flightOrange,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Monospace')),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ...settings.taskPresets.map((preset) {
                  final hrs = _taskAllocations[preset.id] ?? 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${preset.name} ${preset.isBillable ? "(売上対象)" : ""}',
                            style: TextStyle(fontSize: 12, color: palette.textPrimary),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.remove_circle_outline,
                              size: 20, color: palette.textSecondary),
                          onPressed: hrs > 0
                              ? () => setState(() =>
                                  _taskAllocations[preset.id] = (hrs - 0.5).clamp(0.0, 24.0))
                              : null,
                        ),
                        Text('${hrs.toStringAsFixed(1)}h',
                            style: TextStyle(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary)),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline,
                              size: 20, color: AppColors.flightOrange),
                          onPressed: () => setState(() =>
                              _taskAllocations[preset.id] = (hrs + 0.5).clamp(0.0, 24.0)),
                        ),
                      ],
                    ),
                  );
                }).toList(),

                if (isAllocationMismatch)
                  Container(
                    padding: const EdgeInsets.all(8),
                    margin: const EdgeInsets.only(top: 8, bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.flightOrange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.flightOrange, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '工数の合計 (${totalAllocated.toStringAsFixed(1)}h) が純労働時間 (${currentNet.toStringAsFixed(1)}h) と一致していません。',
                            style: const TextStyle(
                                color: AppColors.flightOrange, fontSize: 11),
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
                  ),
                  onPressed: () {
                    final allocationsList = _taskAllocations.entries
                        .where((e) => e.value > 0)
                        .map((e) => TaskAllocation(
                              taskId: e.key,
                              hours: e.value,
                            ))
                        .toList();

                    final map = ref.read(attendanceProvider);
                    final existing =
                        map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
                    final updated = existing.copyWith(
                      dayType: _dayType,
                      expectedHours: _expectedHours,
                      clockIn: _clockIn,
                      clockOut: _clockOut,
                      clearClockIn: _clockIn == null,
                      clearClockOut: _clockOut == null,
                      breakHours: _breakHours,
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('時刻選択',
                      style: TextStyle(
                          color: palette.textPrimary, fontWeight: FontWeight.bold)),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    child: const Text('完了',
                        style: TextStyle(
                            color: AppColors.flightOrange,
                            fontWeight: FontWeight.bold)),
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
