import 'dart:async';

import 'package:ceramic_app/data/commerce_api.dart';
import 'package:ceramic_app/models/product.dart';
import 'package:ceramic_app/models/cart_store.dart' show CartStore;
import 'package:ceramic_app/models/user_data_manager.dart';
import 'package:ceramic_app/screens/cart_screen.dart';
import 'package:ceramic_app/screens/checkout_screen.dart';
import 'package:ceramic_app/screens/order_complete_screen.dart';
import 'package:ceramic_app/screens/order_detail_screen.dart';
import 'package:ceramic_app/screens/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Product product(String id, String seller) => Product(
      id: id,
      title: 'Test $id',
      subTitle: '',
      price: 12000,
      category: '컵',
      stock: 2,
      sellerId: seller,
    );

class CheckoutManager extends UserDataManager {
  final attempts = <String>[];
  Completer<({int totalAmount, int itemCount})> response = Completer();
  String? account = 'test-buyer';
  List<Order> history = [];
  List<Product>? liveCatalog;

  void showCatalog(List<Product> catalog) {
    products
      ..clear()
      ..addAll(catalog);
    notifyListeners();
  }

  @override
  bool get isLoggedIn => true;
  @override
  String? get userId => account;
  @override
  List<Order> get orders => history;
  @override
  String newOrderRequestId() => 'test-key';

  @override
  Future<Map<String, dynamic>> sendCheckout(
      String uid, Map<String, dynamic> payload) async {
    attempts.add(payload['requestId'] as String);
    final receipt = await response.future;
    return {
      'orderId': 'confirmed-order',
      'totalAmount': receipt.totalAmount,
      'itemCount': receipt.itemCount
    };
  }

