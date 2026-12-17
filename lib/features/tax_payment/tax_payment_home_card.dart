// ==========================================
// FILE: lib/features/tax_payment/tax_payment_card.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_detail_page.dart';
import 'tax_payment_provider.dart';

/// 🏛️ スタート画面・納税管理コックピットカード
class TaxPaymentHomeCard extends ConsumerWidget {
  const TaxPaymentHomeCard({super.key});

  int _calcRemainingBusinessDays(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    if (!due.isAfter(today)) return 0;

    int count = 0;
    var cursor = today.add(const Duration(days: 1));
    while (!cursor.isAfter(due)) {
      if (BusinessDayHelper.isBusinessDay(cursor)) {
        count++;
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return count;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appSettings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      appSettings.themeMode,
      colorTheme: appSettings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: appSettings.fontScale);

    final pendingTask = ref.watch(taxPaymentPendingTaskProvider);
    final next = pendingTask.nextRecord;
    final hasAlert = pendingTask.hasTask && next != null;
    final nf = NumberFormat('#,###');
    final remainingBizDays = next != null
        ? _calcRemainingBusinessDays(next.dueDate)
        : 0;

    final mainSummary = next == null
        ? '納付予定なし'
        : '¥${nf.format((next.isTaxConfirmed ? next.actualTaxAmount : next.estimatedTaxAmount).round())}';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final hasOverdueTax =
        next != null &&
        today.isAfter(
          DateTime(next.dueDate.year, next.dueDate.month, next.dueDate.day),
        );

    final alertAccent = hasOverdueTax ? palette.critical : palette.warning;
    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return CockpitModuleCard(
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.request_quote_rounded,
          color: palette.primary,
          size: 18,
        ),
      ),
      title: '納税管理',
      summaryLabel: '次回納付予定',
      mainSummary: mainSummary,
      hasPendingTask: hasAlert,
      isCriticalAlert: hasOverdueTax,
      pendingTaskMessage: hasAlert
          ? '${next.taxCategory.label} の納付期限まであと$remainingBizDays営業日です。'
          : null,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (_) => const TaxPaymentDetailPage()),
        );
      },

      // ==========================================
      // FILE: lib/features/tax_payment/tax_payment_card.dart (2/2)
      // ==========================================
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (next != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${next.taxCategory.label}（${next.targetPeriod}）',
                    style: typo.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (hasAlert ? alertAccent : palette.textSecondary)
                        .withValues(alpha: bgAlpha),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    remainingBizDays == 0 ? '本日納付期限' : 'あと$remainingBizDays営業日',
                    style: typo.caption.copyWith(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      color: hasAlert ? alertAccent : palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '法定期限: ${DateFormat('yyyy/MM/dd').format(next.dueDate)}',
                  style: typo.bodySmall.copyWith(
                    fontFamily: 'Monospace',
                    color: palette.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  next.isTaxConfirmed
                      ? '確定税額 ¥${nf.format(next.actualTaxAmount.round())}'
                      : '仮試算(参考) ¥${nf.format(next.estimatedTaxAmount.round())}',
                  style: typo.bodySmall.copyWith(
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    color: next.isTaxConfirmed
                        ? palette.primary
                        : palette.textSecondary,
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              '直近の未納付スケジュールはありません。',
              style: typo.bodySmall.copyWith(color: palette.textSecondary),
            ),
          ],
        ],
      ),
      alwaysActions: const [],
    );
  }
}
