import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';

/// 🛩️ SOHO LIFE 共通アコーディオン型コックピットモジュールカード UI
class CockpitModuleCard extends ConsumerStatefulWidget {
  final String title;
  final String? summaryLabel;
  final String mainSummary;
  final Widget icon;

  /// ③ 個人向けアラート（自分自身の未完了・期限・差戻し）
  final bool hasPendingTask;
  final String? pendingTaskMessage;
  final bool isCriticalAlert;

  /// ① 管理者・担当者向けアラート（チーム全体の承認待ち・超過など）
  final String? managerAlertMessage;
  final bool isManagerCriticalAlert;

  /// ② チーム進捗バー ＆ チーム進捗画面への直接遷移
  final String? teamProgressSummary;
  final VoidCallback? onTeamProgressTap;

  /// ④ 詳細内容 ＋ 個人詳細画面への遷移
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
    this.managerAlertMessage,
    this.isManagerCriticalAlert = false,
    this.teamProgressSummary,
    this.onTeamProgressTap,
    required this.accordionContent,
    required this.alwaysActions,
    this.onDetailTap,
  });

  @override
  ConsumerState<CockpitModuleCard> createState() => _CockpitModuleCardState();
}

class _CockpitModuleCardState extends ConsumerState<CockpitModuleCard> {
  late bool _isExpanded;

  bool get _hasManagerAlert =>
      widget.managerAlertMessage != null &&
      widget.managerAlertMessage!.trim().isNotEmpty;

  bool get _hasPersonalAlert =>
      widget.hasPendingTask &&
      widget.pendingTaskMessage != null &&
      widget.pendingTaskMessage!.trim().isNotEmpty;

  /// 複数人運用の管理者・経理時（チーム管理セクション表示対象）かどうか
  bool get _hasTeamSection =>
      _hasManagerAlert || widget.onTeamProgressTap != null;

  bool get _hasAnyAlert => _hasManagerAlert || widget.hasPendingTask;

  @override
  void initState() {
    super.initState();
    _isExpanded = _hasAnyAlert;
  }

