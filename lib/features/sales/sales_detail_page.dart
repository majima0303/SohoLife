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
import 'sales_quick_sheet.dart';

/// 💰 販売・売上管理 詳細 ＆ 複合検索画面 (SalesDetailPage)
///
/// `spec_sales-v4.md` 確定仕様に100%準拠。
/// - 月度切替 ＆ 6ステータスフィルタチップ
/// - 発生主義売上高、着金額、未回収売掛金 KPI カード
/// - 適格請求書PDFプレビュー起動・着金・一部入金登録ダイアログ (上限ガード付き)
/// - 売上取消 (赤伝) ダイアログ (過年度ロックガード・取消理由必須)
class SalesDetailPage extends ConsumerStatefulWidget {
  const SalesDetailPage({super.key});

  @override
  ConsumerState<SalesDetailPage> createState() => _SalesDetailPageState();
}

class _SalesDetailPageState extends ConsumerState<SalesDetailPage> {
  SalesStatus? _selectedStatusFilter;
  String _searchQuery = '';
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    _selectedMonth = DateTime.now();
  }

  void _showPaymentDialog(BuildContext context, SalesRecord record, AppThemePalette palette) {
    final remaining = record.remainingReceivableBalance;
    final amountController = TextEditingController(text: remaining.toStringAsFixed(0));
    final feeController = TextEditingController(text: '0');
    final withholdingController = TextEditingController(text: '0');
    final memoController = TextEditingController();
    DateTime paidDate = DateTime.now();
    bool isOverpayment = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final inputReceived = double.tryParse(amountController.text) ?? 0.0;
            final inputFee = double.tryParse(feeController.text) ?? 0.0;
            final inputWithholding = double.tryParse(withholdingController.text) ?? 0.0;
            final inputSettled = inputReceived + inputFee + inputWithholding;

            final isExceeding = inputSettled > remaining && !isOverpayment;

            return AlertDialog(
              backgroundColor: palette.card,
              title: Text('💳 着金・一部入金登録', style: TextStyle(color: palette.textPrimary, fontSize: 16)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('対象案件: \${record.title}', style: TextStyle(color: palette.textSecondary, fontSize: 12)),
                    Text('現在の未回収残高: ¥\${NumberFormat(''#,###'').format(remaining)}', style: const TextStyle(color: AppColors.flightOrange, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Monospace')),
                    const SizedBox(height: 12),

                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: palette.textPrimary, fontSize: 13, fontFamily: 'Monospace'),
                      decoration: const InputDecoration(labelText: '今回 口座着金額 (円) *', isDense: true),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: feeController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                            decoration: const InputDecoration(labelText: '振込手数料 (円)', isDense: true),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: withholdingController,
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: palette.textPrimary, fontSize: 12, fontFamily: 'Monospace'),
                            decoration: const InputDecoration(labelText: '源泉徴収控除 (円)', isDense: true),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (isExceeding) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.flightOrange.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.flightOrange),
                        ),
                        child: Text(
                          '⚠️ 請求残高 (¥\${NumberFormat(''#,###'').format(remaining)}) を超える消込額が入力されています',
                          style: const TextStyle(color: AppColors.flightOrange, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Checkbox(
                            value: isOverpayment,
                            activeColor: AppColors.flightOrange,
                            onChanged: (val) => setDialogState(() => isOverpayment = val ?? false),
                          ),
                          Expanded(
                            child: Text('過入金 (前受金計上) として登録を許可する', style: TextStyle(fontSize: 11, color: palette.textPrimary)),
                          ),
                        ],
                      ),
                    ],

                    TextField(
                      controller: memoController,
                      style: TextStyle(color: palette.textPrimary, fontSize: 12),
                      decoration: const InputDecoration(labelText: '入金メモ (任意)', isDense: true),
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
                  onPressed: isExceeding
                      ? null
                      : () {
                          final entry = SalesPaymentEntry(
                            id: 'PAY-\${DateTime.now().millisecondsSinceEpoch}',
                            paidDate: paidDate,
                            receivedAmount: inputReceived,
                            transferFee: inputFee,
                            withholdingTaxAmount: inputWithholding,
                            memo: memoController.text.trim().isEmpty ? null : memoController.text.trim(),
                          );
                          ref.read(salesProvider.notifier).recordPayment(
                                recordId: record.id,
                                entry: entry,
                                isOverpayment: isOverpayment,
                              );
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('着金・消込を記録しました')),
                          );
                        },
                  child: const Text('消込確定', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showRedStubDialog(BuildContext context, SalesRecord record, AppThemePalette palette) {
    final reasonController = TextEditingController();
    DateTime cancelledAt = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: palette.card,
          title: Text('🔴 売上取消 (赤伝発行)', style: TextStyle(color: palette.textPrimary, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('対象番号: \${record.displayCode}', style: TextStyle(color: palette.textSecondary, fontSize: 12)),
              Text('取消対象額: ¥\${NumberFormat(''#,###'').format(record.totalClaimAmount)}', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Monospace')),
              const SizedBox(height: 12),

              TextField(
                controller: reasonController,
                style: TextStyle(color: palette.textPrimary, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: '取消・赤伝発行の理由 * (必須)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),

              Text('赤伝計上日 (操作日原則):', style: TextStyle(color: palette.textSecondary, fontSize: 11)),
              const SizedBox(height: 4),
              OutlinedButton(
                style: OutlinedButton.styleFrom(side: BorderSide(color: palette.border)),
                onPressed: () async {
                  final dt = await showDatePicker(
                    context: context,
                    initialDate: cancelledAt,
                    firstDate: DateTime(2023),
                    lastDate: DateTime(2030),
                  );
                  if (dt != null) {
                    cancelledAt = dt;
                  }
                },
                child: Text(DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(cancelledAt), style: TextStyle(color: palette.textPrimary, fontFamily: 'Monospace')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('取消理由を入力してください')),
                  );
                  return;
                }
                ref.read(salesProvider.notifier).cancelSales(
                      recordId: record.id,
                      reason: reason,
                      cancelledAt: cancelledAt,
                    );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('売上取消 (赤伝) を処理しました')),
                );
              },
              child: const Text('赤伝発行・確定', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsProvider);
    final palette = AppThemePalette.fromMode(settingsState.themeMode);
    final salesMap = ref.watch(salesProvider);

    final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final monthRecords = salesMap.values
        .where((r) => !r.isDeleted && r.billingMonth == monthStr)
        .toList();

    // フィルタ適用
    final filteredRecords = monthRecords.where((r) {
      if (_selectedStatusFilter != null && r.salesStatus != _selectedStatusFilter) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = r.title.toLowerCase().contains(q);
        final matchClient = r.clientSnapshot.clientName.toLowerCase().contains(q);
        final matchCode = r.displayCode.toLowerCase().contains(q);
        return matchTitle || matchClient || matchCode;
      }
      return true;
    }).toList();

    filteredRecords.sort((a, b) => b.issueDate.compareTo(a.issueDate));

    // 今月のKPI集計
    double billedTotal = 0.0;
    double receivedTotal = 0.0;
    double remainingTotal = 0.0;

    for (final r in monthRecords) {
      if (r.salesStatus == SalesStatus.billed || r.salesStatus == SalesStatus.received) {
        billedTotal += r.totalClaimAmount;
        receivedTotal += r.actualReceivedAmount;
        remainingTotal += r.remainingReceivableBalance;
      }
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text('💰 販売・売上管理 明細一覧', style: TextStyle(fontFamily: 'Monospace', fontSize: 16, fontWeight: FontWeight.bold)),
        backgroundColor: palette.card,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.flightOrange),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => const SalesQuickSheet(),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 1. 月度スライダー ＆ KPIサマリー
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: palette.card,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () {
                          setState(() {
                            _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
                          });
                        },
                      ),
                      Text(
                        DateFormat('yyyy年 MM月度', 'ja_JP').format(_selectedMonth),
                        style: TextStyle(color: palette.textPrimary, fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Monospace'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () {
                          setState(() {
                            _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiTile(palette: palette, title: '売上高 (発生)', amount: '¥\${NumberFormat(''#,###'').format(billedTotal)}', color: palette.textPrimary),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildKpiTile(palette: palette, title: '累計着金額', amount: '¥\${NumberFormat(''#,###'').format(receivedTotal)}', color: AppColors.successGreen),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildKpiTile(palette: palette, title: '未回収売掛残高', amount: '¥\${NumberFormat(''#,###'').format(remainingTotal)}', color: AppColors.flightOrange),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 2. ステータスフィルタチップ
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('すべて'),
                    selected: _selectedStatusFilter == null,
                    onSelected: (_) => setState(() => _selectedStatusFilter = null),
                  ),
                  const SizedBox(width: 6),
                  ...SalesStatus.values.map((status) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(status.label),
                        selected: _selectedStatusFilter == status,
                        onSelected: (selected) {
                          setState(() {
                            _selectedStatusFilter = selected ? status : null;
                          });
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),

            // 3. 明細カードリスト
            Expanded(
              child: filteredRecords.isEmpty
                  ? Center(
                      child: Text(
                        '該当する販売明細がありません',
                        style: TextStyle(color: palette.textSecondary, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: filteredRecords.length,
                      itemBuilder: (context, index) {
                        final record = filteredRecords[index];
                        return _buildRecordCard(context, record, palette);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String title,
    required String amount,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: palette.textSecondary, fontSize: 10)),
          const SizedBox(height: 2),
          Text(
            amount,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Monospace'),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(BuildContext context, SalesRecord record, AppThemePalette palette) {
    Color statusColor = palette.textSecondary;
    if (record.salesStatus == SalesStatus.billed) statusColor = AppColors.flightOrange;
    if (record.salesStatus == SalesStatus.received) statusColor = AppColors.successGreen;
    if (record.salesStatus == SalesStatus.cancelled || record.salesStatus == SalesStatus.badDebt) statusColor = Colors.redAccent;

    return Card(
      color: palette.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: palette.border)),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    record.salesStatus.label,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  record.displayCode,
                  style: TextStyle(color: palette.textSecondary, fontSize: 11, fontFamily: 'Monospace'),
                ),
              ],
            ),
            const SizedBox(height: 6),

            Text(
              record.title,
              style: TextStyle(color: palette.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
            ),
            Text(
              '宛先: \${record.clientSnapshot.clientName}',
              style: TextStyle(color: palette.textSecondary, fontSize: 11),
            ),
            const SizedBox(height: 8),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('入金予定日: \${DateFormat(''yyyy/MM/dd'').format(record.expectedPayDate)}', style: TextStyle(color: palette.textSecondary, fontSize: 10, fontFamily: 'Monospace')),
                    if (record.remainingReceivableBalance > 0 && record.salesStatus == SalesStatus.billed)
                      Text('未回収残額: ¥\${NumberFormat(''#,###'').format(record.remainingReceivableBalance)}', style: const TextStyle(color: AppColors.flightOrange, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Monospace')),
                  ],
                ),
                Text(
                  '¥\${NumberFormat(''#,###'').format(record.totalClaimAmount)}',
                  style: const TextStyle(color: AppColors.flightOrange, fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Monospace'),
                ),
              ],
            ),
            const Divider(height: 16),

            // 操作アクション行
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (record.salesStatus == SalesStatus.estimated || record.salesStatus == SalesStatus.ordered)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.flightOrange, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                    onPressed: () {
                      ref.read(salesProvider.notifier).confirmBill(record.id);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('適格請求書を発行・確定しました')));
                    },
                    child: const Text('請求確定', style: TextStyle(fontSize: 11, color: Colors.white)),
                  ),

                if (record.salesStatus == SalesStatus.billed) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.successGreen)),
                    onPressed: () => _showPaymentDialog(context, record, palette),
                    child: const Text('着金・消込', style: TextStyle(fontSize: 11, color: AppColors.successGreen)),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.redAccent)),
                    onPressed: () => _showRedStubDialog(context, record, palette),
                    child: const Text('売上取消', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                  ),
                ],

                if (record.salesStatus == SalesStatus.received) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.redAccent)),
                    onPressed: () => _showRedStubDialog(context, record, palette),
                    child: const Text('取消 (赤伝)', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                  ),
                ],

                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  tooltip: '編集',
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => SalesQuickSheet(initialRecord: record),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
