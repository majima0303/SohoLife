// ==========================================
// FILE: lib/features/sales/sales_card.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/cockpit_module_card.dart';
import '../settings/settings_provider.dart';
import 'sales_detail_page.dart';
import 'sales_edit_sheet.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// 💰 販売・売上管理 コックピットホームカード UI (SalesHomeCard)
class SalesHomeCard extends ConsumerWidget {
  const SalesHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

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
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.monetization_on_rounded,
          color: palette.primary,
          size: 18,
        ),
      ),
      hasPendingTask: hasWarning,
      isCriticalAlert: hasOverdueReceivable,
      pendingTaskMessage: hasWarning ? '入金期限超過の売掛金、または未請求の受注案件が存在します。' : null,
      onDetailTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SalesDetailPage()),
        );
      },
      // ==========================================
      // FILE: lib/features/sales/sales_card.dart (2/3)
      // ==========================================
      accordionContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildBadge(palette, typo, '請求済: $billedCount件', palette.warning),
              _buildBadge(palette, typo, '未請求: $orderedCount件', palette.info),
              _buildBadge(
                palette,
                typo,
                '入金完了: $receivedCount件',
                palette.success,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (currentMonthRecords.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '今月の販売明細はありません',
                style: typo.bodySmall.copyWith(color: palette.textSecondary),
              ),
            )
          else
            Column(
              children: currentMonthRecords.take(3).map((record) {
                Color statusColor = palette.textSecondary;
                if (record.salesStatus == SalesStatus.billed) {
                  statusColor = palette.warning;
                } else if (record.salesStatus == SalesStatus.ordered) {
                  statusColor = palette.info;
                } else if (record.salesStatus == SalesStatus.received) {
                  statusColor = palette.success;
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
                                style: typo.bodySmall.copyWith(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${record.clientSnapshot.clientName} (${record.displayStatusLabel})',
                                style: typo.caption.copyWith(
                                  color: statusColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          claimFormatted,
                          style: typo.bodyMedium.copyWith(
                            color: palette.primary,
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
      // ==========================================
      // FILE: lib/features/sales/sales_card.dart (3/3)
      // ==========================================
      alwaysActions: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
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
            label: Text(
              '見積・売上登録',
              style: typo.bodyMedium.copyWith(
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
                color: palette.onPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(
    AppThemePalette palette,
    SohoTypography typo,
    String label,
    Color color,
  ) {
    final bgAlpha = palette.isLight ? 0.14 : 0.22;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Text(
        label,
        style: typo.caption.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
