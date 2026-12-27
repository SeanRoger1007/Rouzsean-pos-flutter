/// E-loading provider (Globe, Smart, ...).
class LoadingCategory {
  LoadingCategory(this.id, this.name, this.balance);

  final int id;
  final String name;
  double balance;
}

/// A load promo / denomination of a provider.
class LoadingSubCategory {
  LoadingSubCategory(
    this.id,
    this.categoryId,
    this.name,
    this.cost,
    this.price,
  );

  final int id;
  final int categoryId;
  final String name;
  final double cost;
  final double price;
}

/// A load sale or restock record.
class LoadingTransaction {
  LoadingTransaction(
    this.id,
    this.categoryId,
    this.subCategoryId,
    this.type,
    this.amountDeducted,
    this.amountSold,
    this.amountPaid,
    this.date,
    this.paymentMethod,
  );

  final int id;
  final int categoryId;
  final int subCategoryId;
  final String type; // SALE, RESTOCK
  final double amountDeducted;
  final double amountSold;
  final double amountPaid;
  final String date;
  final String paymentMethod;
}