  @override
  Future<void> reloadProducts({bool requireFresh = false}) async {
    if (liveCatalog == null) return;
    products
      ..clear()
      ..addAll(liveCatalog!);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ko_KR');
  });

  Widget app(UserDataManager manager, Widget screen) =>
      ChangeNotifierProvider.value(
        value: manager,
        child: MaterialApp(home: screen),
      );

  testWidgets('typed search updates when the catalog arrives', (tester) async {
    final manager = CheckoutManager()..showCatalog([]);
    await tester.pumpWidget(app(manager, const SearchScreen()));
    await tester.enterText(find.byType(TextField), ' TEST CUP ');
    await tester.pumpAndSettle();
    expect(find.text('검색 결과가 없습니다.'), findsOneWidget);
    manager.showCatalog([product('cup', 'seller-a')]);
    await tester.pumpAndSettle();
    expect(find.text('Test cup'), findsOneWidget);
  });

  testWidgets(
      'rapid checkout taps start one request and a timeout retry reuses its ID',
      (tester) async {
    final manager = CheckoutManager();
    final cup = product('cup', 'seller-a');
    manager.addToCart(cup);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(manager, const CheckoutScreen.cart()));
    await tester.pumpAndSettle();

    final address = find.text('테스트 배송지 추가');
    await tester.ensureVisible(address);
    await tester.tap(address);
    await tester.pumpAndSettle();
    expect(manager.addresses.single.phone, '010-0000-0000');
    final agreement = find.byType(CheckboxListTile);
    await tester.ensureVisible(agreement);
    await tester.tap(agreement);
    await tester.pumpAndSettle();
    final submitButton = find.widgetWithText(ElevatedButton, '데모 주문하기');
    await tester.tap(submitButton);
    // Deliver a second tap before the disabled state is rebuilt.
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(manager.attempts, ['test-key']);
    expect(find.widgetWithText(ElevatedButton, '처리 중...'), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, '처리 중...')).onPressed,
      isNull,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(OrderCompleteScreen), findsNothing);
    expect(manager.items, hasLength(1));

    manager.response
        .completeError(const CommerceException('응답 없음', retryable: true));
    await tester.pumpAndSettle();
    manager.response = Completer();
    await tester.tap(find.text('주문 결과 다시 확인'));
    await tester.pump();
    manager.response.complete((totalAmount: 15000, itemCount: 1));
    await tester.pumpAndSettle();
    expect(manager.attempts, ['test-key', 'test-key']);
    expect(find.byType(OrderCompleteScreen), findsOneWidget);
    expect(manager.items, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test(
      'recovery from another manager removes only purchased cart quantities once',
      () async {
    final manager = CheckoutManager();
    final cup = product('cup', 'seller-a');
    final plate = product('plate', 'seller-b');
    manager.addToCart(cup);
    manager.addToCart(plate);
    final failure = expectLater(
      manager.submitOrder(
        requestId: 'first-request',
        items: [manager.items.first],
        expectedTotal: 15000,
        mileageUsed: 0,
        couponId: null,
        addressId: 'test-address',
        paymentId: 'test-payment',
      ),
      throwsA(isA<CommerceException>()),
    );
    while (manager.attempts.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    manager.response
        .completeError(const CommerceException('연결 끊김', retryable: true));
    await failure;
    manager.addToCart(cup);
    // The application can restart before the result is known.
    await Future<void>.delayed(Duration.zero);
    final second = CheckoutManager();
    expect(await second.hasPendingCheckout(), isTrue);
    second.response.complete((totalAmount: 15000, itemCount: 1));
    await second.recoverCheckout();
    expect(second.attempts, ['first-request']);
    expect(second.items.map((line) => '${line.product.id}:${line.quantity}'),
        ['cup:1', 'plate:1']);
    expect(await second.hasPendingCheckout(), isFalse);
    await expectLater(
        second.recoverCheckout(), throwsA(isA<CommerceException>()));
    expect(second.items, hasLength(2));
  });

  test('guest and buyer carts are separate and persisted by account', () async {
    final store = CartStore();
    store.add(null, product('guest-cup', 'seller-a'), null, 1);
    store.add('buyer-a', product('a-cup', 'seller-a'), null, 1);
    store.add('buyer-b', product('b-cup', 'seller-b'), null, 1);
    await Future.wait(
        [store.save(null), store.save('buyer-a'), store.save('buyer-b')]);
    final restored = CartStore();
    await Future.wait([
      restored.restore(null),
      restored.restore('buyer-a'),
      restored.restore('buyer-b')
    ]);
    expect(restored.lines(null).single.product.id, 'guest-cup');
    expect(restored.lines('buyer-a').single.product.id, 'a-cup');
    expect(restored.lines('buyer-b').single.product.id, 'b-cup');
    final lineId = restored.lines('buyer-a').single.lineId!;
    await restored.settle('buyer-a', 'receipt-1', {lineId: 1});
    restored.add('buyer-a', product('a-cup', 'seller-a'), null, 1);
    await restored.settle('buyer-a', 'receipt-1', {lineId: 1});
    expect(restored.lines('buyer-a').single.product.id, 'a-cup');
    expect(restored.lines('buyer-b').single.product.id, 'b-cup');
  });

  testWidgets(
      'order details reorder uses current price and skips unavailable or changed options',
      (tester) async {
    final manager = CheckoutManager();
    final cup = product('cup', 'seller-a');
    final deleted = product('deleted', 'seller-a');
    final soldOut = product('sold-out', 'seller-a')..stock = 0;
    final updated = Product(
        id: cup.id,
        title: 'New price',
        subTitle: '',
        price: 16000,
        category: '컵',
        stock: 1,
        sellerId: 'seller-a');
    manager.liveCatalog = [updated, soldOut];
    manager.history = [
      Order(
          id: 'history',
          items: [
            OrderItem(product: cup, quantity: 2, unitPrice: 12000),
            OrderItem(product: deleted, quantity: 1, unitPrice: 12000),
            OrderItem(product: soldOut, quantity: 1, unitPrice: 12000),
            OrderItem(
                product: cup,
                quantity: 1,
                unitPrice: 12000,
                option: 'old-option'),
          ],
          totalAmount: 60000,
          discountAmount: 0,
          mileageUsed: 0,
          addressSummary: '',
          paymentMethodLabel: 'Demo',
          paymentStatus: '결제완료',
          agreementAccepted: true,
          date: DateTime(2026),
          status: '취소완료',
          statusLogs: []),
    ];
    await tester
        .pumpWidget(app(manager, const OrderDetailScreen(orderId: 'history')));
    await tester.pumpAndSettle();
    final reorder = find.text('재주문(장바구니 담기)');
    await tester.ensureVisible(reorder);
    await tester.tap(reorder);
    await tester.pumpAndSettle();
    expect(manager.items.single.product.price, 16000);
    expect(manager.items.single.quantity, 1);
    expect(find.textContaining('상품 4개는 제외'), findsOneWidget);
    expect(find.text('장바구니 보기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'cart checkout selects one seller and keeps other sellers in the cart',
      (tester) async {
    final manager = CheckoutManager();
    manager.addToCart(product('cup', 'seller-a'));
    manager.addToCart(product('plate', 'seller-b'));
    await tester.pumpWidget(app(manager, const Scaffold(body: CartScreen())));
    await tester.pumpAndSettle();
    final actions = find.text('이 판매자 상품 주문');
    expect(actions, findsWidgets);
    await tester.tap(actions.first);
    await tester.pumpAndSettle();
    expect(find.text('Test cup'), findsOneWidget);
    expect(find.text('Test plate'), findsNothing);
    expect(manager.items, hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
