import '../sale/sale_return.dart' show roundMoney;

/// A cashier shift: opened with an opening float, closed with a counted
/// drawer and a frozen Z-reading ([reportJson]).
class Shift {
  Shift({
    required this.id,
    required this.status,
    required this.openedAt,
    required this.openedBy,
    required this.openingCash,
    required this.registerAtOpen,
    required this.gcashAtOpen,
    this.closedAt,
    this.closedBy = '',
    this.countedCash,
    this.expectedCash,
    this.variance,
    this.gcashEnd,
    this.totalSales = 0,
    this.notes = '',
    this.reportJson = '',
  });

  static const String statusOpen = 'OPEN';
  static const String statusClosed = 'CLOSED';

  final int id;
  final String status;
  final String openedAt;
  final String openedBy;
  final double openingCash;

  /// Cash Register (`store_cash`) and GCash balance when the shift opened.
  final double registerAtOpen;
  final double gcashAtOpen;

  final String? closedAt;
  final String closedBy;
  final double? countedCash;
  final double? expectedCash;
  final double? variance;
  final double? gcashEnd;
  final double totalSales;
  final String notes;

  /// The frozen Z-reading saved when the shift closed.
  final String reportJson;

  bool get isOpen => status == statusOpen;
}

/// Raw money totals collected for a time window [start, end].
class ShiftTotals {
  ShiftTotals({
    this.salesCount = 0,
    this.grossSales = 0,
    this.discounts = 0,
    this.cashSales = 0,
    this.gcashSales = 0,
    this.utangSales = 0,
    this.returnCount = 0,
    this.voidCount = 0,
    this.cashRefunds = 0,
    this.gcashRefunds = 0,
    this.utangRefunds = 0,
    this.cashCollections = 0,
    this.gcashCollections = 0,
    this.cashLoadingSales = 0,
    this.gcashLoadingSales = 0,
    this.cashExpenses = 0,
    this.gcashExpenses = 0,
    this.cashIncome = 0,
    this.gcashIncome = 0,
    this.expenseCount = 0,
  });

  final int salesCount;
  final double grossSales;
  final double discounts;
  final double cashSales;
  final double gcashSales;
  final double utangSales;

  final int returnCount;
  final int voidCount;
  final double cashRefunds;
  final double gcashRefunds;
  final double utangRefunds;

  /// Utang payments collected in cash / GCash during the shift.
  final double cashCollections;
  final double gcashCollections;

  /// E-loading sold during the shift, paid in cash / GCash.
  final double cashLoadingSales;
  final double gcashLoadingSales;

  /// Finance expenses by account (restock, bills, owner use, withdrawals...).
  final double cashExpenses;
  final double gcashExpenses;

  /// Finance income by account.
  final double cashIncome;
  final double gcashIncome;

  /// Number of expense transactions in the window.
  final int expenseCount;

  Map<String, Object?> toJson() => {
    'sales_count': salesCount,
    'gross_sales': grossSales,
    'discounts': discounts,
    'cash_sales': cashSales,
    'gcash_sales': gcashSales,
    'utang_sales': utangSales,
    'return_count': returnCount,
    'void_count': voidCount,
    'cash_refunds': cashRefunds,
    'gcash_refunds': gcashRefunds,
    'utang_refunds': utangRefunds,
    'cash_collections': cashCollections,
    'gcash_collections': gcashCollections,
    'cash_loading_sales': cashLoadingSales,
    'gcash_loading_sales': gcashLoadingSales,
    'cash_expenses': cashExpenses,
    'gcash_expenses': gcashExpenses,
    'cash_income': cashIncome,
    'gcash_income': gcashIncome,
    'expense_count': expenseCount,
  };

  factory ShiftTotals.fromJson(Map<String, Object?> json) {
    double d(String key) => (json[key] as num?)?.toDouble() ?? 0.0;
    int i(String key) => (json[key] as num?)?.toInt() ?? 0;
    return ShiftTotals(
      salesCount: i('sales_count'),
      grossSales: d('gross_sales'),
      discounts: d('discounts'),
      cashSales: d('cash_sales'),
      gcashSales: d('gcash_sales'),
      utangSales: d('utang_sales'),
      returnCount: i('return_count'),
      voidCount: i('void_count'),
      cashRefunds: d('cash_refunds'),
      gcashRefunds: d('gcash_refunds'),
      utangRefunds: d('utang_refunds'),
      cashCollections: d('cash_collections'),
      gcashCollections: d('gcash_collections'),
      cashLoadingSales: d('cash_loading_sales'),
      gcashLoadingSales: d('gcash_loading_sales'),
      cashExpenses: d('cash_expenses'),
      gcashExpenses: d('gcash_expenses'),
      cashIncome: d('cash_income'),
      gcashIncome: d('gcash_income'),
      expenseCount: i('expense_count'),
    );
  }
}

