import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/module_type.dart';
import '../../core/presentation/soho_document_preview_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/responsive_helper.dart';
import '../../core/widgets/fiscal_period_selector.dart';
import '../../core/widgets/soho_common_widgets.dart' show SohoLockBanner;
import '../../core/widgets/soho_glass_app_bar.dart';
import '../../core/widgets/soho_responsive_widgets.dart';
import '../expense/expense_provider.dart';
import '../payroll/payroll_provider.dart';
import '../sales/sales_provider.dart';
import '../settings/settings_provider.dart';
import 'accounting_model.dart';
import 'accounting_provider.dart';
import 'annual_ledger_sheet.dart';
import 'manual_journal_sheet.dart';

/// 📒 会計・決算 詳細画面（1カラム / 2ペイン自動切替：PL/BS・仕訳帳・総勘定元帳・CSV出力・年度末繰越）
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

  InputDecoration _buildInputDecoration(
    AppThemePalette palette, {
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(color: palette.textSecondary, fontSize: 12),
      hintText: hintText,
      hintStyle: TextStyle(
        color: palette.textSecondary.withValues(alpha: 0.65),
        fontSize: 12,
      ),
      prefixIcon: prefixIcon,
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
    final palette = AppThemePalette.of(
      context,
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
    final isTwoPane = ResponsiveHelper.isTwoPane(context);

    final isClosed = accSettings.isFiscalYearClosed(fiscalYear);
    final opening = accSettings.getOpeningBalanceForYear(fiscalYear);

    final filteredEntries = entries.where((e) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.debitAccount.toLowerCase().contains(q) ||
          e.creditAccount.toLowerCase().contains(q) ||
          e.description.toLowerCase().contains(q);
    }).toList();

    final appBar = SohoGlassAppBar(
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
            _showExportSheet(palette);
          },
        ),
        if (!isClosed)
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.flightOrange),
            tooltip: '特例ダイレクト仕訳登録',
            onPressed: () async {
              await showSohoAdaptiveSheet<void>(
                context: context,
                palette: palette,
                isWide: true,
                builder: (_) => const ManualJournalSheet(),
              );
              await _refreshAccountingData();
            },
          ),
      ],
    );

    if (!isTwoPane) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: appBar,
        body: _buildSinglePaneBody(
          palette: palette,
          fiscalYear: fiscalYear,
          fiscalEndMonth: fiscalEndMonth,
          statements: statements,
          entries: entries,
          filteredEntries: filteredEntries,
          manualJournals: manualJournals,
          opening: opening,
          isCorporate: isCorporate,
          isTaxExcluded: isTaxExcluded,
          isClosed: isClosed,
        ),
      );
    }

    final masterPane = _buildTwoPaneMaster(
      palette: palette,
      fiscalYear: fiscalYear,
      fiscalEndMonth: fiscalEndMonth,
      statements: statements,
      entriesCount: entries.length,
      isCorporate: isCorporate,
      isTaxExcluded: isTaxExcluded,
      isClosed: isClosed,
    );

    final detailPane = _buildTwoPaneDetail(
      palette: palette,
      fiscalYear: fiscalYear,
      statements: statements,
      entries: entries,
      filteredEntries: filteredEntries,
      manualJournals: manualJournals,
      opening: opening,
      isCorporate: isCorporate,
      isClosed: isClosed,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBar,
      body: SohoMasterDetailLayout(
        palette: palette,
        masterWidth: 380.0,
        maxDetailWidth: 820.0,
        masterPane: masterPane,
        detailPane: detailPane,
      ),
    );
  }

  Widget _buildSinglePaneBody({
    required AppThemePalette palette,
    required int fiscalYear,
    required int fiscalEndMonth,
    required FinancialStatements statements,
    required List entries,
    required List filteredEntries,
    required List manualJournals,
    required FiscalYearOpeningBalance opening,
    required bool isCorporate,
    required bool isTaxExcluded,
    required bool isClosed,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildHeaderControls(
          palette: palette,
          fiscalYear: fiscalYear,
          fiscalEndMonth: fiscalEndMonth,
          isTaxExcluded: isTaxExcluded,
          isClosed: isClosed,
        ),
        const SizedBox(height: 12),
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
    );
  }

  Widget _buildTwoPaneMaster({
    required AppThemePalette palette,
    required int fiscalYear,
    required int fiscalEndMonth,
    required FinancialStatements statements,
    required int entriesCount,
    required bool isCorporate,
    required bool isTaxExcluded,
    required bool isClosed,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildHeaderControls(
          palette: palette,
          fiscalYear: fiscalYear,
          fiscalEndMonth: fiscalEndMonth,
          isTaxExcluded: isTaxExcluded,
          isClosed: isClosed,
        ),
        const SizedBox(height: 14),

        // 経営指標クイックサマリー
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '📊 $fiscalYear年度 決算クイック指標',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Divider(height: 18, color: palette.border),
              _buildAccountRow(palette, '売上高', statements.totalSales),
              _buildAccountRow(
                palette,
                '当期純利益',
                statements.netIncome,
                isBold: true,
                color: statements.netIncome >= 0
                    ? AppColors.successGreen
                    : AppColors.errorRed,
              ),
              _buildAccountRow(palette, '資産合計', statements.totalAssets),
            ],
          ),
        ),
        const SizedBox(height: 14),

        Text(
          '帳票・元帳ビュー切替',
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        _buildNavTile(
          palette: palette,
          index: 0,
          icon: Icons.analytics_rounded,
          title: '損益計算書 (P/L) ＆ 貸借対照表 (B/S)',
          subtitle: isCorporate ? '法人決算サマリー・年度末繰越確定' : '青色申告決算サマリー・年度末繰越',
        ),
        const SizedBox(height: 8),
        _buildNavTile(
          palette: palette,
          index: 1,
          icon: Icons.receipt_long_rounded,
          title: '仕訳帳 ($entriesCount件)',
          subtitle: '自動合成仕訳・特例ダイレクト仕訳の時系列一覧',
        ),
        const SizedBox(height: 8),
        _buildNavTile(
          palette: palette,
          index: 2,
          icon: Icons.account_balance_wallet_rounded,
          title: '総勘定元帳',
          subtitle: '勘定科目別の取引明細・差引残高推移',
        ),
      ],
    );
  }

  Widget _buildNavTile({
    required AppThemePalette palette,
    required int index,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final isSelected = _selectedTab == index;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.flightOrange.withValues(alpha: 0.12)
              : palette.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.flightOrange : palette.border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color:
                    (isSelected
                            ? AppColors.flightOrange
                            : palette.textSecondary)
                        .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: isSelected
                    ? AppColors.flightOrange
                    : palette.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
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

  Widget _buildTwoPaneDetail({
    required AppThemePalette palette,
    required int fiscalYear,
    required FinancialStatements statements,
    required List entries,
    required List filteredEntries,
    required List manualJournals,
    required FiscalYearOpeningBalance opening,
    required bool isCorporate,
    required bool isClosed,
  }) {
    final isTaxExcluded = ref.watch(effectiveIsTaxExcludedProvider);
    final tabTitle = _selectedTab == 0
        ? '損益計算書 (P/L) ＆ 貸借対照表 (B/S)'
        : (_selectedTab == 1 ? '仕訳帳 (${entries.length}件)' : '総勘定元帳');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SohoDetailPaneHeader(
            palette: palette,
            title: tabTitle,
            subtitle: '$fiscalYear年度 決算・帳票ビュー',
            badges: [
              SohoStatusBadge(
                label: isClosed ? '決算確定・繰越済' : '期中進行中',
                color: isClosed
                    ? AppColors.successGreen
                    : AppColors.flightOrange,
              ),
              SohoTagBadge(
                label: isTaxExcluded ? '税抜経理' : '税込経理',
                color: palette.textSecondary,
              ),
            ],
            actions: [
              if (_selectedTab == 0 && !isClosed)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.flightOrange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () =>
                      _confirmRollover(palette, fiscalYear, statements),
                  icon: const Icon(Icons.lock_clock_rounded, size: 16),
                  label: Text(
                    '$fiscalYear年度末 繰越を実行',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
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

  Widget _buildHeaderControls({
    required AppThemePalette palette,
    required int fiscalYear,
    required int fiscalEndMonth,
    required bool isTaxExcluded,
    required bool isClosed,
  }) {
    final statusColor = isClosed
        ? AppColors.successGreen
        : AppColors.flightOrange;
    final statusText = isClosed ? '🔒 決算確定・繰越済' : '📝 期中進行中（リアルタイム合成）';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        if (isClosed) ...[
          const SizedBox(height: 10),
          const SohoLockBanner(
            message: '年度末繰越済みの確定年度のため、新規仕訳・編集・再繰越はロックされています（設定画面から管理者解除可能）。',
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // 1. 期中進行中バッジ（maxWidth制限をなくし、等倍フォントでくっきり表示）
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.45),
                  width: 1.0,
                ),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
            // 2. 経理方式タグ（横幅をコンテンツ幅にフィット）
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: palette.textSecondary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: palette.textSecondary.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Text(
                isTaxExcluded ? '適用: 税抜経理' : '適用: 税込経理',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Monospace',
                  color: palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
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
        Row(
          children: [
            Expanded(
              child: SohoSummaryMetricCard(
                palette: palette,
                label: '当期売上高',
                value: CurrencyFormatter.format(statements.totalSales),
                valueColor: palette.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SohoSummaryMetricCard(
                palette: palette,
                label: '当期費用合計',
                value: CurrencyFormatter.format(
                  statements.totalExpenses + statements.totalPayroll,
                ),
                valueColor: palette.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SohoSummaryMetricCard(
          palette: palette,
          label: '当期純利益（税引前・税引後自動反映）',
          value: CurrencyFormatter.format(statements.netIncome),
          valueColor: statements.netIncome >= 0
              ? AppColors.successGreen
              : AppColors.errorRed,
          isHighlighted: true,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '📈 損益計算書 (P/L) サマリー',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Divider(color: palette.border),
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
              Divider(color: palette.border),
              _buildAccountRow(
                palette,
                '当期純利益',
                statements.netIncome,
                isBold: true,
                color: statements.netIncome >= 0
                    ? AppColors.successGreen
                    : AppColors.errorRed,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(14),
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
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SohoStatusBadge(
                    label: statements.isBalanced ? '貸借一致 OK' : '貸借不一致',
                    color: statements.isBalanced
                        ? AppColors.successGreen
                        : AppColors.errorRed,
                  ),
                ],
              ),
              Divider(color: palette.border),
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
              Divider(color: palette.border),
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
              onPressed: () =>
                  _confirmRollover(palette, fiscalYear, statements),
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
          decoration: _buildInputDecoration(
            palette,
            hintText: '勘定科目・摘要・伝票番号で仕訳を検索',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
          ),
          style: TextStyle(fontSize: 12, color: palette.textPrimary),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 12),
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
                        await showSohoAdaptiveSheet<void>(
                          context: context,
                          palette: palette,
                          isWide: true,
                          builder: (_) => ManualJournalSheet(editEntry: target),
                        );
                        await _refreshAccountingData();
                      }
                    }
                  : null,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: e.isReversal
                        ? AppColors.errorRed.withValues(alpha: 0.6)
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
                        SohoTagBadge(
                          label: e.taxCategory,
                          color: AppColors.flightOrange,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '借) ${e.debitAccount}',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '貸) ${e.creditAccount}',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(e.debitAmount),
                          style: const TextStyle(
                            color: AppColors.flightOrange,
                            fontSize: 12.5,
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
        DropdownButtonFormField<String>(
          key: ValueKey('gl_$targetAccount'),
          initialValue: targetAccount,
          dropdownColor: palette.card,
          style: TextStyle(color: palette.textPrimary, fontSize: 13),
          decoration: _buildInputDecoration(
            palette,
            labelText: '勘定科目を選択（総勘定元帳）',
          ),
          items: accounts
              .map(
                (a) => DropdownMenuItem(
                  value: a,
                  child: Text(
                    a,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedAccount = val);
          },
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(12),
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
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '借方合計: ${CurrencyFormatter.format(totalDebit)} / 貸方合計: ${CurrencyFormatter.format(totalCredit)}',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 10.5,
                      fontFamily: 'Monospace',
                    ),
                  ),
                  Text(
                    '現在残高: ${CurrencyFormatter.format(running)}',
                    style: const TextStyle(
                      color: AppColors.flightOrange,
                      fontSize: 12.5,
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
                        '${df.format(r.entry.date)}  相手科目: ${r.counterAccount}',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '残高: ${CurrencyFormatter.format(r.balance)}',
                        style: const TextStyle(
                          color: AppColors.flightOrange,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Monospace',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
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
                            fontSize: 11.5,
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
                            fontSize: 11.5,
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

  Future<void> _confirmRollover(
    AppThemePalette palette,
    int fiscalYear,
    FinancialStatements statements,
  ) async {
    final ok = await showSohoAdaptiveSheet<bool>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$fiscalYear年度末 繰越確定の確認',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '$fiscalYear年度の全業務データ（売上・経費・給与・仕訳）を編集不可として確定ロックし、期末BS残高を ${fiscalYear + 1}年度の期首残高へ自動引き継ぎします。\n実行してよろしいですか？',
              style: TextStyle(
                fontSize: 12.5,
                color: palette.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetCtx, false),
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
                  onPressed: () => Navigator.pop(sheetCtx, true),
                  child: const Text('繰越確定を実行'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final operatorId = ref.read(settingsProvider).userId;
      await ref
          .read(accountingSettingsProvider.notifier)
          .executeFiscalYearRollover(
            fiscalYear: fiscalYear,
            nextYearOpening: statements.nextYearOpeningBalance,
            operatorUserId: operatorId,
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

  void _showExportSheet(AppThemePalette palette) {
    AccountingExportFormat selectedFormat = AccountingExportFormat.generic;
    showSohoAdaptiveSheet<void>(
      context: context,
      palette: palette,
      builder: (sheetCtx) => Consumer(
        builder: (sheetCtx, dialogRef, _) {
          final currentEntries = dialogRef.watch(
            fiscalYearLedgerEntriesProvider,
          );
          return StatefulBuilder(
            builder: (sheetCtx, setSheetState) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '📤 決算書 PDF ＆ 会計データ出力',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '■ PDF レポート出力（印刷・保存・共有）',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      side: BorderSide(color: palette.border),
                    ),
                    onPressed: () async {
                      await _refreshAccountingData();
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
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        CupertinoPageRoute(
                          builder: (_) => SohoDocumentPreviewPage(
                            title: '決算報告書_${fiscalYear}年度',
                            pdfFileName: '決算報告書_${fiscalYear}年度.pdf',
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
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      side: BorderSide(color: palette.border),
                    ),
                    onPressed: () async {
                      await _refreshAccountingData();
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
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        CupertinoPageRoute(
                          builder: (_) => SohoDocumentPreviewPage(
                            title: '仕訳帳_${fiscalYear}年度',
                            pdfFileName: '仕訳帳_${fiscalYear}年度.pdf',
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
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  Divider(height: 22, color: palette.border),
                  Text(
                    '■ 会計ソフト互換 CSV コピー',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: palette.textSecondary,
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
                            : palette.textSecondary,
                        size: 18,
                      ),
                      title: Text(
                        fmt.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textPrimary,
                        ),
                      ),
                      onTap: () => setSheetState(() => selectedFormat = fmt),
                    );
                  }),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: Text(
                          '閉じる',
                          style: TextStyle(color: palette.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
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
                        label: const Text(
                          'CSVをコピー',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
