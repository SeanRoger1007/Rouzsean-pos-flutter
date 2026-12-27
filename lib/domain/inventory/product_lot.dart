import '../../core/date_time_strategy.dart';
import 'product.dart';

/// Lot or bunch of product that is imported into the inventory.
class ProductLot {
  ProductLot(
    this.id,
    this.dateAdded,
    this.quantity,
    this.product,
    this.unitCost,
  );

  static const int undefinedId = -1;

  final int id;
  final String dateAdded;
  final double quantity;
  final Product product;
  final double unitCost;

  Map<String, String> toMap() => {
    'id': '$id',
    'dateAdded': DateTimeStrategy.format(dateAdded),
    'quantity': '$quantity',
    'productName': product.name,
    'cost': '$unitCost',
  };
}
