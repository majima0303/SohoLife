// ==========================================
// FILE: lib/core/widgets/simulated_user_switcher_pill.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../../features/settings/tenant_member_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// 👤 ホーム画面ヘッダー用：操作ユーザー切替ピル（Stage 2疑似マルチ専用）
class SimulatedUserSwitcherPill extends ConsumerWidget {
  const SimulatedUserSwitcherPill({super.key});

  String _shortRoleLabel(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return '管理者';
      case UserRole.accountant:
        return '経理';
      case UserRole.member:
        return 'メンバー';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.isMultiUserMode) return const SizedBox.shrink();

    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    final current = settings.currentMember;
    final members = settings.activeMembers;

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _showSwitcherSheet(context, ref, current, members),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: palette.primaryContainer,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.primary, width: 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_pin_rounded, size: 15, color: palette.primary),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  '${current.displayName} (${_shortRoleLabel(current.role)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typo.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: palette.primary,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: palette.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // FILE: lib/core/widgets/simulated_user_switcher_pill.dart (2/2)
  // ==========================================
  void _showSwitcherSheet(
    BuildContext context,
    WidgetRef ref,
    TenantMember current,
    List<TenantMember> members,
  ) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('操作ユーザー切替（疑似ログイン）'),
        message: const Text('選択したメンバーの権限ロールで画面表示と操作が切り替わります'),
        actions: members.map((member) {
          final isSelected = member.id == current.id;
          return CupertinoActionSheetAction(
            onPressed: () async {
              await ref
                  .read(settingsProvider.notifier)
                  .switchSimulatedMember(member.id);
              ref.read(rawTargetUserIdProvider.notifier).state = null;
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: Text(
              '${isSelected ? "✓ " : ""}${member.displayName}（${_shortRoleLabel(member.role)}）',
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          );
        }).toList(),
        cancelButton: CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('キャンセル'),
        ),
      ),
    );
  }
}
