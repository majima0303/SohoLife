import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'sales_model.dart';
import 'sales_provider.dart';

/// 💰 販売・売上登録 ＆ 編集モーダルシート (SalesQuickSheet)
///
/// `spec_sales-v4.md` 確定仕様に100%準拠。
/// - 見積・売上明細の新規登録および既存修正
/// - 複数明細行 (SalesItem) の追加・削除・出精値引き (マイナス行)
/// - 外税/内税切替、税率別消費税端数集計、純税抜ベース源泉徴収税自動天引き試算
/// - 取引先マスタ連動 (またはスポット宛先手入力)
/// - 編集モード (widget.initialRecord != null) 時の [保存して次を入力] ボタン自動非活性化
class SalesQuickSheet extends ConsumerStatefulWidget {
  final SalesRecord? initialRecord;

  const SalesQuickSheet({super.key, this.initialRecord});

  @override
  ConsumerState<SalesQuickSheet> createState() => _SalesQuickSheetState();
}

class _SalesQuickSheetState extends ConsumerState<SalesQuickSheet> {
  late TextEditingController _titleController;
  late TextEditingController _spotClientNameController;
  late TextEditingController _spotDeptController;
  late TextEditingController _spotContactController;
  late TextEditingController _memoController;

  late String _selectedClientId;
  late SalesStatus _selectedStatus;
  late TaxCalculationMode _taxMode;
  late DateTime _issueDate;
  late DateTime _expectedPayDate;
  late String _billingMonth;

  List<SalesItem> _items = [];

  @override
  void initState() {
    super.initState();
    final rec = widget.initialRecord;

    _titleController = TextEditingController(text: rec?.title ?? '');
    _spotClientNameController = TextEditingController(text: rec?.clientSnapshot.clientName ?? '');
    _spotDeptController = TextEditingController(text: rec?.clientSnapshot.departmentName ?? '');
    _spotContactController = TextEditingController(text: rec?.clientSnapshot.contactPerson ?? '');
    _memoController = TextEditingController(text: rec?.memo ?? '');

    _selectedClientId = rec?.clientId ?? 'spot';
    _selectedStatus = rec?.salesStatus ?? SalesStatus.estimated;
    _taxMode = rec?.taxMode ?? TaxCalculationMode.taxExcluded;
    _issueDate = rec?.issueDate ?? DateTime.now();
    _expectedPayDate = rec?.expectedPayDate ?? DateTime.now().add(const Duration(days: 30));
    _billingMonth = rec?.billingMonth ?? DateFormat('yyyy-MM').format(DateTime.now());

    if (rec != null && rec.items.isNotEmpty) {
      _items = rec.items.map((i) => i.copyWith()).toList();
    } else {
      _items = [
        SalesItem(
          id: 'ITEM-1',
          itemName: 'システム開発・コンサルティング業務',
          quantity: 1.0,
          unit: '式',
          unitPrice: 300000.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _spotClientNameController.dispose();
    _spotDeptController.dispose();
    _spotContactController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  void _addItem() {
    setState(() {
      _items.add(
        SalesItem(
          id: 'ITEM-\${DateTime.now().millisecondsSinceEpoch}',
          itemName: '新規作業項目',
          quantity: 1.0,
          unit: '式',
          unitPrice: 50000.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: false,
        ),
      );
    });
  }

  void _removeItem(int index) {
    if (_items.length <= 1) return;
    setState(() {
      _items.removeAt(index);
    });
  }

  /// 勤怠工数からの自動引用アクション
  void _importAttendanceHours() {
    // 勤怠工数引用の擬似連携処理 (160時間 * @5,000円)
    setState(() {
      _items.add(
        SalesItem(
          id: 'ITEM-ATT-\${DateTime.now().millisecondsSinceEpoch}',
          itemName: '勤怠月間実績工数分 (160.0h)',
          quantity: 160.0,
          unit: '時間',
          unitPrice: 5000.0,
          taxCategory: SalesTaxCategory.standard10,
          isWithholdingTarget: true,
        ),
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('勤怠モジュールから月間工数を引用追加しました')),
    );
  }

  void _save({required bool keepForNext}) {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('案件・件名を入力してください')),
      );
      return;
    }

    final salesSettings = ref.read(salesSettingsProvider);
    final isEditing = widget.initialRecord != null;

    ClientSnapshot clientSnapshot;
    if (_selectedClientId == 'spot' || _selectedClientId.isEmpty) {
      clientSnapshot = ClientSnapshot(
        clientId: 'spot',
        clientName: _spotClientNameController.text.trim().isEmpty
            ? 'スポット取引先'
            : _spotClientNameController.text.trim(),
        departmentName: _spotDeptController.text.trim(),
        contactPerson: _spotContactController.text.trim(),
      );
    } else {
      final preset = salesSettings.clientPresets.firstWhere(
        (c) => c.id == _selectedClientId,
        orElse: () => ClientPreset(id: _selectedClientId, name: '既存取引先'),
      );
      clientSnapshot = ClientSnapshot(
        clientId: preset.id,
        clientName: preset.name,
        departmentName: preset.departmentName,
        contactPerson: preset.contactPerson,
        honorific: preset.honorific,
        postalCode: preset.postalCode,
        address: preset.address,
        email: preset.email,
      );
    }

    final recordId = isEditing
        ? widget.initialRecord!.id
        : '\${salesSettings.autoPrefix}\${DateFormat(''yyyyMMdd'').format(_issueDate)}-\${DateTime.now().millisecondsSinceEpoch % 1000}';

    final newRecord = SalesRecord(
      id: recordId,
      displayCode: recordId,
      clientId: _selectedClientId,
      clientSnapshot: clientSnapshot,
      title: title,
      items: _items,
      taxMode: _taxMode,
      billingMonth: _billingMonth,
      issueDate: _issueDate,
      expectedPayDate: _expectedPayDate,
      salesStatus: _selectedStatus,
      memo: _memoController.text.trim().isEmpty ? null : _memoController.text.trim(),
      issuerSnapshot: salesSettings.createIssuerSnapshot(),
    );

    ref.read(salesProvider.notifier).saveSalesRecord(newRecord);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEditing ? '販売明細を更新しました' : '販売明細を保存しました (\${newRecord.displayCode})',
        ),
      ),
    );

