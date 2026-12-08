import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/record_helper.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// ⚙️ 経費モジュール専用設定セクション (ExpenseSettingsSection - spec_expense-v6.md 準拠)
class ExpenseSettingsSection extends ConsumerStatefulWidget {
  const ExpenseSettingsSection({super.key});

  @override
  ConsumerState<ExpenseSettingsSection> createState() =>
      _ExpenseSettingsSectionState();
}

class _ExpenseSettingsSectionState
    extends ConsumerState<ExpenseSettingsSection> {
  late TextEditingController _prefixController;
  final TextEditingController _newCategoryController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final settings = ref.read(expenseSettingsProvider);
    _prefixController = TextEditingController(text: settings.autoPrefix);
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _newCategoryController.dispose();
    super.dispose();
  }

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? labelText,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
      hintText: hintText,
      hintStyle: TextStyle(color: palette.textSecondary.withValues(alpha: 0.7)),
      isDense: true,
      filled: true,
      fillColor: palette.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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

  @override
  Widget build(BuildContext context) {
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final settingsNotifier = ref.read(expenseSettingsProvider.notifier);
    final fixedCostsMap = ref.watch(fixedCostsProvider);
    final fixedCostsNotifier = ref.read(fixedCostsProvider.notifier);
    final expensesMap = ref.watch(expenseProvider);
    final appSettings = ref.watch(settingsProvider);
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.of(context, appSettings.themeMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 自動採番プレフィックス ＆ 優先精算モード
        Card(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '⚙️ 基本識別 ＆ 優先精算設定',
                  style: TextStyle(
                    color: AppColors.flightOrange,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '自動採番プレフィックス',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: _prefixController,
                            style: TextStyle(
                              fontFamily: 'Monospace',
                              fontSize: 13,
                              color: palette.textPrimary,
                            ),
                            decoration: _buildInputDecoration(palette),
                            onChanged: (val) =>
                                settingsNotifier.updateAutoPrefix(val),
                          ),
                        ],
                      ),
                    ),
                    if (isCorporate) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '優先精算モード',
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'payroll',
                                  label: Text(
                                    '給与同時',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                                ButtonSegment(
                                  value: 'individual',
                                  label: Text(
                                    '個別',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                              selected: {
                                expenseSettings.preferredSettlementMode,
                              },
                              onSelectionChanged: (val) {
                                settingsNotifier.updatePreferredSettlementMode(
                                  val.first,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. 定額固定費マスタ管理 (自動起票元)
        Card(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '🏢 定額固定費マスタ (自動起票設定)',
                      style: TextStyle(
                        color: AppColors.flightOrange,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        fontFamily: 'Monospace',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.add_circle_outline,
                        color: AppColors.flightOrange,
                        size: 22,
                      ),
                      onPressed: () => _showFixedCostSheet(
                        context,
                        null,
                        isCorporate,
                        palette,
                      ),
                    ),
                  ],
                ),
                if (!isCorporate)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      '※家事按分が必要な固定費は、事業割合計算後の金額でマスタ登録してください。',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.flightOrange,
                      ),
                    ),
                  ),
                if (fixedCostsMap.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '登録済みの固定費マスタはありません。[＋] から登録できます。',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  )
                else
                  ...fixedCostsMap.values.map((fc) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${fc.title} (¥${fc.amount.toStringAsFixed(0)})',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${fc.displayCode} | ${fc.category} | ${fc.vendor} | 毎月 ${fc.isMonthEnd ? "末日" : "${fc.payDay}日"} 引落',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textSecondary,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: palette.textPrimary,
                                ),
                                onPressed: () => _showFixedCostSheet(
                                  context,
                                  fc,
                                  isCorporate,
                                  palette,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: AppColors.errorRed,
                                ),
                                onPressed: () => _showFixedCostDeleteDialog(
                                  context,
                                  fc,
                                  fixedCostsNotifier,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // 3. 勘定科目マスタ管理
        Card(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: palette.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '📋 勘定科目マスタ管理 (参照整合性ガード付き)',
                  style: TextStyle(
                    color: AppColors.flightOrange,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '※使用実績のある科目は誤消去防止のため物理削除がロックされます。非表示切り替えを活用してください。',
                  style: TextStyle(fontSize: 10, color: palette.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: expenseSettings.categories.map((cat) {
                    final isHidden = expenseSettings.hiddenCategoryIds.contains(
                      cat,
                    );
                    final isUsed = expensesMap.values.any(
                      (e) => !e.isDeleted && e.category == cat,
                    );

                    return InputChip(
                      label: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12,
                          color: isHidden
                              ? palette.textSecondary
                              : palette.textPrimary,
                          decoration: isHidden
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      selected: !isHidden,
                      selectedColor: AppColors.flightOrange.withValues(
                        alpha: 0.2,
                      ),
                      backgroundColor: palette.background,
                      side: BorderSide(
                        color: !isHidden
                            ? AppColors.flightOrange.withValues(alpha: 0.5)
                            : palette.border,
                      ),
                      onSelected: (_) {
                        settingsNotifier.toggleCategoryVisibility(cat);
                      },
                      avatar: isHidden
                          ? Icon(
                              Icons.visibility_off_outlined,
                              size: 14,
                              color: palette.textSecondary,
                            )
                          : const Icon(
                              Icons.visibility_outlined,
                              size: 14,
                              color: AppColors.flightOrange,
                            ),
                      onDeleted: isUsed
                          ? null
                          : () async {
                              final ok = await SohoConfirmDeleteDialog.show(
                                context,
                                title: '勘定科目の削除',
                                itemName: cat,
                                message: '未使用の勘定科目「$cat」をマスタから削除しますか？',
                              );
                              if (!ok) return;
                              await settingsNotifier.removeCategory(cat);
                            },
                      deleteIcon: isUsed
                          ? Icon(
                              Icons.lock_outline_rounded,
                              size: 13,
                              color: palette.textSecondary,
                            )
                          : const Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: AppColors.errorRed,
                            ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newCategoryController,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                        decoration: _buildInputDecoration(
                          palette,
                          hintText: '新しい勘定科目名を追加',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.flightOrange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        final cat = _newCategoryController.text.trim();
                        if (cat.isNotEmpty) {
                          settingsNotifier.addCategory(cat);
                          _newCategoryController.clear();
                        }
                      },
                      child: const Text('追加'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showFixedCostSheet(
    BuildContext context,
    FixedCostRecord? initial,
    bool isCorporate,
    AppThemePalette palette,
  ) {
    final titleCtrl = TextEditingController(text: initial?.title ?? '');
    final amountCtrl = TextEditingController(
      text: initial != null && initial.amount > 0
          ? initial.amount.toStringAsFixed(0)
          : '',
    );
    final vendorCtrl = TextEditingController(text: initial?.vendor ?? '');
    final invoiceCtrl = TextEditingController(
      text: initial?.invoiceNumber ?? '',
    );
    final payDayCtrl = TextEditingController(
      text: (initial?.payDay ?? 25).toString(),
    );
    bool isMonthEnd = initial?.isMonthEnd ?? false;
    bool defaultReimbursable = initial?.defaultIsReimbursable ?? false;
    String category = initial?.category ?? '地代家賃';

    final expenseSettings = ref.read(expenseSettingsProvider);
    final fixedCostsNotifier = ref.read(fixedCostsProvider.notifier);
    final appSettings = ref.read(settingsProvider);

    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    initial == null ? '🏢 定額固定費マスタ追加' : '✏️ 定額固定費マスタ編集',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    style: TextStyle(color: palette.textPrimary, fontSize: 13),
                    decoration: _buildInputDecoration(
                      palette,
                      labelText: '件名・摘要 (例: 事務所家賃)*',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontFamily: 'Monospace',
                      fontSize: 13,
                    ),
                    decoration: _buildInputDecoration(
                      palette,
                      labelText: '金額 (税込¥)*',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: vendorCtrl,
                    style: TextStyle(color: palette.textPrimary, fontSize: 13),
                    decoration: _buildInputDecoration(
                      palette,
                      labelText: '支払先 (例: ○○不動産)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: expenseSettings.categories.contains(category)
                        ? category
                        : (expenseSettings.categories.isNotEmpty
                              ? expenseSettings.categories.first
                              : '地代家賃'),
                    dropdownColor: palette.card,
                    style: TextStyle(color: palette.textPrimary, fontSize: 13),
                    items: expenseSettings.categories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              style: TextStyle(color: palette.textPrimary),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => category = val);
                    },
                    decoration: _buildInputDecoration(
                      palette,
                      labelText: '勘定科目',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: invoiceCtrl,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontFamily: 'Monospace',
                      fontSize: 13,
                    ),
                    decoration: _buildInputDecoration(
                      palette,
                      labelText: 'インボイスNo (T13桁・任意)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: payDayCtrl,
                          enabled: !isMonthEnd,
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            color: isMonthEnd
                                ? palette.textSecondary
                                : palette.textPrimary,
                            fontFamily: 'Monospace',
                            fontSize: 13,
                          ),
                          decoration: _buildInputDecoration(
                            palette,
                            labelText: isMonthEnd
                                ? '毎月引落日 (当月末日)'
                                : '毎月引落日 (1-31)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Checkbox(
                        value: isMonthEnd,
                        activeColor: AppColors.flightOrange,
                        onChanged: (val) {
                          setSheetState(() {
                            isMonthEnd = val ?? false;
                            if (isMonthEnd) {
                              payDayCtrl.clear();
                            } else {
                              payDayCtrl.text = '25';
                            }
                          });
                        },
                      ),
                      Text(
                        '当月末日',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (isCorporate)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '自動起票時要精算 (役員立替)',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                      ),
                      value: defaultReimbursable,
                      activeTrackColor: AppColors.flightOrange,
                      onChanged: (val) {
                        setSheetState(() => defaultReimbursable = val);
                      },
                    ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: Text(
                          'キャンセル',
                          style: TextStyle(color: palette.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.flightOrange,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          final title = titleCtrl.text.trim();
                          final amt = double.tryParse(amountCtrl.text) ?? 0.0;
                          if (title.isEmpty || amt <= 0) return;

                          final existingCodes = ref
                              .read(fixedCostsProvider)
                              .values
                              .map((e) => e.displayCode);
                          final nextSeq = RecordHelper.getNextSequenceNumber(
                            existingDisplayCodes: existingCodes,
                            codeHead: 'FIX-',
                          );
                          final displayCode =
                              initial?.displayCode ??
                              RecordHelper.generateMasterDisplayCode(
                                prefix: 'FIX-',
                                sequenceNumber: nextSeq,
                              );
                          final id =
                              initial?.id ??
                              RecordHelper.generateRecordId('fc');

                          final record = FixedCostRecord(
                            id: id,
                            displayCode: displayCode,
                            tenantId: appSettings.tenantId,
                            userId: appSettings.userId,
                            title: title,
                            amount: amt,
                            category: category,
                            vendor: vendorCtrl.text.trim(),
                            invoiceNumber: invoiceCtrl.text.trim(),
                            payDay: isMonthEnd
                                ? 1
                                : (int.tryParse(payDayCtrl.text) ?? 25),
                            isMonthEnd: isMonthEnd,
                            defaultIsReimbursable: isCorporate
                                ? defaultReimbursable
                                : false,
                          );

                          await fixedCostsNotifier.saveFixedCost(record);
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                        child: const Text('保存'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showFixedCostDeleteDialog(
    BuildContext context,
    FixedCostRecord fc,
    FixedCostsNotifier notifier,
  ) async {
    final ok = await SohoConfirmDeleteDialog.show(
      context,
      title: '定額固定費マスタの削除',
      itemName: '${fc.title} (${fc.displayCode})',
      message: 'この固定費マスタを論理削除しますか？\n※来月以降の自動起票が停止し、過去の起票済み明細は保持されます。',
    );
    if (!ok) return;
    await notifier.deleteFixedCost(fc.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('固定費マスタを削除しました')));
    }
  }
}
