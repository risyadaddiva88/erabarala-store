import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/item_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/theme_provider.dart';
import '../models/item.dart';
import '../widgets/currency_formatter.dart';
import '../services/printer_service.dart';
import '../database/database_helper.dart';
import '../theme/app_theme.dart';

class CashierScreen extends StatefulWidget {
  const CashierScreen({super.key});

  @override
  State<CashierScreen> createState() => _CashierScreenState();
}

class _CashierScreenState extends State<CashierScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ItemProvider>().loadItems();
    });
  }

  void _showMessage(BuildContext context, String message, Color color) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
                color == Colors.redAccent
                    ? Icons.error_outline
                    : Icons.check_circle,
                color: Colors.white,
                size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        duration: Duration(milliseconds: color == Colors.redAccent ? 1500 : 600),
        backgroundColor: color,
      ),
    );
  }

  void _handleItemTap(BuildContext context, Item item) {
    final cart = context.read<CartProvider>();
    if (item.isGas) {
      _showGasTypeDialog(context, item);
      return;
    }
    final error = cart.tryAddToCart(item);
    if (error != null) {
      _showMessage(context, error, Colors.redAccent);
    } else {
      _showMessage(context, '${item.name} +1', Colors.green.shade700);
    }
  }

  void _showGasTypeDialog(BuildContext context, Item item) {
    final cart = context.read<CartProvider>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.local_fire_department_rounded,
                color: AppTheme.primaryYellow),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.name,
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: const Text('Pilih jenis transaksi gas:'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              final error = cart.tryAddToCart(item, gasType: 'buy');
              if (error != null) {
                _showMessage(context, error, Colors.redAccent);
              } else {
                _showMessage(context, '${item.name} (Beli Gas) +1',
                    Colors.green.shade700);
              }
            },
            icon: const Icon(Icons.shopping_cart_rounded),
            label: const Text('Beli Gas'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              final error = cart.tryAddToCart(item, gasType: 'refill');
              if (error != null) {
                _showMessage(context, error, Colors.redAccent);
              } else {
                _showMessage(context, '${item.name} (Isi Ulang) +1',
                    Colors.green.shade700);
              }
            },
            icon: const Icon(Icons.autorenew_rounded),
            label: const Text('Isi Ulang'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/logo.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Erabarala Gas Stove'),
          ],
        ),
        actions: [
          Consumer<ThemeProvider>(
            builder: (context, themeProvider, _) {
              return IconButton(
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, anim) =>
                      RotationTransition(turns: anim, child: child),
                  child: Icon(
                    themeProvider.isDark
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded,
                    key: ValueKey(themeProvider.isDark),
                  ),
                ),
                onPressed: () => themeProvider.toggleTheme(),
              );
            },
          ),
          Consumer<CartProvider>(
            builder: (context, cart, _) {
              return Badge(
                label: Text(
                  '${cart.itemCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
                isLabelVisible: cart.itemCount > 0,
                backgroundColor: Colors.redAccent,
                child: IconButton(
                  icon: const Icon(Icons.shopping_cart_rounded),
                  onPressed: cart.itemCount > 0
                      ? () => _showCartSheet(context)
                      : null,
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Download APK banner
          _DownloadApkBanner(),
          // Cart summary bar (animated)
          Consumer<CartProvider>(
            builder: (context, cart, _) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: cart.itemCount > 0 ? 56 : 0,
                curve: Curves.easeInOut,
                child: cart.itemCount > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppTheme.primaryYellow.withValues(alpha: 0.2),
                              AppTheme.accentGold.withValues(alpha: 0.1),
                            ],
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.shopping_bag_rounded,
                                color: AppTheme.primaryYellow, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              '${cart.itemCount} item',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            const Spacer(),
                            Text(
                              formatRupiah(cart.totalAmount),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: AppTheme.primaryYellow,
                              ),
                            ),
                            const SizedBox(width: 12),
                            FilledButton(
                              onPressed: () => _showCartSheet(context),
                              child: const Text('Bayar'),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              );
            },
          ),
          // Item grid
          Expanded(
            child: Consumer<ItemProvider>(
              builder: (context, provider, _) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (provider.items.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.storefront_rounded,
                            size: 72, color: Colors.grey.shade600),
                        const SizedBox(height: 12),
                        Text(
                          'Belum ada barang',
                          style: TextStyle(
                              fontSize: 18, color: Colors.grey.shade400),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tambahkan di menu Barang',
                          style: TextStyle(
                              fontSize: 14, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  );
                }
                return GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.85,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: provider.items.length,
                  itemBuilder: (context, index) {
                    final item = provider.items[index];
                    return _ItemCard(
                      item: item,
                      onTap: () => _handleItemTap(context, item),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showCartSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) {
          return Consumer<CartProvider>(
            builder: (context, cart, _) {
              return Column(
                children: [
                  // Handle bar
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
                    child: Row(
                      children: [
                        Icon(Icons.shopping_cart_rounded,
                            color: AppTheme.primaryYellow),
                        const SizedBox(width: 8),
                        const Text(
                          'Keranjang',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            cart.clearCart();
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.delete_sweep,
                              color: Colors.redAccent, size: 18),
                          label: const Text('Kosongkan',
                              style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: cart.cartItems.length,
                      itemBuilder: (context, index) {
                        final cartItem = cart.cartItems[index];
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          child: ListTile(
                            title: Text(
                              cartItem.isGasRefill
                                  ? '${cartItem.item.name} (Isi Ulang)'
                                  : cartItem.item.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              formatRupiah(cartItem.subtotal),
                              style: TextStyle(color: AppTheme.primaryYellow),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _CircleButton(
                                  icon: Icons.remove,
                                  onTap: () => cart.decrementQuantity(
                                      cartItem.item.id!,
                                      gasType: cartItem.gasType),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 12),
                                  child: Text(
                                    '${cartItem.quantity}',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                _CircleButton(
                                  icon: Icons.add,
                                  onTap: () {
                                    final error = cart.incrementQuantity(
                                        cartItem.item.id!,
                                        gasType: cartItem.gasType);
                                    if (error != null && context.mounted) {
                                      _showMessage(
                                          context, error, Colors.redAccent);
                                    }
                                  },
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.redAccent),
                                  onPressed: () => cart.removeFromCart(
                                      cartItem.item.id!,
                                      gasType: cartItem.gasType),
                                ),
                              ],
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
                              formatRupiah(cart.totalAmount),
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryYellow,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: cart.cartItems.isNotEmpty
                                    ? () => _processPayment(context, 'Cash')
                                    : null,
                                icon: const Icon(Icons.money),
                                label: const Text('Cash'),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 14),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: cart.cartItems.isNotEmpty
                                    ? () => _processPayment(context, 'QRIS')
                                    : null,
                                icon: const Icon(Icons.qr_code),
                                label: const Text('QRIS'),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 14),
                                  backgroundColor: Colors.deepPurple,
                                  foregroundColor: Colors.white,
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
        },
      ),
    );
  }

  Future<void> _processPayment(BuildContext context, String method) async {
    final cart = context.read<CartProvider>();
    final txProvider = context.read<TransactionProvider>();
    final itemProvider = context.read<ItemProvider>();

    // Validasi ulang stok terkini sebelum menyimpan. Checkout di database
    // juga memvalidasi ulang secara atomik, jadi tidak ada pengurangan ganda.
    for (final cartItem in cart.cartItems) {
      Item? latest;
      for (final i in itemProvider.items) {
        if (i.id == cartItem.item.id) {
          latest = i;
          break;
        }
      }
      if (latest == null) {
        _showMessage(context, '${cartItem.item.name} tidak ditemukan lagi',
            Colors.redAccent);
        return;
      }
      if (latest.stock < cartItem.quantity) {
        _showMessage(
          context,
          'Stok "${latest.name}" tidak mencukupi (tersedia ${latest.stock}, dibutuhkan ${cartItem.quantity})',
          Colors.redAccent,
        );
        return;
      }
    }
    int transactionId = 0;
    try {
      transactionId = await txProvider.checkout(
        cart.cartItems,
        cart.totalAmount,
        method,
      );
    } on StockException catch (e) {
      _showMessage(context, e.message, Colors.redAccent);
      await itemProvider.loadItems();
      return;
    } catch (e) {
      _showMessage(context, 'Transaksi gagal: $e', Colors.redAccent);
      return;
    }

    try {
      final printerConnected = await PrinterService.instance.isConnected();
      if (printerConnected) {
        final details = await DatabaseHelper.instance
            .getTransactionDetails(transactionId);
        final transactions = await DatabaseHelper.instance.getAllTransactions();
        final transaction =
            transactions.firstWhere((t) => t.id == transactionId);
        await PrinterService.instance.printReceipt(transaction, details);
      }
    } catch (_) {}

    cart.clearCart();
    // Muat ulang daftar barang agar stok di halaman kasir menampilkan jumlah terbaru.
    await itemProvider.loadItems();

    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Text('Transaksi #$transactionId berhasil! ($method)'),
            ],
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }
}

class _ItemCard extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;

  const _ItemCard({
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final imagePath = item.imagePath;
    final hasImage = imagePath != null && File(imagePath).existsSync();
    final cardColor = Theme.of(context).cardTheme.color ?? AppTheme.cardDark;
    final outOfStock = item.isOutOfStock;
    final lowStock = item.isLowStock;

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: AppTheme.primaryYellow.withValues(alpha: 0.2),
        child: Opacity(
          opacity: outOfStock ? 0.55 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: AppTheme.primaryYellow.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasImage)
                  Expanded(
                    flex: 3,
                    child: ClipRRect(
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(16)),
                      child: SizedBox(
                        width: double.infinity,
                        child: Image.file(
                          File(imagePath),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                          maxLines: hasImage ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.isGas
                              ? 'Berisi: ${item.stock} | Kosong: ${item.emptyStock}'
                              : 'Stok: ${item.stock}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: outOfStock
                                ? Colors.redAccent
                                : lowStock
                                    ? Colors.orange
                                    : Colors.green,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                formatRupiah(item.price),
                                style: TextStyle(
                                  color: AppTheme.primaryYellow,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryYellow
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(Icons.add_rounded,
                                  size: 18, color: AppTheme.primaryYellow),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppTheme.primaryYellow.withValues(alpha: 0.2),
        ),
        child: Icon(icon, size: 18, color: AppTheme.primaryYellow),
      ),
    );
  }
}

/// Banner unduh APK: membuka halaman Releases repositori GitHub,
/// tempat workflow CI mengunggah APK rilis terbaru.
class _DownloadApkBanner extends StatefulWidget {
  @override
  State<_DownloadApkBanner> createState() => _DownloadApkBannerState();
}

class _DownloadApkBannerState extends State<_DownloadApkBanner> {
  static const String releasesUrl =
      'https://github.com/risyadaddiva/erabarala-store/releases/latest';
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    return Dismissible(
      key: const Key('download-apk-banner'),
      direction: DismissDirection.vertical,
      onDismissed: (_) => setState(() => _dismissed = true),
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Material(
          color: AppTheme.primaryYellow,
          borderRadius: BorderRadius.circular(14),
          elevation: 3,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              final uri = Uri.parse(releasesUrl);
              try {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(releasesUrl),
                      backgroundColor: Colors.brown,
                    ),
                  );
                }
              }
            },
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.android_rounded,
                      color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unduh Aplikasi (APK)',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Versi terbaru tersedia di halaman rilis',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      final uri = Uri.parse(releasesUrl);
                      try {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(releasesUrl),
                              backgroundColor: Colors.brown,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Unduh'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.darkGray,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close,
                        color: Colors.white70, size: 20),
                    onPressed: () => setState(() => _dismissed = true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
