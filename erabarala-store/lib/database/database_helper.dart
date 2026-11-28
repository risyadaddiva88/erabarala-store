import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/item.dart';
import '../models/transaction.dart' as model;
import '../models/transaction_detail.dart';
import '../models/cart_item.dart';

class StockException implements Exception {
  final String message;
  StockException(this.message);
}

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('erabarala_store.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(
      path,
      version: 3,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        price REAL NOT NULL,
        image_path TEXT,
        stock INTEGER NOT NULL DEFAULT 0,
        empty_stock INTEGER NOT NULL DEFAULT 0,
        product_type TEXT NOT NULL DEFAULT 'regular'
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date_time TEXT NOT NULL,
        total_amount REAL NOT NULL,
        payment_method TEXT NOT NULL,
        note TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE transaction_details (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id INTEGER NOT NULL,
        item_id INTEGER NOT NULL,
        quantity INTEGER NOT NULL,
        subtotal REAL NOT NULL,
        gas_type TEXT,
        FOREIGN KEY (transaction_id) REFERENCES transactions (id) ON DELETE CASCADE,
        FOREIGN KEY (item_id) REFERENCES items (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE transaction_edit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id INTEGER NOT NULL,
        edited_at TEXT NOT NULL,
        change_type TEXT NOT NULL,
        data_before TEXT NOT NULL,
        data_after TEXT NOT NULL
      )
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE items ADD COLUMN image_path TEXT');
    }
    if (oldVersion < 3) {
      await db.execute(
          "ALTER TABLE items ADD COLUMN stock INTEGER NOT NULL DEFAULT 0");
      await db.execute(
          "ALTER TABLE items ADD COLUMN empty_stock INTEGER NOT NULL DEFAULT 0");
      await db.execute(
          "ALTER TABLE items ADD COLUMN product_type TEXT NOT NULL DEFAULT 'regular'");
      await db.execute('ALTER TABLE transactions ADD COLUMN note TEXT');
      await db.execute('ALTER TABLE transaction_details ADD COLUMN gas_type TEXT');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS transaction_edit_logs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          transaction_id INTEGER NOT NULL,
          edited_at TEXT NOT NULL,
          change_type TEXT NOT NULL,
          data_before TEXT NOT NULL,
          data_after TEXT NOT NULL
        )
      ''');
    }
  }

  // ── Item CRUD ──

  Future<int> insertItem(Item item) async {
    final db = await database;
    return await db.insert('items', item.toMap());
  }

  Future<List<Item>> getAllItems() async {
    final db = await database;
    final result = await db.query('items', orderBy: 'name ASC');
    return result.map((map) => Item.fromMap(map)).toList();
  }

  Future<Item?> getItem(int id) async {
    final db = await database;
    final result = await db.query('items', where: 'id = ?', whereArgs: [id]);
    if (result.isEmpty) return null;
    return Item.fromMap(result.first);
  }

  Future<int> updateItem(Item item) async {
    final db = await database;
    return await db.update(
      'items',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<int> deleteItem(int id) async {
    final db = await database;
    return await db.delete('items', where: 'id = ?', whereArgs: [id]);
  }

  // ── Stock operations (harus dipanggil di dalam db.transaction) ──

  /// Kembalikan (reversal) dampak stok dari satu detail transaksi lama.
  Future<void> _revertDetailStock(Transaction txn, TransactionDetail detail) async {
    final rows = await txn
        .query('items', where: 'id = ?', whereArgs: [detail.itemId]);
    if (rows.isEmpty) return; // barang sudah dihapus, tidak ada yang dikembalikan
    final item = Item.fromMap(rows.first);

    if (item.isGas) {
      // Gas: refill mengurangi berisi & menambah kosong; buy hanya mengurangi berisi.
      final isRefill = detail.gasType == 'refill';
      final newFilled = item.stock + detail.quantity;
      final newEmpty =
          item.emptyStock + (isRefill ? -detail.quantity : 0);
      if (newEmpty < 0) {
        throw StockException(
            'Stok gas kosong untuk "${item.name}" tidak cukup untuk pembatalan transaksi lama.');
      }
      await txn.update(
        'items',
        {'stock': newFilled, 'empty_stock': newEmpty},
        where: 'id = ?',
        whereArgs: [item.id],
      );
    } else {
      await txn.update(
        'items',
        {'stock': item.stock + detail.quantity},
        where: 'id = ?',
        whereArgs: [item.id],
      );
    }
  }

  /// Terapkan (apply) dampak stok dari satu detail transaksi baru.
  Future<void> _applyDetailStock(Transaction txn, TransactionDetail detail) async {
    final rows = await txn
        .query('items', where: 'id = ?', whereArgs: [detail.itemId]);
    if (rows.isEmpty) {
      throw StockException('Barang tidak ditemukan (ID ${detail.itemId}).');
    }
    final item = Item.fromMap(rows.first);
    final isRefill = detail.gasType == 'refill';

    if (item.isGas) {
      if (item.stock < detail.quantity) {
        throw StockException(
            'Stok gas berisi "${item.name}" tidak mencukupi (tersedia ${item.stock}, dibutuhkan ${detail.quantity}).');
      }
      final newEmpty =
          item.emptyStock + (isRefill ? detail.quantity : 0);
      await txn.update(
        'items',
        {'stock': item.stock - detail.quantity, 'empty_stock': newEmpty},
        where: 'id = ?',
        whereArgs: [item.id],
      );
    } else {
      if (item.stock < detail.quantity) {
        throw StockException(
            'Stok "${item.name}" tidak mencukupi (tersedia ${item.stock}, dibutuhkan ${detail.quantity}).');
      }
      await txn.update(
        'items',
        {'stock': item.stock - detail.quantity},
        where: 'id = ?',
        whereArgs: [item.id],
      );
    }
  }

  // ── Transaction Operations ──

  /// Simpan transaksi baru + detail + pengurangan stok secara atomik.
  /// Melempar [StockException] (tanpa perubahan apa pun) jika stok tidak cukup.
  Future<int> insertTransaction(
    model.Transaction transaction,
    List<TransactionDetail> details,
  ) async {
    final db = await database;
    int transactionId = 0;
    await db.transaction((txn) async {
      transactionId = await txn.insert('transactions', transaction.toMap());
      for (final detail in details) {
        final detailMap = detail.toMap();
        detailMap['transaction_id'] = transactionId;
        await txn.insert('transaction_details', detailMap);
        await _applyDetailStock(txn, detail);
      }
    });
    return transactionId;
  }

  /// Edit transaksi yang sudah ada: kembalikan dampak stok transaksi lama,
  /// lalu terapkan dampak transaksi baru — semuanya dalam satu database transaction.
  /// Identitas transaksi (id, tanggal dibuat) dipertahankan.
  Future<void> updateTransaction({
    required model.Transaction transaction,
    required List<TransactionDetail> newDetails,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final txId = transaction.id!;

      final oldTxRows =
          await txn.query('transactions', where: 'id = ?', whereArgs: [txId]);
      if (oldTxRows.isEmpty) {
        throw StockException('Transaksi #$txId tidak ditemukan.');
      }
      final oldTx = model.Transaction.fromMap(oldTxRows.first);

      final oldDetailRows = await txn.query('transaction_details',
          where: 'transaction_id = ?', whereArgs: [txId]);
      final oldDetails =
          oldDetailRows.map((m) => TransactionDetail.fromMap(m)).toList();

      // 1. Reversal dampak stok transaksi lama.
      for (final detail in oldDetails) {
        await _revertDetailStock(txn, detail);
      }

      // 2. Update baris transaksi: total, metode bayar, note. Tanggal asli dipertahankan
      //    kecuali null (maka dipakai tanggal lama).
      await txn.update(
        'transactions',
        {
          'total_amount': transaction.totalAmount,
          'payment_method': transaction.paymentMethod,
          'note': transaction.note,
        },
        where: 'id = ?',
        whereArgs: [txId],
      );

      // 3. Ganti detail: hapus lama, insert baru (transaction_id tetap).
      await txn
          .delete('transaction_details', where: 'transaction_id = ?', whereArgs: [txId]);
      for (final detail in newDetails) {
        final detailMap = detail.toMap();
        detailMap['transaction_id'] = txId;
        detailMap.remove('id');
        await txn.insert('transaction_details', detailMap);
        await _applyDetailStock(txn, detail);
      }

      // 4. Catat log edit lokal.
      final logData = {
        'before': {
          'total_amount': oldTx.totalAmount,
          'payment_method': oldTx.paymentMethod,
          'note': oldTx.note,
          'details': oldDetailRows,
        },
        'after': {
          'total_amount': transaction.totalAmount,
          'payment_method': transaction.paymentMethod,
          'note': transaction.note,
          'details': newDetails.map((d) => d.toMap()).toList(),
        },
      };
      await txn.insert('transaction_edit_logs', {
        'transaction_id': txId,
        'edited_at': DateTime.now().toIso8601String(),
        'change_type': 'edit',
        'data_before': logData['before'].toString(),
        'data_after': logData['after'].toString(),
      });
    });
  }

  Future<List<Map<String, dynamic>>> getEditLogs(int transactionId) async {
    final db = await database;
    return await db.query('transaction_edit_logs',
        where: 'transaction_id = ?',
        orderBy: 'edited_at DESC',
        whereArgs: [transactionId]);
  }

  Future<List<model.Transaction>> getAllTransactions() async {
    final db = await database;
    final result =
        await db.query('transactions', orderBy: 'date_time DESC');
    return result.map((map) => model.Transaction.fromMap(map)).toList();
  }

  Future<List<model.Transaction>> getTransactionsByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    final db = await database;
    final result = await db.query(
      'transactions',
      where: 'date_time >= ? AND date_time <= ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'date_time DESC',
    );
    return result.map((map) => model.Transaction.fromMap(map)).toList();
  }

  Future<List<TransactionDetail>> getTransactionDetails(
      int transactionId) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT td.*, i.name as item_name, i.price as item_price
      FROM transaction_details td
      LEFT JOIN items i ON td.item_id = i.id
      WHERE td.transaction_id = ?
    ''', [transactionId]);
    return result.map((map) => TransactionDetail.fromMap(map)).toList();
  }

  Future<double> getTotalRevenue(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(total_amount), 0) as total FROM transactions WHERE date_time >= ? AND date_time <= ?',
      [start.toIso8601String(), end.toIso8601String()],
    );
    return (result.first['total'] as num).toDouble();
  }

  Future<int> getTransactionCount(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM transactions WHERE date_time >= ? AND date_time <= ?',
      [start.toIso8601String(), end.toIso8601String()],
    );
    return (result.first['count'] as int);
  }

  Future<int> getTotalQuantitySold(DateTime start, DateTime end) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(td.quantity), 0) as total_qty
      FROM transaction_details td
      INNER JOIN transactions t ON td.transaction_id = t.id
      WHERE t.date_time >= ? AND t.date_time <= ?
    ''', [start.toIso8601String(), end.toIso8601String()]);
    return (result.first['total_qty'] as num).toInt();
  }

  Future<List<Map<String, dynamic>>> getItemSalesSummary(
      DateTime start, DateTime end) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT i.id, i.name, COALESCE(SUM(td.quantity), 0) as qty_sold,
             COALESCE(SUM(td.subtotal), 0) as total_revenue
      FROM items i
      LEFT JOIN transaction_details td ON i.id = td.item_id
      LEFT JOIN transactions t ON td.transaction_id = t.id
        AND t.date_time >= ? AND t.date_time <= ?
      GROUP BY i.id, i.name
      ORDER BY qty_sold DESC
    ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  Future<List<model.Transaction>> getTransactionsByDateRangeAndItem(
    DateTime start,
    DateTime end,
    int itemId,
  ) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT DISTINCT t.*
      FROM transactions t
      INNER JOIN transaction_details td ON t.id = td.transaction_id
      WHERE t.date_time >= ? AND t.date_time <= ? AND td.item_id = ?
      ORDER BY t.date_time DESC
    ''', [start.toIso8601String(), end.toIso8601String(), itemId]);
    return result.map((map) => model.Transaction.fromMap(map)).toList();
  }

  Future<void> close() async {
    final db = await database;
    db.close();
    _database = null;
  }
}
