/// Product or item represents the real product in store.
class Product {
  Product(
    this.id,
    this.name,
    this.barcode,
    this.unitPrice, {
    String? imagePath,
    this.lowStockThreshold = 10,
    this.categoryId = -1,
    this.isPack = false,
    this.piecesPerPack = 1,
    this.piecePrice = 0.0,
  }) : imagePath = imagePath ?? '';

  static const int undefinedId = -1;

  final int id;
  String name;
  String barcode;
  double unitPrice;
  String imagePath;
  int lowStockThreshold;
  int categoryId;
  bool isPack;
  int piecesPerPack;
  double piecePrice;

  Map<String, String> toMap() => {
    'id': '$id',
    'name': name,
    'barcode': barcode,
    'unitPrice': '$unitPrice',
    'imagePath': imagePath,
    'lowStockThreshold': '$lowStockThreshold',
    'categoryId': '$categoryId',
    'isPack': '$isPack',
    'piecesPerPack': '$piecesPerPack',
    'piecePrice': '$piecePrice',
  };
}
