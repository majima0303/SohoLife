import 'package:flutter_test/flutter_test.dart';
import 'package:soho_life/core/models/base_record.dart';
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

    test(
      '経費ステータスフィルタ：本登録確定(approved)のみ仕訳合成されdraft/pending/rejectedは除外されること',
      () {
        ExpenseRecord makeExp(String id, ApprovalStatus status, double amount) {
          return ExpenseRecord(
            id: id,
            displayCode: 'EXP-$id',
            status: status,
            date: DateTime(2026, 5, 10),
            title: 'テスト経費_$id',
            amount: amount,
            taxRate: 0.10,
            taxAmount: amount / 11,
            category: '消耗品費',
            vendor: 'テスト店',
            isReimbursable: false,
          );
        }

        final entries = service.synthesizeEntries(
          salesRecords: const [],
          expenseRecords: [
            makeExp('draft', ApprovalStatus.draft, 1100.0),
            makeExp('pending', ApprovalStatus.pending, 2200.0),
            makeExp('rejected', ApprovalStatus.rejected, 3300.0),
            makeExp('approved', ApprovalStatus.approved, 5500.0),
          ],
          payrollRecords: const [],
          taxRecords: const [],
          manualJournals: const [],
          isTaxExcluded: true,
          isCorporate: true,
        );

        expect(entries.length, 2);
        expect(entries[0].id, 'approved-base');
        expect(entries[0].debitAmount, 5000.0);
        expect(entries[1].id, 'approved-tax');
        expect(entries[1].debitAmount, 500.0);
      },
    );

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
        status: ApprovalStatus.approved,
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

    test('過入金時の「前受金」計上と一部入金時の売掛金残高推移が正しく処理されること', () {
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

      final unearnedEntry = entries.firstWhere((e) => e.creditAccount == '前受金');
      expect(unearnedEntry.debitAccount, '普通預金');
      expect(unearnedEntry.debitAmount, 20000.0);

      final st = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: const FiscalYearOpeningBalance(fiscalYear: 2026),
        periodEntries: entries,
        isCorporate: true,
      );

      expect(st.bsAssets['売掛金'], 70000.0);
      expect(st.bsLiabilities['前受金'], 20000.0);
      expect(st.bsAssets['普通預金'], 170000.0);
      expect(st.isBalanced, isTrue);
    });

    test('未精算消費税（納付超過・還付超過）の自動相殺と翌期繰越残高の貸借一致が保たれること', () {
      // ケースA：納付超過（仮受消費税 30,000円 - 仮払消費税 5,000円 = 納付超過 25,000円）
      final salesA = createTestSales(
        id: 'sal_vat_pay',
        displayCode: 'INV-20260901-01',
        salesStatus: SalesStatus.billed,
        invoiceDate: DateTime(2026, 9, 1),
        subtotalAmount: 300000.0,
        taxAmount: 30000.0,
      );
      final expenseA = ExpenseRecord(
        id: 'exp_vat_pay',
        displayCode: 'EXP-20260915-01',
        status: ApprovalStatus.approved,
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

      const opening2026 = FiscalYearOpeningBalance(
        fiscalYear: 2026,
        bankOpeningBalance: 1000000.0,
        capitalStock: 1000000.0,
      );

      final entriesA = service.synthesizeEntries(
        salesRecords: [salesA],
        expenseRecords: [expenseA],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      // 決算整理仕訳を手入力しなくても自動相殺で繰越されること
      final stA = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: opening2026,
        periodEntries: entriesA,
        isCorporate: true,
      );
      expect(stA.isBalanced, isTrue);

      final nextA = stA.nextYearOpeningBalance;
      expect(nextA.fiscalYear, 2027);
      expect(nextA.isAutoCarriedOver, isTrue);
      expect(nextA.accountsReceivable, 330000.0);
      expect(nextA.officerLoan, 55000.0);
      expect(nextA.accountsPayable, 25000.0);
      expect(nextA.retainedEarningsOrProprietorCapital, 250000.0);

      final stNextA = service.buildFinancialStatements(
        fiscalYear: 2027,
        opening: nextA,
        periodEntries: const [],
        isCorporate: true,
      );
      expect(stNextA.isBalanced, isTrue);

      // ケースB：還付超過（仮受消費税 10,000円 - 仮払消費税 40,000円 = 還付超過 30,000円）
      final salesB = createTestSales(
        id: 'sal_vat_ref',
        displayCode: 'INV-20261001-01',
        salesStatus: SalesStatus.billed,
        invoiceDate: DateTime(2026, 10, 1),
        subtotalAmount: 100000.0,
        taxAmount: 10000.0,
      );
      final expenseB = ExpenseRecord(
        id: 'exp_vat_ref',
        displayCode: 'EXP-20261015-01',
        status: ApprovalStatus.approved,
        date: DateTime(2026, 10, 15),
        title: '開発用ワークステーション購入',
        amount: 440000.0,
        taxRate: 0.10,
        taxAmount: 40000.0,
        category: '消耗品費',
        vendor: 'PCショップ',
        isReimbursable: false,
      );

      final entriesB = service.synthesizeEntries(
        salesRecords: [salesB],
        expenseRecords: [expenseB],
        payrollRecords: const [],
        taxRecords: const [],
        manualJournals: const [],
        isTaxExcluded: true,
        isCorporate: true,
      );

      final stB = service.buildFinancialStatements(
        fiscalYear: 2026,
        opening: opening2026,
        periodEntries: entriesB,
        isCorporate: true,
      );
      final nextB = stB.nextYearOpeningBalance;
      expect(nextB.prepaidTax, 30000.0);
      expect(nextB.accountsPayable, 0.0);
      expect(nextB.retainedEarningsOrProprietorCapital, -300000.0);

      final stNextB = service.buildFinancialStatements(
        fiscalYear: 2027,
        opening: nextB,
        periodEntries: const [],
        isCorporate: true,
      );
      expect(stNextB.isBalanced, isTrue);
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
      expect(rows.first.year, 2026);
      expect(rows.first.month, 4);
      expect(rows.first.openingBalance, 1000000.0);
      expect(rows.first.depositTotal, 300000.0);
      expect(rows.first.closingBalance, 1300000.0);

      expect(rows[1].year, 2026);
      expect(rows[1].month, 5);
      expect(rows[1].openingBalance, 1300000.0);
      expect(rows[1].closingBalance, 1300000.0);

      expect(rows[9].year, 2027);
      expect(rows[9].month, 1);
      expect(rows[9].openingBalance, 1100000.0);

      expect(rows.last.year, 2027);
      expect(rows.last.month, 3);
      expect(rows.last.depositTotal, 100000.0);
      expect(rows.last.closingBalance, 1200000.0);
    });

    test('仕訳帳CSVエクスポート(generateExportCsv)がダブルクォートエスケープ付きで出力されること', () {
      final entries = [
        LedgerEntry(
          id: 'csv_01',
          date: DateTime(2026, 4, 15),
          debitAccount: '売掛金',
          debitAmount: 100000.0,
          creditAccount: '売上高',
          creditAmount: 100000.0,
          description: '株式会社"テスト" / 開発費',
          taxCategory: '10%',
          sourceModule: 'sales',
        ),
      ];

      final csv = service.generateExportCsv(
        entries: entries,
        format: AccountingExportFormat.generic,
      );
      final lines = csv.trim().split('\n');
      expect(lines.length, 2);
      expect(lines[0], '日付,借方科目,借方金額,貸方科目,貸方金額,摘要,税区分,発生元');
      expect(
        lines[1],
        '2026/04/15,売掛金,100000,売上高,100000,"株式会社""テスト"" / 開発費",10%,sales',
      );
    });
    test('外部会計ソフト互換CSV（弥生会計・freee・マネーフォワード）が各仕様フォーマットで出力されること', () {
      final entries = [
        LedgerEntry(
          id: 'exp_csv_01',
          date: DateTime(2026, 5, 10),
          debitAccount: '通信費',
          debitAmount: 5000.0,
          creditAccount: '普通預金',
          creditAmount: 5000.0,
          description: 'クラウド利用料 "Proプラン"',
          taxCategory: '10%',
          sourceModule: 'expense',
        ),
        LedgerEntry(
          id: 'exp_csv_02',
          date: DateTime(2026, 5, 10),
          debitAccount: '仮払消費税',
          debitAmount: 500.0,
          creditAccount: '普通預金',
          creditAmount: 500.0,
          description: '消費税: クラウド利用料',
          taxCategory: '10%',
          sourceModule: 'expense',
        ),
      ];

      // 1. 弥生会計 仕訳インポート形式（識別フラグ2000・連番・全13列）
      final yayoiCsv = service.generateExportCsv(
        entries: entries,
        format: AccountingExportFormat.yayoi,
      );
      final yayoiLines = yayoiCsv.trim().split('\n');
      expect(yayoiLines.length, 3);
      expect(
        yayoiLines[0],
        '識別フラグ,伝票No,決算,取引日付,借方勘定科目,借方補助科目,借方税区分,借方金額,貸方勘定科目,貸方補助科目,貸方税区分,貸方金額,摘要',
      );
      expect(
        yayoiLines[1],
        '2000,1,,2026/05/10,通信費,,10%,5000,普通預金,,10%,5000,"クラウド利用料 ""Proプラン"""',
      );
      expect(
        yayoiLines[2],
        '2000,2,,2026/05/10,仮払消費税,,10%,500,普通預金,,10%,500,"消費税: クラウド利用料"',
      );

      // 2. freee会計 仕訳インポート形式（収支区分「振替」・管理番号ID・備考に貸方科目連結・全11列）
      final freeeCsv = service.generateExportCsv(
        entries: entries,
        format: AccountingExportFormat.freee,
      );
      final freeeLines = freeeCsv.trim().split('\n');
      expect(freeeLines.length, 3);
      expect(freeeLines[0], '収支区分,管理番号,発生日,決済期日,取引先,勘定科目,税区分,金額,税計算区分,税額,備考');
      expect(
        freeeLines[1],
        '振替,exp_csv_01,2026/05/10,,,通信費,10%,5000,内税,0,"普通預金 / クラウド利用料 ""Proプラン"""',
      );

      // 3. マネーフォワード クラウド仕訳形式（取引No連番・全11列）
      final mfCsv = service.generateExportCsv(
        entries: entries,
        format: AccountingExportFormat.moneyForward,
      );
      final mfLines = mfCsv.trim().split('\n');
      expect(mfLines.length, 3);
      expect(
        mfLines[0],
        '取引No,取引日,借方勘定科目,借方補助科目,借方税区分,借方金額(円),貸方勘定科目,借方補助科目,貸方税区分,貸方金額(円),摘要',
      );
      expect(
        mfLines[1],
        '1,2026/05/10,通信費,,10%,5000,普通預金,,10%,5000,"クラウド利用料 ""Proプラン"""',
      );
    });
  });
}
