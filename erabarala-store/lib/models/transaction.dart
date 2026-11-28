class Transaction {
  final int? id;
  final DateTime dateTime;
  final double totalAmount;
  final String paymentMethod; // 'Cash' atau 'QRIS'
  final String?
      note; // keterangan tambahan, mis. 'Beli Gas' / 'Isi Ulang Gas'

  Transaction({
    this.id,
    required this.dateTime,
    required this.totalAmount,
    required this.paymentMethod,
    this.note,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'date_time': dateTime.toIso8601String(),
      'total_amount': totalAmount,
      'payment_method': paymentMethod,
      'note': note,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'] as int?,
      dateTime: DateTime.parse(map['date_time'] as String),
      totalAmount: (map['total_amount'] as num).toDouble(),
      paymentMethod: map['payment_method'] as String,
      note: map['note'] as String?,
    );
  }

  Transaction copyWith({
    int? id,
    DateTime? dateTime,
    double? totalAmount,
    String? paymentMethod,
    String? note,
  }) {
    return Transaction(
      id: id ?? this.id,
      dateTime: dateTime ?? this.dateTime,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      note: note ?? this.note,
    );
  }
}
