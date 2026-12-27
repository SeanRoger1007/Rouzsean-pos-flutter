/// Table and database names (port of `DatabaseContents`).
abstract final class DatabaseContents {
  static const String database = 'com.refresh.db1';
  static const String databaseFileName = 'POS.db';
  static const int databaseVersion = 30;

  static const String tableProductCatalog = 'product_catalog';
  static const String tableStock = 'stock';
  static const String tableSale = 'sale';
  static const String tableSaleLineItem = 'sale_lineitem';
  static const String tableStockSum = 'stock_sum';
  static const String tableCapital = 'capital';
  static const String tableStaff = 'staff';
  static const String tableStaffWorkLog = 'staff_work_log';
  static const String tableCategory = 'category';
  static const String tableFinanceCategory = 'finance_category';
  static const String tableFinanceTransaction = 'finance_transaction';
  static const String tableLoadingCategory = 'loading_category';
  static const String tableLoadingSubCategory = 'loading_subcategory';
  static const String tableLoadingTransaction = 'loading_transaction';
  static const String tableCustomer = 'customer';
  static const String tableCustomerLedger = 'customer_ledger';
  static const String tableSaleReturn = 'sale_return';
  static const String tableSaleReturnItem = 'sale_return_item';
  static const String tableStockAdjustment = 'stock_adjustment';
  static const String tableShift = 'shift';
  static const String language = 'language';
}
