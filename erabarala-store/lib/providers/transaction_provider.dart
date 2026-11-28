import 'package:flutter/foundation.dart';
import '../database/database_helper.dart';
import '../models/transaction.dart' as model;
import '../models/transaction_detail.dart';
import '../models/cart_item.dart';

class TransactionProvider extends ChangeNotifier {
  List<model.Transaction> _transactions = [];
  bool _isLoading = false;

  List<model.Transaction> get transactions => _transactions;
  bool get isLoading => _isLoading;

  final DatabaseHelper _db = DatabaseHelper.instance;

  /// Simpan transaksi baru. Melempar [StockException] jika stok tidak cukup;
  /// dalam hal itu tidak ada data yang berubah.
  Future<int> checkout(
    List<CartItem> cartItems,
    double totalAmount,
    String paymentMethod,
  ) async {
    final transaction = model.Transaction(
      dateTime: DateTime.now(),
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      note: _buildNote(cartItems),
    );

    final details = cartItems.map((ci) {
      return TransactionDetail(
        transactionId: 0,
        itemId: ci.item.id!,
        quantity: ci.quantity,
        subtotal: ci.subtotal,
        gasType: ci.isGasRefill ? 'refill' : (ci.item.isGas ? 'buy' : null),
      );
    }).toList();

    final transactionId = await _db.insertTransaction(transaction, details);
    await loadTransactions();
    return transactionId;
  }

  String? _buildNote(List<CartItem> cartItems) {
    final hasRefill = cartItems.any((ci) => ci.isGasRefill);
    final hasBuy = cartItems.any((ci) => ci.item.isGas && !ci.isGasRefill);
    if (hasRefill && hasBuy) return 'Beli Gas & Isi Ulang';
    if (hasRefill) return 'Isi Ulang Gas';
    if (hasBuy) return 'Beli Gas';
    return null;
  }

  /// Edit transaksi yang sudah tersimpan dengan koreksi stok atomik.
  /// [newDetails] adalah daftar detail hasil koreksi; transaction_id pada
  /// masing-masing akan diarahkan ke transaksi yang diedit.
  Future<void> editTransaction(
    model.Transaction transaction,
    List<TransactionDetail> newDetails,
  ) async {
    await _db.updateTransaction(
      transaction: transaction,
      newDetails: newDetails,
    );
    await loadTransactions();
  }

  Future<void> loadTransactions() async {
    _isLoading = true;
    notifyListeners();
    _transactions = await _db.getAllTransactions();
    _isLoading = false;
    notifyListeners();
  }

  Future<List<model.Transaction>> getTransactionsByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    return await _db.getTransactionsByDateRange(start, end);
  }

  Future<List<TransactionDetail>> getTransactionDetails(
      int transactionId) async {
    return await _db.getTransactionDetails(transactionId);
  }

  Future<double> getTotalRevenue(DateTime start, DateTime end) async {
    return await _db.getTotalRevenue(start, end);
  }

  Future<int> getTransactionCount(DateTime start, DateTime end) async {
    return await _db.getTransactionCount(start, end);
  }

  Future<int> getTotalQuantitySold(DateTime start, DateTime end) async {
    return await _db.getTotalQuantitySold(start, end);
  }

  Future<List<Map<String, dynamic>>> getItemSalesSummary(
      DateTime start, DateTime end) async {
    return await _db.getItemSalesSummary(start, end);
  }

  Future<List<model.Transaction>> getTransactionsByDateRangeAndItem(
    DateTime start,
    DateTime end,
    int itemId,
  ) async {
    return await _db.getTransactionsByDateRangeAndItem(start, end, itemId);
  }
}
