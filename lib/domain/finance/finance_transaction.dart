class FinanceTransaction {
  FinanceTransaction(
    this.id,
    this.categoryId,
    this.amount,
    this.date,
    this.account,
    this.notes, [
    this.categoryName = '',
  ]);

  final int id;
  final int categoryId;
  final double amount;
  final String date;
  final String account;
  final String notes;
  final String categoryName;
}
