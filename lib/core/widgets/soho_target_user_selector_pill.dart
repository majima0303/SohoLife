// ==========================================
// FILE: lib/core/widgets/soho_target_user_selector_pill.dart (1/3)
// ==========================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/settings_provider.dart';
import '../../features/settings/tenant_member_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'soho_responsive_widgets.dart';

/// 🟢 メンバー選択バー用の個別ステータス表示情報（色ドット ＋ 状態ラベル）
class MemberSelectorStatusInfo {
  final Color dotColor;
  final String? statusLabel;

  const MemberSelectorStatusInfo({required this.dotColor, this.statusLabel});
}

/// 全業務画面共通・対象者切替バー（2名以上 ＆ admin/accountant操作時のみ表示）
/// ※ 内部 userId は一切表示せず、displayName のみ描画する
class SohoTargetUserSelectorPill extends ConsumerWidget {
  final AppThemePalette palette;
  final bool includeAllOption;
  final String allOptionLabel;
  final String? selectedUserId;
  final ValueChanged<String?> onSelected;
  final MemberSelectorStatusInfo? Function(TenantMember member)?
  memberStatusBuilder;

  const SohoTargetUserSelectorPill({
    super.key,
    required this.palette,
    this.includeAllOption = true,
    this.allOptionLabel = '全員',
    required this.selectedUserId,
    required this.onSelected,
    this.memberStatusBuilder,
  });

  String _roleLabel(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return '管理者';
      case UserRole.accountant:
        return '経理担当';
      case UserRole.member:
        return 'メンバー';
    }
  }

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

    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    // includeAllOption が false で現在 null の場合は操作ユーザーを選択扱い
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
            style: typo.caption.copyWith(fontWeight: FontWeight.bold),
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
                        typo: typo,
                        label: allOptionLabel,
                        isSelected: effectiveSelected == null,
                        onTap: () => onSelected(null),
                      ),
                    ),
                  ...activeMembers.map((member) {
                    final isSelected = effectiveSelected == member.userId;
                    final statusInfo = memberStatusBuilder?.call(member);
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _buildChip(
                        typo: typo,
                        label: member.displayName,
                        isSelected: isSelected,
                        statusInfo: statusInfo,
                        onTap: () => onSelected(member.userId),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openSearchSheet(
              context,
              typo: typo,
              activeMembers: activeMembers,
              effectiveSelected: effectiveSelected,
            ),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.border, width: 0.9),
              ),
              child: Icon(
                Icons.search_rounded,
                size: 15,
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // FILE: lib/core/widgets/soho_target_user_selector_pill.dart (2/3)
  // ==========================================
  Widget _buildChip({
    required SohoTypography typo,
    required String label,
    required bool isSelected,
    MemberSelectorStatusInfo? statusInfo,
    required VoidCallback onTap,
  }) {
    final badgeText = statusInfo?.statusLabel?.trim() ?? '';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? palette.primary : palette.primaryContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? palette.primary
                : palette.primary.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (statusInfo != null) ...[
              Container(
                width: 6.5,
                height: 6.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? palette.onPrimary : statusInfo.dotColor,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: typo.caption.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? palette.onPrimary : palette.primary,
              ),
            ),
            if (badgeText.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(
                '($badgeText)',
                style: typo.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isSelected
                      ? palette.onPrimary.withValues(alpha: 0.92)
                      : statusInfo!.dotColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openSearchSheet(
    BuildContext context, {
    required SohoTypography typo,
    required List<TenantMember> activeMembers,
    required String? effectiveSelected,
  }) {
    String query = '';
    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final q = query.trim().toLowerCase();
          final filtered = activeMembers.where((m) {
            if (q.isEmpty) return true;
            final st = memberStatusBuilder?.call(m)?.statusLabel ?? '';
            return m.displayName.toLowerCase().contains(q) ||
                m.employeeName.toLowerCase().contains(q) ||
                _roleLabel(m.role).contains(q) ||
                st.toLowerCase().contains(q);
          }).toList();

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.people_alt_outlined,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '対象メンバーを選択 (${activeMembers.length}名)',
                        style: typo.titleMedium,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                TextField(
                  autofocus: true,
                  style: typo.bodyMedium,
                  decoration: InputDecoration(
                    hintText: '氏名・権限ロール・ステータスで検索...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: palette.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onChanged: (v) => setSheetState(() => query = v),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (includeAllOption && q.isEmpty)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            effectiveSelected == null
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: palette.primary,
                            size: 18,
                          ),
                          title: Text(
                            allOptionLabel,
                            style: typo.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onTap: () {
                            onSelected(null);
                            Navigator.pop(sheetCtx);
                          },
                        ),

                      ...filtered.map((m) {
                        final isSel = effectiveSelected == m.userId;
                        final st = memberStatusBuilder?.call(m);
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            isSel
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: isSel
                                ? palette.primary
                                : palette.textSecondary,
                            size: 18,
                          ),
                          title: Row(
                            children: [
                              if (st != null) ...[
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: st.dotColor,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  m.displayName,
                                  style: typo.bodyMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (st?.statusLabel != null &&
                                  st!.statusLabel!.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: st.dotColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    st.statusLabel!,
                                    style: typo.caption.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: st.dotColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            _roleLabel(m.role),
                            style: typo.caption,
                          ),
                          onTap: () {
                            onSelected(m.userId);
                            Navigator.pop(sheetCtx);
                          },
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
