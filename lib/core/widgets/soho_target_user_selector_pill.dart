import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';

/// 👥 各業務画面上部用：対象者切替ピル（2名以上 ＆ admin/accountant操作時のみ表示）
/// ※ 内部 userId は一切表示せず、displayName のみ描画する
class SohoTargetUserSelectorPill extends ConsumerWidget {
  final AppThemePalette palette;
  final bool includeAllOption;
  final String? selectedUserId;
  final ValueChanged<String?> onSelected;

  const SohoTargetUserSelectorPill({
    super.key,
    required this.palette,
    this.includeAllOption = true,
    required this.selectedUserId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // 1人運用時、または一般メンバー(member)操作時は完全非表示
    if (!settings.canSwitchTargetUser) {
      return const SizedBox.shrink();
    }

    final activeMembers = settings.activeMembers;
    if (activeMembers.length < 2) {
      return const SizedBox.shrink();
    }

    // includeAllOption が false（給与・年調など）で現在 null の場合は先頭メンバーを選択扱い
    final effectiveSelected = (!includeAllOption && selectedUserId == null)
        ? settings.userId
        : selectedUserId;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(
            Icons.people_alt_outlined,
            size: 15,
            color: palette.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            '対象:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (includeAllOption)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _buildChip(
                        label: '全員',
                        isSelected: effectiveSelected == null,
                        onTap: () => onSelected(null),
                      ),
                    ),
                  ...activeMembers.map((member) {
                    final isSelected = effectiveSelected == member.userId;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _buildChip(
                        label: member.displayName,
                        isSelected: isSelected,
                        onTap: () => onSelected(member.userId),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.flightOrange
              : AppColors.flightOrange.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.flightOrange
                : AppColors.flightOrange.withValues(alpha: 0.4),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : AppColors.flightOrange,
          ),
        ),
      ),
    );
  }
}