    if (keepForNext && !isEditing) {
      setState(() {
        _titleController.clear();
        _memoController.clear();
        _items = [
          SalesItem(
            id: 'ITEM-1',
            itemName: 'システム開発・コンサルティング業務',
            quantity: 1.0,
            unit: '式',
            unitPrice: 300000.0,
            taxCategory: SalesTaxCategory.standard10,
            isWithholdingTarget: true,
          ),
        ];
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final salesSettings = ref.watch(salesSettingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);
    final isEditing = widget.initialRecord != null;

    final subtotal = SalesRecord.calculateSubtotal(_items, _taxMode);
    final taxAmount = SalesRecord.calculateTaxAmount(_items, _taxMode);
    final withholding = SalesRecord.calculateWithholdingTaxAmount(_items, _taxMode);
    final totalClaim = SalesRecord.calculateTotalClaim(_items, _taxMode);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: palette.card.withOpacity(0.96),
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // iOS モーダルノッチグラブ
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // タイトルバー
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.receipt_long_rounded, color: AppColors.flightOrange, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          isEditing ? '💰 販売明細の編集' : '💰 見積・売上登録',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Divider(color: palette.border, height: 16),

                // 1. 件名 ＆ ステータス選択
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _titleController,
                        style: TextStyle(color: palette.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: '件名・案件タイトル *',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<SalesStatus>(
                        value: _selectedStatus,
                        style: TextStyle(color: palette.textPrimary, fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'ステータス',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: SalesStatus.values.map((s) {
                          return DropdownMenuItem(
                            value: s,
                            child: Text(s.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedStatus = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 2. 取引先選択 (マスタ選択 or スポット)
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: salesSettings.clientPresets.any((c) => c.id == _selectedClientId)
                            ? _selectedClientId
                            : 'spot',
                        style: TextStyle(color: palette.textPrimary, fontSize: 12),
                        decoration: InputDecoration(
                          labelText: '取引先選択',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: [
                          const DropdownMenuItem(value: 'spot', child: Text('＋ スポット取引先 (手入力)')),
                          ...salesSettings.clientPresets.where((c) => !c.isDeleted).map((c) {
                            return DropdownMenuItem(value: c.id, child: Text(c.name));
                          }),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedClientId = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.flightOrange),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      ),
                      onPressed: _importAttendanceHours,
                      icon: const Icon(Icons.access_time_rounded, size: 16, color: AppColors.flightOrange),
                      label: const Text(
                        '工数引用',
                        style: TextStyle(fontSize: 11, color: AppColors.flightOrange, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),

                if (_selectedClientId == 'spot') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _spotClientNameController,
                    style: TextStyle(color: palette.textPrimary, fontSize: 12),
                    decoration: InputDecoration(
                      labelText: 'スポット取引先名',
                      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 11),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // 3. 発行日 / 入金予定日 / 税計算モード
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('請求・見積日:', style: TextStyle(color: palette.textSecondary, fontSize: 10)),
                          const SizedBox(height: 2),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: palette.border),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            ),
                            onPressed: () async {
                              final dt = await showDatePicker(
                                context: context,
                                initialDate: _issueDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2030),
                              );
                              if (dt != null) {
                                setState(() {
                                  _issueDate = dt;
                                  _billingMonth = DateFormat('yyyy-MM').format(dt);
                                });
                              }
                            },
                            child: Text(
                              DateFormat('yyyy/MM/dd').format(_issueDate),
                              style: TextStyle(fontSize: 11, color: palette.textPrimary, fontFamily: 'Monospace'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('入金予定日:', style: TextStyle(color: palette.textSecondary, fontSize: 10)),
                          const SizedBox(height: 2),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: palette.border),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            ),
                            onPressed: () async {
                              final dt = await showDatePicker(
                                context: context,
                                initialDate: _expectedPayDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2030),
                              );
                              if (dt != null) {
                                setState(() => _expectedPayDate = dt);
                              }
                            },
                            child: Text(
                              DateFormat('yyyy/MM/dd').format(_expectedPayDate),
                              style: TextStyle(fontSize: 11, color: palette.textPrimary, fontFamily: 'Monospace'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<TaxCalculationMode>(
                        value: _taxMode,
                        style: TextStyle(color: palette.textPrimary, fontSize: 11),
                        decoration: InputDecoration(
                          labelText: '税モード',
                          labelStyle: TextStyle(color: palette.textSecondary, fontSize: 10),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: TaxCalculationMode.values.map((m) {
                          return DropdownMenuItem(value: m, child: Text(m.label));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _taxMode = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 4. 複数明細行セクション (SalesItem)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '📋 明細品目リスト (\${_items.length}件)',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _addItem,
                      icon: const Icon(Icons.add_rounded, size: 16, color: AppColors.flightOrange),
                      label: const Text('行追加', style: TextStyle(color: AppColors.flightOrange, fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _items.length,
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.background.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border, width: 0.8),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: TextFormField(
                                  initialValue: item.itemName,
                                  style: TextStyle(color: palette.textPrimary, fontSize: 12),
                                  decoration: const InputDecoration(
                                    labelText: '品目名・摘要',
                                    isDense: true,
                                  ),
                                  onChanged: (val) {
                                    _items[index] = item.copyWith(itemName: val);
                                    setState(() {});
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: item.unitPrice.toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                                  decoration: const InputDecoration(
                                    labelText: '単価 (値引きは-)',
                                    isDense: true,
                                  ),
                                  onChanged: (val) {
                                    final p = double.tryParse(val) ?? 0.0;
                                    _items[index] = item.copyWith(unitPrice: p);
                                    setState(() {});
                                  },
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline_rounded, color: Colors.redAccent, size: 18),
                                onPressed: () => _removeItem(index),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  initialValue: item.quantity.toString(),
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(color: palette.textPrimary, fontSize: 11),
                                  decoration: const InputDecoration(labelText: '数量', isDense: true),
                                  onChanged: (val) {
                                    final q = double.tryParse(val) ?? 1.0;
                                    _items[index] = item.copyWith(quantity: q);
                                    setState(() {});
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 2,
                                child: DropdownButtonFormField<SalesTaxCategory>(
                                  value: item.taxCategory,
                                  style: TextStyle(color: palette.textPrimary, fontSize: 11),
                                  decoration: const InputDecoration(labelText: '税率', isDense: true),
                                  items: SalesTaxCategory.values.map((tc) {
                                    return DropdownMenuItem(value: tc, child: Text(tc.label));
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      _items[index] = item.copyWith(taxCategory: val);
                                      setState(() {});
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Row(
                                children: [
                                  Checkbox(
                                    value: item.isWithholdingTarget,
                                    activeColor: AppColors.flightOrange,
                                    onChanged: (val) {
                                      _items[index] = item.copyWith(isWithholdingTarget: val ?? false);
                                      setState(() {});
                                    },
                                  ),
                                  Text('源泉徴収', style: TextStyle(fontSize: 10, color: palette.textSecondary)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),

                // 5. リアルタイム小計・税額サマリー
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.flightOrange.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.flightOrange.withOpacity(0.3)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('税抜小計:', style: TextStyle(color: palette.textSecondary, fontSize: 11)),
                          Text(
                            '¥\${NumberFormat(''#,###'').format(subtotal)}',
                            style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('消費税額 (\${_taxMode.label}):', style: TextStyle(color: palette.textSecondary, fontSize: 11)),
                          Text(
                            '¥\${NumberFormat(''#,###'').format(taxAmount)}',
                            style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                          ),
                        ],
                      ),
                      if (withholding > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('源泉徴収税予定額 (天引き):', style: const TextStyle(color: AppColors.flightOrange, fontSize: 11)),
                            Text(
                              '-¥\${NumberFormat(''#,###'').format(withholding)}',
                              style: const TextStyle(color: AppColors.flightOrange, fontSize: 12, fontFamily: 'Monospace', fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('最終差引請求額:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          Text(
                            '¥\${NumberFormat(''#,###'').format(totalClaim)}',
                            style: const TextStyle(
                              color: AppColors.flightOrange,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              fontFamily: 'Monospace',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 6. アクションボタン (保存して閉じる / 保存して次を入力)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: isEditing ? palette.border : AppColors.flightOrange,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: isEditing ? null : () => _save(keepForNext: true),
                        child: Text(
                          '保存して次を入力',
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            color: isEditing
                                ? palette.textSecondary.withOpacity(0.5)
                                : AppColors.flightOrange,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.flightOrange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _save(keepForNext: false),
                        child: Text(
                          isEditing ? '変更内容を更新' : '保存して閉じる',
                          style: const TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