  @override
  void didUpdateWidget(covariant CockpitModuleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldHadAlert =
        (oldWidget.managerAlertMessage != null &&
            oldWidget.managerAlertMessage!.trim().isNotEmpty) ||
        oldWidget.hasPendingTask;
    if (_hasAnyAlert && !oldHadAlert) {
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
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );

    final bool anyCritical =
        (_hasManagerAlert && widget.isManagerCriticalAlert) ||
        (widget.hasPendingTask && widget.isCriticalAlert);

    final Color overallAccentColor = anyCritical
        ? palette.critical
        : palette.warning;

    final Color personalAccentColor = widget.isCriticalAlert
        ? palette.critical
        : palette.warning;
    final Color personalBgColor = personalAccentColor.withValues(
      alpha: palette.isLight ? 0.12 : 0.20,
    );
    final Color personalTextColor = widget.isCriticalAlert
        ? palette.critical
        : palette.textPrimary;

    final Color managerAccentColor = widget.isManagerCriticalAlert
        ? palette.critical
        : palette.warning;
    final Color managerBgColor = managerAccentColor.withValues(
      alpha: palette.isLight ? 0.12 : 0.20,
    );
    final Color managerTextColor = widget.isManagerCriticalAlert
        ? palette.critical
        : palette.textPrimary;

    final borderColor = _hasAnyAlert ? overallAccentColor : palette.border;
    final borderWidth = _hasAnyAlert ? 1.5 : 1.0;

    final String? collapsedMessage = _hasManagerAlert
        ? widget.managerAlertMessage
        : (_hasPersonalAlert ? widget.pendingTaskMessage : null);
    final bool collapsedIsCritical = _hasManagerAlert
        ? widget.isManagerCriticalAlert
        : widget.isCriticalAlert;
    final Color collapsedAccent = collapsedIsCritical
        ? palette.critical
        : palette.warning;
    final Color collapsedBg = collapsedAccent.withValues(
      alpha: palette.isLight ? 0.12 : 0.20,
    );
    final Color collapsedText = collapsedIsCritical
        ? palette.critical
        : palette.textPrimary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: _hasAnyAlert
            ? [
                BoxShadow(
                  color: overallAccentColor.withValues(alpha: 0.20),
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
                            color: _hasAnyAlert
                                ? overallAccentColor
                                : palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    // 折りたたみ時のコンパクトアラート表示
                    if (!_isExpanded && collapsedMessage != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: collapsedBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: collapsedAccent.withValues(alpha: 0.55),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              collapsedIsCritical
                                  ? Icons.error_outline_rounded
                                  : Icons.warning_amber_rounded,
                              size: 14,
                              color: collapsedAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                collapsedMessage,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: typo.bodySmall.copyWith(
                                  color: collapsedText,
                                  fontWeight: collapsedIsCritical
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
            // 2. アコーディオン展開エリア (①〜④ 共通4段構成)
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
                      child: _hasTeamSection
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ========================================
                                // グループ A: チーム管理（複数人運用の管理者・経理時）
                                // ========================================
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: palette.primaryContainer.withValues(
                                      alpha: palette.isLight ? 0.38 : 0.25,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: palette.primary.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.admin_panel_settings_rounded,
                                            size: 14,
                                            color: palette.primary,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'チーム管理（管理者・経理）',
                                            style: typo.caption.copyWith(
                                              color: palette.primary,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),

                                      // ① 管理者・担当者向けアラート
                                      if (_hasManagerAlert) ...[
                                        Container(
                                          width: double.infinity,
                                          margin: EdgeInsets.only(
                                            bottom:
                                                widget.onTeamProgressTap != null
                                                ? 8
                                                : 0,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: managerBgColor,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: managerAccentColor
                                                  .withValues(alpha: 0.55),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                widget.isManagerCriticalAlert
                                                    ? Icons
                                                          .error_outline_rounded
                                                    : Icons
                                                          .warning_amber_rounded,
                                                color: managerAccentColor,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  widget.managerAlertMessage!,
                                                  style: typo.bodySmall
                                                      .copyWith(
                                                        color: managerTextColor,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      // ② チーム進捗バー ＆ チーム進捗画面へボタン
                                      if (widget.onTeamProgressTap != null) ...[
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.groups_outlined,
                                              size: 16,
                                              color: palette.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                widget.teamProgressSummary ??
                                                    'チーム管理・承認',
                                                style: typo.caption.copyWith(
                                                  color: palette.textPrimary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: InkWell(
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              widget.onTeamProgressTap!();
                                            },
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: palette.primary,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'チーム進捗画面へ',
                                                    style: typo.caption
                                                        .copyWith(
                                                          color:
                                                              palette.onPrimary,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                  const SizedBox(width: 2),
                                                  Icon(
                                                    Icons.chevron_right_rounded,
                                                    size: 14,
                                                    color: palette.onPrimary,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                // ========================================
                                // グループ B: 個人エリア（自分のアラート・明細・詳細画面）
                                // ========================================
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: palette.background.withValues(
                                      alpha: palette.isLight ? 0.55 : 0.35,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.person_outline_rounded,
                                            size: 14,
                                            color: palette.textSecondary,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'あなたの詳細・明細',
                                            style: typo.caption.copyWith(
                                              color: palette.textSecondary,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),

                                      // ③ 個人向けアラート
                                      if (_hasPersonalAlert) ...[
                                        Container(
                                          width: double.infinity,
                                          margin: const EdgeInsets.only(
                                            bottom: 10,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: personalBgColor,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: personalAccentColor
                                                  .withValues(alpha: 0.55),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                widget.isCriticalAlert
                                                    ? Icons
                                                          .error_outline_rounded
                                                    : Icons
                                                          .warning_amber_rounded,
                                                color: personalAccentColor,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  widget.pendingTaskMessage!,
                                                  style: typo.bodySmall
                                                      .copyWith(
                                                        color:
                                                            personalTextColor,
                                                        fontWeight:
                                                            widget
                                                                .isCriticalAlert
                                                            ? FontWeight.w700
                                                            : FontWeight.w600,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],

                                      // ④ 詳細内容（自分用のプレビューコンテンツ）
                                      widget.accordionContent,

                                      // ④末尾 右下 詳細画面リンク
                                      if (widget.onDetailTap != null) ...[
                                        const SizedBox(height: 10),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: InkWell(
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              widget.onDetailTap!();
                                            },
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: palette.primaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    '詳細画面へ',
                                                    style: typo.bodySmall
                                                        .copyWith(
                                                          color:
                                                              palette.primary,
                                                          fontWeight:
                                                              FontWeight.w700,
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
                                ),
                              ],
                            )
                          : Column(
                              // ========================================
                              // 1人運用・一般メンバー時（従来どおり枠なしフラット表示）
                              // ========================================
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ③ 個人向けアラート
                                if (_hasPersonalAlert) ...[
                                  Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: personalBgColor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: personalAccentColor.withValues(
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
                                          color: personalAccentColor,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            widget.pendingTaskMessage!,
                                            style: typo.bodySmall.copyWith(
                                              color: personalTextColor,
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
                                // ④ 詳細内容（自分用のプレビューコンテンツ）
                                widget.accordionContent,
                                // ④末尾 右下 詳細画面リンク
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
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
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
