// ==========================================
// FILE: lib/core/widgets/soho_view_mode_toggle.dart
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 🔄 全業務画面共通・表示モード（個人／チーム集計）切替トグル
/// ・admin / accountant かつ有効メンバー2名以上の場合のみ表示
/// ・1人法人・個人事業主・member ロール操作時は完全非表示
class SohoViewModeToggle extends ConsumerWidget {
  final AppThemePalette palette;
  final bool isTeamMode;
  final ValueChanged<bool> onChanged;
  final String personalLabel;
  final String teamLabel;

  const SohoViewModeToggle({
    super.key,
    required this.palette,
    required this.isTeamMode,
    required this.onChanged,
    this.personalLabel = '個人',
    this.teamLabel = 'チーム集計',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.canSwitchTargetUser || settings.activeMembers.length < 2) {
      return const SizedBox.shrink();
    }

    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegment(
            typo: typo,
            icon: Icons.person_outline_rounded,
            label: personalLabel,
            isSelected: !isTeamMode,
            onTap: () {
              if (isTeamMode) onChanged(false);
            },
          ),
          const SizedBox(width: 2),
          _buildSegment(
            typo: typo,
            icon: Icons.groups_outlined,
            label: teamLabel,
            isSelected: isTeamMode,
            onTap: () {
              if (!isTeamMode) onChanged(true);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSegment({
    required SohoTypography typo,
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? palette.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? palette.onPrimary : palette.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: typo.caption.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? palette.onPrimary : palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