/// An X-reading (shift still open) or Z-reading (shift closed): sales by
/// payment method, voids / refunds, cash drawer reconciliation and GCash
/// movement for one shift.
class ShiftReading {
  ShiftReading({
    required this.shiftId,
    required this.isFinal,
    required this.openedAt,
    required this.asOf,
    required this.cashier,
    this.closedBy = '',
    required this.openingCash,
    required this.registerAtOpen,
    required this.registerNow,
    required this.gcashAtOpen,
    required this.gcashNow,
    required this.totals,
    this.countedCash,
    this.notes = '',
  });

  final int shiftId;

  /// True for a Z-reading (closed shift), false for a live X-reading.
  final bool isFinal;
  final String openedAt;

  /// Report time: when the shift closed, or "now" for an X-reading.
  final String asOf;
  final String cashier;
  final String closedBy;

  /// Opening float entered when the shift was opened.
  final double openingCash;

  /// Cash Register (`store_cash`) when the shift opened / at report time.
  final double registerAtOpen;
  final double registerNow;

  /// GCash balance when the shift opened / at report time.
  final double gcashAtOpen;
  final double gcashNow;

  final ShiftTotals totals;
  final double? countedCash;
  final String notes;

  double get netCashSales => roundMoney(totals.cashSales - totals.cashRefunds);
  double get netGcashSales =>
      roundMoney(totals.gcashSales - totals.gcashRefunds);
  double get netUtangSales =>
      roundMoney(totals.utangSales - totals.utangRefunds);

  double get totalRefunds => roundMoney(
    totals.cashRefunds + totals.gcashRefunds + totals.utangRefunds,
  );

  /// Sales minus voids / refunds of any payment method.
  double get netSales => roundMoney(totals.grossSales - totalRefunds);

  /// Cash movement we can attribute to a known source during the shift.
  double get cashItemized => roundMoney(
    netCashSales +
        totals.cashCollections +
        totals.cashLoadingSales -
        totals.cashExpenses +
        totals.cashIncome,
  );

  /// Change of the Cash Register balance during the shift.
  double get cashRegisterDelta => roundMoney(registerNow - registerAtOpen);

  /// Cash that moved without a recorded source (manual balance edits, other
  /// devices on sync, expenses dated on the same day before the shift...).
  double get cashOther => roundMoney(cashRegisterDelta - cashItemized);

  /// What should be in the drawer: opening float plus everything that moved
  /// through the Cash Register during the shift.
  double get expectedCash => roundMoney(openingCash + cashRegisterDelta);

  double get gcashItemized => roundMoney(
    netGcashSales +
        totals.gcashCollections +
        totals.gcashLoadingSales -
        totals.gcashExpenses +
        totals.gcashIncome,
  );

  double get gcashNetChange => roundMoney(gcashNow - gcashAtOpen);
  double get gcashOther => roundMoney(gcashNetChange - gcashItemized);

  /// Counted cash minus expected cash (negative = short, positive = over).
  double? get variance {
    final counted = countedCash;
    if (counted == null) return null;
    return roundMoney(counted - expectedCash);
  }

  bool get hasVariance => variance != null && variance!.abs() > 0.005;

  ShiftReading frozen({
    required double counted,
    required String closedBy,
    required String notes,
    required String closedAt,
  }) {
    return ShiftReading(
      shiftId: shiftId,
      isFinal: true,
      openedAt: openedAt,
      asOf: closedAt,
      cashier: cashier,
      closedBy: closedBy,
      openingCash: openingCash,
      registerAtOpen: registerAtOpen,
      registerNow: registerNow,
      gcashAtOpen: gcashAtOpen,
      gcashNow: gcashNow,
      totals: totals,
      countedCash: roundMoney(counted),
      notes: notes,
    );
  }

  Map<String, Object?> toJson() => {
    'shift_id': shiftId,
    'is_final': isFinal,
    'opened_at': openedAt,
    'as_of': asOf,
    'cashier': cashier,
    'closed_by': closedBy,
    'opening_cash': openingCash,
    'register_at_open': registerAtOpen,
    'register_now': registerNow,
    'gcash_at_open': gcashAtOpen,
    'gcash_now': gcashNow,
    'counted_cash': countedCash,
    'notes': notes,
    'totals': totals.toJson(),
  };

  factory ShiftReading.fromJson(Map<String, Object?> json) {
    double d(String key) => (json[key] as num?)?.toDouble() ?? 0.0;
    return ShiftReading(
      shiftId: (json['shift_id'] as num?)?.toInt() ?? 0,
      isFinal: json['is_final'] == true,
      openedAt: json['opened_at'] as String? ?? '',
      asOf: json['as_of'] as String? ?? '',
      cashier: json['cashier'] as String? ?? '',
      closedBy: json['closed_by'] as String? ?? '',
      openingCash: d('opening_cash'),
      registerAtOpen: d('register_at_open'),
      registerNow: d('register_now'),
      gcashAtOpen: d('gcash_at_open'),
      gcashNow: d('gcash_now'),
      countedCash: (json['counted_cash'] as num?)?.toDouble(),
      notes: json['notes'] as String? ?? '',
      totals: ShiftTotals.fromJson(
        (json['totals'] as Map?)?.cast<String, Object?>() ?? const {},
      ),
    );
  }
}

