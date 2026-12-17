import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/soho_responsive_widgets.dart';
import '../settings_provider.dart';
import '../tenant_member_model.dart';

/// 🏢 グループA-1：事業者名・メンバー管理（RBAC）・運営形態・決算月設定セクション
class GeneralTenantSection extends ConsumerStatefulWidget {
  const GeneralTenantSection({super.key});

  @override
  ConsumerState<GeneralTenantSection> createState() =>
      _GeneralTenantSectionState();
}

class _GeneralTenantSectionState extends ConsumerState<GeneralTenantSection> {
  late final TextEditingController _companyNameCtrl;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _companyNameCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _companyNameCtrl.dispose();
    super.dispose();
  }

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? hintText,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    ),
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: palette.textSecondary.withValues(alpha: 0.7)),
      filled: true,
      fillColor: palette.background,
      contentPadding: contentPadding,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.primary, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(
      context,
      settings.themeMode,
      colorTheme: settings.colorTheme,
    );
    final typo = SohoTypography(palette: palette, scale: settings.fontScale);

    if (!_initialized) {
      _companyNameCtrl.text = settings.companyName;
      _initialized = true;
    }

    final isCorporate = settings.businessMode == BusinessMode.corporate;
    final canManage = settings.canManageMembers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ============================================================
        // 1. 事業者名・運営形態・決算月（管理者のみ編集可）
        // ============================================================
        _buildTenantBasicCard(
          context: context,
          palette: palette,
          typo: typo,
          settings: settings,
          notifier: notifier,
          isCorporate: isCorporate,
          canManage: canManage,
        ),
        const SizedBox(height: 14),

        // ============================================================
        // 2. メンバー・権限管理（RBAC・管理者のみ追加/編集可）
        // ============================================================
        _buildMemberManagementCard(
          context: context,
          palette: palette,
          typo: typo,
          settings: settings,
          notifier: notifier,
          canManage: canManage,
        ),
      ],
    );
  }

  /// 🏢 1. 事業者名・運営形態・決算月
  Widget _buildTenantBasicCard({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings settings,
    required SettingsNotifier notifier,
    required bool isCorporate,
    required bool canManage,
  }) {
    return Card(
      color: palette.card,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.business_rounded, size: 18, color: palette.primary),
                const SizedBox(width: 8),
                Text('事業者名・運営形態・決算月', style: typo.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            Text('事業者名 / 屋号（ホーム画面・全帳票PDF共通）', style: typo.bodySmall),
            const SizedBox(height: 6),
            TextField(
              controller: _companyNameCtrl,
              enabled: canManage,
              style: typo.bodyMedium,
              decoration: _buildInputDecoration(
                palette,
                hintText: '例: 株式会社SOHO LIFE / 山田デザイン事務所',
              ),
              onChanged: (val) => notifier.updateCompanyName(val),
            ),
            const SizedBox(height: 14),
            Text('運営形態モード', style: typo.bodySmall),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<BusinessMode>(
                groupValue: settings.businessMode,
                backgroundColor: palette.cardElevated,
                thumbColor: palette.primary,
                children: {
                  for (final mode in BusinessMode.values)
                    mode: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        mode.label,
                        style: typo.bodySmall.copyWith(
                          color: settings.businessMode == mode
                              ? palette.onPrimary
                              : palette.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                },
                onValueChanged: canManage
                    ? (val) {
                        if (val != null) notifier.updateBusinessMode(val);
                      }
                    : (_) {},
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('事業年度 決算月', style: typo.bodyMedium),
                      Text(
                        isCorporate ? '法人の定款に定められた決算月を選択' : '個人事業主は12月決算固定です',
                        style: typo.bodySmall,
                      ),
                    ],
                  ),
                ),
                DropdownButton<int>(
                  value: settings.effectiveFiscalEndMonth,
                  dropdownColor: palette.card,
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                  items: List.generate(12, (i) => i + 1)
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text('$m月決算')),
                      )
                      .toList(),
                  onChanged: (isCorporate && canManage)
                      ? (val) {
                          if (val != null) notifier.updateFiscalEndMonth(val);
                        }
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 👥 2. メンバー・権限管理（RBAC）
  Widget _buildMemberManagementCard({
    required BuildContext context,
    required AppThemePalette palette,
    required SohoTypography typo,
    required AppSettings settings,
    required SettingsNotifier notifier,
    required bool canManage,
  }) {
    return Card(
      color: palette.card,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.groups_rounded, size: 18, color: palette.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'メンバー・権限管理 (${settings.activeMembers.length}名有効)',
                    style: typo.titleMedium,
                  ),
                ),
                if (canManage)
                  TextButton.icon(
                    onPressed: () =>
                        _showMemberEditSheet(context, palette, typo, notifier),
                    icon: Icon(
                      Icons.person_add_alt_1_rounded,
                      size: 16,
                      color: palette.primary,
                    ),
                    label: Text(
                      '追加',
                      style: typo.bodySmall.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final member in settings.members)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: member.id == settings.activeMemberId
                        ? palette.primary
                        : palette.border,
                    width: member.id == settings.activeMemberId ? 1.4 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  member.displayName,
                                  style: typo.bodyMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: member.isActive
                                        ? palette.textPrimary
                                        : palette.textMuted,
                                  ),
                                ),
                              ),
                              if (!member.isActive) ...[
                                const SizedBox(width: 6),
                                Text('(無効)', style: typo.caption),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${member.role.label} / 扶養親族: ${member.dependentsCount}人',
                            style: typo.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (canManage)
                      IconButton(
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: palette.textSecondary,
                        ),
                        onPressed: () => _showMemberEditSheet(
                          context,
                          palette,
                          typo,
                          notifier,
                          target: member,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showMemberEditSheet(
    BuildContext context,
    AppThemePalette palette,
    SohoTypography typo,
    SettingsNotifier notifier, {
    TenantMember? target,
  }) {
    final isEdit = target != null;
    final nameCtrl = TextEditingController(text: target?.displayName ?? '');
    final officialCtrl = TextEditingController(
      text: target?.employeeName ?? '',
    );
    var selectedRole = target?.role ?? UserRole.member;
    var dependents = target?.dependentsCount ?? 0;
    var isActive = target?.isActive ?? true;

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEdit ? 'メンバー情報・権限の編集' : '新規メンバー追加',
                  style: typo.titleMedium,
                ),
                const SizedBox(height: 12),
                Text('表示名（画面・切替ピル用）', style: typo.bodySmall),
                const SizedBox(height: 4),
                TextField(
                  controller: nameCtrl,
                  style: typo.bodyMedium,
                  decoration: _buildInputDecoration(
                    palette,
                    hintText: '例: 佐藤 健太',
                  ),
                ),
                const SizedBox(height: 10),
                Text('正式氏名（給与明細・源泉徴収票印字用）', style: typo.bodySmall),
                const SizedBox(height: 4),
                TextField(
                  controller: officialCtrl,
                  style: typo.bodyMedium,
                  decoration: _buildInputDecoration(
                    palette,
                    hintText: '空欄時は表示名を使用',
                  ),
                ),
                const SizedBox(height: 10),
                Text('権限ロール (RBAC)', style: typo.bodySmall),
                const SizedBox(height: 4),
                DropdownButtonFormField<UserRole>(
                  initialValue: selectedRole,
                  dropdownColor: palette.card,
                  style: typo.bodyMedium,
                  decoration: _buildInputDecoration(palette),
                  items: UserRole.values
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => selectedRole = val);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('扶養親族等の数（甲欄）', style: typo.bodyMedium),
                    Row(
                      children: [
                        IconButton(
                          onPressed: dependents > 0
                              ? () => setSheetState(() => dependents--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('$dependents人', style: typo.bodyMedium),
                        IconButton(
                          onPressed: () => setSheetState(() => dependents++),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                  ],
                ),
                if (isEdit)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text('メンバーアカウント有効', style: typo.bodyMedium),
                    value: isActive,
                    activeTrackColor: palette.success,
                    onChanged: (v) => setSheetState(() => isActive = v),
                  ),
                const SizedBox(height: 14),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    if (isEdit) {
                      final err = await notifier.updateTenantMember(
                        target.copyWith(
                          displayName: nameCtrl.text.trim(),
                          employeeName: officialCtrl.text.trim(),
                          role: selectedRole,
                          dependentsCount: dependents,
                          isActive: isActive,
                        ),
                      );
                      if (err != null && sheetCtx.mounted) {
                        ScaffoldMessenger.of(sheetCtx)
                            .showSnackBar(SnackBar(content: Text(err)));
                        return;
                      }
                    } else {
                      await notifier.addTenantMember(
                        displayName: nameCtrl.text.trim(),
                        employeeName: officialCtrl.text.trim(),
                        role: selectedRole,
                        dependentsCount: dependents,
                      );
                    }
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                  child: Text(
                    isEdit ? '保存する' : '追加する',
                    style: typo.bodyMedium.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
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
