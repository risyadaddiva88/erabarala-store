import 'item.dart';

class CartItem {
  final Item item;
  int quantity;
  // 'buy' atau 'refill', hanya untuk produk gas
  final String? gasType;

  CartItem({required this.item, this.quantity = 1, this.gasType});

  bool get isGasRefill => gasType == 'refill';

  double get subtotal => item.price * quantity;
}
