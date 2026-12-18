// ==========================================
// FILE: lib/features/home/widgets/pending_tasks_accordion.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/module_type.dart';
import '../../../core/module/soho_module.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/responsive_helper.dart';
import '../../settings/settings_provider.dart';

/// 📋 要対応タスク情報（HomePage 互換モデル）
class PendingTaskAlert {
  final ModuleType moduleType;
  final SohoModule module;
  final String message;
  final bool isCritical;

  const PendingTaskAlert({
    required this.moduleType,
    required this.module,
    required this.message,
    this.isCritical = false,
  });
}

/// ⚠️ ホーム画面最上部・要対応タスク アコーディオンバナー
class PendingTasksAccordion extends ConsumerStatefulWidget {
  final AppThemePalette palette;
  final List<PendingTaskAlert> alerts;
  final bool initiallyExpanded;
  final ValueChanged<PendingTaskAlert>? onAlertTap;

  const PendingTasksAccordion({
    super.key,
    required this.palette,
    required this.alerts,
    this.initiallyExpanded = false,
    this.onAlertTap,
  });

  @override
  ConsumerState<PendingTasksAccordion> createState() =>
      _PendingTasksAccordionState();
}

class _PendingTasksAccordionState extends ConsumerState<PendingTasksAccordion> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  void _toggleExpand() {
    HapticFeedback.selectionClick();
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.alerts.isEmpty) return const SizedBox.shrink();

    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final palette = widget.palette;
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final isExpandedScreen = ResponsiveHelper.isExpanded(context);
    final isCompact = ResponsiveHelper.isCompact(context);
    final hasAnyCritical = widget.alerts.any((t) => t.isCritical);

    final bannerAccent = hasAnyCritical ? palette.critical : palette.warning;
    final bannerBgAlpha = palette.isLight ? 0.10 : 0.18;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      margin: EdgeInsets.symmetric(horizontal: isCompact ? 14 : 12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bannerAccent, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: bannerAccent.withValues(alpha: 0.16),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ==========================================
            // FILE: lib/features/home/widgets/pending_tasks_accordion.dart (2/3)
            // ==========================================
            // ヘッダー行（タップでアコーディオン開閉）
            InkWell(
              onTap: _toggleExpand,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                color: bannerAccent.withValues(alpha: bannerBgAlpha),
                child: Row(
                  children: [
                    Icon(
                      hasAnyCritical
                          ? Icons.error_outline_rounded
                          : Icons.warning_amber_rounded,
                      color: bannerAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '要対応タスク（${widget.alerts.length}件）',
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: hasAnyCritical
                            ? palette.critical
                            : palette.textPrimary,
                      ),
                    ),
                    if (!_isExpanded) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${widget.alerts.first.moduleType.title}: ${widget.alerts.first.message}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: typo.bodySmall.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: _isExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: bannerAccent,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 展開エリア（個別タスク一覧）
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _isExpanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: isExpandedScreen && widget.alerts.length >= 2
                          ? _buildTwoColumnTaskList(context, typo)
                          : Column(
                              children: widget.alerts
                                  .map((a) => _buildTaskRow(context, typo, a))
                                  .toList(),
                            ),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTwoColumnTaskList(BuildContext context, SohoTypography typo) {
    final rows = <Widget>[];
    for (int i = 0; i < widget.alerts.length; i += 2) {
      final first = widget.alerts[i];
      final second = (i + 1 < widget.alerts.length)
          ? widget.alerts[i + 1]
          : null;
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildTaskRow(context, typo, first)),
            const SizedBox(width: 10),
            Expanded(
              child: second != null
                  ? _buildTaskRow(context, typo, second)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  // ==========================================
  // FILE: lib/features/home/widgets/pending_tasks_accordion.dart (3/3)
  // ==========================================
  Widget _buildTaskRow(
    BuildContext context,
    SohoTypography typo,
    PendingTaskAlert alert,
  ) {
    final palette = widget.palette;
    final accent = alert.isCritical ? palette.critical : palette.warning;
    final bgAlpha = palette.isLight ? 0.12 : 0.20;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 0.9),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          HapticFeedback.selectionClick();
          if (widget.onAlertTap != null) {
            widget.onAlertTap!(alert);
          } else {
            alert.module.openDetailPage(context);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: bgAlpha),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(alert.moduleType.icon, size: 12, color: accent),
                    const SizedBox(width: 4),
                    Text(
                      alert.moduleType.title,
                      style: typo.caption.copyWith(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  alert.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: typo.bodySmall.copyWith(
                    color: alert.isCritical
                        ? palette.critical
                        : palette.textPrimary,
                    fontWeight: alert.isCritical
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  HapticFeedback.lightImpact();
                  alert.module.openDetailPage(context);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '確認',
                        style: typo.caption.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: palette.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
