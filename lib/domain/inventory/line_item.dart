import 'dart:math' as math;

import '../../core/formatters.dart';
import 'product.dart';

/// LineItem of Sale.
class LineItem {
  factory LineItem(Product product, double quantity) =>
      LineItem.withId(undefined, product, quantity, product.unitPrice);

  LineItem.withId(
    this.id,
    this.product,
    this.quantity,
    this.unitPriceAtSale, [
    this.isPieceSale = false,
  ]);

  static const int undefined = -1;

  int id;
  final Product product;
  double quantity;
  double unitPriceAtSale;
  bool isPieceSale;

  void addQuantity(double amount) {
    quantity += amount;
  }

  /// Total price of this line. Piece sales are priced per piece, using the
  /// pack's `piecesPerPack` to convert the stored pack-fraction quantity.
  double get totalPriceAtSale {
    if (isPieceSale) {
      final actualPieces = (quantity * product.piecesPerPack).round();
      return product.piecePrice * actualPieces;
    }
    return unitPriceAtSale * quantity;
  }

  double get priceAtSale => unitPriceAtSale;
  set priceAtSale(double value) => unitPriceAtSale = value;

  Map<String, String> toMap() {
    final map = <String, String>{'name': product.name};

    var qty = quantity;
    var unit = '';
    if (product.isPack) {
      if (isPieceSale) {
        unit = ' Pc';
        qty = (quantity * product.piecesPerPack).roundToDouble();
      } else {
        unit = ' Pk';
      }
    }

    final qtyStr = qty == qty.truncateToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
    map['quantity'] = '$qtyStr$unit';
    map['price'] = fixed2(totalPriceAtSale);
    return map;
  }

  /// Rounds to the nearest integer piece count for piece sales.
  static int piecesOf(LineItem item) =>
      math.max(0, (item.quantity * item.product.piecesPerPack).round());

  @override
  bool operator ==(Object other) => other is LineItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
