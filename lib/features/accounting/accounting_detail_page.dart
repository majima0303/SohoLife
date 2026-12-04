import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/constants/module_type.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_glass_app_bar.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';
import 'accounting_provider.dart';
import 'annual_ledger_sheet.dart';
import 'manual_journal_sheet.dart';
import '../sales/sales_provider.dart';
import '../payroll/payroll_provider.dart';
import '../expense/expense_provider.dart';
import '../../core/presentation/soho_document_preview_page.dart';

/// 📒 会計・決算 詳細画面 (AccountingDetailPage: PL/BS・仕訳帳・総勘定元帳・CSV出力・年度末繰越)
class AccountingDetailPage extends ConsumerStatefulWidget {
  const AccountingDetailPage({super.key});

  @override
  ConsumerState<AccountingDetailPage> createState() =>
      _AccountingDetailPageState();
}

class _AccountingDetailPageState extends ConsumerState<AccountingDetailPage> {
  int _selectedTab = 0; // 0: PL/BS, 1: 仕訳帳, 2: 総勘定元帳
  String _searchQuery = '';
  String _selectedAccount = '普通預金';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshAccountingData();
    });
  }

  /// 最新の全業務データ（売上・経費・給与・会計設定・特例仕訳）と集計キャッシュを強制リフレッシュ
  Future<void> _refreshAccountingData() async {
    await ref.read(accountingSettingsProvider.notifier).load();
    await ref.read(manualJournalListProvider.notifier).load();
    await ref.read(salesRecordListProvider.notifier).loadRecords();
    await ref.read(expenseProvider.notifier).loadExpenses();
    await ref.read(payrollProvider.notifier).loadAll();

    ref.invalidate(fiscalYearLedgerEntriesProvider);
    ref.invalidate(fiscalYearFinancialStatementsProvider);
    ref.invalidate(fiscalYearPassbookRowsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.fromMode(
      ref.watch(settingsProvider.select((s) => s.themeMode)),
    );
    final fiscalYear = ref.watch(selectedAccountingFiscalYearProvider);
    final fiscalEndMonth = ref.watch(
      settingsProvider.select((s) => s.effectiveFiscalEndMonth),
    );
    final accSettings = ref.watch(accountingSettingsProvider);
    final statements = ref.watch(fiscalYearFinancialStatementsProvider);
    final entries = ref.watch(fiscalYearLedgerEntriesProvider);
    final manualJournals = ref.watch(manualJournalListProvider);
    final isCorporate = ref.watch(isCorporateBusinessModeProvider);
    final isTaxExcluded = ref.watch(effectiveIsTaxExcludedProvider);

    final isClosed = accSettings.isFiscalYearClosed(fiscalYear);
    final opening = accSettings.getOpeningBalanceForYear(fiscalYear);

    final filteredEntries = entries.where((e) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.debitAccount.toLowerCase().contains(q) ||
          e.creditAccount.toLowerCase().contains(q) ||
          e.description.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: SohoGlassAppBar(
        moduleType: ModuleType.accounting,
        title: '会計・決算管理',
        actions: [
          IconButton(
            icon: const Icon(
              Icons.menu_book_rounded,
              color: AppColors.flightOrange,
            ),
            tooltip: '12ヶ月通帳ビュー',
            onPressed: () async {
              await _refreshAccountingData();
              if (!context.mounted) return;
              Navigator.push(
                context,
                CupertinoPageRoute(builder: (_) => const AnnualLedgerSheet()),
              );
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.picture_as_pdf_rounded,
              color: AppColors.flightOrange,
            ),
            tooltip: 'PDF レポート出力',
            onPressed: () async {
              await _refreshAccountingData();
              if (!context.mounted) return;
              _showExportDialog();
            },
          ),
          if (!isClosed)
            IconButton(
              icon: const Icon(
                Icons.add_rounded,
                color: AppColors.flightOrange,
              ),
              tooltip: '特例ダイレクト仕訳登録',
              onPressed: () async {
                await showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const ManualJournalSheet(),
                );
                await _refreshAccountingData();
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. 年度セレクター
          FiscalPeriodSelector(
            palette: palette,
            fiscalYear: fiscalYear,
            fiscalEndMonth: fiscalEndMonth,
            startMonthIndex: 0,
            endMonthIndex: 11,
            showMonthRangeBar: false,
            onFiscalYearChanged: (newYear) {
              ref.read(selectedAccountingFiscalYearProvider.notifier).state =
                  newYear;
            },
            onRangeChanged: (_, _) {},
          ),
          const SizedBox(height: 10),

          // 2. 年度ステータス ＆ 経理方式バッジバー
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color:
                      (isClosed
                              ? AppColors.successGreen
                              : AppColors.flightOrange)
                          .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isClosed ? '🔒 決算確定・繰越済' : '📝 期中進行中（リアルタイム合成）',
                  style: TextStyle(
                    color: isClosed
                        ? AppColors.successGreen
                        : AppColors.flightOrange,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.border),
                ),
                child: Text(
                  isTaxExcluded ? '適用: 税抜経理' : '適用: 税込経理',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3. 3タブ切替（0: PL/BS ／ 1: 仕訳帳 ／ 2: 総勘定元帳）
          CupertinoSlidingSegmentedControl<int>(
            groupValue: _selectedTab,
            children: {
              0: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('PL/BS', style: TextStyle(fontSize: 12)),
              ),
              1: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '仕訳帳 (${entries.length})',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              2: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('総勘定元帳', style: TextStyle(fontSize: 12)),
              ),
            },
            onValueChanged: (val) {
              if (val != null) setState(() => _selectedTab = val);
            },
          ),
          const SizedBox(height: 14),

          if (_selectedTab == 0)
            _buildPlBsSection(
              palette: palette,
              fiscalYear: fiscalYear,
              statements: statements,
              isCorporate: isCorporate,
              isClosed: isClosed,
            )
          else if (_selectedTab == 1)
            _buildJournalSection(
              palette: palette,
              entries: filteredEntries,
              manualJournals: manualJournals,
              isClosed: isClosed,
            )
          else
            _buildGeneralLedgerSection(
              palette: palette,
              entries: entries,
              opening: opening,
              isCorporate: isCorporate,
            ),
        ],
      ),
    );
  }

  Widget _buildPlBsSection({
    required AppThemePalette palette,
    required int fiscalYear,
    required FinancialStatements statements,
    required bool isCorporate,
    required bool isClosed,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 損益計算書 (PL) カード
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '📈 損益計算書 (P/L) サマリー',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(),
              _buildAccountRow(palette, '売上高', statements.totalSales),
              _buildAccountRow(
                palette,
                isCorporate ? '役員報酬・給与高' : '給料手当高',
                -statements.totalPayroll,
              ),
              ...statements.plExpenseBreakdown.entries.map(
                (e) => _buildAccountRow(palette, '  ・${e.key}', -e.value),
              ),
              if (statements.nonOperatingNet.abs() > 0.01)
                _buildAccountRow(
                  palette,
                  '営業外損益・貸倒等',
                  statements.nonOperatingNet,
                ),
              if (statements.corporateTaxes.abs() > 0.01)
                _buildAccountRow(
                  palette,
                  '法人税、住民税及び事業税',
                  -statements.corporateTaxes,
                ),
              const Divider(),
              _buildAccountRow(
                palette,
                '当期純利益',
                statements.netIncome,
                isBold: true,
                color: statements.netIncome >= 0
                    ? AppColors.successGreen
                    : Colors.redAccent,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 貸借対照表 (BS) カード
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '⚖️ 貸借対照表 (B/S) 期末残高',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (statements.isBalanced
                                  ? AppColors.successGreen
                                  : Colors.red)
                              .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      statements.isBalanced ? '貸借一致 OK' : '貸借不一致',
                      style: TextStyle(
                        color: statements.isBalanced
                            ? AppColors.successGreen
                            : Colors.red,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(),
              Text(
                '【資産の部】',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ...statements.bsAssets.entries.map(
                (e) => _buildAccountRow(palette, '  ${e.key}', e.value),
              ),
              _buildAccountRow(
                palette,
                '資産合計',
                statements.totalAssets,
                isBold: true,
              ),
              const SizedBox(height: 8),
              Text(
                '【負債の部】',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (statements.bsLiabilities.isEmpty)
                _buildAccountRow(palette, '  (負債残高なし)', 0.0)
              else
                ...statements.bsLiabilities.entries.map(
                  (e) => _buildAccountRow(palette, '  ${e.key}', e.value),
                ),
              const SizedBox(height: 8),
              Text(
                '【純資産の部】',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ...statements.bsEquity.entries.map(
                (e) => _buildAccountRow(palette, '  ${e.key}', e.value),
              ),
              const Divider(),
              _buildAccountRow(
                palette,
                '負債・純資産合計',
                statements.totalLiabilitiesAndEquity,
                isBold: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // 年度末繰越実行ボタン
        if (!isClosed)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.flightOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _confirmRollover(fiscalYear, statements),
              icon: const Icon(Icons.lock_clock_rounded),
              label: Text(
                '$fiscalYear年度末 繰越を実行（確定ロック）',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// タブ2：仕訳帳（全取引の時系列一覧）
  Widget _buildJournalSection({
    required AppThemePalette palette,
    required List entries,
    required List manualJournals,
    required bool isClosed,
  }) {
    final df = DateFormat('yyyy/MM/dd');
    return Column(
      children: [
        TextField(
          decoration: InputDecoration(
            hintText: '勘定科目・摘要・伝票番号で仕訳を検索',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            isDense: true,
            filled: true,
            fillColor: palette.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: palette.border),
            ),
          ),
          style: TextStyle(fontSize: 12, color: palette.textPrimary),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '該当する仕訳データはありません',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          )
        else
          ...entries.map((e) {
            final isManual = e.sourceModule == 'manual';
            return InkWell(
              onTap: (isManual && !isClosed)
                  ? () async {
                      final target = manualJournals
                          .where((m) => m.id == e.id)
                          .firstOrNull;
                      if (target != null) {
                        await showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => ManualJournalSheet(editEntry: target),
                        );
                        await _refreshAccountingData();
                      }
                    }
                  : null,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: e.isReversal
                        ? Colors.redAccent.withValues(alpha: 0.5)
                        : palette.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${df.format(e.date)}  [${e.sourceModule.toUpperCase()}]',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 10,
                            fontFamily: 'Monospace',
                          ),
                        ),
                        Text(
                          e.taxCategory,
                          style: const TextStyle(
                            color: AppColors.flightOrange,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '借) ${e.debitAccount}',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '貸) ${e.creditAccount}',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(e.debitAmount),
                          style: const TextStyle(
                            color: AppColors.flightOrange,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      e.description,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  /// タブ3：総勘定元帳（勘定科目別の取引明細・差引残高推移）
  Widget _buildGeneralLedgerSection({
    required AppThemePalette palette,
    required List entries,
    required FiscalYearOpeningBalance opening,
    required bool isCorporate,
  }) {
    final df = DateFormat('yyyy/MM/dd');
    final accountSet = {
      '普通預金',
      '売掛金',
      '売上高',
      isCorporate ? '役員報酬' : '給料手当',
      isCorporate ? '役員借入金' : '事業主借',
      '未払金',
      '預り金',
      '仮受消費税',
      '仮払消費税',
    };
    for (final e in entries) {
      accountSet.add(e.debitAccount);
      accountSet.add(e.creditAccount);
    }
    final accounts = accountSet.toList();
    final targetAccount = accounts.contains(_selectedAccount)
        ? _selectedAccount
        : accounts.first;
    final isCreditNormal = _isCreditNormalAccount(targetAccount);
    final openingBal = _getOpeningBalanceForAccount(
      targetAccount,
      opening,
      isCorporate,
    );
    final matched = entries
        .where(
          (e) =>
              e.debitAccount == targetAccount ||
              e.creditAccount == targetAccount,
        )
        .toList();
    double running = openingBal;
    double totalDebit = 0.0;
    double totalCredit = 0.0;
    final rows = matched.map((e) {
      final debit = e.debitAccount == targetAccount ? e.debitAmount : 0.0;
      final credit = e.creditAccount == targetAccount ? e.creditAmount : 0.0;
      totalDebit += debit;
      totalCredit += credit;
      running += isCreditNormal ? (credit - debit) : (debit - credit);
      final counterAccount = e.debitAccount == targetAccount
          ? e.creditAccount
          : e.debitAccount;
      return (
        entry: e,
        debit: debit,
        credit: credit,
        balance: running,
        counterAccount: counterAccount,
      );
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField(
          key: ValueKey('gl_$targetAccount'),
          initialValue: targetAccount,
          decoration: InputDecoration(
            labelText: '勘定科目を選択（総勘定元帳）',
            isDense: true,
            filled: true,
            fillColor: palette.card,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          items: accounts
              .map(
                (a) => DropdownMenuItem(
                  value: a,
                  child: Text(a, style: const TextStyle(fontSize: 13)),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedAccount = val);
          },
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '期首繰越残高',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    CurrencyFormatter.format(openingBal),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '借方合計: ${CurrencyFormatter.format(totalDebit)} / 貸方合計: ${CurrencyFormatter.format(totalCredit)}',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 10,
                      fontFamily: 'Monospace',
                    ),
                  ),
                  Text(
                    '現在残高: ${CurrencyFormatter.format(running)}',
                    style: const TextStyle(
                      color: AppColors.flightOrange,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Monospace',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                '「$targetAccount」の当期取引はありません',
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            ),
          )
        else
          ...rows.map((r) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${df.format(r.entry.date)}  相手科目: ${r.counterAccount}',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '残高: ${CurrencyFormatter.format(r.balance)}',
                        style: const TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.debit > 0
                              ? '借方: ${CurrencyFormatter.format(r.debit)}'
                              : '借方: -',
                          style: TextStyle(
                            color: r.debit > 0
                                ? AppColors.successGreen
                                : palette.textSecondary,
                            fontSize: 11,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          r.credit > 0
                              ? '貸方: ${CurrencyFormatter.format(r.credit)}'
                              : '貸方: -',
                          style: TextStyle(
                            color: r.credit > 0
                                ? palette.textPrimary
                                : palette.textSecondary,
                            fontSize: 11,
                            fontFamily: 'Monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    r.entry.description,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  bool _isCreditNormalAccount(String account) {
    const creditAccounts = {
      '未払金',
      '未払法人税等',
      '未払消費税等',
      '役員借入金',
      '事業主借',
      '前受金',
      '預り金',
      '仮受消費税',
      '資本金',
      '繰越利益剰余金',
      '元入金',
      '売上高',
      '受取利息',
      '為替差益',
      '雑収入',
    };
    return creditAccounts.contains(account);
  }

  double _getOpeningBalanceForAccount(
    String account,
    FiscalYearOpeningBalance opening,
    bool isCorporate,
  ) {
    switch (account) {
      case '普通預金':
        return opening.bankOpeningBalance;
      case '売掛金':
        return opening.accountsReceivable;
      case '仮払税金':
      case '事業主貸':
        return opening.prepaidTax;
      case '未払金':
        return opening.accountsPayable;
      case '役員借入金':
      case '事業主借':
        return opening.officerLoan;
      case '前受金':
        return opening.unearnedRevenue;
      case '預り金':
        return opening.depositsReceived;
      case '資本金':
        return isCorporate ? opening.capitalStock : 0.0;
      default:
        return 0.0;
    }
  }

  Widget _buildAccountRow(
    AppThemePalette palette,
    String label,
    double amount, {
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isBold ? palette.textPrimary : palette.textSecondary,
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            CurrencyFormatter.format(amount),
            style: TextStyle(
              color: color ?? palette.textPrimary,
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontFamily: 'Monospace',
            ),
          ),
        ],
      ),
    );
  }

  Future _confirmRollover(
    int fiscalYear,
    FinancialStatements statements,
  ) async {
    final ok = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$fiscalYear年度末 繰越確定の確認'),
        content: Text(
          '$fiscalYear年度の全業務データ（売上・経費・給与・仕訳）を編集不可として確定ロックし、期末BS残高を ${fiscalYear + 1}年度の期首残高へ自動引き継ぎします。\n実行してよろしいですか？',
          style: const TextStyle(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.flightOrange,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('繰越確定を実行'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(accountingSettingsProvider.notifier)
          .executeFiscalYearRollover(
            fiscalYear: fiscalYear,
            nextYearOpening: statements.nextYearOpeningBalance,
          );
      await _refreshAccountingData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$fiscalYear年度を確定ロックし、${fiscalYear + 1}年度へ期首残高を繰り越しました',
            ),
          ),
        );
      }
    }
  }

  void _showExportDialog() {
    AccountingExportFormat selectedFormat = AccountingExportFormat.generic;
    showDialog(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final currentEntries = dialogRef.watch(
            fiscalYearLedgerEntriesProvider,
          );
          return StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              title: const Text(
                '📤 決算書 PDF ＆ 会計データ出力',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '■ PDF レポート出力（印刷・保存・共有）',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    // 1つ目：決算報告書 PDF ボタン
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await _refreshAccountingData();

                          // ★ ダイアログを閉じる前に必要な値とサービスをすべて取り出す
                          final pdfService = dialogRef.read(
                            accountingPdfServiceProvider,
                          );
                          final fiscalYear = dialogRef.read(
                            selectedAccountingFiscalYearProvider,
                          );
                          final fiscalEndMonth = dialogRef.read(
                            settingsProvider.select(
                              (s) => s.effectiveFiscalEndMonth,
                            ),
                          );
                          final statements = dialogRef.read(
                            fiscalYearFinancialStatementsProvider,
                          );
                          final passbookRows = dialogRef.read(
                            fiscalYearPassbookRowsProvider,
                          );
                          final settings = dialogRef.read(settingsProvider);
                          final isCorporate = dialogRef.read(
                            isCorporateBusinessModeProvider,
                          );
                          final isTaxExcluded = dialogRef.read(
                            effectiveIsTaxExcludedProvider,
                          );

                          if (ctx.mounted) Navigator.pop(ctx);
                          if (!mounted) return;

                          Navigator.push(
                            context,
                            CupertinoPageRoute(
                              builder: (_) => SohoDocumentPreviewPage(
                                title: '決算報告書_${fiscalYear}年度',
                                pdfFileName: '決算報告書_${fiscalYear}年度.pdf',
                                // ★ buildPdf 内では破棄済みの dialogRef を使わない
                                buildPdf: (_) =>
                                    pdfService.generateFinancialStatementPdf(
                                      fiscalYear: fiscalYear,
                                      fiscalEndMonth: fiscalEndMonth,
                                      statements: statements,
                                      passbookRows: passbookRows,
                                      settings: settings,
                                      isCorporate: isCorporate,
                                      isTaxExcluded: isTaxExcluded,
                                    ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.picture_as_pdf_rounded,
                          color: AppColors.flightOrange,
                          size: 18,
                        ),
                        label: const Text(
                          '決算報告書 PDF（P/L・B/S・資金繰り）',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // 2つ目：仕訳帳 PDF ボタン
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await _refreshAccountingData();

                          // ★ ダイアログを閉じる前に必要な値とサービスをすべて取り出す
                          final pdfService = dialogRef.read(
                            accountingPdfServiceProvider,
                          );
                          final fiscalYear = dialogRef.read(
                            selectedAccountingFiscalYearProvider,
                          );
                          final fiscalEndMonth = dialogRef.read(
                            settingsProvider.select(
                              (s) => s.effectiveFiscalEndMonth,
                            ),
                          );
                          final latestEntries = dialogRef.read(
                            fiscalYearLedgerEntriesProvider,
                          );
                          final settings = dialogRef.read(settingsProvider);
                          final isTaxExcluded = dialogRef.read(
                            effectiveIsTaxExcludedProvider,
                          );

                          if (ctx.mounted) Navigator.pop(ctx);
                          if (!mounted) return;

                          Navigator.push(
                            context,
                            CupertinoPageRoute(
                              builder: (_) => SohoDocumentPreviewPage(
                                title: '仕訳帳_${fiscalYear}年度',
                                pdfFileName: '仕訳帳_${fiscalYear}年度.pdf',
                                // ★ buildPdf 内では破棄済みの dialogRef を使わない
                                buildPdf: (_) => pdfService.generateJournalPdf(
                                  fiscalYear: fiscalYear,
                                  fiscalEndMonth: fiscalEndMonth,
                                  entries: latestEntries,
                                  settings: settings,
                                  isTaxExcluded: isTaxExcluded,
                                ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.picture_as_pdf_rounded,
                          color: AppColors.flightOrange,
                          size: 18,
                        ),
                        label: Text(
                          '仕訳帳 PDF（全 ${currentEntries.length} 件）',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    const Divider(height: 20),
                    const Text(
                      '■ 会計ソフト互換 CSV コピー',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...AccountingExportFormat.values.map((fmt) {
                      final isSelected = selectedFormat == fmt;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: isSelected
                              ? AppColors.flightOrange
                              : Colors.grey,
                          size: 18,
                        ),
                        title: Text(
                          fmt.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onTap: () => setDialogState(() => selectedFormat = fmt),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('閉じる'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await _refreshAccountingData();
                    final latestEntries = dialogRef.read(
                      fiscalYearLedgerEntriesProvider,
                    );
                    final csv = dialogRef
                        .read(ledgerSynthesisServiceProvider)
                        .generateExportCsv(
                          entries: latestEntries,
                          format: selectedFormat,
                        );
                    await Clipboard.setData(ClipboardData(text: csv));
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${selectedFormat.label} (${latestEntries.length}件) をクリップボードにコピーしました',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('CSVをコピー', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
