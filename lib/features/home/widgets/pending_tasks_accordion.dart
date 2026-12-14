import 'package:flutter/material.dart';

import '../../../../core/constants/module_type.dart';
import '../../../../core/module/soho_module.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive_helper.dart';

/// 🚨 画面最上部バナー表示用の未完了タスク項目モデル
class PendingTaskAlert {
  final ModuleType moduleType;
  final SohoModule module;
  final String message;

  const PendingTaskAlert({
    required this.moduleType,
    required this.module,
    required this.message,
  });
}

/// ⚠️ ホーム画面最上部：要対応タスクアコーディオンバナー
class PendingTasksAccordion extends StatefulWidget {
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
  State<PendingTasksAccordion> createState() => _PendingTasksAccordionState();
}

class _PendingTasksAccordionState extends State<PendingTasksAccordion> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final alerts = widget.alerts;
    if (alerts.isEmpty) return const SizedBox.shrink();

    final palette = widget.palette;
    final useTwoColumnGrid =
        ResponsiveHelper.isExpanded(context) && alerts.length > 1;
    final firstAlert = alerts.first;

    Widget buildAlertItem(PendingTaskAlert alert) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (widget.onAlertTap != null) {
            widget.onAlertTap!(alert);
          } else {
            alert.module.openDetailPage(context);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: useTwoColumnGrid
              ? BoxDecoration(
                  color: palette.card.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.warningOrange.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                )
              : null,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.flightOrange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  alert.moduleType.title,
                  style: const TextStyle(
                    color: AppColors.flightOrange,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  alert.message,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.warningOrange,
                size: 18,
              ),
            ],
          ),
        ),
      );
    }

    final expandedRows = <Widget>[];
    if (useTwoColumnGrid) {
      for (var idx = 0; idx < alerts.length; idx += 2) {
        if (idx > 0) {
          expandedRows.add(const SizedBox(height: 8));
        }
        expandedRows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: buildAlertItem(alerts[idx])),
                const SizedBox(width: 10),
                Expanded(
                  child: idx + 1 < alerts.length
                      ? buildAlertItem(alerts[idx + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      for (var idx = 0; idx < alerts.length; idx++) {
        if (idx > 0) {
          expandedRows.add(
            Divider(
              height: 10,
              color: AppColors.warningOrange.withValues(alpha: 0.25),
            ),
          );
        }
        expandedRows.add(buildAlertItem(alerts[idx]));
      }
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          AppColors.warningOrange.withValues(alpha: 0.14),
          palette.card,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.warningOrange.withValues(alpha: 0.75),
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // タップで開閉するヘッダー行
            InkWell(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.warningOrange,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '要対応タスク（${alerts.length}件）',
                      style: const TextStyle(
                        color: AppColors.warningOrange,
                        fontFamily: 'Monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isExpanded
                            ? ''
                            : '${firstAlert.moduleType.title}: ${firstAlert.message}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      _isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: AppColors.warningOrange,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),

            // 展開時の個別タスク一覧
            if (_isExpanded) ...[
              Divider(
                height: 1,
                color: AppColors.warningOrange.withValues(alpha: 0.3),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: expandedRows,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
