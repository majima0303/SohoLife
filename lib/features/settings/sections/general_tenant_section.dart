import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../settings_provider.dart';
import '../tenant_member_model.dart';

/// 🏢 グループA-1：事業者名・メンバー管理（RBAC）・運営形態・決算月・UIテーマ設定セクション
class GeneralTenantSection extends ConsumerWidget {
  const GeneralTenantSection({super.key});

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
        borderSide: const BorderSide(color: AppColors.flightOrange, width: 1.6),
      ),
    );
  }

  String _roleShort(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return '管理者';
      case UserRole.accountant:
        return '経理担当';
      case UserRole.member:
        return 'メンバー';
    }
  }

  Future<void> _showMemberEditorDialog(
    BuildContext context,
    SettingsNotifier notifier,
    AppThemePalette palette, {
    TenantMember? editingMember,
  }) async {
    final nameCtrl = TextEditingController(
      text: editingMember?.displayName ?? '',
    );
    final officialNameCtrl = TextEditingController(
      text: editingMember?.employeeName ?? '',
    );
    var selectedRole = editingMember?.role ?? UserRole.member;
    var dependents = editingMember?.dependentsCount ?? 0;
    var isActive = editingMember?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.card,
          title: Text(
            editingMember == null ? '＋ メンバーを追加' : 'メンバー情報の編集',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: palette.textPrimary,
            ),
          ),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '表示名（画面・切替ピル・監査履歴用）*',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: palette.textPrimary, fontSize: 13),
                    decoration: _buildInputDecoration(
                      palette,
                      hintText: '例: 鈴木 一郎',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '正式氏名（給与明細・源泉徴収票印字用）',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: officialNameCtrl,
                    style: TextStyle(color: palette.textPrimary, fontSize: 13),
                    decoration: _buildInputDecoration(
                      palette,
                      hintText: '空欄時は表示名を自動使用',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '権限ロール (RBAC)',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: UserRole.values.map((r) {
                      final isSel = selectedRole == r;
                      return ChoiceChip(
                        label: Text(
                          _roleShort(r),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSel ? Colors.white : palette.textPrimary,
                          ),
                        ),
                        selected: isSel,
                        selectedColor: AppColors.flightOrange,
                        backgroundColor: palette.background,
                        onSelected: (_) =>
                            setDialogState(() => selectedRole = r),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '税法上の扶養親族等数',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: AppColors.flightOrange,
                              size: 20,
                            ),
                            onPressed: dependents > 0
                                ? () => setDialogState(() => dependents--)
                                : null,
                          ),
                          Text(
                            '$dependents人',
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontWeight: FontWeight.bold,
                              color: palette.textPrimary,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle_outline,
                              color: AppColors.flightOrange,
                              size: 20,
                            ),
                            onPressed: dependents < 20
                                ? () => setDialogState(() => dependents++)
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (editingMember != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'アカウント有効',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textPrimary,
                          ),
                        ),
                        CupertinoSwitch(
                          value: isActive,
                          activeTrackColor: AppColors.flightOrange,
                          onChanged: (v) => setDialogState(() => isActive = v),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final disp = nameCtrl.text.trim();
                if (disp.isEmpty) return;
                final official = officialNameCtrl.text.trim();
                if (editingMember == null) {
                  Navigator.of(ctx).pop();
                  await notifier.addTenantMember(
                    displayName: disp,
                    employeeName: official,
                    role: selectedRole,
                    dependentsCount: dependents,
                  );
                } else {
                  final err = await notifier.updateTenantMember(
                    editingMember.copyWith(
                      displayName: disp,
                      employeeName: official.isNotEmpty ? official : disp,
                      role: selectedRole,
                      dependentsCount: dependents,
                      isActive: isActive,
                    ),
                  );
                  if (err != null) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(err),
                          backgroundColor: AppColors.errorRed,
                        ),
                      );
                    }
                  } else if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      officialNameCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final palette = AppThemePalette.of(context, settings.themeMode);
    final isCorporate = settings.businessMode == BusinessMode.corporate;
    final canManage = settings.canManageMembers;

    final labelStyle = TextStyle(
      color: palette.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      fontFamily: 'Monospace',
    );
    final visibleMemberList = settings.isMember
        ? settings.members
              .where((m) => m.id == settings.activeMemberId)
              .toList()
        : settings.members;

    return Card(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canManage) ...[
              Text('事業者名 / 会社名', style: labelStyle),
              const SizedBox(height: 6),
              TextFormField(
                key: ValueKey('company_${settings.companyName}'),
                initialValue: settings.companyName,
                style: TextStyle(
                  fontFamily: 'Monospace',
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                decoration: _buildInputDecoration(palette),
                onChanged: (val) => notifier.updateCompanyName(val),
              ),
              const SizedBox(height: 16),
            ],

            Text(
              '操作中ユーザー氏名（${settings.currentMember.displayName} / ${_roleShort(settings.userRole)}）',
              style: labelStyle,
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: ValueKey('emp_${settings.activeMemberId}'),
              initialValue: settings.employeeName,
              style: TextStyle(
                fontSize: 13,
                color: palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              decoration: _buildInputDecoration(palette, hintText: '例: 山田 太郎'),
              onChanged: (val) =>
                  notifier.updateEmployeeTaxProfile(employeeName: val),
            ),
            const SizedBox(height: 16),

            // メンバー一覧 ＆ 追加（adminは全員編集可、accountantは全員閲覧可、memberは自分のみ表示）
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  settings.isMember
                      ? 'マイプロフィール情報'
                      : 'テナントメンバー管理 (${settings.activeMembers.length}名有効)',
                  style: labelStyle,
                ),
                if (canManage)
                  TextButton.icon(
                    icon: const Icon(
                      Icons.person_add_alt_1_rounded,
                      size: 16,
                      color: AppColors.flightOrange,
                    ),
                    label: const Text(
                      'メンバー追加',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.flightOrange,
                      ),
                    ),
                    onPressed: () =>
                        _showMemberEditorDialog(context, notifier, palette),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ...visibleMemberList.map((m) {
              final isCurrent = m.id == settings.activeMemberId;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isCurrent ? AppColors.flightOrange : palette.border,
                    width: isCurrent ? 1.3 : 1.0,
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
                              Text(
                                m.displayName,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: m.isActive
                                      ? palette.textPrimary
                                      : palette.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.flightOrange.withValues(
                                    alpha: 0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  _roleShort(m.role),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.flightOrange,
                                  ),
                                ),
                              ),
                              if (!m.isActive) ...[
                                const SizedBox(width: 4),
                                Text(
                                  '(無効)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (m.employeeName.isNotEmpty &&
                              m.employeeName != m.displayName)
                            Text(
                              '帳票氏名: ${m.employeeName} / 扶養${m.dependentsCount}人',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: palette.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (canManage)
                      IconButton(
                        icon: Icon(
                          Icons.edit_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                        tooltip: 'メンバー編集',
                        onPressed: () => _showMemberEditorDialog(
                          context,
                          notifier,
                          palette,
                          editingMember: m,
                        ),
                      ),
                  ],
                ),
              );
            }),
            if (canManage) ...[
              const SizedBox(height: 12),
              Text('運営形態モード', style: labelStyle),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<BusinessMode>(
                  segments: const [
                    ButtonSegment(
                      value: BusinessMode.corporate,
                      label: Text('1人法人モード', style: TextStyle(fontSize: 12)),
                    ),
                    ButtonSegment(
                      value: BusinessMode.soleProprietor,
                      label: Text('個人事業主モード', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  selected: {settings.businessMode},
                  onSelectionChanged: (newSelection) =>
                      notifier.updateBusinessMode(newSelection.first),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('事業年度 決算月', style: labelStyle),
                  if (isCorporate)
                    SizedBox(
                      width: 136,
                      child: DropdownButtonFormField<int>(
                        initialValue: settings.fiscalEndMonth,
                        isDense: true,
                        dropdownColor: palette.card,
                        style: TextStyle(
                          fontFamily: 'Monospace',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        items: List.generate(12, (i) => i + 1)
                            .map(
                              (m) => DropdownMenuItem<int>(
                                value: m,
                                child: Text(
                                  '$m月決算',
                                  style: TextStyle(
                                    fontFamily: 'Monospace',
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) notifier.updateFiscalEndMonth(val);
                        },
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.flightOrange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.flightOrange.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Text(
                        '12月決算（個人事業主は12月固定）',
                        style: TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 11,
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Text('カラーテーマ / ダークモード選択', style: labelStyle),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton(
                segments: const [
                  ButtonSegment(value: AppThemeMode.system, label: Text('OS')),
                  ButtonSegment(value: AppThemeMode.navy, label: Text('Navy')),
                  ButtonSegment(value: AppThemeMode.oled, label: Text('OLED')),
                  ButtonSegment(
                    value: AppThemeMode.slate,
                    label: Text('Slate'),
                  ),
                  ButtonSegment(
                    value: AppThemeMode.light,
                    label: Text('Light'),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (newSelection) =>
                    notifier.updateThemeMode(newSelection.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
