import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'product.dart';

class CartItem {
  final Product product;
  final String? option;
  final int quantity;
  final String? lineId;

  CartItem(
      {required this.product, this.option, this.quantity = 1, this.lineId});

  CartItem withQuantity(int value) => CartItem(
      product: product, option: option, quantity: value, lineId: lineId);
}

class CartStore {
  final _carts = <String?, List<CartItem>>{};
  final _restores = <String?, Future<void>>{};
  final _receipts = <String?, Set<String>>{};
  final _writes = <String?, Future<void>>{};
  static final _random = Random.secure();

  List<CartItem> lines(String? uid) => _carts.putIfAbsent(uid, () => []);

  String _key(String? uid) =>
      uid == null ? 'oud.cart.guest' : 'oud.cart.user.$uid';

  Future<void> restore(String? uid) => _restores.putIfAbsent(uid, () async {
        try {
          final prefs = await SharedPreferences.getInstance();
          final saved = prefs.getString(_key(uid));
          if (saved == null) return;
          final data = jsonDecode(saved) as Map<String, dynamic>;
          _receipts[uid] = (data['receipts'] as List).cast<String>().toSet();
          final current = lines(uid);
          for (final raw in data['lines'] as List) {
            final row = raw as Map<String, dynamic>;
            final p = row['product'] as Map<String, dynamic>;
            final item = CartItem(
              lineId: row['id'] as String,
              option: row['option'] as String?,
              quantity: row['quantity'] as int,
              product: Product(
                id: p['id'] as String,
                title: p['title'] as String,
                subTitle: '',
                category: p['category'] as String,
                price: p['price'] as int,
                salePrice: p['salePrice'] as int?,
                isSale: p['isSale'] as bool,
                stock: p['stock'] as int,
                image: p['image'] as String?,
                sellerId: p['sellerId'] as String?,
                options: (p['options'] as List).cast<String>(),
              ),
            );
            if (!current.any((line) =>
                line.product.id == item.product.id &&
                line.option == item.option)) {
              current.add(item);
            }
          }
        } on Exception {
          // A damaged local cart must not prevent authentication or browsing.
        } on TypeError {
          // The on-device cache may contain a different schema.
        }
      });

  Future<void> save(String? uid) {
    final previous = _writes[uid];
    final next = () async {
      try {
        if (previous != null) await previous;
      } catch (_) {
        // A later snapshot can still replace a failed write.
      }
      await restore(uid);
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
          _key(uid),
          jsonEncode({
            'receipts': (_receipts[uid] ?? {}).toList(),
            'lines': [
              for (final line in lines(uid))
                {
                  'id': line.lineId,
                  'option': line.option,
                  'quantity': line.quantity,
                  'product': {
                    'id': line.product.id,
                    'title': line.product.title,
                    'category': line.product.category,
                    'price': line.product.price,
                    'salePrice': line.product.salePrice,
                    'isSale': line.product.isSale,
                    'stock': line.product.stock,
                    'image': line.product.image,
                    'sellerId': line.product.sellerId,
                    'options': line.product.options,
                  },
                },
            ],
          }));
      if (!saved) throw StateError('Could not save cart');
    }();
    _writes[uid] = next;
    return next;
  }

  int add(String? uid, Product product, String? option, int quantity) {
    if (quantity <= 0 ||
        (product.options.isEmpty
            ? option != null
            : !product.options.contains(option))) {
      return 0;
    }
    final cart = lines(uid);
    final existing = cart.where((line) => line.product.id == product.id);
    final remaining = min(99, product.stock) -
        existing.fold<int>(0, (sum, line) => sum + line.quantity);
    if (remaining <= 0) return 0;
    final count = min(quantity, remaining);
    final index = cart.indexWhere(
        (line) => line.product.id == product.id && line.option == option);
    if (index < 0) {
      final id =
          '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff)}';
      cart.add(CartItem(
          product: product, option: option, quantity: count, lineId: id));
    } else {
      final line = cart[index];
      cart[index] = CartItem(
          product: product,
          option: option,
          quantity: line.quantity + count,
          lineId: line.lineId);
    }
    return count;
  }

  Future<void> settle(
      String uid, String orderId, Map<String, int> purchased) async {
    await restore(uid);
    final receipts = _receipts.putIfAbsent(uid, () => {});
    if (receipts.add(orderId)) {
      final cart = lines(uid);
      for (var index = cart.length - 1; index >= 0; index--) {
        final line = cart[index];
        final count = purchased[line.lineId];
        if (count == null) continue;
        if (count >= line.quantity) {
          cart.removeAt(index);
        } else {
          cart[index] = line.withQuantity(line.quantity - count);
        }
      }
      if (receipts.length > 32) receipts.remove(receipts.first);
    }
    await save(uid);
  }
}
