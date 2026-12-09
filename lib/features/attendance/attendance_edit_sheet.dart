import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../accounting/accounting_provider.dart';
import '../sales/sales_model.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_provider.dart';
import 'attendance_model.dart';
import 'attendance_provider.dart';

/// 工数配分候補アイテム（売上モジュール明細 / プリセット統合用）
class _SelectableTaskItem {
  final String id;
  final String name;
  final String subLabel;
  final bool isBillable;

  const _SelectableTaskItem({
    required this.id,
    required this.name,
    required this.subLabel,
    required this.isBillable,
  });
}

/// 📱 打刻・予実詳細調整モーダルボトムシート (AttendanceBottomSheet - spec_core-v5.md 準拠)
class AttendanceBottomSheet extends ConsumerStatefulWidget {
  final String? dateKey;
  const AttendanceBottomSheet({super.key, this.dateKey});

  @override
  ConsumerState<AttendanceBottomSheet> createState() =>
      _AttendanceBottomSheetState();
}

class _AttendanceBottomSheetState extends ConsumerState<AttendanceBottomSheet> {
  late String _targetDateKey;
  AttendanceDayType _dayType = AttendanceDayType.work;
  double _expectedHours = 8.0;
  DateTime? _clockIn;
  DateTime? _clockOut;
  double _breakHours = 1.0;
  bool _isOvernight = false;
  final Map<String, double> _taskAllocations = {};
  String? _memo;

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

    _dayType = rec.dayType;
    _expectedHours = rec.expectedHours;
    _clockIn = rec.clockIn;
    _clockOut = rec.clockOut;
    _breakHours = rec.breakHours;
    _isOvernight = rec.isOvernight;
    _memo = rec.memo;

