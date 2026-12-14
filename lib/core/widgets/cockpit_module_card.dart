import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../utils/responsive_helper.dart';

/// 🛩️ SOHO LIFE 共通アコーディオン型コックピットモジュールカード UI
///
/// 01_common_foundation.md / 02_home_and_settings.md 準拠・視認性＆操作感ブラッシュアップ版。
/// - ヘッダー: モジュールアイコンカプセル ＋ タイトル（＋折りたたみ時要対応バッジ） ＋ 強調メイン数値（20pt Monospace）
/// - 未完了タスク自動強調 (hasPendingTask == true): 枠線フライトオレンジ (0xFFF18F01, 1.5pt) ＋ 初期自動展開
/// - 滑らかな開閉アニメーション (AnimatedSize + AnimatedRotation) ＋ HapticFeedback
/// - 常時アクションバー (カード下部固定)
class CockpitModuleCard extends ConsumerStatefulWidget {
  final String title;
  final String? summaryLabel; // 金額の真上に表示する小さなルビ（例：「今期累計損益」「今月の経費」）
  final String mainSummary;
  final Widget icon;
  final bool hasPendingTask;
  final String? pendingTaskMessage;
  final bool isCriticalAlert; // ← 追加（true: 超過・危険レベル2 / false: 要対応レベル1）
  final Widget accordionContent;
  final List<Widget> alwaysActions;
  final VoidCallback? onDetailTap;

  const CockpitModuleCard({
    super.key,
    required this.title,
    this.summaryLabel,
    required this.mainSummary,
    required this.icon,
    this.hasPendingTask = false,
    this.pendingTaskMessage,
    this.isCriticalAlert = false,
    required this.accordionContent,
    required this.alwaysActions,
    this.onDetailTap,
  });

  @override
  ConsumerState<CockpitModuleCard> createState() => _CockpitModuleCardState();
}

class _CockpitModuleCardState extends ConsumerState<CockpitModuleCard> {
  bool _isExpanded = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      // カルーセル対象（isCompact）または未完了タスクあり時は初期展開
      _isExpanded =
          widget.hasPendingTask || ResponsiveHelper.isCompact(context);
    }
  }

  @override
  void initState() {
    super.initState();
    // hasPendingTask == true の場合は初期状態から自動強制展開
    _isExpanded = widget.hasPendingTask;
  }

  @override
  void didUpdateWidget(covariant CockpitModuleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasPendingTask && !oldWidget.hasPendingTask) {
      setState(() {
        _isExpanded = true;
      });
    }
  }

  void _toggleExpand() {
    HapticFeedback.selectionClick();
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, themeMode);

    // 2段階アラート配色（レベル2: 超過・危険＝赤 / レベル1: 要対応＝オレンジ＋通常文字）
    final Color alertAccentColor = widget.isCriticalAlert
        ? AppColors.errorRed
        : AppColors.flightOrange;
    final Color alertBgColor = widget.isCriticalAlert
        ? AppColors.errorRed.withValues(alpha: 0.10)
        : AppColors.flightOrange.withValues(alpha: 0.12);
    final Color alertTextColor = widget.isCriticalAlert
        ? AppColors.errorRed
        : palette.textPrimary;

    final borderColor = widget.hasPendingTask
        ? alertAccentColor
        : palette.border;
    final borderWidth = widget.hasPendingTask ? 1.5 : 1.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: widget.hasPendingTask
            ? [
                BoxShadow(
                  color: alertAccentColor.withValues(alpha: 0.20),
                  blurRadius: 12,
                  spreadRadius: 0.5,
                  offset: const Offset(0, 2),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ==========================================
            // 1. ヘッダーエリア (タップで滑らかに開閉)
            // ==========================================
            InkWell(
              onTap: _toggleExpand,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        widget.icon,
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.summaryLabel != null &&
                                widget.summaryLabel!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 1),
                                child: Text(
                                  widget.summaryLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 165),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  widget.mainSummary,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Monospace',
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    letterSpacing: -0.5,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        AnimatedRotation(
                          turns: _isExpanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: widget.hasPendingTask
                                ? alertAccentColor
                                : palette.textSecondary,
                          ),
                        ),
                      ],
                    ),

                    // 2行目（全幅1列）：折りたたみ時のアラート
                    if (!_isExpanded &&
                        widget.hasPendingTask &&
                        widget.pendingTaskMessage != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: alertBgColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: alertAccentColor.withValues(alpha: 0.45),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              widget.isCriticalAlert
                                  ? Icons.error_outline_rounded
                                  : Icons.warning_amber_rounded,
                              size: 14,
                              color: alertAccentColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                widget.pendingTaskMessage!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: alertTextColor,
                                  fontSize: 11.5,
                                  fontWeight: widget.isCriticalAlert
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ==========================================
            // 2. アコーディオン展開エリア (AnimatedSize)
            // ==========================================
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _isExpanded
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: palette.border.withValues(alpha: 0.7),
                            width: 0.8,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 未完了タスク警告バナー (展開時詳細表示)
                          if (widget.hasPendingTask &&
                              widget.pendingTaskMessage != null) ...[
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: alertBgColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: alertAccentColor.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    widget.isCriticalAlert
                                        ? Icons.error_outline_rounded
                                        : Icons.warning_amber_rounded,
                                    color: alertAccentColor,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.pendingTaskMessage!,
                                      style: TextStyle(
                                        color: alertTextColor,
                                        fontSize: 12,
                                        fontWeight: widget.isCriticalAlert
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          // モジュール固有プレビューコンテンツ
                          widget.accordionContent,
                          // 右下 詳細画面リンク
                          if (widget.onDetailTap != null) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  widget.onDetailTap!();
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.flightOrange.withValues(
                                      alpha: 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '詳細画面へ',
                                        style: TextStyle(
                                          color: AppColors.flightOrange,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      SizedBox(width: 2),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: AppColors.flightOrange,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
            // ==========================================
            // 3. 常時アクションバー (カード下部固定)
            // ==========================================
            if (widget.alwaysActions.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.background.withValues(alpha: 0.55),
                  border: Border(
                    top: BorderSide(
                      color: palette.border.withValues(alpha: 0.8),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: widget.alwaysActions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
