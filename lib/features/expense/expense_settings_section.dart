import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/soho_theme_extension.dart';
import '../../core/utils/record_helper.dart';
import '../../core/vault/local_device_settings_storage.dart';
import '../../core/widgets/soho_confirm_delete_dialog.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../../core/widgets/soho_common_widgets.dart' show sohoInputDecoration;

import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';

/// 経費モジュール専用設定セクション (ExpenseSettingsSection - spec_expense-v8.md 準拠)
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
    final expensesMap = ref.watch(expenseProvider);
    final (:palette, :typo, settings: appSettings) = ref.watchSohoTheme(
      context,
    );
    final isCorporate = appSettings.businessMode == BusinessMode.corporate;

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
                Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18, color: palette.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '基本識別 ＆ 優先精算設定',
                        style: typo.bodyMedium.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('自動採番プレフィックス', style: typo.caption),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: _prefixController,
                            style: typo.bodyMedium.copyWith(
                              color: palette.primary,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Monospace',
                            ),
                            decoration: sohoInputDecoration(palette, typo),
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
                            Text('優先精算モード', style: typo.caption),
                            const SizedBox(height: 4),
                            SegmentedButton<String>(
                              segments: [
                                ButtonSegment(
                                  value: 'payroll',
                                  label: Text('給与同時', style: typo.caption),
                                ),
                                ButtonSegment(
                                  value: 'individual',
                                  label: Text('個別', style: typo.caption),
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

        // 2. Gemini APIキー設定 ＆ 接続テスト
        GeminiOcrSettingsCard(palette: palette),
        const SizedBox(height: 14),

        // 3. 定額固定費マスタ管理 (自動起票元)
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
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.business_rounded,
                            size: 18,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '定額固定費マスタ (自動起票設定)',
                              style: typo.bodyMedium.copyWith(
                                color: palette.primary,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Monospace',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),

                    IconButton(
                      icon: Icon(
                        Icons.add_circle_outline,
                        color: palette.primary,
                        size: 22,
                      ),
                      onPressed: () => _showFixedCostSheet(
                        context,
                        null,
                        isCorporate,
                        palette,
                        typo,
                      ),
                    ),
                  ],
                ),
                if (!isCorporate)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '※家事按分が必要な固定費は、事業割合計算後の金額でマスタ登録してください。',
                      style: typo.caption,
                    ),
                  ),
                if (fixedCostsMap.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '登録済みの固定費マスタはありません。[＋] から登録できます。',
                      style: typo.bodySmall,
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
                                  style: typo.bodyMedium.copyWith(
                                    color: palette.primary,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'Monospace',
                                  ),
                                ),
                                Text(
                                  '${fc.displayCode} | ${fc.category} | ${fc.vendor} | 毎月 ${fc.isMonthEnd ? "末日" : "${fc.payDay}日"} 引落',
                                  style: typo.caption,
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
                                  typo,
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: palette.critical,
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

        // 4. 勘定科目マスタ管理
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
                  children: [
                    Icon(
                      Icons.list_alt_rounded,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '勘定科目マスタ管理 (参照整合性ガード付き)',
                        style: typo.bodyMedium.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                Text(
                  '※使用実績のある科目は誤消去防止のため物理削除がロックされます。非表示切り替えを活用してください。',
                  style: typo.caption,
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
                        style: typo.bodySmall.copyWith(
                          color: isHidden
                              ? palette.textSecondary
                              : palette.textPrimary,
                          decoration: isHidden
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      selected: !isHidden,
                      selectedColor: palette.primary.withValues(alpha: 0.2),
                      backgroundColor: palette.background,
                      side: BorderSide(
                        color: !isHidden
                            ? palette.primary.withValues(alpha: 0.5)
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
                          : Icon(
                              Icons.visibility_outlined,
                              size: 14,
                              color: palette.primary,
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
                          : Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: palette.critical,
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                        decoration: sohoInputDecoration(
                          palette,
                          typo,
                          hintText: '新しい勘定科目名を追加',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                      ),
                      onPressed: () {
                        final cat = _newCategoryController.text.trim();
                        if (cat.isNotEmpty) {
                          settingsNotifier.addCategory(cat);
                          _newCategoryController.clear();
                        }
                      },
                      child: Text(
                        '追加',
                        style: typo.bodySmall.copyWith(
                          color: palette.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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
    SohoTypography typo,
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

    showSohoAdaptiveSheet(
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
                  Row(
                    children: [
                      Icon(
                        initial == null
                            ? Icons.business_rounded
                            : Icons.edit_rounded,
                        size: 18,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          initial == null ? '定額固定費マスタ追加' : '定額固定費マスタ編集',
                          style: typo.titleMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    style: typo.bodySmall.copyWith(color: palette.textPrimary),
                    decoration: sohoInputDecoration(
                      palette,
                      typo,
                      labelText: '件名・摘要 (例: 事務所家賃)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.right,
                    style: typo.bodySmall.copyWith(
                      color: palette.textPrimary,
                      fontFamily: 'Monospace',
                    ),
                    decoration: sohoInputDecoration(
                      palette,
                      typo,
                      labelText: '金額 (税込¥)',
                      prefixText: '¥ ',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: vendorCtrl,
                    style: typo.bodySmall.copyWith(color: palette.textPrimary),
                    decoration: sohoInputDecoration(
                      palette,
                      typo,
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
                    style: typo.bodySmall.copyWith(color: palette.textPrimary),
                    items: expenseSettings.categories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              style: typo.bodySmall.copyWith(
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => category = val);
                    },
                    decoration: sohoInputDecoration(
                      palette,
                      typo,
                      labelText: '勘定科目',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: invoiceCtrl,
                    style: typo.bodySmall.copyWith(
                      color: palette.textPrimary,
                      fontFamily: 'Monospace',
                    ),
                    decoration: sohoInputDecoration(
                      palette,
                      typo,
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
                          style: typo.bodySmall.copyWith(
                            color: isMonthEnd
                                ? palette.textSecondary
                                : palette.textPrimary,
                            fontFamily: 'Monospace',
                          ),
                          decoration: sohoInputDecoration(
                            palette,
                            typo,
                            labelText: isMonthEnd
                                ? '毎月引落日 (当月末日)'
                                : '毎月引落日 (1-31)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Checkbox(
                        value: isMonthEnd,
                        activeColor: palette.primary,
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
                        style: typo.bodySmall.copyWith(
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
                        style: typo.bodySmall.copyWith(
                          color: palette.textPrimary,
                        ),
                      ),
                      value: defaultReimbursable,
                      activeTrackColor: palette.primary,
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
                          style: typo.bodySmall.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: palette.onPrimary,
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
                        child: Text(
                          '保存',
                          style: typo.bodySmall.copyWith(
                            color: palette.onPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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

/// Gemini APIキー設定 ＆ 接続テストカード
class GeminiOcrSettingsCard extends ConsumerStatefulWidget {
  final AppThemePalette palette;

  const GeminiOcrSettingsCard({super.key, required this.palette});

  @override
  ConsumerState<GeminiOcrSettingsCard> createState() =>
      _GeminiOcrSettingsCardState();
}

class _GeminiOcrSettingsCardState extends ConsumerState<GeminiOcrSettingsCard> {
  late final TextEditingController _apiKeyController;
  bool _obscureText = true;
  bool _isTesting = false;
  bool? _lastTestSuccess;
  String? _testResultMessage;

  @override
  void initState() {
    super.initState();
    final savedKey = ref.read(geminiApiKeyProvider);
    _apiKeyController = TextEditingController(text: savedKey);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  /// 利用可能なGeminiモデルを自動取得して疎通テスト
  Future<void> _testConnection() async {
    final key = _apiKeyController.text.trim();
    if (key.isEmpty) {
      setState(() {
        _lastTestSuccess = false;
        _testResultMessage = 'APIキーを入力してください';
      });
      return;
    }

    await ref.read(geminiApiKeyProvider.notifier).saveApiKey(key);

    setState(() {
      _isTesting = true;
      _testResultMessage = null;
    });

    try {
      const host =
          'generativelanguage.'
          'googleapis.com';
      final listUri = Uri.https(host, '/v1beta/models', {'key': key});
      final listRes = await http
          .get(listUri)
          .timeout(const Duration(seconds: 12));

      if (!mounted) return;

      if (listRes.statusCode != 200) {
        String errorDetail = 'HTTP ${listRes.statusCode}';
        try {
          final body = jsonDecode(listRes.body);
          final msg = body['error']?['message'] as String?;
          if (msg != null && msg.isNotEmpty) errorDetail = msg;
        } catch (_) {}

        setState(() {
          _isTesting = false;
          _lastTestSuccess = false;
          _testResultMessage = '接続失敗: $errorDetail';
        });
        return;
      }

      final data = jsonDecode(listRes.body) as Map<String, dynamic>;
      final models = (data['models'] as List<dynamic>? ?? [])
          .map((m) => (m['name'] as String? ?? '').replaceFirst('models/', ''))
          .where((name) => name.contains('flash'))
          .toList();

      setState(() {
        _isTesting = false;
        _lastTestSuccess = true;
        _testResultMessage = models.isNotEmpty
            ? '接続成功！利用可能モデル: ${models.take(3).join(', ')}'
            : '接続成功（APIキー有効）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        _lastTestSuccess = false;
        _testResultMessage = '通信エラー詳細: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemePalette palette = widget.palette;
    final fontScale = ref.watch(settingsProvider.select((s) => s.fontScale));
    final typo = SohoTypography(palette: palette, scale: fontScale);
    final String currentSavedKey = ref.watch(geminiApiKeyProvider);

    if (_apiKeyController.text.isEmpty && currentSavedKey.isNotEmpty) {
      _apiKeyController.text = currentSavedKey;
    }

    return Card(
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: palette.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '領収書OCR・Gemini API設定',
                      style: typo.bodyMedium.copyWith(
                        color: palette.primary,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Monospace',
                      ),
                    ),
                  ],
                ),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (currentSavedKey.isNotEmpty
                                ? palette.success
                                : palette.primary)
                            .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    currentSavedKey.isNotEmpty ? '設定済' : '未設定',
                    style: typo.badge.copyWith(
                      color: currentSavedKey.isNotEmpty
                          ? palette.success
                          : palette.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '※APIキーはこの端末のローカル領域のみに保存され、JSONバックアップには含まれません。',
              style: typo.caption,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureText,
              style: typo.bodyMedium.copyWith(
                color: palette.primary,
                fontWeight: FontWeight.bold,
                fontFamily: 'Monospace',
              ),
              decoration: InputDecoration(
                labelText: 'Gemini API Key (AIza...)',
                labelStyle: typo.bodySmall.copyWith(
                  color: palette.textSecondary,
                ),
                isDense: true,
                filled: true,
                fillColor: palette.background,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureText
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                  onPressed: () => setState(() => _obscureText = !_obscureText),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: palette.border),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                  ),
                  onPressed: _isTesting ? null : _testConnection,
                  icon: _isTesting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_rounded, size: 16),
                  label: Text(
                    _isTesting ? 'テスト中...' : '接続テスト',
                    style: typo.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: palette.onPrimary,
                  ),
                  onPressed: () async {
                    await ref
                        .read(geminiApiKeyProvider.notifier)
                        .saveApiKey(_apiKeyController.text);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Gemini APIキーを端末ローカルに保存しました'),
                        backgroundColor: palette.success,
                      ),
                    );
                  },
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: Text(
                    '保存',
                    style: typo.bodySmall.copyWith(
                      color: palette.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (_testResultMessage != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    _lastTestSuccess == true
                        ? Icons.check_circle_rounded
                        : Icons.error_outline_rounded,
                    size: 15,
                    color: _lastTestSuccess == true
                        ? palette.success
                        : palette.critical,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _testResultMessage!,
                      style: typo.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _lastTestSuccess == true
                            ? palette.success
                            : palette.critical,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
