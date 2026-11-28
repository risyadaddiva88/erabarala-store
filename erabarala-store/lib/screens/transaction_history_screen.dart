import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../providers/item_provider.dart';
import '../models/transaction.dart' as model;
import '../models/transaction_detail.dart';
import '../models/item.dart';
import '../database/database_helper.dart';
import '../widgets/currency_formatter.dart';
import '../services/printer_service.dart';
import '../theme/app_theme.dart';

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  DateTime? _filterStart;
  DateTime? _filterEnd;
  String? _filterError;

  /// Daftar transaksi hasil filter tanggal.
  /// Jumlah transaksi dan total nominal dihitung dari daftar ini,
  /// bukan dari keseluruhan data di database.
  List<model.Transaction> _getFilteredTransactions(
      List<model.Transaction> all) {
    if (_filterStart == null || _filterEnd == null) return all;
    // Awal hari 00:00 untuk tanggal awal dan akhir hari 23:59:59.999
    // untuk tanggal akhir, agar transaksi di tanggal batas ikut terhitung.
    final start = DateTime(
        _filterStart!.year, _filterStart!.month, _filterStart!.day);
    final end = DateTime(_filterEnd!.year, _filterEnd!.month,
        _filterEnd!.day, 23, 59, 59, 999);
    return all
        .where((tx) =>
            !tx.dateTime.isBefore(start) && !tx.dateTime.isAfter(end))
        .toList();
  }

  Future<void> _pickStartDate() async {
    final picked = await _pickDate(_filterStart ?? DateTime.now());
    if (picked == null) return;
    setState(() {
      _filterStart = picked;
      if (_filterEnd != null &&
          DateUtils.dateOnly(picked).isAfter(DateUtils.dateOnly(_filterEnd!))) {
        _filterError =
            'Tanggal awal tidak boleh lebih besar dari tanggal akhir';
      } else {
        _filterError = null;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await _pickDate(_filterEnd ?? DateTime.now());
    if (picked == null) return;
    setState(() {
      _filterEnd = picked;
      if (_filterStart != null &&
          DateUtils.dateOnly(_filterStart!)
              .isAfter(DateUtils.dateOnly(picked))) {
        _filterError =
            'Tanggal awal tidak boleh lebih besar dari tanggal akhir';
      } else {
        _filterError = null;
      }
    });
  }

  Future<DateTime?> _pickDate(DateTime initial) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primaryYellow,
                  onPrimary: AppTheme.darkGray,
                ),
          ),
          child: child!,
        );
      },
    );
  }

  void _resetFilter() {
    setState(() {
      _filterStart = null;
      _filterEnd = null;
      _filterError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_rounded,
                color: AppTheme.primaryYellow, size: 24),
            const SizedBox(width: 8),
            const Text('Riwayat Transaksi'),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: Consumer<TransactionProvider>(
              builder: (context, provider, _) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                final filtered = _getFilteredTransactions(
                    provider.transactions);
                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long_rounded,
                            size: 72, color: Colors.grey.shade600),
                        const SizedBox(height: 12),
                        Text(
                          _filterStart != null || _filterEnd != null
                              ? 'Tidak ada transaksi pada rentang ini'
                              : 'Belum ada transaksi',
                          style: TextStyle(
                              fontSize: 18, color: Colors.grey.shade400),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final tx = filtered[index];
                    return _TransactionTile(transaction: tx, index: index);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    final dateFormat = DateFormat('dd/MM/yyyy');
    final hasFilter = _filterStart != null || _filterEnd != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _DateFieldButton(
                  label: _filterStart != null
                      ? dateFormat.format(_filterStart!)
                      : 'Tanggal Awal',
                  icon: Icons.calendar_today,
                  onTap: _pickStartDate,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('s.d.'),
              ),
              Expanded(
                child: _DateFieldButton(
                  label: _filterEnd != null
                      ? dateFormat.format(_filterEnd!)
                      : 'Tanggal Akhir',
                  icon: Icons.calendar_today,
                  onTap: _pickEndDate,
                ),
              ),
              if (hasFilter)
                IconButton(
                  tooltip: 'Reset filter',
                  icon: const Icon(Icons.filter_alt_off_rounded,
                      color: Colors.redAccent),
                  onPressed: _resetFilter,
                ),
            ],
          ),
          if (_filterError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.redAccent, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _filterError!,
                      style:
                          const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          // Ringkasan dihitung dari hasil filter, dengan sumber data yang sama
          // dengan daftar transaksi di atas.
          Consumer<TransactionProvider>(
            builder: (context, provider, _) {
              final filtered =
                  _getFilteredTransactions(provider.transactions);
              final totalNominal = filtered.fold<double>(
                  0, (sum, tx) => sum + tx.totalAmount);
              return Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  '${filtered.length} transaksi | Total: ${formatRupiah(totalNominal)}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DateFieldButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _DateFieldButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.primaryYellow.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: AppTheme.primaryYellow.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.primaryYellow),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryYellow,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final model.Transaction transaction;
  final int index;

  const _TransactionTile({required this.transaction, required this.index});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final isCash = transaction.paymentMethod == 'Cash';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isCash
              ? Colors.green.withValues(alpha: 0.2)
              : Colors.purple.withValues(alpha: 0.2),
          child: Icon(
            isCash ? Icons.money : Icons.qr_code,
            color: isCash ? Colors.green : Colors.purple,
            size: 20,
          ),
        ),
        title: Text(
          formatRupiah(transaction.totalAmount),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${dateFormat.format(transaction.dateTime)} | ${transaction.paymentMethod}'
          '${transaction.note != null ? ' | ${transaction.note}' : ''}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Icon(Icons.chevron_right, color: Colors.grey.shade500),
        onTap: () => _showTransactionDetail(context),
      ),
    );
  }

  Future<void> _showTransactionDetail(BuildContext context) async {
    final provider = context.read<TransactionProvider>();
    final details = await provider.getTransactionDetails(transaction.id!);
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _TransactionDetailSheet(
        transaction: transaction,
        details: details,
      ),
    );
  }
}

