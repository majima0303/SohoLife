// ==========================================
// FILE: lib/features/payroll/payroll_settings_section.dart (1/2)
// ==========================================
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/base_record.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'payroll_model.dart';
import 'payroll_provider.dart';

/// 👔 給与モジュール詳細設定UIセクション (`PayrollSettingsSection` - spec_payroll-v7.md 準拠)
/// - 会社単位の設定 (`PayrollSettings`) と 個人単位の設定 (`UserPayrollMaster` / `AppSettings`) を明確に分離
/// - 住民税は特別徴収税額通知書準拠（前年1〜5月読み取り専用 ＋ 当年度6月〜翌年5月ブランク入力）
class PayrollSettingsSection extends ConsumerStatefulWidget {
  const PayrollSettingsSection({super.key});

  @override
  ConsumerState<PayrollSettingsSection> createState() =>
      _PayrollSettingsSectionState();
}

class _PayrollSettingsSectionState
    extends ConsumerState<PayrollSettingsSection> {
  String? _syncedUserId;
  late int _taxNoticeYear; // 住民税通知書年度 (例: 2026 -> 2026-06 〜 2027-05)

  late TextEditingController _prefixController;
  late TextEditingController _employeeNameController;
  late TextEditingController _baseSalaryController;
  late TextEditingController _allowancesController;
  late TextEditingController _healthController;
  late TextEditingController _nursingController;
  late TextEditingController _pensionController;
  late TextEditingController _employmentController;
  late TextEditingController _manualTaxController;
  final Map<String, TextEditingController> _residentTaxControllers = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // 1月〜5月は前年度通知が現行サイクル、6月〜12月は当年度通知が現行サイクル
    _taxNoticeYear = now.month >= 6 ? now.year : now.year - 1;

    _prefixController = TextEditingController();
    _employeeNameController = TextEditingController();
    _baseSalaryController = TextEditingController();
    _allowancesController = TextEditingController();
    _healthController = TextEditingController();
    _nursingController = TextEditingController();
    _pensionController = TextEditingController();
    _employmentController = TextEditingController();
    _manualTaxController = TextEditingController();
  }

  /// 選択中の通知年度（6月〜翌年5月）の12ヶ月キーリストを生成
  List<String> _buildNoticeYearMonths(int noticeYear) {
    return [
      for (int m = 6; m <= 12; m++)
        '$noticeYear-${m.toString().padLeft(2, '0')}',
      for (int m = 1; m <= 5; m++)
        '${noticeYear + 1}-${m.toString().padLeft(2, '0')}',
    ];
  }

  void _syncControllers({
    required String targetUserId,
    required String resolvedEmployeeName,
    required PayrollSettings payrollSettings,
    required UserPayrollMaster master,
  }) {
    if (_syncedUserId == targetUserId) return;
    _prefixController.text = payrollSettings.autoPrefix;
    _employeeNameController.text = resolvedEmployeeName;
    for (final c in _residentTaxControllers.values) {
      c.dispose();
    }
    _residentTaxControllers.clear();
    _applyMasterToControllers(master);
    _syncedUserId = targetUserId;
  }

  void _applyMasterToControllers(UserPayrollMaster master) {
    _baseSalaryController.text = CurrencyFormatter.format(
      master.defaultBaseSalary,
    );
    _allowancesController.text = CurrencyFormatter.format(
      master.defaultAllowances,
    );
    _healthController.text = CurrencyFormatter.format(master.healthInsurance);
    _nursingController.text = CurrencyFormatter.format(
      master.nursingCareInsurance,
    );
    _pensionController.text = CurrencyFormatter.format(master.welfarePension);
    _employmentController.text = CurrencyFormatter.format(
      master.employmentInsurance,
    );
    _manualTaxController.text = CurrencyFormatter.format(
      master.defaultIncomeTax,
    );
  }

  TextEditingController _getResidentTaxController(
    String ymKey,
    UserPayrollMaster master,
  ) {
    return _residentTaxControllers.putIfAbsent(ymKey, () {
      final val = master.getResidentTaxOrNull(ymKey);
      return TextEditingController(
        text: val == null ? '' : CurrencyFormatter.format(val),
      );
    });
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _employeeNameController.dispose();
    _baseSalaryController.dispose();
    _allowancesController.dispose();
    _healthController.dispose();
    _nursingController.dispose();
    _pensionController.dispose();
    _employmentController.dispose();
    _manualTaxController.dispose();
    for (final c in _residentTaxControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    if (appSettings.businessMode != BusinessMode.corporate) {
      return const SizedBox.shrink();
    }

    final payrollState = ref.watch(payrollProvider);
    final payrollNotifier = ref.read(payrollProvider.notifier);
    final settingsNotifier = ref.read(settingsProvider.notifier);

    if (payrollState.isLoading) {
      return Center(child: CircularProgressIndicator(color: palette.primary));
    }

    final targetUserId = ref.watch(effectivePayrollTargetUserIdProvider);
    final activeMembers = appSettings.members.where((m) => m.isActive).toList();
    final canManagePayroll = appSettings.canApproveAndManagePayroll;
    final canSwitchMember = canManagePayroll && activeMembers.length >= 2;

    // 対象メンバーの氏名・扶養親族等数を解決（UIDは一切表示しない）
    String resolvedEmployeeName = appSettings.employeeName;
    int resolvedDependentsCount = appSettings.dependentsCount;
    for (final m in activeMembers) {
      if (m.userId == targetUserId) {
        resolvedEmployeeName = m.employeeName.trim().isNotEmpty
            ? m.employeeName.trim()
            : m.displayName.trim();
        resolvedDependentsCount = m.dependentsCount;
        break;
      }
    }

    final master = payrollState.getMasterOrDefault(
      targetUserId,
      appSettings.tenantId,
    );
    _syncControllers(
      targetUserId: targetUserId,
      resolvedEmployeeName: resolvedEmployeeName,
      payrollSettings: payrollState.settings,
      master: master,
    );

    final displayRecipientLabel = resolvedEmployeeName.trim().isEmpty
        ? '受給者マスタ'
        : '${resolvedEmployeeName.trim()} 様';

    return SohoResponsiveContainer(
      maxWidth: 840.0,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          if (!canManagePayroll) ...[
            SohoLockBanner(
              palette: palette,
              message: '一般メンバー権限では会社支給ルール・基本給・社保・住民税マスタの編集はできません（閲覧のみ）。',
            ),
            const SizedBox(height: 10),
          ],

          // =================================================================
          // 🏢 会社単位の設定（全社員・役員共通の支払日ルール・源泉税計算方式）
          // =================================================================
          SohoSectionHeader(
            palette: palette,
            icon: Icons.business_rounded,
            title: '会社単位の設定（支給ルール・税計算方式）',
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
                      '自動採番プレフィックス',
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: _prefixController,
                        enabled: canManagePayroll,
                        style: typo.bodyMedium.copyWith(
                          fontFamily: 'Monospace',
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onChanged: (val) => payrollNotifier.updateSettings(
                          payrollState.settings.copyWith(
                            autoPrefix: val.trim(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '支給月区分',
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SegmentedButton<PayrollPayMonthType>(
                      segments: [
                        ButtonSegment(
                          value: PayrollPayMonthType.currentMonth,
                          label: Text('当月払い', style: typo.caption),
                        ),
                        ButtonSegment(
                          value: PayrollPayMonthType.nextMonth,
                          label: Text('翌月払い', style: typo.caption),
                        ),
                      ],
                      selected: {payrollState.settings.payMonthType},
                      onSelectionChanged: canManagePayroll
                          ? (setVal) {
                              if (setVal.isNotEmpty) {
                                payrollNotifier.updateSettings(
                                  payrollState.settings.copyWith(
                                    payMonthType: setVal.first,
                                  ),
                                );
                              }
                            }
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '毎月支給日',
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment<int>(
                          value: 10,
                          label: Text('10日', style: typo.caption),
                        ),
                        ButtonSegment<int>(
                          value: 25,
                          label: Text('25日', style: typo.caption),
                        ),
                        ButtonSegment<int>(
                          value: 31,
                          label: Text('末日', style: typo.caption),
                        ),
                      ],
                      selected: <int>{payrollState.settings.payDay},
                      onSelectionChanged: canManagePayroll
                          ? (Set<int> setVal) {
                              if (setVal.isNotEmpty) {
                                payrollNotifier.updateSettings(
                                  payrollState.settings.copyWith(
                                    payDay: setVal.first,
                                  ),
                                );
                              }
                            }
                          : null,
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '土日祝の前倒し自動補正',
                            style: typo.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '休日該当時、直前の営業日へ自動前倒し',
                            style: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CupertinoSwitch(
                      value: payrollState.settings.autoShiftWeekend,
                      activeTrackColor: palette.primary,
                      onChanged: canManagePayroll
                          ? (val) => payrollNotifier.updateSettings(
                              payrollState.settings.copyWith(
                                autoShiftWeekend: val,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '源泉所得税の自動計算（電算機計算の特例）',
                            style: typo.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '全受給者の総支給額・社保・扶養人数から月額甲欄を自動算出',
                            style: typo.caption.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CupertinoSwitch(
                      value: payrollState.settings.useAutoIncomeTax,
                      activeTrackColor: palette.primary,
                      onChanged: canManagePayroll
                          ? (val) => payrollNotifier.updateSettings(
                              payrollState.settings.copyWith(
                                useAutoIncomeTax: val,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // =================================================================
          // 👤 個人単位の設定（対象受給者の基本給・社保・住民税通知書マスタ）
          // =================================================================
          if (canSwitchMember) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: activeMembers.map((member) {
                    final isSelected = member.userId == targetUserId;
                    final label = member.employeeName.trim().isNotEmpty
                        ? member.employeeName.trim()
                        : (member.displayName.trim().isNotEmpty
                              ? member.displayName.trim()
                              : 'メンバー');
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          label,
                          style: typo.bodySmall.copyWith(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? palette.onPrimary
                                : palette.textPrimary,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: palette.primary,
                        backgroundColor: palette.card,
                        onSelected: (_) {
                          ref
                              .read(
                                selectedPayrollTargetUserIdProvider.notifier,
                              )
                              .state = member
                              .userId;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
          SohoSectionHeader(
            palette: palette,
            icon: Icons.person_outline_rounded,
            title: '個人単位の設定（$displayRecipientLabel）',
            trailing: canManagePayroll
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final reset = master.resetToPresets();
                          await payrollNotifier.saveMaster(reset);
                          setState(() => _applyMasterToControllers(reset));
                        },
                        child: Text(
                          '[ 初期値復元 ]',
                          style: typo.caption.copyWith(
                            color: palette.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () async {
                          final zeroed = master.resetToZero();
                          await payrollNotifier.saveMaster(zeroed);
                          setState(() => _applyMasterToControllers(zeroed));
                        },
                        child: Text(
                          '[ 0円クリア ]',
                          style: typo.caption.copyWith(
                            color: palette.textSecondary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  )
                : null,
          ),
          // 👤-1. 受給者プロフィール・扶養情報
          SohoGroupedCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '受給者プロフィール・扶養情報（年調・帳票共通）',
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _employeeNameController,
                  enabled: targetUserId == appSettings.userId,
                  style: typo.bodyMedium,
                  decoration: InputDecoration(
                    labelText: '受給者氏名（明細書・源泉徴収票印字）',
                    labelStyle: typo.bodySmall.copyWith(
                      color: palette.textSecondary,
                    ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onChanged: (val) {
                    if (targetUserId == appSettings.userId) {
                      settingsNotifier.updateEmployeeTaxProfile(
                        employeeName: val.trim(),
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '税法上の扶養親族等の数（甲欄）',
                      style: typo.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline_rounded),
                          onPressed:
                              (targetUserId == appSettings.userId &&
                                  resolvedDependentsCount > 0)
                              ? () => settingsNotifier.updateEmployeeTaxProfile(
                                  dependentsCount: resolvedDependentsCount - 1,
                                )
                              : null,
                        ),
                        Text(
                          '$resolvedDependentsCount 人',
                          style: typo.titleMedium.copyWith(
                            color: palette.primary,
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline_rounded),
                          onPressed: targetUserId == appSettings.userId
                              ? () => settingsNotifier.updateEmployeeTaxProfile(
                                  dependentsCount: resolvedDependentsCount + 1,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 👤-2. 標準支給月額
          SohoGroupedCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '標準支給月額（定期同額給与・基本給マスタ）',
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '役員報酬 / 基本給',
                  controller: _baseSalaryController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(defaultBaseSalary: v),
                  ),
                ),
                const SizedBox(height: 8),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '標準各種手当',
                  controller: _allowancesController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(defaultAllowances: v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 👤-3. 社会保険料マスタ
          SohoGroupedCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '社会保険料マスタ（標準月額）',
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '健康保険料',
                  controller: _healthController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(healthInsurance: v),
                  ),
                ),
                const SizedBox(height: 8),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '介護保険料（40歳以上）',
                  controller: _nursingController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(nursingCareInsurance: v),
                  ),
                ),
                const SizedBox(height: 8),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '厚生年金保険料',
                  controller: _pensionController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(welfarePension: v),
                  ),
                ),
                const SizedBox(height: 8),
                _buildAmountField(
                  palette: palette,
                  typo: typo,
                  label: '雇用保険料',
                  controller: _employmentController,
                  enabled: canManagePayroll,
                  onChanged: (v) => payrollNotifier.saveMaster(
                    master.copyWith(employmentInsurance: v),
                  ),
                ),
                if (!payrollState.settings.useAutoIncomeTax) ...[
                  Divider(color: palette.border, height: 18),
                  _buildAmountField(
                    palette: palette,
                    typo: typo,
                    label: '手動固定 源泉所得税（個人別）',
                    controller: _manualTaxController,
                    enabled: canManagePayroll,
                    onChanged: (v) => payrollNotifier.saveMaster(
                      master.copyWith(defaultIncomeTax: v),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 👤-4. 住民税
          _buildResidentTaxNoticeCard(
            palette: palette,
            typo: typo,
            master: master,
            payrollNotifier: payrollNotifier,
            canManagePayroll: canManagePayroll,
          ),
          if (canManagePayroll) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: Text(
                  '当期12ヶ月分の給与枠を一括生成（${appSettings.effectiveFiscalEndMonth}月決算基準）',
                  style: typo.bodySmall.copyWith(
                    color: palette.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () async {
                  final endMonth = appSettings.effectiveFiscalEndMonth;
                  final fy = FiscalYearHelper.getCurrentFiscalYear(
                    now: DateTime.now(),
                    fiscalEndMonth: endMonth,
                  );
                  final count = await payrollNotifier.generateFiscalYearRecords(
                    fiscalYear: fy,
                    fiscalEndMonth: endMonth,
                    targetUserId: targetUserId,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          count > 0
                              ? '$fy年度（$endMonth月決算）の給与枠を $count ヶ月分一括生成しました'
                              : '$fy年度（$endMonth月決算）の給与枠はすでに全月作成済みです',
                        ),
                        backgroundColor: palette.success,
                      ),
                    );
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ==========================================
  // FILE: lib/features/payroll/payroll_settings_section.dart (2/2)
  // ==========================================
  Widget _buildResidentTaxNoticeCard({
    required AppThemePalette palette,
    required SohoTypography typo,
    required UserPayrollMaster master,
    required PayrollNotifier payrollNotifier,
    required bool canManagePayroll,
  }) {
    final prevYearMonths = [
      for (int m = 1; m <= 5; m++)
        '$_taxNoticeYear-${m.toString().padLeft(2, '0')}',
    ];
    final currentNoticeMonths = _buildNoticeYearMonths(_taxNoticeYear);
    return SohoGroupedCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '住民税 特別徴収税額通知書入力',
                  style: typo.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    onPressed: () => setState(() => _taxNoticeYear--),
                  ),
                  Text(
                    '$_taxNoticeYear年度通知',
                    style: typo.bodySmall.copyWith(
                      color: palette.primary,
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                    onPressed: () => setState(() => _taxNoticeYear++),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.background.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 13,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$_taxNoticeYear年1月〜5月分（前年通知登録済・変更不可）',
                      style: typo.caption.copyWith(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: prevYearMonths.map((ym) {
                    final m = int.parse(ym.split('-').last);
                    final val = master.getResidentTaxOrNull(ym);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.card,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: palette.border, width: 0.7),
                      ),
                      child: Text(
                        '$m月: ${val == null ? '未登録' : CurrencyFormatter.format(val)}',
                        style: typo.caption.copyWith(
                          color: palette.textSecondary,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$_taxNoticeYear年6月〜${_taxNoticeYear + 1}年5月分（未入力は空白）',
                style: typo.caption.copyWith(fontWeight: FontWeight.bold),
              ),
              if (canManagePayroll)
                GestureDetector(
                  onTap: () async {
                    final juneKey = '$_taxNoticeYear-06';
                    final juneText = _getResidentTaxController(
                      juneKey,
                      master,
                    ).text.trim();
                    if (juneText.isEmpty) return;
                    final juneVal = CurrencyFormatter.parse(juneText);
                    final updatedMap = Map<String, double>.from(
                      master.residentTaxByYearMonth,
                    );
                    for (final ym in currentNoticeMonths.skip(1)) {
                      updatedMap[ym] = juneVal;
                      _getResidentTaxController(ym, master).text =
                          CurrencyFormatter.format(juneVal);
                    }
                    await payrollNotifier.saveMaster(
                      master.copyWith(residentTaxByYearMonth: updatedMap),
                    );
                  },
                  child: Text(
                    '[ 7月〜5月へ6月分をコピー ]',
                    style: typo.caption.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (int row = 0; row < 6; row++) ...[
            if (row > 0) const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _buildCompactResidentTaxCell(
                    palette: palette,
                    typo: typo,
                    ymKey: currentNoticeMonths[row * 2],
                    master: master,
                    payrollNotifier: payrollNotifier,
                    enabled: canManagePayroll,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildCompactResidentTaxCell(
                    palette: palette,
                    typo: typo,
                    ymKey: currentNoticeMonths[row * 2 + 1],
                    master: master,
                    payrollNotifier: payrollNotifier,
                    enabled: canManagePayroll,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactResidentTaxCell({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String ymKey,
    required UserPayrollMaster master,
    required PayrollNotifier payrollNotifier,
    required bool enabled,
  }) {
    final parts = ymKey.split('-');
    final shortLabel = '${parts[0].substring(2)}/${parts[1]}月';
    final ctrl = _getResidentTaxController(ymKey, master);
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            shortLabel,
            style: typo.caption.copyWith(
              color: palette.textSecondary,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 34,
            child: TextField(
              controller: ctrl,
              enabled: enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [CurrencyFormatter.inputFormatter()],
              textAlign: TextAlign.right,
              onTap: () {
                ctrl.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: ctrl.text.length,
                );
              },
              style: typo.bodySmall.copyWith(
                color: enabled ? palette.textPrimary : palette.textSecondary,
                fontFamily: 'Monospace',
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: '未入力',
                hintStyle: typo.caption.copyWith(
                  color: palette.textSecondary.withValues(alpha: 0.45),
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onChanged: (val) {
                final trimmed = val.trim();
                final updatedMap = Map<String, double>.from(
                  master.residentTaxByYearMonth,
                );
                if (trimmed.isEmpty) {
                  updatedMap.remove(ymKey);
                } else {
                  updatedMap[ymKey] = CurrencyFormatter.parse(trimmed);
                }
                payrollNotifier.saveMaster(
                  master.copyWith(residentTaxByYearMonth: updatedMap),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAmountField({
    required AppThemePalette palette,
    required SohoTypography typo,
    required String label,
    required TextEditingController controller,
    required ValueChanged<double> onChanged,
    bool enabled = true,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: typo.bodySmall.copyWith(color: palette.textSecondary),
          ),
        ),
        SizedBox(
          width: 145,
          height: 36,
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.number,
            inputFormatters: [CurrencyFormatter.inputFormatter()],
            textAlign: TextAlign.right,
            onTap: () {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            },
            style: typo.bodyMedium.copyWith(
              color: enabled ? palette.textPrimary : palette.textSecondary,
              fontFamily: 'Monospace',
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: (val) => onChanged(CurrencyFormatter.parse(val)),
          ),
        ),
      ],
    );
  }
}
