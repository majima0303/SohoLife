import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'sales_detail_page.dart';
import 'sales_model.dart';
import 'sales_provider.dart';
import 'sales_edit_sheet.dart';

/// 💰 販売・売上管理 コックピットホームカード UI (SalesHomeCard)
class SalesHomeCard extends ConsumerWidget {
  const SalesHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appThemeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final palette = AppThemePalette.of(context, appThemeMode);

    final currentMonthRecords = ref.watch(currentMonthSalesProvider);
    final totalConfirmedSales = ref.watch(
      currentMonthConfirmedSalesTotalProvider,
    );
    final hasWarning = ref.watch(salesPendingTaskWarningProvider);

    int billedCount = 0;
    int orderedCount = 0;
    int receivedCount = 0;
    for (final r in currentMonthRecords) {
      if (r.salesStatus == SalesStatus.billed) billedCount++;
      if (r.salesStatus == SalesStatus.ordered) orderedCount++;
      if (r.salesStatus == SalesStatus.received) receivedCount++;
    }

    final formattedTotal = CurrencyFormatter.format(totalConfirmedSales);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final hasOverdueReceivable = ref.watch(salesRecordListProvider).any((s) {
      if (s.isDeleted || s.salesStatus != SalesStatus.billed) return false;
      final due = s.expectedPayDate;
      if (due == null) return false;
      final dueDay = DateTime(due.year, due.month, due.day);
      return today.isAfter(dueDay);
    });

    return CockpitModuleCard(
      title: '販売管理',
      summaryLabel: '今月の売上',
      mainSummary: formattedTotal,
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.flightOrange.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.monetization_on_rounded,
          color: AppColors.flightOrange,
          size: 18,
        ),
      ),
      hasPendingTask: hasWarning,
      isCriticalAlert: hasOverdueReceivable, // 入金期日超過は赤、期日接近はオレンジ
      pendingTaskMessage: hasWarning ? '入金期限超過の売掛金、または未請求の受注案件が存在します。' : null,
      onDetailTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SalesDetailPage()),
        );
      },
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildBadge(
                palette,
                '請求済: $billedCount件',
                AppColors.flightOrange,
              ),
              const SizedBox(width: 6),
              _buildBadge(
                palette,
                '未請求: $orderedCount件',
                palette.textSecondary,
              ),
              const SizedBox(width: 6),
              _buildBadge(
                palette,
                '入金完了: $receivedCount件',
                AppColors.successGreen,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (currentMonthRecords.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '今月の販売明細はありません',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
            )
          else
            Column(
              children: currentMonthRecords.take(3).map((record) {
                Color statusColor = palette.textSecondary;
                if (record.salesStatus == SalesStatus.billed) {
                  statusColor = AppColors.flightOrange;
                }
                if (record.salesStatus == SalesStatus.received) {
                  statusColor = AppColors.successGreen;
                }

                final claimFormatted = CurrencyFormatter.format(
                  record.totalClaimAmount,
                );

                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => SalesQuickSheet(editRecord: record),
                    );
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.background.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                record.title,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${record.clientSnapshot.clientName} (${record.displayStatusLabel})',
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          claimFormatted,
                          style: const TextStyle(
                            color: AppColors.flightOrange,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
      alwaysActions: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
              elevation: 2,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const SalesQuickSheet(),
              );
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text(
              '見積・売上登録',
              style: TextStyle(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(AppThemePalette palette, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
