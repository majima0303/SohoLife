import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../settings/settings_provider.dart';
import 'year_end_tax_detail_page.dart';
import 'year_end_tax_model.dart';
import 'year_end_tax_provider.dart';

/// 📑 年末調整モジュール詳細設定UIセクション (`YearEndTaxSettingsSection`)
class YearEndTaxSettingsSection extends ConsumerWidget {
  const YearEndTaxSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appSettings = ref.watch(settingsProvider);
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final palette = AppThemePalette.of(context, appSettings.themeMode);
    final yetState = ref.watch(yearEndTaxProvider);
    final activeRecord = yetState.activeRecord;
    final status = activeRecord?.workflowStatus ?? YearEndTaxStatus.draft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        SohoSectionHeader(
          palette: palette,
          title: '📑 年末調整・源泉徴収還付設定',
          trailing: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (_) => const YearEndTaxDetailPage(),
                ),
              );
            },
            child: const Text(
              '[ 源泉徴収簿を開く ]',
              style: TextStyle(
                color: AppColors.flightOrange,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        SohoGroupedCard(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${yetState.selectedYear}年分 年末調整ステータス',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  status == YearEndTaxStatus.completed
                      ? SohoStatusBadge.success(status.label)
                      : status == YearEndTaxStatus.draft
                      ? SohoStatusBadge.neutral(status.label, palette)
                      : SohoStatusBadge.warning(status.label),
                ],
              ),
              Divider(color: palette.border, height: 18),
              Text(
                '還流先・締切自動化ルール',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '12月給与支払日の5営業日前までの承認は12月給与へ、締切後および再年調確定時は翌年1月給与の源泉徴収還付へ自動反映されます。',
                style: TextStyle(color: palette.textSecondary, fontSize: 11.5),
              ),
              Divider(color: palette.border, height: 18),
              Text(
                '給与設定の税法上扶養親族数（自動連携）: 現在 ${appSettings.dependentsCount} 名',
                style: TextStyle(color: palette.textSecondary, fontSize: 11.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
