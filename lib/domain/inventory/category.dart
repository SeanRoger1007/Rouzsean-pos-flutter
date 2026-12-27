/// Category represents a group of products.
class Category {
  Category(this.id, this.name, this.color, [this.icon = '']);

  Category.withoutId(this.name, this.color, [this.icon = ''])
    : id = undefinedId;

  static const int undefinedId = -1;

  final int id;
  String name;
  String color;
  String icon;

  Map<String, String> toMap() => {
    'id': '$id',
    'name': name,
    'color': color,
    'icon': icon,
  };
}