    for (final alloc in rec.allocations) {
      _taskAllocations[alloc.taskPresetId] = alloc.hours;
    }
  }

  List<_SelectableTaskItem> _buildTaskCandidates({
    required bool isSalesEnabled,
    required AttendanceSettings attSettings,
    required List<SalesRecord> salesRecords,
  }) {
    if (!isSalesEnabled) {
      return attSettings.taskPresets
          .map(
            (p) => _SelectableTaskItem(
              id: p.id,
              name: p.name,
              subLabel: p.isBillable ? '💰 売上対象' : '🏢 社内非課金',
              isBillable: p.isBillable,
            ),
          )
          .toList();
    }
    final candidates = <_SelectableTaskItem>[];

    // 1. 売上モジュールの有効案件（取消・貸倒・論理削除以外、または既に工数割当済みの案件）
    final activeSales = salesRecords.where((r) {
      if (r.isDeleted) return false;
      if (_taskAllocations.containsKey(r.id)) return true;
      return r.salesStatus != SalesStatus.cancelled &&
          r.salesStatus != SalesStatus.badDebt;
    });

    for (final s in activeSales) {
      final client = s.clientSnapshot.clientName;
      final title = client.isNotEmpty ? '$client / ${s.title}' : s.title;
      candidates.add(
        _SelectableTaskItem(
          id: s.id,
          name: title,
          subLabel: '💰 売上案件 (${s.displayCode}・${s.displayStatusLabel})',
          isBillable: true,
        ),
      );
    }

    // 2. 設定画面の非課金プリセット（社内業務・打合せ等）
    for (final p in attSettings.taskPresets.where((p) => !p.isBillable)) {
      candidates.add(
        _SelectableTaskItem(
          id: p.id,
          name: p.name,
          subLabel: '🏢 社内非課金',
          isBillable: false,
        ),
      );
    }

    return candidates;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(attendanceSettingsProvider);
    final appSettings = ref.watch(settingsProvider);
    final accSettings = ref.watch(accountingSettingsProvider);
    final palette = AppThemePalette.fromMode(appSettings.themeMode);
    final isSalesEnabled = appSettings.isModuleEnabled(ModuleType.sales);
    final salesRecords = isSalesEnabled
        ? ref.watch(salesRecordListProvider)
        : const <SalesRecord>[];

    final targetDate = DateTime.tryParse(_targetDateKey) ?? DateTime.now();
    final isClosedYear = BusinessDayHelper.isClosedFiscalYear(
      targetDate: targetDate,
      fiscalEndMonth: appSettings.effectiveFiscalEndMonth,
      closedFiscalYears: accSettings.closedFiscalYears,
    );
    final taskCandidates = _buildTaskCandidates(
      isSalesEnabled: isSalesEnabled,
      attSettings: settings,
      salesRecords: salesRecords,
    );

    final currentNet = AttendanceRecord.calculateHours(
      clockIn: _clockIn,
      clockOut: _clockOut,
      breakHours: _breakHours,
      isOvernight: _isOvernight,
      roundingUnit: settings.roundingUnit,
    );

    final totalAllocated = _taskAllocations.values.fold(0.0, (a, b) => a + b);
    final isAllocationMismatch =
        (currentNet > 0) && (totalAllocated != currentNet);

    final map = ref.watch(attendanceProvider);
    final rec =
        map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
    final displayCode = rec.displayCode.isNotEmpty
        ? rec.displayCode
        : '${settings.autoPrefix}${_targetDateKey.replaceAll('-', '')}';

    String roundedInStr = '';
    if (_clockIn != null) {
      final rIn = AttendanceRecord.roundClockIn(
        _clockIn!,
        settings.roundingUnit,
      );
      roundedInStr = DateFormat('HH:mm').format(rIn);
    }

    String roundedOutStr = '';
    if (_clockOut != null) {
      final rOut = AttendanceRecord.roundClockOut(
        _clockOut!,
        settings.roundingUnit,
        isOvernight: _isOvernight,
      );
      roundedOutStr =
          '${_isOvernight ? "翌" : ""}${DateFormat('HH:mm').format(rOut)}';
    }
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: palette.card.withValues(alpha: 0.95),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // ヘッダー行 (タイトル・管理コードバッジ・ゴミ箱削除・閉じる)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                '✈️ 勤怠打刻・詳細編集',
                                style: TextStyle(
                                  fontFamily: 'Monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.flightOrange.withValues(
                                    alpha: 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AppColors.flightOrange.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  displayCode,
                                  style: const TextStyle(
                                    color: AppColors.flightOrange,
                                    fontSize: 11,
                                    fontFamily: 'Monospace',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '対象日: $_targetDateKey',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isClosedYear)
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.errorRed,
                        ),
                        tooltip: '論理削除',
                        onPressed: () => _confirmDelete(context, displayCode),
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
                Divider(color: palette.border, height: 20),
                if (isClosedYear) ...[
                  const SohoLockBanner(
                    message: '会計モジュールで年度末繰越が確定済みの過年度のため、勤怠の編集・削除はできません。',
                  ),
                  const SizedBox(height: 12),
                ],
                // カード①：勤務区分 ＆ 予定工数設定
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '区分 ＆ 予定工数設定',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: AttendanceDayType.values.map((type) {
                            final selected = _dayType == type;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  type.label,
                                  style: TextStyle(
                                    fontFamily: 'Monospace',
                                    fontSize: 12,
                                    color: selected
                                        ? Colors.white
                                        : palette.textPrimary,
                                  ),
                                ),
                                selected: selected,
                                selectedColor: AppColors.flightOrange,
                                backgroundColor: palette.card,
                                onSelected: isClosedYear
                                    ? null
                                    : (val) {
                                        if (val) {
                                          setState(() {
                                            _dayType = type;
                                            if (type.isZeroExpectedHours) {
                                              _expectedHours = 0.0;
                                            } else if (type ==
                                                AttendanceDayType
                                                    .halfPaidLeave) {
                                              _expectedHours = 4.0;
                                            } else {
                                              _expectedHours =
                                                  type.defaultHours;
                                            }
                                          });
                                        }
                                      },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            '予定工数:',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: AppColors.flightOrange,
                              size: 22,
                            ),
                            onPressed: (!isClosedYear && _expectedHours > 0.0)
                                ? () => setState(
                                    () => _expectedHours =
                                        (_expectedHours - 0.5).clamp(0.0, 24.0),
                                  )
                                : null,
                          ),
                          Text(
                            '${_expectedHours.toStringAsFixed(1)}h',
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: palette.textPrimary,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle_outline,
                              color: AppColors.flightOrange,
                              size: 22,
                            ),
                            onPressed: (!isClosedYear && _expectedHours < 24.0)
                                ? () => setState(
                                    () => _expectedHours =
                                        (_expectedHours + 0.5).clamp(0.0, 24.0),
                                  )
                                : null,
                          ),
                          const Spacer(),
                          ...[8.0, 4.0, 0.0].map((h) {
                            final sel = _expectedHours == h;
                            return Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: ActionChip(
                                label: Text(
                                  '${h.toStringAsFixed(1)}h',
                                  style: TextStyle(
                                    fontFamily: 'Monospace',
                                    fontSize: 11,
                                    color: sel
                                        ? Colors.white
                                        : palette.textPrimary,
                                  ),
                                ),
                                backgroundColor: sel
                                    ? AppColors.flightOrange
                                    : palette.card,
                                onPressed: isClosedYear
                                    ? null
                                    : () => setState(() => _expectedHours = h),
                              ),
                            );
                          }),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // カード②：実績打刻時刻・端数丸め ＆ 休憩スライダー
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.6),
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
                            '実績出退勤打刻 (${settings.roundingUnit.label})',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '出:切り上げ / 退:切り捨て',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 10,
                              fontFamily: 'Monospace',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '出勤時刻 (切り上げ)',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                            color: _clockIn != null
                                                ? AppColors.flightOrange
                                                : palette.border,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                        ),
                                        onPressed: isClosedYear
                                            ? null
                                            : () {
                                                final now = DateTime.now();
                                                final baseIn =
                                                    _clockIn ??
                                                    DateTime(
                                                      targetDate.year,
                                                      targetDate.month,
                                                      targetDate.day,
                                                      now.hour,
                                                      now.minute,
                                                    );
                                                _showTimePicker(
                                                  context,
                                                  baseIn,
                                                  (dt) {
                                                    setState(
                                                      () => _clockIn = DateTime(
                                                        targetDate.year,
                                                        targetDate.month,
                                                        targetDate.day,
                                                        dt.hour,
                                                        dt.minute,
                                                      ),
                                                    );
                                                  },
                                                  palette,
                                                );
                                              },
                                        child: Text(
                                          _clockIn != null
                                              ? DateFormat('HH:mm')
                                                    .format(_clockIn!)
                                              : '--:--',
                                          style: TextStyle(
                                            fontFamily: 'Monospace',
                                            fontWeight: FontWeight.bold,
                                            color: _clockIn != null
                                                ? palette.textPrimary
                                                : palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!isClosedYear && _clockIn != null)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: AppColors.errorRed,
                                        ),
                                        tooltip: '出勤クリア',
                                        onPressed: () =>
                                            setState(() => _clockIn = null),
                                      ),
                                  ],
                                ),
                                if (roundedInStr.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      left: 2,
                                    ),
                                    child: Text(
                                      '➔ 判定: $roundedInStr',
                                      style: const TextStyle(
                                        color: AppColors.flightOrange,
                                        fontSize: 10,
                                        fontFamily: 'Monospace',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '退勤時刻 (切り捨て)',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                            color: _clockOut != null
                                                ? AppColors.successGreen
                                                : palette.border,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                        ),
                                        onPressed: isClosedYear
                                            ? null
                                            : () {
                                                final now = DateTime.now();
                                                final baseOut =
                                                    _clockOut ??
                                                    DateTime(
                                                      targetDate.year,
                                                      targetDate.month,
                                                      targetDate.day,
                                                      now.hour,
                                                      now.minute,
                                                    );
                                                _showTimePicker(
                                                  context,
                                                  baseOut,
                                                  (dt) {
                                                    setState(
                                                      () =>
                                                          _clockOut = DateTime(
                                                            targetDate.year,
                                                            targetDate.month,
                                                            targetDate.day,
                                                            dt.hour,
                                                            dt.minute,
                                                          ),
                                                    );
                                                  },
                                                  palette,
                                                );
                                              },
                                        child: Text(
                                          _clockOut != null
                                              ? '${_isOvernight ? "翌" : ""}${DateFormat('HH:mm').format(_clockOut!)}'
                                              : '--:-- (勤務中)',
                                          style: TextStyle(
                                            fontFamily: 'Monospace',
                                            fontWeight: FontWeight.bold,
                                            color: _clockOut != null
                                                ? palette.textPrimary
                                                : palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!isClosedYear && _clockOut != null)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: AppColors.errorRed,
                                        ),
                                        tooltip: '退勤クリア',
                                        onPressed: () =>
                                            setState(() => _clockOut = null),
                                      ),
                                  ],
                                ),
                                if (roundedOutStr.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      left: 2,
                                    ),
                                    child: Text(
                                      '➔ 判定: $roundedOutStr',
                                      style: const TextStyle(
                                        color: AppColors.successGreen,
                                        fontSize: 10,
                                        fontFamily: 'Monospace',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '日跨ぎ勤務 (翌日退勤)',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'Monospace',
                              color: palette.textPrimary,
                            ),
                          ),
                          CupertinoSwitch(
                            value: _isOvernight,
                            activeTrackColor: AppColors.flightOrange,
                            onChanged: isClosedYear
                                ? null
                                : (val) => setState(() => _isOvernight = val),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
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
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                              color: palette.textPrimary,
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
                        onChanged: isClosedYear
                            ? null
                            : (val) => setState(() => _breakHours = val),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.flightOrange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.flightOrange.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '計算純労働時間 (端数丸め後)',
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontSize: 12,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              '${currentNet.toStringAsFixed(1)}h',
                              style: const TextStyle(
                                fontFamily: 'Monospace',
                                color: AppColors.flightOrange,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // カード③：案件別工数配分 (売上モジュール連動対応)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.background.withValues(alpha: 0.6),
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
                            isSalesEnabled
                                ? '案件別工数配分 (売上案件連動)'
                                : '案件別工数配分 (プリセット)',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '合計: ${totalAllocated.toStringAsFixed(1)}h / ${currentNet.toStringAsFixed(1)}h',
                            style: TextStyle(
                              color: isAllocationMismatch
                                  ? AppColors.warningOrange
                                  : AppColors.successGreen,
                              fontSize: 11,
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (taskCandidates.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '選択可能な案件がありません。売上明細または非課金プリセットを登録してください。',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ...taskCandidates.map((item) {
                        final hrs = _taskAllocations[item.id] ?? 0.0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: palette.border,
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        item.subLabel,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: item.isBillable
                                              ? AppColors.flightOrange
                                              : palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.remove_circle_outline,
                                    size: 20,
                                    color: palette.textSecondary,
                                  ),
                                  onPressed: (!isClosedYear && hrs > 0)
                                      ? () => setState(
                                          () => _taskAllocations[item.id] =
                                              (hrs - 0.5).clamp(0.0, 24.0),
                                        )
                                      : null,
                                ),
                                Text(
                                  '${hrs.toStringAsFixed(1)}h',
                                  style: TextStyle(
                                    fontFamily: 'Monospace',
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 20,
                                    color: AppColors.flightOrange,
                                  ),
                                  onPressed: isClosedYear
                                      ? null
                                      : () => setState(
                                          () => _taskAllocations[item.id] =
                                              (hrs + 0.5).clamp(0.0, 24.0),
                                        ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: (!isClosedYear && currentNet > 0)
                                      ? () {
                                          setState(() {
                                            _taskAllocations.clear();
                                            _taskAllocations[item.id] =
                                                currentNet;
                                          });
                                        }
                                      : null,
                                  child: const Text(
                                    '⚡ 100%',
                                    style: TextStyle(
                                      color: AppColors.flightOrange,
                                      fontSize: 11,
                                      fontFamily: 'Monospace',
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      if (isAllocationMismatch)
                        Container(
                          padding: const EdgeInsets.all(8),
                          margin: const EdgeInsets.only(top: 6),
                          decoration: BoxDecoration(
                            color: AppColors.warningOrange.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.warningOrange.withValues(
                                alpha: 0.4,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.warning_amber_rounded,
                                color: AppColors.warningOrange,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '配分合計 (${totalAllocated.toStringAsFixed(1)}h) が計算労働時間 (${currentNet.toStringAsFixed(1)}h) と一致していません。',
                                  style: const TextStyle(
                                    color: AppColors.warningOrange,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 保存ボタン
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isClosedYear
                        ? palette.textSecondary
                        : AppColors.flightOrange,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isClosedYear
                      ? () => Navigator.pop(context)
                      : () => _saveRecord(context),
                  icon: Icon(
                    isClosedYear
                        ? Icons.lock_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 20,
                  ),
                  label: Text(
                    isClosedYear ? '閉じる（過年度ロック中）' : '保存して反映する',
                    style: const TextStyle(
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

  void _saveRecord(BuildContext context) {
    final allocationsList = _taskAllocations.entries
        .where((e) => e.value > 0)
        .map((e) => TaskAllocation(taskPresetId: e.key, hours: e.value))
        .toList();

    final map = ref.read(attendanceProvider);
    final existing =
        map[_targetDateKey] ?? AttendanceRecord(dateKey: _targetDateKey);
    final targetDate = DateTime.tryParse(_targetDateKey) ?? DateTime.now();

    final normalizedIn = _clockIn == null
        ? null
        : DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            _clockIn!.hour,
            _clockIn!.minute,
          );
    final normalizedOut = _clockOut == null
        ? null
        : DateTime(
            targetDate.year,
            targetDate.month,
            targetDate.day,
            _clockOut!.hour,
            _clockOut!.minute,
          );

    final updated = existing.copyWith(
      dayType: _dayType,
      expectedHours: _expectedHours,
      clockIn: normalizedIn,
      clearClockIn: normalizedIn == null,
      clockOut: normalizedOut,
      clearClockOut: normalizedOut == null,
      breakHours: _breakHours,
      isOvernight: _isOvernight,
      allocations: allocationsList,
      memo: _memo,
      updatedAt: DateTime.now(),
      version: existing.version + 1,
    );

    ref.read(attendanceProvider.notifier).updateRecord(updated);
    Navigator.pop(context);
  }

  Future<void> _confirmDelete(BuildContext context, String displayCode) async {
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '勤怠レコードの削除',
      itemName: '$displayCode ($_targetDateKey)',
      message: 'この勤怠レコードを論理削除しますか？（設定のゴミ箱管理から復元可能です）',
    );
    if (!ok) return;
    await ref.read(attendanceProvider.notifier).deleteRecord(_targetDateKey);
    if (context.mounted) {
      Navigator.pop(context);
    }
  }

  void _showTimePicker(
    BuildContext context,
    DateTime initialDate,
    ValueChanged<DateTime> onSelected,
    AppThemePalette palette,
  ) {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => Container(
        height: 260,
        color: palette.card,
        child: Column(
          children: [
            Container(
              color: palette.background,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                      style: TextStyle(color: AppColors.flightOrange),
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
