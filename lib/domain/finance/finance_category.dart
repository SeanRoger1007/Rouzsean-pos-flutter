class FinanceCategory {
  FinanceCategory(this.id, this.name, this.type);

  final int id;
  final String name;
  final String type; // EXPENSE or INCOME

  bool get isCustom => id == -2;
}
