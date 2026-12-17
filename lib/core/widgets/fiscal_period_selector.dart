// ==========================================
// FILE: lib/core/widgets/fiscal_period_selector.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 📅 事業年度・選択月範囲の計算ヘルパー（売上・会計共通）
class FiscalYearHelper {
  /// 運営形態と現在日付から初期の対象会計年度を算出
  static int getCurrentFiscalYear({
    required DateTime now,
    required int fiscalEndMonth,
  }) {
    if (fiscalEndMonth == 12) return now.year;
    // 例: 3月決算の場合、1〜3月は前年度扱い
    return now.month <= fiscalEndMonth ? now.year - 1 : now.year;
  }

  /// 対象年度の12ヶ月分の DateTime(year, month, 1) リストを生成
  static List<DateTime> getMonthsInFiscalYear({
    required int fiscalYear,
    required int fiscalEndMonth,
  }) {
    if (fiscalEndMonth == 12) {
      return List.generate(12, (i) => DateTime(fiscalYear, i + 1, 1));
    }
    final startMonth = fiscalEndMonth + 1;
    return List.generate(12, (i) => DateTime(fiscalYear, startMonth + i, 1));
  }

  /// 年度表示ラベルを生成（例: "2026年度（2026/04～2027/03）"）
  static String formatFiscalYearLabel({
    required int fiscalYear,
    required int fiscalEndMonth,
  }) {
    final months = getMonthsInFiscalYear(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final first = months.first;
    final last = months.last;
    final s = '${first.year}/${first.month.toString().padLeft(2, '0')}';
    final e = '${last.year}/${last.month.toString().padLeft(2, '0')}';
    return '$fiscalYear年度（$s～$e）';
  }

  /// 選択されたインデックス範囲 (startIndex 〜 endIndex) の開始日時・終了日時を取得
  static ({DateTime start, DateTime end}) getRangeBounds({
    required int fiscalYear,
    required int fiscalEndMonth,
    required int startIndex,
    required int endIndex,
  }) {
    final months = getMonthsInFiscalYear(
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
    );
    final sIdx = startIndex.clamp(0, 11);
    final eIdx = endIndex.clamp(0, 11);
    final firstMonth = months[sIdx];
    final lastMonth = months[eIdx];

    return (
      start: DateTime(firstMonth.year, firstMonth.month, 1),
      end: DateTime(lastMonth.year, lastMonth.month + 1, 0, 23, 59, 59),
    );
  }
}

/// 📅 共通・対象年度セレクター ＆ 12ヶ月複数範囲選択バー（売上・会計共通）
class FiscalPeriodSelector extends ConsumerStatefulWidget {
  final AppThemePalette palette;
  final int fiscalYear;
  final int fiscalEndMonth; // 個人事業主=12固定, 法人=1〜12
  final int startMonthIndex; // 0〜11 (初期値 0)
  final int endMonthIndex; // 0〜11 (初期値 11)
  final bool showMonthRangeBar; // false の場合は年度セレクターのみ表示
  final ValueChanged<int> onFiscalYearChanged;
  final void Function(int startIndex, int endIndex) onRangeChanged;

  const FiscalPeriodSelector({
    super.key,
    required this.palette,
    required this.fiscalYear,
    required this.fiscalEndMonth,
    required this.startMonthIndex,
    required this.endMonthIndex,
    this.showMonthRangeBar = true,
    required this.onFiscalYearChanged,
    required this.onRangeChanged,
  });

  @override
  ConsumerState<FiscalPeriodSelector> createState() =>
      _FiscalPeriodSelectorState();
}

// ==========================================
// FILE: lib/core/widgets/fiscal_period_selector.dart (2/3)
// ==========================================
class _FiscalPeriodSelectorState extends ConsumerState<FiscalPeriodSelector> {
  int? _anchorIndex; // 1タップ目の基準月インデックス

  void _handleMonthTap(int tappedIndex) {
    final isFullYear =
        widget.startMonthIndex == 0 && widget.endMonthIndex == 11;

    // 1. 全月選択中、または既に範囲選択済みの場合は、タップした月を「単月選択」にする
    if (isFullYear || widget.startMonthIndex != widget.endMonthIndex) {
      _anchorIndex = tappedIndex;
      widget.onRangeChanged(tappedIndex, tappedIndex);
      return;
    }

    // 2. 単月選択中の同じ月をもう一度タップした場合は「全月（年度全体）」へリセット
    if (widget.startMonthIndex == tappedIndex &&
        widget.endMonthIndex == tappedIndex) {
      _anchorIndex = null;
      widget.onRangeChanged(0, 11);
      return;
    }

    // 3. 1タップ目と異なる月をタップした場合は、その間を「連続範囲選択」する
    final base = _anchorIndex ?? widget.startMonthIndex;
    final newStart = base < tappedIndex ? base : tappedIndex;
    final newEnd = base > tappedIndex ? base : tappedIndex;
    _anchorIndex = null;
    widget.onRangeChanged(newStart, newEnd);
  }

  @override
  Widget build(BuildContext context) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: widget.palette, scale: fontScale);

    final months = FiscalYearHelper.getMonthsInFiscalYear(
      fiscalYear: widget.fiscalYear,
      fiscalEndMonth: widget.fiscalEndMonth,
    );
    final isFullYear =
        widget.startMonthIndex == 0 && widget.endMonthIndex == 11;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: widget.palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 対象年度セレクター（左右矢印切替）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(
                  Icons.chevron_left_rounded,
                  color: widget.palette.textPrimary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  _anchorIndex = null;
                  widget.onFiscalYearChanged(widget.fiscalYear - 1);
                },
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    FiscalYearHelper.formatFiscalYearLabel(
                      fiscalYear: widget.fiscalYear,
                      fiscalEndMonth: widget.fiscalEndMonth,
                    ),
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: widget.palette.textPrimary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  _anchorIndex = null;
                  widget.onFiscalYearChanged(widget.fiscalYear + 1);
                },
              ),
            ],
          ),

          if (widget.showMonthRangeBar) ...[
            const Divider(height: 14),

            // 2. 期間指定ヘッダー ＆ 全月リセットボタン
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '■ 期間指定（単月・複数範囲選択）',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typo.caption.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () {
                    _anchorIndex = null;
                    widget.onRangeChanged(0, 11);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isFullYear
                          ? widget.palette.primary
                          : widget.palette.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isFullYear
                            ? widget.palette.primary
                            : widget.palette.border,
                      ),
                    ),
                    child: Text(
                      '全月 (年度)',
                      style: typo.caption.copyWith(
                        color: isFullYear
                            ? widget.palette.onPrimary
                            : widget.palette.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // ==========================================
            // FILE: lib/core/widgets/fiscal_period_selector.dart (3/3)
            // ==========================================
            // 3. 12ヶ月タイル（横並び均等割付）
            Row(
              children: List.generate(12, (index) {
                final m = months[index].month;
                final isSelected =
                    index >= widget.startMonthIndex &&
                    index <= widget.endMonthIndex;

                return Expanded(
                  child: GestureDetector(
                    onTap: () => _handleMonthTap(index),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? widget.palette.primary
                            : widget.palette.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? widget.palette.primary
                              : widget.palette.border,
                          width: 0.8,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$m',
                            style: typo.caption.copyWith(
                              color: isSelected
                                  ? widget.palette.onPrimary
                                  : widget.palette.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '月',
                            style: typo.caption.copyWith(
                              color: isSelected
                                  ? widget.palette.onPrimary.withValues(
                                      alpha: 0.9,
                                    )
                                  : widget.palette.textSecondary,
                              fontSize: 10.5 * fontScale.factor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}
