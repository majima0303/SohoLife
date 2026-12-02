import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
// import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// ⚙️ 経費モジュール専用設定セクション (ExpenseSettingsSection)
///
/// `spec_core-v3.md` ＆ `spec_expense-v3.md` 確定仕様に100%準拠。
/// - 自動採番キープレフィックス (autoPrefix: 初期値 EXP-)
/// - 定額固定費マスタ管理（追加・編集・論理削除、支払日/末日設定、立替初期値）
/// - 優先精算モード設定 ('payroll': 給与同時 / 'individual': 個別)
/// - 勘定科目マスタ選択肢の追加・削除管理
/// - 5パターンUIテーマガバナンス対応 (AppThemePalette.fromMode)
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

  @override
  Widget build(BuildContext context) {
    final expenseSettings = ref.watch(expenseSettingsProvider);
    final settingsNotifier = ref.read(expenseSettingsProvider.notifier);
    final fixedCostsMap = ref.watch(fixedCostsProvider);
    final fixedCostsNotifier = ref.read(fixedCostsProvider.notifier);
    final appSettings = ref.watch(settingsProvider);
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.fromMode(appSettings.themeMode);

    // 論理削除されていない定額固定費マスタのみを抽出
    final activeFixedCosts = fixedCostsMap.values
        .where((fc) => !fc.isDeleted)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 自動採番プレフィックス ＆ 優先精算モード
        Card(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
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
                          Text('自動採番プレフィックス', style: TextStyle(fontSize: 11, color: palette.textSecondary)),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: _prefixController,
                            style: TextStyle(fontFamily: 'Monospace', fontSize: 13, color: palette.textPrimary),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: palette.background,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: palette.border),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onChanged: (val) => settingsNotifier.updateAutoPrefix(val),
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
                            Text('優先精算モード', style: TextStyle(fontSize: 11, color: palette.textSecondary)),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment(value: 'payroll', label: Text('給与同時', style: TextStyle(fontSize: 11))),
                                  ButtonSegment(value: 'individual', label: Text('個別', style: TextStyle(fontSize: 11))),
                                ],
                                selected: {expenseSettings.preferredSettlementMode},
                                onSelectionChanged: (val) {
                                  settingsNotifier.updatePreferredSettlementMode(val.first);
                                },
                              ),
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
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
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
                      icon: const Icon(Icons.add_circle_outline, color: AppColors.flightOrange, size: 22),
                      onPressed: () => _showFixedCostDialog(context, null, isCorporate, palette),
                    ),
                  ],
                ),
                if (!isCorporate)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      '※家事按分が必要な固定費は、事業割合計算後の金額でマスタ登録してください。',
                      style: TextStyle(fontSize: 11, color: AppColors.flightOrange),
                    ),
                  ),
                if (activeFixedCosts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '登録済みの固定費マスタはありません。[＋] から登録できます。',
                      style: TextStyle(fontSize: 12, color: palette.textSecondary),
                    ),
                  )
                else
                  ...activeFixedCosts.map((fc) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.background.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(8),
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
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: palette.textPrimary),
                                ),
                                Text(
                                  '${fc.category} | ${fc.vendor} | 毎月 ${fc.isMonthEnd ? "末日" : "${fc.payDay}日"} 引き落とし',
                                  style: TextStyle(fontSize: 11, color: palette.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: Icon(Icons.edit_outlined, size: 18, color: palette.textPrimary),
                                onPressed: () => _showFixedCostDialog(context, fc, isCorporate, palette),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.errorRed),
                                onPressed: () => fixedCostsNotifier.deleteFixedCost(fc.id),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. 勘定科目マスタ選択肢の追加・管理
        Card(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border, width: 1.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '📋 勘定科目マスタ管理',
                  style: TextStyle(
                    color: AppColors.flightOrange,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    fontFamily: 'Monospace',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: expenseSettings.categories.map((cat) {
                    return Chip(
                      label: Text(cat, style: TextStyle(fontSize: 12, color: palette.textPrimary)),
                      backgroundColor: palette.background,
                      deleteIcon: const Icon(Icons.cancel, size: 14),
                      onDeleted: expenseSettings.categories.length > 1
                          ? () => settingsNotifier.removeCategory(cat)
                          : null,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newCategoryController,
                        style: TextStyle(fontSize: 12, color: palette.textPrimary),
                        decoration: InputDecoration(
                          hintText: '新しい勘定科目名',
                          isDense: true,
                          filled: true,
                          fillColor: palette.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
                      onPressed: () {
                        final cat = _newCategoryController.text.trim();
                        if (cat.isNotEmpty) {
                          settingsNotifier.addCategory(cat);
                          _newCategoryController.clear();
                        }
                      },
                      child: const Text('追加', style: TextStyle(color: Colors.white)),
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

  void _showFixedCostDialog(
    BuildContext context,
    FixedCostRecord? initial,
    bool isCorporate,
    AppThemePalette palette,
  ) {
    final titleCtrl = TextEditingController(text: initial?.title ?? '');
    final amountCtrl = TextEditingController(text: initial?.amount.toStringAsFixed(0) ?? '');
    final vendorCtrl = TextEditingController(text: initial?.vendor ?? '');
    final invoiceCtrl = TextEditingController(text: initial?.invoiceNumber ?? '');
    final payDayCtrl = TextEditingController(text: (initial?.payDay ?? 25).toString());
    bool isMonthEnd = initial?.isMonthEnd ?? false;
    bool defaultReimbursable = initial?.defaultIsReimbursable ?? false;
    String category = initial?.category ?? '地代家賃';

    final expenseSettings = ref.read(expenseSettingsProvider);
    final fixedCostsNotifier = ref.read(fixedCostsProvider.notifier);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: palette.card,
              title: Text(
                initial == null ? '🏢 定額固定費マスタ追加' : '✏️ 定額固定費マスタ編集',
                style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      style: TextStyle(color: palette.textPrimary),
                      decoration: InputDecoration(
                        labelText: '件名・摘要 (例: 事務所家賃)',
                        labelStyle: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: palette.textPrimary, fontFamily: 'Monospace'),
                      decoration: InputDecoration(
                        labelText: '金額 (税込¥)',
                        labelStyle: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    TextField(
                      controller: vendorCtrl,
                      style: TextStyle(color: palette.textPrimary),
                      decoration: InputDecoration(
                        labelText: '支払先 (例: ○○不動産)',
                        labelStyle: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      value: expenseSettings.categories.contains(category)
                          ? category
                          : expenseSettings.categories.first,
                      dropdownColor: palette.card,
                      items: expenseSettings.categories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c, style: TextStyle(color: palette.textPrimary))))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => category = val);
                      },
                      decoration: InputDecoration(
                        labelText: '勘定科目',
                        labelStyle: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    TextField(
                      controller: invoiceCtrl,
                      style: TextStyle(color: palette.textPrimary, fontFamily: 'Monospace'),
                      decoration: InputDecoration(
                        labelText: 'インボイスNo (T13桁・任意)',
                        labelStyle: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: payDayCtrl,
                            enabled: !isMonthEnd,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: palette.textPrimary, fontFamily: 'Monospace'),
                            decoration: InputDecoration(
                              labelText: '毎月引き落とし日 (1-31)',
                              labelStyle: TextStyle(color: palette.textSecondary),
                            ),
                          ),
                        ),
                        Checkbox(
                          value: isMonthEnd,
                          activeColor: AppColors.flightOrange,
                          onChanged: (val) {
                            setDialogState(() => isMonthEnd = val ?? false);
                          },
                        ),
                        Text('当月末日', style: TextStyle(fontSize: 12, color: palette.textPrimary)),
                      ],
                    ),
                    if (isCorporate)
                      SwitchListTile(
                        title: Text('自動起票時要精算 (役員立替)', style: TextStyle(fontSize: 12, color: palette.textPrimary)),
                        value: defaultReimbursable,
                        activeColor: AppColors.flightOrange,
                        onChanged: (val) {
                          setDialogState(() => defaultReimbursable = val);
                        },
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange),
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    final amt = double.tryParse(amountCtrl.text) ?? 0.0;
                    if (title.isEmpty || amt <= 0) return;

                    final id = initial?.id ?? 'FIX-${DateTime.now().millisecondsSinceEpoch}';
                    final record = FixedCostRecord(
                      id: id,
                      title: title,
                      amount: amt,
                      category: category,
                      vendor: vendorCtrl.text.trim(),
                      invoiceNumber: invoiceCtrl.text.trim(),
                      payDay: int.tryParse(payDayCtrl.text) ?? 25,
                      isMonthEnd: isMonthEnd,
                      defaultIsReimbursable: isCorporate ? defaultReimbursable : false,
                      createdAt: initial?.createdAt,
                    );

                    await fixedCostsNotifier.saveFixedCost(record);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('保存', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
