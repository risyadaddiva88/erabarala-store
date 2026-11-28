class Item {
  static const int lowStockThreshold = 5;
  static const String typeRegular = 'regular';
  static const String typeGas = 'gas';

  final int? id;
  final String name;
  final double price;
  final String? imagePath;
  final int stock; // gas berisi untuk produk gas
  final int emptyStock; // gas kosong, hanya relevan untuk produk gas
  final String productType; // 'regular' atau 'gas'

  Item({
    this.id,
    required this.name,
    required this.price,
    this.imagePath,
    this.stock = 0,
    this.emptyStock = 0,
    this.productType = typeRegular,
  });

  bool get isGas => productType == typeGas;
  bool get isOutOfStock => stock <= 0;
  bool get isLowStock => !isOutOfStock && stock <= lowStockThreshold;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'price': price,
      'image_path': imagePath,
      'stock': stock,
      'empty_stock': emptyStock,
      'product_type': productType,
    };
  }

  factory Item.fromMap(Map<String, dynamic> map) {
    return Item(
      id: map['id'] as int?,
      name: map['name'] as String,
      price: (map['price'] as num).toDouble(),
      imagePath: map['image_path'] as String?,
      stock: (map['stock'] as num?)?.toInt() ?? 0,
      emptyStock: (map['empty_stock'] as num?)?.toInt() ?? 0,
      productType: (map['product_type'] as String?) ?? typeRegular,
    );
  }

  Item copyWith({
    int? id,
    String? name,
    double? price,
    String? imagePath,
    int? stock,
    int? emptyStock,
    String? productType,
  }) {
    return Item(
      id: id ?? this.id,
      name: name ?? this.name,
      price: price ?? this.price,
      imagePath: imagePath ?? this.imagePath,
      stock: stock ?? this.stock,
      emptyStock: emptyStock ?? this.emptyStock,
      productType: productType ?? this.productType,
    );
  }
}
