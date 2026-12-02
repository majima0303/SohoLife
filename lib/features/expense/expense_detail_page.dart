import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../settings/settings_provider.dart';
import 'expense_model.dart';
import 'expense_provider.dart';
import 'expense_quick_sheet.dart';

/// 📸 経費詳細画面 (ExpenseDetailPage)
///
/// `spec_expense.md` (Ver 3.0) 確定仕様に100%準拠。
/// - ナビゲーションバー: すりガラスブラー (BackdropFilter), 右上に [ ＋ 経費登録 ]
/// - 月度切替 ＆ 月次KPIサマリーカード: 今月経費合計・未精算立替・消費税内訳 (10%/8%)
/// - 1人法人モード時の未精算立替一括消込アクション
/// - 日別経費明細リスト: 科目バッジ, 支払先, 税込金額 (Monospace), 証憑アイコン, 不備バッジ
class ExpenseDetailPage extends ConsumerStatefulWidget {
  const ExpenseDetailPage({super.key});

  @override
  ConsumerState<ExpenseDetailPage> createState() => _ExpenseDetailPageState();
}

class _ExpenseDetailPageState extends ConsumerState<ExpenseDetailPage> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final expenseMap = ref.watch(expenseProvider);
    final settingsState = ref.watch(settingsProvider);
    final isCorporate = settingsState.businessMode == BusinessMode.corporate;
    final palette = AppThemePalette.fromMode(settingsState.themeMode);

    final year = _selectedMonth.year;
    final month = _selectedMonth.month;

    // 選択月の明細フィルター (発生日降順)
    final monthlyExpenses = expenseMap.values.where((e) {
      return e.date.year == year && e.date.month == month;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    // 今月KPI集計
    final totalAmount = monthlyExpenses.fold(0.0, (sum, e) => sum + e.amount);
    final totalTax10 = monthlyExpenses
        .where((e) => (e.taxRate - 0.10).abs() < 0.001)
        .fold(0.0, (sum, e) => sum + e.taxAmount);
    final totalTax8 = monthlyExpenses
        .where((e) => (e.taxRate - 0.08).abs() < 0.001)
        .fold(0.0, (sum, e) => sum + e.taxAmount);

    final unsettledExpenses = monthlyExpenses
        .where((e) => isCorporate && e.isReimbursable && !e.isSettled)
        .toList();
    final unsettledAmount =
        unsettledExpenses.fold(0.0, (sum, e) => sum + e.amount);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: AppBar(
              backgroundColor: palette.card.withOpacity(0.85),
              elevation: 0,
              title: Text(
                '📸 経費詳細 // ${year}年${month.toString().padLeft(2, '0')}月度',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontFamily: 'Monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.add_rounded, color: AppColors.flightOrange),
                  tooltip: '新規経費登録',
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => const ExpenseQuickSheet(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 月度切替ヘッダー
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left_rounded, color: palette.textPrimary),
                  onPressed: () {
                    setState(() {
                      _selectedMonth =
                          DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
                    });
                  },
                ),
                Text(
                  DateFormat('yyyy年MM月度').format(_selectedMonth),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.chevron_right_rounded, color: palette.textPrimary),
                  onPressed: () {
                    setState(() {
                      _selectedMonth =
                          DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 月次KPIカード
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildKpiTile(
                        palette: palette,
                        label: '今月経費合計',
                        value: '¥${NumberFormat('#,###').format(totalAmount)}',
                        color: AppColors.flightOrange,
                      ),
                      if (isCorporate)
                        _buildKpiTile(
                          palette: palette,
                          label: '未精算立替額',
                          value: '¥${NumberFormat('#,###').format(unsettledAmount)}',
                          color: unsettledAmount > 0
                              ? AppColors.warningOrange
                              : palette.textSecondary,
                        ),
                    ],
                  ),
                  Divider(color: palette.border, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildKpiTile(
                        palette: palette,
                        label: '10%消費税額',
                        value: '¥${NumberFormat('#,###').format(totalTax10)}',
                        color: palette.textPrimary,
                      ),
                      _buildKpiTile(
                        palette: palette,
                        label: '8%軽減税率額',
                        value: '¥${NumberFormat('#,###').format(totalTax8)}',
                        color: palette.textPrimary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 1人法人モード時: 一括精算消込ボタン
            if (isCorporate && unsettledExpenses.isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _showBatchSettleDialog(
                    context,
                    unsettledExpenses,
                    unsettledAmount,
                    palette,
                  ),
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                  label: Text(
                    '未精算立替経費 (${unsettledExpenses.length}件 / ¥${NumberFormat('#,###').format(unsettledAmount)}) を一括消込',
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 日別経費明細一覧
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '📋 経費明細一覧 (${monthlyExpenses.length}件)',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontFamily: 'Monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (monthlyExpenses.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 40, color: palette.textSecondary),
                    const SizedBox(height: 8),
                    Text(
                      '該当月度の経費データはありません。',
                      style: TextStyle(color: palette.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              )
            else
              ...monthlyExpenses.map((rec) {
                final dateStr = DateFormat('MM/dd (E)', 'ja_JP').format(rec.date);
                final isInvalidInvoice = !rec.isValidInvoiceNumber;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isInvalidInvoice ? AppColors.flightOrange : palette.border,
                      width: isInvalidInvoice ? 1.2 : 1.0,
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              dateStr,
                              style: TextStyle(
                                fontFamily: 'Monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.flightOrange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                rec.category,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.flightOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '¥${NumberFormat('#,###').format(rec.amount)}',
                          style: TextStyle(
                            fontFamily: 'Monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${rec.vendor.isNotEmpty ? rec.vendor : rec.title} ${rec.memo != null ? "(${rec.memo})" : ""}',
                              style: TextStyle(color: palette.textSecondary, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Row(
                            children: [
                              if (rec.receiptBase64 != null)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(Icons.attach_file_rounded, size: 14, color: AppColors.successGreen),
                                ),
                              if (isInvalidInvoice)
                                Container(
                                  margin: const EdgeInsets.only(right: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.flightOrange.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: const Text('T番号不備', style: TextStyle(fontSize: 9, color: AppColors.flightOrange)),
                                ),
                              if (isCorporate && rec.isReimbursable)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: rec.isSettled
                                        ? AppColors.successGreen.withOpacity(0.2)
                                        : AppColors.warningOrange.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    rec.isSettled ? '精算済' : '未精算',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: rec.isSettled ? AppColors.successGreen : AppColors.warningOrange,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: palette.textSecondary, size: 18),
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => ExpenseQuickSheet(initialRecord: rec),
                      );
                    },
                  ),
                );
              }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiTile({
    required AppThemePalette palette,
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(color: palette.textSecondary, fontSize: 11, fontFamily: 'Monospace'),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontFamily: 'Monospace',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    );
  }

  void _showBatchSettleDialog(
    BuildContext context,
    List<ExpenseRecord> unsettledList,
    double totalAmt,
    AppThemePalette palette,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.card,
        title: Text('立替経費の一括精算消込', style: TextStyle(color: palette.textPrimary, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '対象月度の未精算個人立替経費 (${unsettledList.length}件) を個別消込します。',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('合計消込額:', style: TextStyle(fontSize: 12, fontFamily: 'Monospace')),
                  Text(
                    '¥${NumberFormat('#,###').format(totalAmt)}',
                    style: const TextStyle(
                      fontFamily: 'Monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.successGreen,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('キャンセル', style: TextStyle(color: palette.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.successGreen),
            onPressed: () {
              final targetIds = unsettledList.map((e) => e.id).toList();
              ref.read(expenseProvider.notifier).batchSettleReimbursableExpenses(
                    settlementMethod: 'individual',
                    settlementDate: DateTime.now(),
                  );
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('未精算経費 ${unsettledList.length}件 の消込を完了しました'),
                  backgroundColor: AppColors.successGreen,
                ),
              );
            },
            child: const Text('消込実行', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
