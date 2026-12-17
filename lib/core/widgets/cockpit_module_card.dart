// ==========================================
// FILE: lib/core/widgets/cockpit_module_card.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🛩️ SOHO LIFE 共通アコーディオン型コックピットモジュールカード UI
class CockpitModuleCard extends ConsumerStatefulWidget {
  final String title;
  final String? summaryLabel;
  final String mainSummary;
  final Widget icon;
  final bool hasPendingTask;
  final String? pendingTaskMessage;
  final bool isCriticalAlert;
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
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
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
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    // 2段階アラート配色（レベル2: 超過・危険＝critical / レベル1: 要対応＝warning）
    final Color alertAccentColor = widget.isCriticalAlert
        ? palette.critical
        : palette.warning;
    final Color alertBgColor = alertAccentColor.withValues(
      alpha: palette.isLight ? 0.12 : 0.20,
    );
    final Color alertTextColor = widget.isCriticalAlert
        ? palette.critical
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
            // FILE: lib/core/widgets/cockpit_module_card.dart (2/3)
            // ==========================================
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
                            style: typo.titleMedium.copyWith(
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
                                  style: typo.caption.copyWith(
                                    color: palette.textSecondary,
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
                                  style: typo.heroAmount.copyWith(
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
                            color: alertAccentColor.withValues(alpha: 0.55),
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
                                style: typo.bodySmall.copyWith(
                                  color: alertTextColor,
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
            // FILE: lib/core/widgets/cockpit_module_card.dart (3/3)
            // ==========================================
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
                                    alpha: 0.55,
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
                                      style: typo.bodySmall.copyWith(
                                        color: alertTextColor,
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
                                    color: palette.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '詳細画面へ',
                                        style: typo.bodySmall.copyWith(
                                          color: palette.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: palette.primary,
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