/// Result of closing a shift: the frozen Z-reading or an error message.
class ShiftCloseResult {
  ShiftCloseResult.success(ShiftReading this.reading) : error = null;
  ShiftCloseResult.error(this.error) : reading = null;

  final ShiftReading? reading;
  final String? error;
}

enum ReadingTone { normal, good, bad, muted }

/// One label / value line of a reading report.
class ReadingLine {
  const ReadingLine.amount(
    this.label,
    double this.amount, {
    this.strong = false,
    this.tone = ReadingTone.normal,
  }) : text = null;

  const ReadingLine.text(
    this.label,
    String this.text, {
    this.strong = false,
    this.tone = ReadingTone.normal,
  }) : amount = null;

  final String label;
  final double? amount;
  final String? text;
  final bool strong;
  final ReadingTone tone;
}

/// A titled group of [ReadingLine]s (shared by the on-screen reading and the
/// printed PDF).
class ReadingBlock {
  ReadingBlock(this.title, this.lines);

  final String title;
  final List<ReadingLine> lines;
}

/// Builds the report sections of [r] in display order.
List<ReadingBlock> buildReadingBlocks(ShiftReading r) {
  final t = r.totals;
  return [
    ReadingBlock('SALES', [
      ReadingLine.text('Transactions', '${t.salesCount}'),
      ReadingLine.amount('Gross sales', t.grossSales),
      if (t.discounts > 0.005)
        ReadingLine.amount('Discounts', -t.discounts, tone: ReadingTone.muted),
      ReadingLine.amount('Net sales', r.netSales, strong: true),
      ReadingLine.amount('Cash', t.cashSales),
      ReadingLine.amount('GCash', t.gcashSales),
      ReadingLine.amount('Utang', t.utangSales),
    ]),
    ReadingBlock('VOIDS & REFUNDS', [
      ReadingLine.text('Records', '${t.returnCount} (${t.voidCount} void)'),
      ReadingLine.amount('Cash refunds', -t.cashRefunds),
      ReadingLine.amount('GCash refunds', -t.gcashRefunds),
      ReadingLine.amount('Utang reversals', -t.utangRefunds),
    ]),
    ReadingBlock('CASH DRAWER', [
      ReadingLine.amount('Opening float', r.openingCash),
      ReadingLine.amount('Cash sales', t.cashSales),
      ReadingLine.amount('Cash refunds', -t.cashRefunds),
      ReadingLine.amount('Utang payments (cash)', t.cashCollections),
      ReadingLine.amount('Loading sales (cash)', t.cashLoadingSales),
      ReadingLine.amount('Cash expenses', -t.cashExpenses),
      ReadingLine.amount('Other income', t.cashIncome),
      if (r.cashOther.abs() > 0.005)
        ReadingLine.amount(
          'Other adjustments',
          r.cashOther,
          tone: ReadingTone.muted,
        ),
      ReadingLine.amount('Expected cash', r.expectedCash, strong: true),
      if (r.countedCash != null) ...[
        ReadingLine.amount('Counted cash', r.countedCash!, strong: true),
        if (r.hasVariance)
          ReadingLine.amount(
            r.variance! > 0 ? 'Over' : 'Short',
            r.variance!.abs(),
            strong: true,
            tone: r.variance! > 0 ? ReadingTone.good : ReadingTone.bad,
          )
        else
          const ReadingLine.text(
            'Over / Short',
            'Balanced',
            strong: true,
            tone: ReadingTone.good,
          ),
      ],
    ]),
    ReadingBlock('GCASH', [
      ReadingLine.amount('GCash sales', t.gcashSales),
      ReadingLine.amount('GCash refunds', -t.gcashRefunds),
      ReadingLine.amount('Utang payments (GCash)', t.gcashCollections),
      ReadingLine.amount('Loading sales (GCash)', t.gcashLoadingSales),
      ReadingLine.amount('GCash expenses', -t.gcashExpenses),
      ReadingLine.amount('Other income', t.gcashIncome),
      if (r.gcashOther.abs() > 0.005)
        ReadingLine.amount(
          'Other adjustments',
          r.gcashOther,
          tone: ReadingTone.muted,
        ),
      ReadingLine.amount('Net change', r.gcashNetChange, strong: true),
      ReadingLine.amount('GCash balance', r.gcashNow, strong: true),
    ]),
  ];
}