class _TransactionDetailSheet extends StatelessWidget {
  final model.Transaction transaction;
  final List<TransactionDetail> details;

  const _TransactionDetailSheet({
    required this.transaction,
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final isCash = transaction.paymentMethod == 'Cash';
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, scrollController) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade600,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Transaksi #${transaction.id}',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Chip(
                        label: Text(
                          transaction.paymentMethod,
                          style: TextStyle(
                            color: isCash
                                ? Colors.green.shade900
                                : Colors.purple.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: isCash
                            ? Colors.green.withValues(alpha: 0.2)
                            : Colors.purple.withValues(alpha: 0.2),
                        side: BorderSide.none,
                      ),
                    ],
                  ),
                  Text(
                    dateFormat.format(transaction.dateTime),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: details.length,
                itemBuilder: (context, index) {
                  final detail = details[index];
                  final gasLabel = detail.gasType == 'refill'
                      ? ' (Isi Ulang)'
                      : detail.gasType == 'buy'
                          ? ' (Beli Gas)'
                          : '';
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          AppTheme.primaryYellow.withValues(alpha: 0.15),
                      radius: 18,
                      child: Text(
                        '${detail.quantity}x',
                        style: TextStyle(
                          color: AppTheme.primaryYellow,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    title: Text(
                      '${detail.itemName ?? 'Item #${detail.itemId}'}$gasLabel',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      '${detail.quantity} x ${formatRupiah(detail.itemPrice ?? 0)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Text(
                      formatRupiah(detail.subtotal),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryYellow,
                      ),
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total:',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        formatRupiah(transaction.totalAmount),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryYellow,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _editTransaction(context),
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Edit'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _printReceipt(context),
                          icon: const Icon(Icons.print_rounded),
                          label: const Text('Cetak Nota'),
                          style: FilledButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _editTransaction(BuildContext context) async {
    final itemProvider = context.read<ItemProvider>();
    await itemProvider.loadItems();
    if (!context.mounted) return;
    Navigator.pop(context); // tutup sheet detail dulu
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _EditTransactionSheet(
        transaction: transaction,
        details: details,
      ),
    );
  }

  Future<void> _printReceipt(BuildContext context) async {
    try {
      final connected = await PrinterService.instance.isConnected();
      if (!connected) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Printer tidak terhubung. Hubungkan di menu Printer.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
      // Ambil ulang detail dari database agar struk mencerminkan data terbaru
      // jika transaksi sudah pernah diedit.
      final latestDetails = await DatabaseHelper.instance
          .getTransactionDetails(transaction.id!);
      final allTx = await DatabaseHelper.instance.getAllTransactions();
      final latestTx =
          allTx.firstWhere((t) => t.id == transaction.id!, orElse: () => transaction);
      await PrinterService.instance.printReceipt(latestTx, latestDetails);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nota berhasil dicetak!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mencetak: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

/// Sheet untuk mengedit transaksi yang sudah tersimpan.
/// Perubahan disimpan lewat TransactionProvider.editTransaction yang
/// melakukan koreksi stok (reversal lama + apply baru) dalam satu
/// database transaction.
class _EditTransactionSheet extends StatefulWidget {
  final model.Transaction transaction;
  final List<TransactionDetail> details;

  const _EditTransactionSheet({
    required this.transaction,
    required this.details,
  });

  @override
  State<_EditTransactionSheet> createState() => _EditTransactionSheetState();
}

class _EditTransactionSheetState extends State<_EditTransactionSheet> {
  late List<TransactionDetail> _details;
  late String _paymentMethod;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _details = widget.details
        .map((d) => TransactionDetail(
              id: d.id,
              transactionId: d.transactionId,
              itemId: d.itemId,
              quantity: d.quantity,
              subtotal: d.subtotal,
              itemName: d.itemName,
              itemPrice: d.itemPrice,
              gasType: d.gasType,
            ))
        .toList();
    _paymentMethod = widget.transaction.paymentMethod;
  }

  double get _total => _details.fold(0, (sum, d) => sum + d.subtotal);

  String? _validate() {
    for (final d in _details) {
      if (d.quantity <= 0) {
        return 'Kuantitas ${d.itemName ?? d.itemId} tidak boleh nol atau negatif';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final error = _validate();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.redAccent),
      );
      return;
    }
    // Konfirmasi sebelum menyimpan perubahan transaksi.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Simpan Perubahan?'),
        content: Text(
          'Transaksi #${widget.transaction.id} akan diperbarui. Stok barang '
          'dikoreksi otomatis. Total baru: ${formatRupiah(_total)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    final updated = widget.transaction.copyWith(
      totalAmount: _total,
      paymentMethod: _paymentMethod,
    );
    try {
      await context.read<TransactionProvider>().editTransaction(updated, _details);
      // Stok bisa berubah setelah edit, muat ulang daftar barang.
      await context.read<ItemProvider>().loadItems();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Transaksi #${widget.transaction.id} berhasil diperbarui'),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } on StockException catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _addItem() async {
    final itemProvider = context.read<ItemProvider>();
    final items = itemProvider.items;
    if (items.isEmpty) return;
    final picked = await showDialog<Item>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Tambah Barang'),
        children: items
            .map(
              (item) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, item),
                child: Text(
                  '${item.name} (${formatRupiah(item.price)}'
                  '${item.isGas ? ', berisi: ${item.stock}' : ', stok: ${item.stock}'})',
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked == null || !mounted) return;

    String? gasType;
    if (picked.isGas) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Jenis Transaksi Gas'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'buy'),
              child: const Text('Beli Gas'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'refill'),
              child: const Text('Isi Ulang'),
            ),
          ],
        ),
      );
      if (chosen == null) return;
      gasType = chosen;
    }

    setState(() {
      _details.add(TransactionDetail(
        transactionId: widget.transaction.id!,
        itemId: picked.id!,
        quantity: 1,
        subtotal: picked.price,
        itemName: picked.name,
        itemPrice: picked.price,
        gasType: gasType,
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade600,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.edit_rounded, color: AppTheme.primaryYellow),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Edit Transaksi #${widget.transaction.id}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                dateFormat.format(widget.transaction.dateTime),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: _details.length,
                itemBuilder: (context, index) {
                  final detail = _details[index];
                  return _EditDetailTile(
                    key: ValueKey('${detail.itemId}_${detail.gasType}_$index'),
                    detail: detail,
                    onIncrement: () {
                      setState(() {
                        _details[index] = detail.copyWith(
                          quantity: detail.quantity + 1,
                          subtotal: (detail.itemPrice ?? 0) *
                              (detail.quantity + 1),
                        );
                      });
                    },
                    onDecrement: () {
                      setState(() {
                        _details[index] = detail.copyWith(
                          quantity: detail.quantity - 1,
                          subtotal: (detail.itemPrice ?? 0) *
                              (detail.quantity - 1),
                        );
                      });
                    },
                    onRemove: () {
                      setState(() => _details.removeAt(index));
                    },
                    onGasTypeChanged: detail.gasType == null
                        ? null
                        : (String newType) {
                            setState(() {
                              _details[index] =
                                  detail.copyWith(gasType: newType);
                            });
                          },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  const Text('Metode Pembayaran:',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Cash', label: Text('Cash')),
                        ButtonSegment(value: 'QRIS', label: Text('QRIS')),
                      ],
                      selected: {_paymentMethod},
                      onSelectionChanged: (selection) {
                        setState(() => _paymentMethod = selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: OutlinedButton.icon(
                onPressed: _addItem,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Tambah Barang'),
              ),
            ),
            const Divider(height: 1),
            Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Baru:',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      Text(
                        formatRupiah(_total),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryYellow,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isSaving || _details.isEmpty ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_rounded),
                      label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Perubahan'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EditDetailTile extends StatelessWidget {
  final TransactionDetail detail;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;
  final ValueChanged<String>? onGasTypeChanged;

  const _EditDetailTile({
    super.key,
    required this.detail,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    this.onGasTypeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final gasLabel = detail.gasType == 'refill'
        ? ' (Isi Ulang)'
        : detail.gasType == 'buy'
            ? ' (Beli Gas)'
            : '';
    return ListTile(
      title: Text(
        '${detail.itemName ?? 'Item #${detail.itemId}'}$gasLabel',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(formatRupiah(detail.subtotal)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              Icons.remove_circle_outline,
              color: detail.quantity <= 1 ? Colors.grey : Colors.redAccent,
            ),
            onPressed: detail.quantity <= 1 ? null : onDecrement,
          ),
          Text(
            '${detail.quantity}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline,
                color: Colors.green),
            onPressed: onIncrement,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
