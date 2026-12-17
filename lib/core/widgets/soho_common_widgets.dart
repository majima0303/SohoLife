// ==========================================
// FILE: lib/core/widgets/soho_common_widgets.dart (1/2)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🔒 確定済み年度ロック警告バナー（全業務詳細画面共通）
class SohoLockBanner extends ConsumerWidget {
  final AppThemePalette palette;
  final String message;

  const SohoLockBanner({
    super.key,
    required this.palette,
    required this.message,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final bgAlpha = palette.isLight ? 0.14 : 0.22;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: palette.warning.withValues(alpha: 0.65),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 16, color: palette.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: typo.bodySmall.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 📅 単月選択バー（給与・勤怠・経費などの月次切替共通）
class SohoSingleMonthBar extends ConsumerWidget {
  final AppThemePalette palette;
  final int year;
  final int month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final String? suffixLabel;

  const SohoSingleMonthBar({
    super.key,
    required this.palette,
    required this.year,
    required this.month,
    required this.onPrev,
    required this.onNext,
    this.suffixLabel,
  });
  // ==========================================
  // FILE: lib/core/widgets/soho_common_widgets.dart (2/2)
  // ==========================================
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left_rounded, color: palette.textPrimary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onPrev,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$year年 ${month.toString().padLeft(2, '0')}月',
                style: typo.titleMedium.copyWith(fontFamily: 'Monospace'),
              ),
              if (suffixLabel != null && suffixLabel!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: palette.primary.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    suffixLabel!,
                    style: typo.badge.copyWith(color: palette.primary),
                  ),
                ),
              ],
            ],
          ),
          IconButton(
            icon: Icon(Icons.chevron_right_rounded, color: palette.textPrimary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}
