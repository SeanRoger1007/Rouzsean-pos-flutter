/// A stock adjustment recorded outside of sales: a write-off (damaged,
/// expired, lost) or stock added back (found stock, correction).
class StockAdjustment {
  StockAdjustment(
    this.id,
    this.productId,
    this.type,
    this.quantity,
    this.unitCost,
    this.totalCost,
    this.reason,
    this.note,
    this.date,
  );

  static const String typeRemove = 'REMOVE';
  static const String typeAdd = 'ADD';

  static const String reasonDamaged = 'DAMAGED';
  static const String reasonExpired = 'EXPIRED';
  static const String reasonLost = 'LOST';
  static const String reasonFound = 'FOUND';
  static const String reasonCorrection = 'CORRECTION';
  static const String reasonOther = 'OTHER';

  /// Reasons offered for write-offs (stock removed).
  static const List<String> removeReasons = [
    reasonDamaged,
    reasonExpired,
    reasonLost,
    reasonCorrection,
    reasonOther,
  ];

  /// Reasons offered for stock added back.
  static const List<String> addReasons = [
    reasonFound,
    reasonCorrection,
    reasonOther,
  ];

  static String reasonLabel(String reason) {
    switch (reason) {
      case reasonDamaged:
        return 'Damaged';
      case reasonExpired:
        return 'Expired';
      case reasonLost:
        return 'Lost / Missing';
      case reasonFound:
        return 'Found stock';
      case reasonCorrection:
        return 'Correction';
      default:
        return 'Other';
    }
  }

  final int id;
  final int productId;

  /// [typeRemove] for a write-off or [typeAdd] for stock added back.
  final String type;

  /// Positive amount in product units (packs, or pack fractions for pieces).
  final double quantity;

  /// Average purchase cost per product unit at the time of the adjustment.
  final double unitCost;

  /// [quantity] x [unitCost], rounded to centavos.
  final double totalCost;

  final String reason;
  final String note;

  /// SQL date-time string in Philippine time.
  final String date;

  bool get isRemoval => type == typeRemove;
  bool get isAddition => type == typeAdd;
}
