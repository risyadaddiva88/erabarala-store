import 'package:flutter/foundation.dart';
import '../models/item.dart';
import '../models/cart_item.dart';

class CartProvider extends ChangeNotifier {
  final List<CartItem> _cartItems = [];

  List<CartItem> get cartItems => List.unmodifiable(_cartItems);

  double get totalAmount =>
      _cartItems.fold(0, (sum, item) => sum + item.subtotal);

  int get itemCount => _cartItems.fold(0, (sum, item) => sum + item.quantity);

  /// Gas dengan jenis transaksi berbeda (beli vs isi ulang) disimpan
  /// sebagai baris keranjang terpisah.
  int _indexOf(int itemId, String? gasType) {
    return _cartItems.indexWhere(
        (ci) => ci.item.id == itemId && ci.gasType == gasType);
  }

  /// Coba tambah item ke keranjang. Return null jika berhasil,
  /// atau pesan error jika stok tidak cukup.
  String? tryAddToCart(Item item, {String? gasType}) {
    if (item.isOutOfStock) {
      return '${item.name} stoknya habis';
    }
    final effectiveType = item.isGas ? (gasType ?? 'buy') : null;
    final index = _indexOf(item.id!, effectiveType);
    if (index != -1) {
      final totalQtyForItem = _cartItems
          .where((ci) => ci.item.id == item.id)
          .fold(0, (sum, ci) => sum + ci.quantity);
      if (totalQtyForItem + 1 > item.stock) {
        return 'Stok ${item.name} tidak cukup (tersedia ${item.stock})';
      }
      _cartItems[index].quantity++;
    } else {
      // Stok gabungan semua baris item yang sama juga tidak boleh melebihi stok.
      final totalQtyForItem = _cartItems
          .where((ci) => ci.item.id == item.id)
          .fold(0, (sum, ci) => sum + ci.quantity);
      if (totalQtyForItem + 1 > item.stock) {
        return 'Stok ${item.name} tidak cukup (tersedia ${item.stock})';
      }
      _cartItems.add(
          CartItem(item: item, gasType: item.isGas ? effectiveType : null));
    }
    notifyListeners();
    return null;
  }

  void removeFromCart(int itemId, {String? gasType}) {
    _cartItems.removeWhere(
        (ci) => ci.item.id == itemId && ci.gasType == gasType);
    notifyListeners();
  }

  /// Return null jika berhasil, pesan error jika melebihi stok.
  String? incrementQuantity(int itemId, {String? gasType}) {
    final index = _indexOf(itemId, gasType);
    if (index != -1) {
      final entry = _cartItems[index];
      final totalQtyForItem = _cartItems
          .where((ci) => ci.item.id == itemId)
          .fold(0, (sum, ci) => sum + ci.quantity);
      if (totalQtyForItem + 1 > entry.item.stock) {
        return 'Stok ${entry.item.name} tidak cukup (tersedia ${entry.item.stock})';
      }
      entry.quantity++;
      notifyListeners();
    }
    return null;
  }

  void decrementQuantity(int itemId, {String? gasType}) {
    final index = _indexOf(itemId, gasType);
    if (index != -1) {
      if (_cartItems[index].quantity > 1) {
        _cartItems[index].quantity--;
      } else {
        _cartItems.removeAt(index);
      }
      notifyListeners();
    }
  }

  void clearCart() {
    _cartItems.clear();
    notifyListeners();
  }
}
