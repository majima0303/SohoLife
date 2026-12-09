import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../../features/settings/tenant_member_model.dart';
import '../theme/app_colors.dart';

/// 👤 ホーム画面ヘッダー用：操作ユーザー切替ピル（Stage 2疑似マルチ専用）
/// ※ 将来 Stage 3（Supabase Auth移行）時はこのウィジェット1つを削除するだけでクラウド認証へ置換可能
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
    // 有効メンバーが1名のみのときは完全非表示（1人運用時の美しさを維持）
    if (!settings.isMultiUserMode) return const SizedBox.shrink();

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
            color: AppColors.flightOrange.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.flightOrange, width: 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.person_pin_rounded,
                size: 15,
                color: AppColors.flightOrange,
              ),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  '${current.displayName} (${_shortRoleLabel(current.role)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.flightOrange,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: AppColors.flightOrange,
              ),
            ],
          ),
        ),
      ),
    );
  }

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
