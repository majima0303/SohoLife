import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/features/accounting/accounting_model.dart';
import 'package:soho_life/features/accounting/services/ledger_synthesis_service.dart';
import 'package:soho_life/features/expense/expense_model.dart';
import 'package:soho_life/features/payroll/payroll_model.dart';
import 'package:soho_life/features/sales/sales_model.dart';
import 'package:soho_life/features/tax_payment/tax_payment_model.dart';

void main() {
  const service = LedgerSynthesisService();

  SalesRecord createTestSales({
    required String id,
    required String displayCode,
    required SalesStatus salesStatus,
    DateTime? invoiceDate,
    double subtotalAmount = 100000.0,
    double taxAmount = 10000.0,
    List<SalesPaymentEntry>? paymentHistory,
    double actualReceivedAmount = 0.0,
    double exchangeGainLoss = 0.0,
    DateTime? cancelledAt,
  }) {
    return SalesRecord(
      id: id,
      displayCode: displayCode,
      clientId: 'cli_01',
      clientSnapshot: ClientSnapshot(clientId: 'cli_01', clientName: 'テスト株式会社'),
      title: 'システム開発委託',
      items: [
        SalesItem(
          id: 'itm_01',
          itemName: 'システム開発',
          quantity: 1.0,
          unitPrice: subtotalAmount,
        ),
      ],
      subtotalAmount: subtotalAmount,
      taxAmount: taxAmount,
      totalClaimAmount: subtotalAmount + taxAmount,
      billingMonth: '2026-04',
      invoiceDate: invoiceDate ?? DateTime(2026, 4, 15),
      salesStatus: salesStatus,
      paymentHistory: paymentHistory,
      actualReceivedAmount: actualReceivedAmount,
      exchangeGainLoss: exchangeGainLoss,
      cancelledAt: cancelledAt,
    );
  }

  group('LedgerSynthesisService 仕訳合成・PL/BS集計テスト', () {
    test('売上（請求済・入金完了）が税抜経理で正しく複式仕訳に合成されること', () {
      final sales = createTestSales(
        id: 'sal_01',
        displayCode: 'INV-20260415-01',
        salesStatus: SalesStatus.received,
        invoiceDate: DateTime(2026, 4, 15),
        subtotalAmount: 100000.0,
        taxAmount: 10000.0,
        actualReceivedAmount: 109560.0,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_01',
            paidDate: DateTime(2026, 5, 31),
            receivedAmount: 109560.0,
            transferFee: 440.0,
          ),
        ],
      );

      final entries = service.synthesizeEntries(
        salesRecords: [sales],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      expect(entries.length, 4);
      expect(entries[0].debitAccount, '売掛金');
      expect(entries[0].creditAccount, '売上高');
      expect(entries[0].debitAmount, 100000.0);
      expect(entries[1].debitAccount, '売掛金');
      expect(entries[1].creditAccount, '仮受消費税');
      expect(entries[1].debitAmount, 10000.0);
      expect(entries[2].debitAccount, '普通預金');
      expect(entries[2].creditAccount, '売掛金');
      expect(entries[2].debitAmount, 109560.0);

      expect(entries[3].debitAccount, '支払手数料');
      expect(entries[3].creditAccount, '売掛金');
      expect(entries[3].debitAmount, 440.0);
    });

    test('見積中(estimated)・受注済(ordered)は会計仕訳に計上されないこと', () {
      final est = createTestSales(
        id: 'sal_est',
        displayCode: 'EST-20260401-01',
        salesStatus: SalesStatus.estimated,
      );
      final ord = createTestSales(
        id: 'sal_ord',
        displayCode: 'ORD-20260402-01',
        salesStatus: SalesStatus.ordered,
      );

      final entries = service.synthesizeEntries(
        salesRecords: [est, ord],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      expect(entries, isEmpty);
    });

    test('赤伝取消(cancelled)で売上・仮受消費税・着金返金の反対仕訳が起票され残高相殺されること', () {
      final cancelledSales = createTestSales(
        id: 'sal_can',
        displayCode: 'INV-20260410-01',
        salesStatus: SalesStatus.cancelled,
        invoiceDate: DateTime(2026, 4, 10),
        cancelledAt: DateTime(2026, 4, 25),
        subtotalAmount: 200000.0,
        taxAmount: 20000.0,
        actualReceivedAmount: 220000.0,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_can_01',
            paidDate: DateTime(2026, 4, 20),
            receivedAmount: 220000.0,
          ),
        ],
      );

      final entries = service.synthesizeEntries(
        salesRecords: [cancelledSales],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      final reversals = entries.where((e) => e.isReversal).toList();
      expect(reversals.length, 3);
      expect(reversals[0].debitAccount, '売上高');
      expect(reversals[0].debitAmount, 200000.0);
      expect(reversals[1].debitAccount, '仮受消費税');
      expect(reversals[1].debitAmount, 20000.0);
      expect(reversals[2].debitAccount, '売掛金');
      expect(reversals[2].creditAccount, '普通預金');
      expect(reversals[2].debitAmount, 220000.0);

      final st = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: const FiscalYearOpeningBalance(fiscalYear: 2026),
        periodEntries: entries,
        isCorporate: true,
      );
      expect(st.totalSales, 0.0);
      expect(st.bsAssets['普通預金'], 0.0);
      expect(st.bsAssets.containsKey('売掛金'), isFalse);
      expect(st.isBalanced, isTrue);
    });

    test('貸倒処理(badDebt)で売掛金残高のみが貸倒損失へ振り替えられること', () {
      final badDebtSales = createTestSales(
        id: 'sal_bad',
        displayCode: 'INV-20260501-01',
        salesStatus: SalesStatus.badDebt,
        invoiceDate: DateTime(2026, 5, 1),
        cancelledAt: DateTime(2026, 8, 31),
        subtotalAmount: 100000.0,
        taxAmount: 10000.0,
        actualReceivedAmount: 30000.0,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_part_01',
            paidDate: DateTime(2026, 6, 30),
            receivedAmount: 30000.0,
          ),
        ],
      );

      final entries = service.synthesizeEntries(
        salesRecords: [badDebtSales],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      final badEntry = entries.firstWhere((e) => e.debitAccount == '貸倒損失');
      expect(badEntry.creditAccount, '売掛金');
      expect(badEntry.debitAmount, 80000.0);

      final st = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: const FiscalYearOpeningBalance(fiscalYear: 2026),
        periodEntries: entries,
        isCorporate: true,
      );
      expect(st.bsAssets.containsKey('売掛金'), isFalse);
      expect(st.nonOperatingNet, -80000.0);
      expect(st.isBalanced, isTrue);
    });

    test('個人事業主モード（税込経理）で事業主貸・事業主借・元入金へ自動マッピングされること', () {
      final sales = createTestSales(
        id: 'sal_sole',
        displayCode: 'INV-20260601-01',
        salesStatus: SalesStatus.received,
        invoiceDate: DateTime(2026, 6, 1),
        subtotalAmount: 100000.0,
        taxAmount: 10000.0,
        actualReceivedAmount: 99790.0,
        paymentHistory: [
          SalesPaymentEntry(
            id: 'pay_sole_01',
            paidDate: DateTime(2026, 6, 30),
            receivedAmount: 99790.0,
            withholdingTaxAmount: 10210.0,
          ),
        ],
      );

      final ownerExpense = ExpenseRecord(
        id: 'exp_sole',
        displayCode: 'EXP-20260610-01',
        date: DateTime(2026, 6, 10),
        title: '打ち合わせカフェ代',
        amount: 2200.0,
        taxRate: 0.10,
        taxAmount: 200.0,
        category: '会議費',
        vendor: 'カフェ',
        isReimbursable: true,
        settlementStatus: SettlementStatus.unsettled,
      );

      final entries = service.synthesizeEntries(
        salesRecords: [sales],
        expenseRecords: [ownerExpense],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: false,
        isCorporate: false,
      );

      final whtEntry = entries.firstWhere((e) => e.id.endsWith('-wht'));
      expect(whtEntry.debitAccount, '事業主貸');
      expect(whtEntry.debitAmount, 10210.0);

      final expEntry = entries.firstWhere((e) => e.sourceModule == 'expense');
      expect(expEntry.debitAmount, 2200.0);
      expect(expEntry.creditAccount, '事業主借');

      final st = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: const FiscalYearOpeningBalance(
          fiscalYear: 2026,
          bankOpeningBalance: 500000.0,
        ),
        periodEntries: entries,
        isCorporate: false,
      );

      expect(st.totalSales, 110000.0);
      expect(st.totalExpenses, 2200.0);
      expect(st.bsAssets['事業主貸'], 10210.0);
      expect(st.bsLiabilities['事業主借'], 2200.0);
      expect(st.bsEquity.containsKey('資本金'), isFalse);
      expect(st.bsEquity.containsKey('元入金'), isTrue);
      expect(st.isBalanced, isTrue);
    });

    test('2段階納税仕訳（中間納付・決算未払確定・翌期納付）と対象外スキップが正しく処理されること', () {
      final interimTax = TaxPaymentRecord(
        id: 'tax_int',
        displayCode: 'TAX-2026-01',
        targetFiscalYear: 2026,
        taxCategory: TaxCategory.corporateTax,
        paymentType: TaxPaymentType.interim,
        isApplicable: true,
        targetPeriod: '2026年度 中間納付',
        dueDate: DateTime(2026, 11, 30),
        actualTaxAmount: 100000.0,
        isPaid: true,
        paidDate: DateTime(2026, 11, 25),
      );

      final finalTax = TaxPaymentRecord(
        id: 'tax_fin',
        displayCode: 'TAX-2026-02',
        targetFiscalYear: 2026,
        taxCategory: TaxCategory.corporateTax,
        paymentType: TaxPaymentType.finalReturn,
        isApplicable: true,
        targetPeriod: '2026年度 期末確定申告',
        dueDate: DateTime(2027, 5, 31),
        fiscalClosingDate: DateTime(2027, 3, 31),
        interimDeductedTax: 100000.0,
        actualTaxAmount: 150000.0,
        isTaxConfirmed: true,
        isPaid: true,
        paidDate: DateTime(2027, 5, 20),
      );

      final skippedTax = TaxPaymentRecord(
        id: 'tax_skip',
        displayCode: 'TAX-2026-03',
        targetFiscalYear: 2026,
        taxCategory: TaxCategory.consumptionTax,
        paymentType: TaxPaymentType.interim,
        isApplicable: false,
        targetPeriod: '2026年度 消費税中間納付',
        dueDate: DateTime(2026, 11, 30),
        actualTaxAmount: 50000.0,
        isPaid: true,
        paidDate: DateTime(2026, 11, 25),
      );

      final entries = service.synthesizeEntries(
        salesRecords: const [],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: [interimTax, finalTax, skippedTax],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      expect(entries.length, 4);
      expect(entries[0].debitAccount, '仮払法人税等');
      expect(entries[0].debitAmount, 100000.0);
      expect(entries[1].debitAccount, '法人税、住民税及び事業税');
      expect(entries[1].creditAccount, '仮払法人税等');
      expect(entries[1].debitAmount, 100000.0);
      expect(entries[2].debitAccount, '法人税、住民税及び事業税');
      expect(entries[2].creditAccount, '未払法人税等');
      expect(entries[2].debitAmount, 150000.0);
      expect(entries[3].debitAccount, '未払法人税等');
      expect(entries[3].creditAccount, '普通預金');
      expect(entries[3].debitAmount, 150000.0);

      final fy2026Entries = service.synthesizeEntries(
        salesRecords: const [],
        expenseRecords: const [],
        payrollRecords: const [],
        taxRecords: [interimTax, finalTax, skippedTax],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
        periodStart: DateTime(2026, 4, 1),
        periodEnd: DateTime(2027, 3, 31),
      );

      final st2026 = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: const FiscalYearOpeningBalance(
          fiscalYear: 2026,
          bankOpeningBalance: 1000000.0,
          capitalStock: 1000000.0,
        ),
        periodEntries: fy2026Entries,
        isCorporate: true,
      );

      expect(st2026.corporateTaxes, 250000.0);
      expect(st2026.bsLiabilities['未払金'], 150000.0);
      expect(st2026.bsAssets.containsKey('仮払税金'), isFalse);
      expect(st2026.isBalanced, isTrue);
    });

    test('12ヶ月通帳ビュー(buildPassbookRows)が3月決算の年跨ぎと月末残高を正確に推移させること', () {
      final entries = <LedgerEntry>[
        LedgerEntry(
          id: 'pb_01',
          date: DateTime(2026, 4, 30),
          debitAccount: '普通預金',
          debitAmount: 300000.0,
          creditAccount: '売掛金',
          creditAmount: 300000.0,
          description: '4月入金',
          taxCategory: '対象外',
          sourceModule: 'sales',
        ),
        LedgerEntry(
          id: 'pb_02',
          date: DateTime(2026, 12, 25),
          debitAccount: '役員報酬',
          debitAmount: 200000.0,
          creditAccount: '普通預金',
          creditAmount: 200000.0,
          description: '12月給与出金',
          taxCategory: '対象外',
          sourceModule: 'payroll',
        ),
        LedgerEntry(
          id: 'pb_03',
          date: DateTime(2027, 3, 31),
          debitAccount: '普通預金',
          debitAmount: 100000.0,
          creditAccount: '売掛金',
          creditAmount: 100000.0,
          description: '3月期末入金',
          taxCategory: '対象外',
          sourceModule: 'sales',
        ),
      ];

      final rows = service.buildPassbookRows(
        fiscalYear: 2026,
        fiscalEndMonth: 3,
        bankOpeningBalance: 1000000.0,
        allEntries: entries,
      );

      expect(rows.length, 12);
      // 初月: 2026年4月
      expect(rows.first.year, 2026);
      expect(rows.first.month, 4);
      expect(rows.first.openingBalance, 1000000.0);
      expect(rows.first.depositTotal, 300000.0);
      expect(rows.first.closingBalance, 1300000.0);

      // 取引のない月（5月）は残高がそのまま引き継がれること
      expect(rows[1].year, 2026);
      expect(rows[1].month, 5);
      expect(rows[1].openingBalance, 1300000.0);
      expect(rows[1].closingBalance, 1300000.0);

      // 年跨ぎ後の2027年1月
      expect(rows[9].year, 2027);
      expect(rows[9].month, 1);
      expect(rows[9].openingBalance, 1100000.0);

      // 決算月: 2027年3月
      expect(rows.last.year, 2027);
      expect(rows.last.month, 3);
      expect(rows.last.depositTotal, 100000.0);
      expect(rows.last.closingBalance, 1200000.0);
    });
  });

  test('過入金時の「前受金」計上と一部入金時の売掛金残高推移が正しく処理されること', () {
    // 1. 一部入金（請求 110,000円 に対し、第1回着金 40,000円・billed 維持）
    final partialSales = createTestSales(
      id: 'sal_part',
      displayCode: 'INV-20260701-01',
      salesStatus: SalesStatus.billed,
      invoiceDate: DateTime(2026, 7, 1),
      subtotalAmount: 100000.0,
      taxAmount: 10000.0,
      actualReceivedAmount: 40000.0,
      paymentHistory: [
        SalesPaymentEntry(
          id: 'pay_part_1',
          paidDate: DateTime(2026, 7, 31),
          receivedAmount: 40000.0,
        ),
      ],
    );

    // 2. 過入金（請求 110,000円 に対し、130,000円着金・超過 20,000円を前受金計上）
    final overpaidSales = createTestSales(
      id: 'sal_over',
      displayCode: 'INV-20260801-01',
      salesStatus: SalesStatus.received,
      invoiceDate: DateTime(2026, 8, 1),
      subtotalAmount: 100000.0,
      taxAmount: 10000.0,
      actualReceivedAmount: 130000.0,
      paymentHistory: [
        SalesPaymentEntry(
          id: 'pay_over_1',
          paidDate: DateTime(2026, 8, 31),
          receivedAmount: 130000.0,
        ),
      ],
    );

    final entries = service.synthesizeEntries(
      salesRecords: [partialSales, overpaidSales],
      expenseRecords: const [],
      payrollRecords: const [],
      taxRecords: const [],
      manualJournals: const [],
      isTaxExcluded: true,
      isCorporate: true,
    );

    // 過入金の超過 20,000円が「普通預金 / 前受金」として仕訳合成されること
    final unearnedEntry = entries.firstWhere((e) => e.creditAccount == '前受金');
    expect(unearnedEntry.debitAccount, '普通預金');
    expect(unearnedEntry.debitAmount, 20000.0);

    final st = service.buildFinancialStatements(
      fiscalYear: 2026,
      opening: const FiscalYearOpeningBalance(fiscalYear: 2026),
      periodEntries: entries,
      isCorporate: true,
    );

    // 一部入金分の売掛金残高（110,000 - 40,000 = 70,000円）と前受金 20,000円が残ること
    expect(st.bsAssets['売掛金'], 70000.0);
    expect(st.bsLiabilities['前受金'], 20000.0);
    expect(st.bsAssets['普通預金'], 170000.0);
    expect(st.isBalanced, isTrue);
  });

  test('年度末繰越（nextYearOpeningBalance）で期末BS残高・繰越利益剰余金が翌期へ自動引き継ぎされること', () {
    final sales = createTestSales(
      id: 'sal_carry',
      displayCode: 'INV-20260901-01',
      salesStatus: SalesStatus.billed,
      invoiceDate: DateTime(2026, 9, 1),
      subtotalAmount: 300000.0,
      taxAmount: 30000.0,
    );

    final expense = ExpenseRecord(
      id: 'exp_carry',
      displayCode: 'EXP-20260915-01',
      date: DateTime(2026, 9, 15),
      title: 'ソフトウェア利用料',
      amount: 55000.0,
      taxRate: 0.10,
      taxAmount: 5000.0,
      category: '通信費',
      vendor: 'SaaSベンダー',
      isReimbursable: true,
      settlementStatus: SettlementStatus.unsettled,
    );

    // 決算整理仕訳：仮受消費税(30,000)と仮払消費税(5,000)を相殺し、差額25,000円を未払消費税等へ振替
    final taxSettlementJournals = [
      ManualJournalEntry(
        id: 'man_tax_1',
        displayCode: 'JRN-20270331-01',
        date: DateTime(2027, 3, 31),
        debitAccount: '仮受消費税',
        debitAmount: 30000.0,
        creditAccount: '仮払消費税',
        creditAmount: 5000.0,
        description: '決算消費税精算（仮払相殺）',
      ),
      ManualJournalEntry(
        id: 'man_tax_2',
        displayCode: 'JRN-20270331-02',
        date: DateTime(2027, 3, 31),
        debitAccount: '仮受消費税',
        debitAmount: 0.0,
        creditAccount: '未払消費税等',
        creditAmount: 25000.0,
        description: '決算消費税精算（未払消費税確定）',
      ),
    ];

    const opening2026 = FiscalYearOpeningBalance(
      fiscalYear: 2026,
      bankOpeningBalance: 1000000.0,
      capitalStock: 1000000.0,
    );

    final entries2026 = service.synthesizeEntries(
      salesRecords: [sales],
      expenseRecords: [expense],
      payrollRecords: const [],
      taxRecords: const [],
      manualJournals: taxSettlementJournals,
      isTaxExcluded: true,
      isCorporate: true,
    );

    final st2026 = service.buildFinancialStatements(
      fiscalYear: 2026,
      opening: opening2026,
      periodEntries: entries2026,
      isCorporate: true,
    );

    expect(st2026.isBalanced, isTrue);

    final nextOpening = st2026.nextYearOpeningBalance;

    // 翌年度・自動繰越ロックフラグおよび各BS科目残高の引き継ぎ確認
    expect(nextOpening.fiscalYear, 2027);
    expect(nextOpening.isAutoCarriedOver, isTrue);
    expect(nextOpening.bankOpeningBalance, 1000000.0);
    expect(nextOpening.accountsReceivable, 330000.0);
    expect(nextOpening.officerLoan, 55000.0);
    expect(nextOpening.accountsPayable, 25000.0);
    expect(nextOpening.capitalStock, 1000000.0);
    expect(nextOpening.retainedEarningsOrProprietorCapital, 250000.0);

    // 引き継いだ期首残高で2027年度の期首BSを生成しても貸借一致すること
    final st2027OpeningOnly = service.buildFinancialStatements(
      fiscalYear: 2027,
      opening: nextOpening,
      periodEntries: const [],
      isCorporate: true,
    );
    expect(st2027OpeningOnly.netIncome, 0.0);
    expect(st2027OpeningOnly.bsAssets['売掛金'], 330000.0);
    expect(st2027OpeningOnly.bsLiabilities['役員借入金'], 55000.0);
    expect(st2027OpeningOnly.bsLiabilities['未払金'], 25000.0);
    expect(st2027OpeningOnly.bsEquity['繰越利益剰余金'], 250000.0);
    expect(st2027OpeningOnly.isBalanced, isTrue);
  });
}
