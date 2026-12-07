import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/business_day_helper.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'tax_payment_detail_page.dart';
import 'tax_payment_edit_sheet.dart';
import 'tax_payment_provider.dart';

/// 🏛️ スタート画面・納税管理デュアルアクションコックピットカード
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
    final palette = AppThemePalette.of(context, appSettings.themeMode);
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

    return CockpitModuleCard(
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.flightOrange.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.request_quote_rounded,
          color: AppColors.flightOrange,
          size: 18,
        ),
      ),
      title: '納税管理 // 次回納付期限',
      mainSummary: mainSummary,
      hasPendingTask: hasAlert,
      pendingTaskMessage: hasAlert
          ? '${next.taxCategory.label} の納付期限まであと$remainingBizDays営業日です。'
          : null,
      onDetailTap: () {
        Navigator.push(
          context,
          CupertinoPageRoute(builder: (_) => const TaxPaymentDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (next != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${next.taxCategory.label}（${next.targetPeriod}）',
                    style: TextStyle(
                      fontSize: 13,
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
                    color: (hasAlert ? AppColors.flightOrange : Colors.grey)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    remainingBizDays == 0 ? '本日納付期限' : 'あと$remainingBizDays営業日',
                    style: TextStyle(
                      fontFamily: 'Monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: hasAlert
                          ? AppColors.flightOrange
                          : palette.textSecondary,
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
                  style: TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  next.isTaxConfirmed
                      ? '確定税額 ¥${nf.format(next.actualTaxAmount.round())}'
                      : '仮試算(参考) ¥${nf.format(next.estimatedTaxAmount.round())}',
                  style: TextStyle(
                    fontFamily: 'Monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: next.isTaxConfirmed
                        ? AppColors.flightOrange
                        : palette.textSecondary,
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              '直近の未納付スケジュールはありません。',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          ],
        ],
      ),
      alwaysActions: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: next == null
                ? null
                : () => showTaxPaymentEditSheet(context, next),
            icon: const Icon(Icons.edit_note, size: 16),
            label: const Text('申告確定・納付登録', style: TextStyle(fontSize: 11)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (_) => const TaxPaymentDetailPage(),
                ),
              );
            },
            icon: const Icon(Icons.calendar_month, size: 16),
            label: const Text(
              '年間スケジュール',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
