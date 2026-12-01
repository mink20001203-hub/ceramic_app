import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../data/commerce_api.dart';
import '../data/firestore_paths.dart';
import 'cart_store.dart';
import 'product.dart';
import '../repositories/product_repository.dart';

export 'cart_store.dart' show CartItem;

// 사용자 화면 상태를 앱 전역에서 관리하는 클래스
// 필요한 데이터만 들고 있어 화면이 복잡해지지 않도록 중앙 관리한다.

enum UserRole { user, seller, admin }

class Review {
  final String productId;
  final String productName;
  final double rating;
  final String comment;
  final DateTime date;
  final String? imagePath;

  Review({
    required this.productId,
    required this.productName,
    required this.rating,
    required this.comment,
    required this.date,
    this.imagePath,
  });
}

class MileageLog {
  final String id;
  final String title;
  final int delta;
  final DateTime date;
  final String description;

  MileageLog({
    required this.id,
    required this.title,
    required this.delta,
    required this.date,
    required this.description,
  });
}

class OrderItem {
  final Product product;
  final String? option;
  final int quantity;
  final int unitPrice;

  OrderItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    this.option,
  });
}

class Order {
  final String id;
  final List<OrderItem> items;
  final int totalAmount;
  final int discountAmount;
  final int mileageUsed;
  final String? couponTitle;
  final String addressSummary;
  final String paymentMethodLabel;
  final String paymentStatus;
  final bool agreementAccepted;
  final String? buyerId;
  final String? sellerId;
  final DateTime date;
  String status;
  String? trackingNumber;
  String? shippingMemo;
  DateTime? shippedAt;
  String? cancelReason;
  DateTime? canceledAt;
  final List<OrderStatusLog> statusLogs;

  Order({
    required this.id,
    required this.items,
    required this.totalAmount,
    required this.discountAmount,
    required this.mileageUsed,
    this.couponTitle,
    required this.addressSummary,
    required this.paymentMethodLabel,
    required this.paymentStatus,
    required this.agreementAccepted,
    this.buyerId,
    this.sellerId,
    required this.date,
    required this.status,
    this.trackingNumber,
    this.shippingMemo,
    this.shippedAt,
    this.cancelReason,
    this.canceledAt,
    required this.statusLogs,
  });
}

class OrderStatusLog {
  final String status;
  final DateTime date;
  final String actor;

  OrderStatusLog(
      {required this.status, required this.date, required this.actor});
}

class Address {
  final String id;
  final String label;
  final String recipient;
  final String addressLine;
  final String phone;
  final String requestNote;
  final bool isDefault;

  Address({
    required this.id,
    required this.label,
    required this.recipient,
    required this.addressLine,
    required this.phone,
    this.requestNote = '',
    this.isDefault = false,
  });
}

class PaymentMethod {
  final String id;
  final String label;
  final String type;

  PaymentMethod({
    required this.id,
    required this.label,
    required this.type,
  });
}

class Coupon {
  final String id;
  final String title;
  final int discountAmount;
  final int minOrderAmount;
  final List<String> allowedCategories;
  final List<String> allowedProductIds;
  bool isUsed;

  Coupon({
    required this.id,
    required this.title,
    required this.discountAmount,
    required this.minOrderAmount,
    this.allowedCategories = const [],
    this.allowedProductIds = const [],
    this.isUsed = false,
  });
}

class AdminUserSummary {
  final String id;
  final String email;
  final String userName;
  final UserRole role;

  AdminUserSummary({
    required this.id,
    required this.email,
    required this.userName,
    required this.role,
  });
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type;
  final String? orderId;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.orderId,
    required this.createdAt,
  });
}

class PolicyArticle {
  final String id;
  final String title;
  final String summary;
  final String content;
  final DateTime updatedAt;

  PolicyArticle({
    required this.id,
    required this.title,
    required this.summary,
    required this.content,
    required this.updatedAt,
  });
}

class SupportFaqEntry {
  final String id;
  final String question;
  final String answer;

  SupportFaqEntry({
    required this.id,
    required this.question,
    required this.answer,
  });
}

class UserDataManager with ChangeNotifier {
  static const String _defaultSellerId = 'seller_demo';


  static List<PaymentMethod> _defaultPaymentMethods() => [
        PaymentMethod(id: 'pm1', label: '신용카드', type: 'CARD'),
        PaymentMethod(id: 'pm2', label: '네이버페이', type: 'NAVER'),
        PaymentMethod(id: 'pm3', label: '카카오페이', type: 'KAKAO'),
      ];

  bool _isLoggedIn = false;
  String? _userId;
  UserRole _role = UserRole.user;
  String _userName = "손님";
  String _userEmail = '';
  String _profileBio = '지속 가능한 세라믹을 탐구합니다.';
  String _profilePhone = '';
  String _profileImageUrl = '';
  int _mileage = 1500;
  int _reviewCount = 0;
  String? _backendError;
  bool _autoLoginEnabled = true;

  final bool _firebaseReady;
  FirebaseAuth? _auth;
  FirebaseFirestore? _db;

  bool get isLoggedIn => _isLoggedIn;
  String? get userId => _userId;
  UserRole get role => _role;
  bool get isAdmin => _role == UserRole.admin;
  bool get isSeller => _role == UserRole.seller || _role == UserRole.admin;
  String get userName => _userName;
  String get userEmail => _userEmail;
  String get profileBio => _profileBio;
  String get profilePhone => _profilePhone;
  String get profileImageUrl => _profileImageUrl;
  int get mileage => _mileage;
  int get reviewCount => _reviewCount;
  String? get backendError => _backendError;
  bool get autoLoginEnabled => _autoLoginEnabled;

  final List<Product> _products = [];
  List<Product> get products => _products;
  bool _productsLoading = false;
  bool _remoteProductsEnabled = false;
  bool get productsLoading => _productsLoading;
  bool get remoteProductsEnabled => _remoteProductsEnabled;

  final List<Address> _addresses = [];
  final List<PaymentMethod> _paymentMethods = _defaultPaymentMethods();
  static List<Coupon> _defaultCoupons() => [
    Coupon(
        id: 'c1',
        title: '웰컴 5,000원',
        discountAmount: 5000,
        minOrderAmount: 30000,
        allowedCategories: ['컵', '접시']),
    Coupon(
        id: 'c2',
        title: '세일 10,000원',
        discountAmount: 10000,
        minOrderAmount: 70000,
        allowedProductIds: ['p9', 'p10']),
  ];
  final List<Coupon> _coupons = _defaultCoupons();
  String _selectedAddressId = '';
  String _selectedPaymentId = '';
  String? _selectedCouponId;
  final Set<String> _readNotificationIds = <String>{};

  final List<PolicyArticle> _policyArticles = <PolicyArticle>[
    PolicyArticle(
      id: 'shipping',
      title: '배송/교환/반품 정책',
      summary: '배송 일정, 파손 대응, 교환/반품 기준 안내',
      content:
          '기본 배송비 3,000원, 50,000원 이상 무료배송입니다.\n파손/오배송은 수령 후 7일 이내 접수 시 무상 재배송 또는 환불 처리됩니다.\n단순 변심 반품은 미사용 상태에서만 가능하며 왕복 배송비가 부과될 수 있습니다.',
      updatedAt: DateTime(2026, 4, 1),
    ),
    PolicyArticle(
      id: 'privacy',
      title: '개인정보 처리방침',
      summary: '수집 항목, 이용 목적, 보관 기간 안내',
      content:
          '주문 처리 및 배송을 위해 필요한 최소 개인정보를 수집하며, 관련 법령에 따라 안전하게 보관/파기합니다.\n고객은 언제든지 열람, 정정, 삭제를 요청할 수 있습니다.',
      updatedAt: DateTime(2026, 4, 1),
    ),
    PolicyArticle(
      id: 'terms',
      title: '서비스 이용약관',
      summary: '회원 이용 조건, 주문/결제 책임, 분쟁 처리 기준',
      content:
          '회원은 정확한 정보로 주문해야 하며, 부정 사용이 확인되면 서비스 이용이 제한될 수 있습니다.\n주문/결제/환불 분쟁은 전자상거래법 및 회사 내부 분쟁 처리 절차에 따라 진행됩니다.',
      updatedAt: DateTime(2026, 4, 1),
    ),
  ];

  final List<SupportFaqEntry> _supportFaqs = <SupportFaqEntry>[
    SupportFaqEntry(
      id: 'faq-1',
      question: '배송은 얼마나 걸리나요?',
      answer: '평균 1~3일 내 출고되며 지역에 따라 1~2일 추가 소요될 수 있습니다.',
    ),
    SupportFaqEntry(
      id: 'faq-2',
      question: '파손되었을 때 어떻게 접수하나요?',
      answer: '주문 상세의 고객센터 안내에 따라 사진과 함께 접수하면 우선 재배송으로 처리합니다.',
    ),
    SupportFaqEntry(
      id: 'faq-3',
      question: '취소는 언제까지 가능한가요?',
      answer: '배송 준비 전까지는 즉시 취소 가능하며, 이후에는 판매자 확인 후 처리됩니다.',
    ),
  ];

  UserDataManager(
      {bool firebaseReady = false, bool remoteProductsEnabled = false})
      : _firebaseReady = firebaseReady,
        _remoteProductsEnabled = remoteProductsEnabled {
    if (_firebaseReady) {
      _auth = FirebaseAuth.instance;
      _db = FirebaseFirestore.instance;
    }
    _products.addAll(dummyProducts);
    if (_addresses.isNotEmpty) {
      _selectedAddressId = _addresses.first.id;
    }
    if (_paymentMethods.isNotEmpty) {
      _selectedPaymentId = _paymentMethods.first.id;
    }
    reloadProducts();
    _wishlistReady = _restoreWishlist();
    _restoreCart(null);
    _restoreSession();
    _loadPublicContent();
  }


  String _roleToString(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return 'admin';
      case UserRole.seller:
        return 'seller';
      case UserRole.user:
        return 'user';
    }
  }

  UserRole _roleFromString(String? role) {
    switch (role) {
      case 'admin':
        return UserRole.admin;
      case 'seller':
        return UserRole.seller;
      default:
        return UserRole.user;
    }
  }

  Future<void> _loadOrdersFromCollection() async {
    if (!_firebaseReady || _db == null || _userId == null) return;

    final uid = _userId;
    const source = GetOptions(source: Source.server);
    QuerySnapshot<Map<String, dynamic>> snapshot;
    if (_role == UserRole.user) {
      snapshot = await _db!
          .collection(FirestorePaths.orders)
          .where('buyerId', isEqualTo: _userId)
          .get(source);
    } else if (_role == UserRole.seller) {
      snapshot = await _db!
          .collection(FirestorePaths.orders)
          .where('sellerId', isEqualTo: _userId)
          .get(source);
    } else {
      snapshot = await _db!.collection(FirestorePaths.orders).get(source);
    }

    if (_userId != uid) return;
    final loaded = snapshot.docs.map((doc) {
      final data = doc.data();
      data['id'] ??= doc.id;
      return _orderFromMap(data);
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    _orders
      ..clear()
      ..addAll(loaded);
  }

  List<String> currentSellerScopeIds() {
    final userId = _userId;
    if (userId == null) return <String>[_defaultSellerId];
    final ids = <String>{userId};
    final email = _userEmail.toLowerCase();
    if (email == 'seller@ceramic.com') {
      // Backward compatibility for demo data created before sellerId migration
      // and for seed alias IDs.
      ids.add(_defaultSellerId);
      ids.add('seller_uid');
    }
    if (email == 'seller2@ceramic.com') {
      ids.add('seller_uid_2');
    }
    return ids.toList();
  }

  bool canAccessSellerRecord(String? sellerId) {
    if (_role == UserRole.admin) return true;
    if (_role != UserRole.seller) return false;
    if (sellerId == null || sellerId.trim().isEmpty) return false;
    return currentSellerScopeIds().contains(sellerId);
  }

  Future<void> _restoreSession() async {
    if (!_firebaseReady || _auth == null) return;
    final prefs = await SharedPreferences.getInstance();
    _autoLoginEnabled = prefs.getBool('autoLoginEnabled') ?? true;
    if (!_autoLoginEnabled) {
      await _auth?.signOut();
      return;
    }
    final user = _auth!.currentUser;
    if (user == null) return;
    _isLoggedIn = true;
    _userId = user.uid;
    final email = user.email ?? '';
    _userEmail = email;
    _role = UserRole.user;
    await _restoreCart(user.uid);
    await _loadFromBackend();
    notifyListeners();
  }

  ProductRepository _productRepository() {
    if (_remoteProductsEnabled && _firebaseReady && _db != null) {
      return FirestoreProductRepository(_db!);
    }
    return LocalProductRepository();
  }

  Future<void> reloadProducts({bool requireFresh = false}) async {
    _productsLoading = true;
    notifyListeners();
    try {
      final items = await _productRepository().fetchProducts(requireFresh: requireFresh);
      _products
        ..clear()
        ..addAll(items);
    } catch (_) {
      if (requireFresh) {
        throw const CommerceException('현재 상품 정보를 불러오지 못했습니다. 다시 시도해 주세요.');
      }
      if (_products.isEmpty) {
        _products.addAll(dummyProducts);
      }
    } finally {
      _productsLoading = false;
      notifyListeners();
    }
  }

  Future<void> setRemoteProductsEnabled(bool enabled) async {
    _remoteProductsEnabled = enabled;
    await reloadProducts();
  }

  Future<void> addProductBySeller({
    required String title,
    required String subTitle,
    required int price,
    required String category,
    required int stock,
    String? image,
    bool isNew = true,
    bool isSale = false,
    int? salePrice,
    List<String> options = const [],
  }) async {
    final sellerId = _userId ?? _defaultSellerId;
    final id = 'p_${DateTime.now().millisecondsSinceEpoch}';
    final product = Product(
      id: id,
      title: title,
      subTitle: subTitle,
      price: price,
      image: image,
      category: category,
      stock: stock,
      isNew: isNew,
      isSale: isSale,
      salePrice: salePrice,
      options: options,
      sellerId: sellerId,
    );

    _products.insert(0, product);
    notifyListeners();

    if (_remoteProductsEnabled && _firebaseReady && _db != null) {
      try {
        await _db!.collection(FirestorePaths.products).doc(id).set({
          'title': title,
          'subTitle': subTitle,
          'price': price,
          'image': image,
          'category': category,
          'stock': stock,
          'isNew': isNew,
          'isSale': isSale,
          'salePrice': salePrice,
          'options': options,
          'sellerId': sellerId,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        _products.removeWhere((p) => p.id == id);
        notifyListeners();
        rethrow;
      }
    }
  }

  Future<void> updateProductBySeller(
    Product product, {
    required String title,
    required String subTitle,
    required int price,
    required String category,
    required int stock,
    String? image,
    bool? isNew,
    bool? isSale,
    int? salePrice,
    List<String>? options,
  }) async {
    final index = _products.indexWhere((p) => p.id == product.id);
    if (index == -1) return;

    final updated = Product(
      id: product.id,
      title: title,
      subTitle: subTitle,
      price: price,
      image: image,
      category: category,
      stock: stock,
      isNew: isNew ?? product.isNew,
      isSale: isSale ?? product.isSale,
      salePrice: salePrice,
      options: options ?? product.options,
      sellerId: product.sellerId ?? _userId ?? _defaultSellerId,
    );

    if (_remoteProductsEnabled && _firebaseReady && _db != null) {
      final ref = _db!.collection(FirestorePaths.products).doc(product.id);
      await _db!.runTransaction((tx) async {
        final current = await tx.get(ref);
        if (!current.exists || (stock != product.stock && current.get('stock') != product.stock)) {
          throw const CommerceException('판매 중 재고가 변경되었습니다. 상품 목록을 새로고침해 주세요.');
        }
        tx.update(ref, {
          'title': title,
          'subTitle': subTitle,
          'price': price,
          'image': image,
          'category': category,
          if (stock != product.stock) 'stock': stock,
          'isNew': isNew ?? product.isNew,
          'isSale': isSale ?? product.isSale,
          'salePrice': salePrice,
          'options': options ?? product.options,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      await reloadProducts();
    } else {
      _products[index] = updated;
      notifyListeners();
    }
  }

  Future<void> deleteProductBySeller(Product product) async {
    if (_remoteProductsEnabled && _firebaseReady && _db != null) {
      await _db!.collection(FirestorePaths.products).doc(product.id).delete();
    }
    _products.removeWhere((p) => p.id == product.id);
    await _wishlistReady;
    if (_wishlistIds.remove(product.id)) await _saveWishlist();
    _cartWithQuantity.removeWhere((item) => item.product.id == product.id);
    _saveCart(userId);
    notifyListeners();

  }

  List<Address> get addresses => _addresses;
  List<PaymentMethod> get paymentMethods => _paymentMethods;
  List<Coupon> get coupons => _coupons;
  int get availableCouponCount => _coupons.where((c) => !c.isUsed).length;
  int get totalCouponCount => _coupons.length;

  Address? get selectedAddress {
    if (_addresses.isEmpty) return null;
    return _addresses.firstWhere((a) => a.id == _selectedAddressId,
        orElse: () => _addresses.first);
  }
  PaymentMethod? get selectedPayment {
    if (_paymentMethods.isEmpty) return null;
    return _paymentMethods.firstWhere((p) => p.id == _selectedPaymentId,
        orElse: () => _paymentMethods.first);
  }

  Coupon? get selectedCoupon {
    if (_selectedCouponId == null) return null;
    return _coupons.firstWhere((c) => c.id == _selectedCouponId,
        orElse: () => _coupons.first);
  }

  List<PolicyArticle> get policyArticles => List<PolicyArticle>.unmodifiable(
        _policyArticles..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
      );

  List<SupportFaqEntry> get supportFaqs =>
      List<SupportFaqEntry>.unmodifiable(_supportFaqs);

  List<AppNotification> get notifications {
    final List<AppNotification> all = <AppNotification>[];
    for (final order in _orders) {
      final accessibleToCurrentUser = _role == UserRole.admin ||
          order.buyerId == _userId ||
          canAccessSellerRecord(order.sellerId);
      if (!accessibleToCurrentUser) continue;

      for (int i = 0; i < order.statusLogs.length; i++) {
        final log = order.statusLogs[i];
        final id = '${order.id}_${log.status}_${log.date.microsecondsSinceEpoch}_$i';
        all.add(
          AppNotification(
            id: id,
            title: _notificationTitleByStatus(log.status),
            body: '주문 ${order.id} · ${log.status} · ${log.actor}',
            type: 'order_status',
            orderId: order.id,
            createdAt: log.date,
          ),
        );
      }
    }
    all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  int get unreadNotificationCount =>
      notifications.where((n) => !_readNotificationIds.contains(n.id)).length;

  bool isNotificationRead(String id) => _readNotificationIds.contains(id);

  void markNotificationAsRead(String id) {
    if (_readNotificationIds.add(id)) {
      _persist();
      notifyListeners();
    }
  }

  void markAllNotificationsAsRead() {
    for (final item in notifications) {
      _readNotificationIds.add(item.id);
    }
    _persist();
    notifyListeners();
  }

  void setSelectedAddress(String id) {
    _selectedAddressId = id;
    _persist();
    notifyListeners();
  }

  void setSelectedPayment(String id) {
    _selectedPaymentId = id;
    _persist();
    notifyListeners();
  }

  void setSelectedCoupon(String? id) {
    _selectedCouponId = id;
    _persist();
    notifyListeners();
  }

  Future<String> redeemCouponCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) return '쿠폰 코드를 입력해 주세요.';

    if (_coupons.any((coupon) => coupon.id.toUpperCase() == normalized)) {
      return '이미 등록된 쿠폰입니다.';
    }

    if (normalized == 'WELCOME10') {
      final coupon =
        Coupon(
          id: 'WELCOME10',
          title: '웰컴 10,000원',
          discountAmount: 10000,
          minOrderAmount: 50000,
        );
      await _upsertCoupon(coupon);
      _coupons.add(coupon);
      notifyListeners();
      return '웰컴 쿠폰이 등록되었습니다.';
    }

    if (normalized == 'SHIPFREE') {
      final coupon =
        Coupon(
          id: 'SHIPFREE',
          title: '무료배송 쿠폰',
          discountAmount: 3000,
          minOrderAmount: 30000,
        );
      await _upsertCoupon(coupon);
      _coupons.add(coupon);
      notifyListeners();
      return '무료배송 쿠폰이 등록되었습니다.';
    }

    return '유효하지 않은 쿠폰 코드입니다.';
  }

  void removeAddress(String id) {
    _addresses.removeWhere((a) => a.id == id);
    if (_addresses.isEmpty) {
      _selectedAddressId = '';
    } else if (_selectedAddressId == id) {
      _selectedAddressId = _addresses.first.id;
    }
    _deleteAddress(id);
    _persist();
    notifyListeners();
  }

  void removePaymentMethod(String id) {
    _paymentMethods.removeWhere((p) => p.id == id);
    if (_paymentMethods.isEmpty) {
      _selectedPaymentId = '';
    } else if (_selectedPaymentId == id) {
      _selectedPaymentId = _paymentMethods.first.id;
    }
    _deletePaymentMethod(id);
    _persist();
    notifyListeners();
  }

  Future<void> addAddress(Address address) async {
    await _upsertAddress(address);
    _addresses.add(address);
    _selectedAddressId = address.id;
    _persist();
    notifyListeners();
  }

  void updateAddress(Address updated) {
    final index = _addresses.indexWhere((a) => a.id == updated.id);
    if (index != -1) {
      _addresses[index] = updated;
      _upsertAddress(updated);
      _persist();
      notifyListeners();
    }
  }

  void setDefaultAddress(String id) {
    if (_addresses.any((a) => a.id == id)) {
      _selectedAddressId = id;
      _persist();
      notifyListeners();
    }
  }

  void addPaymentMethod(PaymentMethod method) {
    _paymentMethods.add(method);
    _selectedPaymentId = method.id;
    _upsertPaymentMethod(method);
    _persist();
    notifyListeners();
  }

  void updatePaymentMethod(PaymentMethod method) {
    final index = _paymentMethods.indexWhere((p) => p.id == method.id);
    if (index != -1) {
      _paymentMethods[index] = method;
      _upsertPaymentMethod(method);
      _persist();
      notifyListeners();
    }
  }

  void setDefaultPayment(String id) {
    if (_paymentMethods.any((p) => p.id == id)) {
      _selectedPaymentId = id;
      _persist();
      notifyListeners();
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String name,
  }) async {
    if (!_firebaseReady) {
      throw FirebaseAuthException(code: 'network-request-failed', message: '인증 서버에 연결되지 않았습니다.');
    }

    final cred = await _auth!.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    _isLoggedIn = true;
    _userId = cred.user?.uid;
    _userName = name;
    _userEmail = email;
    _role = UserRole.user;
    try {
      await _restoreCart(_userId);
      await _persist(creating: true);
      await _loadFromBackend();
    } catch (_) {
      // 네트워크/Firestore 오류가 있어도 로그인/회원가입 자체는 유지한다.
    }
    notifyListeners();
  }

  Future<void> login({required String email, required String password}) async {
    if (!_firebaseReady) {
      throw FirebaseAuthException(code: 'network-request-failed', message: '인증 서버에 연결되지 않았습니다.');
    }

    await _auth!.signInWithEmailAndPassword(email: email, password: password);

    _isLoggedIn = true;
    _userId = _auth!.currentUser?.uid;
    _userEmail = email;
    _role = UserRole.user;
    try {
      await _restoreCart(_userId);
      await _loadFromBackend();
    } catch (_) {
      // Firestore 오프라인 등으로 실패해도 로그인은 성공 처리
    }
    notifyListeners();
  }

  void logout() {
    _isLoggedIn = false;
    _userId = null;
    _role = UserRole.user;
    _userName = "손님";
    _userEmail = '';
    _profileBio = '지속 가능한 세라믹을 탐구합니다.';
    _profilePhone = '';
    _profileImageUrl = '';
    _readNotificationIds.clear();
    _addresses.clear();
    _paymentMethods
      ..clear()
      ..addAll(_defaultPaymentMethods());
    _coupons
      ..clear()
      ..addAll(_defaultCoupons());
    _orders.clear();
    _legacyOrders.clear();
    _reviews.clear();
    _mileageLogs.clear();
    _mileage = 1500;
    _reviewCount = 0;
    _selectedAddressId = '';
    _selectedPaymentId = '';
    _selectedCouponId = null;
    if (_firebaseReady) {
      _auth?.signOut();
    }
    _restoreCart(null);
    notifyListeners();
  }

  void setUserName(String name) {
    _userName = name;
    _persist();
    notifyListeners();
  }

  Future<void> updateProfile({
    required String name,
    required String phone,
    required String bio,
    String? imageUrl,
  }) async {
    _userName = name.trim().isEmpty ? _userName : name.trim();
    _profilePhone = phone.trim();
    _profileBio = bio.trim().isEmpty ? _profileBio : bio.trim();
    if (imageUrl != null) {
      _profileImageUrl = imageUrl.trim();
    }
    await _persist();
    notifyListeners();
  }

  int _currentTabIndex = 0;
  int get currentTabIndex => _currentTabIndex;
  void setTabIndex(int index) {
    _currentTabIndex = index;
    notifyListeners();
  }

  final List<Order> _orders = [];
  final List<Order> _legacyOrders = [];
  List<Order> get orders {
    final liveIds = _orders.map((order) => order.id).toSet();
    return [..._orders, ..._legacyOrders.where((order) => !liveIds.contains(order.id))];
  }

  bool isLegacyOrder(Order order) => _legacyOrders.any((saved) => saved.id == order.id) &&
      !_orders.any((saved) => saved.id == order.id);

  List<Product> get purchasedProducts {
    final Map<String, Product> map = {};
    for (final order in _orders) {
      for (final item in order.items) {
        map[item.product.id] = item.product;
      }
    }
    return map.values.toList();
  }

  static const _wishlistKey = 'wishlistProductIds';
  final Set<String> _wishlistIds = {};
  late final Future<void> _wishlistReady;
  SharedPreferences? _wishlistPreferences;

  List<Product> get wishlist {
    final productsById = {for (final product in _products) product.id: product};
    return [
      for (final id in _wishlistIds)
        if (productsById[id] case final product?) product,
    ];
  }

  Future<void> _restoreWishlist() async {
    try {
      _wishlistPreferences = await SharedPreferences.getInstance();
      _wishlistIds.addAll(_wishlistPreferences?.getStringList(_wishlistKey) ?? []);
    } catch (error) {
      debugPrint('Could not restore wishlist: $error');
    }
    notifyListeners();
  }

  Future<void> _saveWishlist() async {
    try {
      await _wishlistPreferences?.setStringList(_wishlistKey, _wishlistIds.toList());
    } catch (error) {
      debugPrint('Could not save wishlist: $error');
    }
  }

  Future<void> toggleWishlist(Product product) async {
    await _wishlistReady;
    if (!_wishlistIds.remove(product.id)) _wishlistIds.add(product.id);
    notifyListeners();
    await _saveWishlist();
  }

  bool isFavorite(Product product) => _wishlistIds.contains(product.id);

  final _cart = CartStore();
  List<CartItem> get _cartWithQuantity => _cart.lines(userId);
  List<CartItem> get items {
    final catalog = {for (final product in _products) product.id: product};
    return [
      for (final line in _cartWithQuantity)
        CartItem(product: catalog[line.product.id] ?? line.product, option: line.option,
            quantity: line.quantity, lineId: line.lineId),
    ];
  }

  Future<void> _restoreCart(String? uid) async {
    await _cart.restore(uid);
    if (userId == uid) notifyListeners();
  }

  Future<void> _saveCart(String? uid) async {
    try {
      await _cart.save(uid);
    } catch (error) {
      debugPrint('Could not save local cart: $error');
    }
  }

  Future<void> transferGuestCart(Set<String>? productIds) async {
    final uid = userId;
    if (uid == null || isSeller) return;
    await _cart.restore(null);
    await _cart.restore(uid);
    if (userId != uid) return;
    final catalog = {for (final product in _products) product.id: product};
    final guest = _cart.lines(null);
    for (var index = guest.length - 1; index >= 0; index--) {
      final line = guest[index];
      if (productIds != null && !productIds.contains(line.product.id)) continue;
      final product = catalog[line.product.id];
      if (product == null) continue;
      final moved = _cart.add(uid, product, line.option, line.quantity);
      if (moved == line.quantity) {
        guest.removeAt(index);
      } else if (moved > 0) {
        guest[index] = line.withQuantity(line.quantity - moved);
      }
    }
    notifyListeners();
    await Future.wait([_saveCart(uid), _saveCart(null)]);
  }

  Future<({int added, int skipped})> addOrderToCart(Order order) async {
    final uid = userId;
    await _cart.restore(uid);
    await reloadProducts(requireFresh: true);
    if (userId != uid) throw const CommerceException('계정이 변경되었습니다.');
    final catalog = {for (final product in _products) product.id: product};
    var added = 0;
    var skipped = 0;
    for (final line in order.items) {
      final product = catalog[line.product.id];
      final count = product == null ? 0 : _cart.add(uid, product, line.option, line.quantity);
      added += count;
      skipped += line.quantity - count;
    }
    if (added > 0) {
      notifyListeners();
      await _saveCart(uid);
    }
    return (added: added, skipped: skipped);
  }

  void addToCart(Product product, {String? selectedOption}) =>
      addToCartMultiple(product, 1, selectedOption: selectedOption);

  void addToCartMultiple(Product product, int quantity, {String? selectedOption}) {
    final uid = userId;
    if (_cart.add(uid, product, selectedOption, quantity) > 0) {
      _saveCart(uid);
      notifyListeners();
    }
  }

  void incrementQuantity(String productId, String? option) {
    final current = items.where((line) => line.product.id == productId && line.option == option).firstOrNull;
    if (current != null) addToCart(current.product, selectedOption: option);
  }

  void decrementQuantity(String productId, String? option) {
    final cart = _cartWithQuantity;
    final index = cart.indexWhere((item) => item.product.id == productId && item.option == option && item.quantity > 1);
    if (index < 0) return;
    cart[index] = cart[index].withQuantity(cart[index].quantity - 1);
    _saveCart(userId);
    notifyListeners();
  }

  void removeSingleItem(String productId, String? option) {
    _cartWithQuantity.removeWhere((item) => item.product.id == productId && item.option == option);
    _saveCart(userId);
    notifyListeners();
  }

  void clearCart() {
    _cartWithQuantity.clear();
    _saveCart(userId);
    notifyListeners();
  }

  int get totalAmount => items.fold(0, (total, line) => total + _getEffectivePrice(line.product) * line.quantity);

  int _getEffectivePrice(Product product) {
    if (product.isSale && product.salePrice != null) {
      return product.salePrice!;
    }
    return product.price;
  }

  String newOrderRequestId() {
    final db = _db;
    if (db == null) throw const CommerceException('주문 서버에 연결되지 않았습니다.');
    return db.collection(FirestorePaths.orders).doc().id;
  }

  Future<({int totalAmount, int itemCount})> submitOrder({
    required String requestId,
    required List<CartItem> items,
    required int expectedTotal,
    required int mileageUsed,
    required String? couponId,
    required String addressId,
    required String paymentId,
  }) async {
    final uid = userId;
    if (uid == null) {
      throw const CommerceException('로그인이 필요합니다.');
    }
    final intent = <String, dynamic>{
      'items': [
        for (final item in items)
          {
            'productId': item.product.id,
            'option': item.option,
            'quantity': item.quantity,
            'unitPrice': _getEffectivePrice(item.product),
          },
      ],
      'expectedTotal': expectedTotal,
      'mileage': mileageUsed,
      'couponId': couponId,
      'addressId': addressId,
      'paymentId': paymentId,
      'agreementAccepted': true,
    };
    return _sendPendingOrder(uid, intent: intent, requestId: requestId, purchased: {
      for (final item in items)
        if (item.lineId != null) item.lineId!: item.quantity,
    });
  }

  final Set<String> _sendingCheckouts = {};

  Future<bool> hasPendingCheckout() async {
    final uid = userId;
    if (uid == null) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.containsKey('oud.pending-checkout.$uid');
  }

  Future<({int totalAmount, int itemCount})> recoverCheckout() async {
    final uid = userId;
    if (uid == null) throw const CommerceException('로그인이 필요합니다.');
    return _sendPendingOrder(uid);
  }

  Future<({int totalAmount, int itemCount})> _sendPendingOrder(
    String uid, {Map<String, dynamic>? intent, String? requestId, Map<String, int>? purchased}
  ) async {
    if (!_sendingCheckouts.add(uid)) throw const CommerceException('이미 주문을 확인하고 있습니다.');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final key = 'oud.pending-checkout.$uid';
      final saved = prefs.getString(key);
      final Map<String, dynamic> payload;
      Map<String, int> cartLines;
      if (saved != null) {
        final data = Map<String, dynamic>.from(jsonDecode(saved) as Map);
        // Older pending orders stored only the callable payload.
        payload = (data['payload'] as Map<String, dynamic>?) ?? data;
        cartLines = (data['cartLines'] as Map?)?.cast<String, int>() ?? {};
        final previousIntent = Map<String, dynamic>.of(payload)..remove('requestId');
        if (intent != null && jsonEncode(previousIntent) != jsonEncode(intent)) {
          throw const CommerceException('확인 중인 주문이 있습니다. 주문 내역에서 먼저 결과를 확인해 주세요.');
        }
      } else {
        if (intent == null) throw const CommerceException('확인할 주문이 없습니다.');
        payload = {...intent, 'requestId': requestId};
        cartLines = purchased ?? {};
        if (cartLines.isNotEmpty) await _cart.save(uid);
        if (!await prefs.setString(key, jsonEncode({'payload': payload, 'cartLines': cartLines}))) {
          throw const CommerceException('주문 요청을 이 기기에 저장하지 못했습니다.');
        }
      }

      if (userId != uid) {
        throw const CommerceException('주문을 시작한 계정으로 다시 로그인해 주세요.');
      }
      final Map<String, dynamic> result;
      try {
        result = await sendCheckout(uid, payload);
      } on CommerceException catch (error) {
        if (!error.retryable) await prefs.remove(key);
        rethrow;
      }
      final receipt = (totalAmount: (result['totalAmount'] as num).toInt(),
          itemCount: (result['itemCount'] as num).toInt());
      if (cartLines.isNotEmpty) {
        await _cart.settle(uid, result['orderId'] as String, cartLines);
      }
      await prefs.remove(key);
      if (userId == uid) {
        notifyListeners();
        try {
          await refreshCommerce();
        } catch (_) {
          // The order has committed; refresh is not part of the transaction.
        }
      }
      return receipt;
    } on CommerceException {
      rethrow;
    } catch (_) {
      throw const CommerceException('주문 결과를 확인하지 못했습니다. 주문 내역에서 다시 확인해 주세요.', retryable: true);
    } finally {
      _sendingCheckouts.remove(uid);
    }
  }

  @protected
  Future<Map<String, dynamic>> sendCheckout(String uid, Map<String, dynamic> payload) async {
    final auth = _auth;
    if (auth?.currentUser?.uid != uid) {
      throw const CommerceException('주문을 시작한 계정으로 다시 로그인해 주세요.', retryable: true);
    }
    return CommerceApi(auth!).call('createCommerceOrder', payload);
  }

  Future<void> refreshCommerce() async {
    if (_userId != null) await _loadFromBackend();
    await reloadProducts();
  }

  bool canRequestCancellation(Order order) =>
      !isLegacyOrder(order) && (order.status == '결제완료' || order.status == '배송준비');

  bool canSellerShip(Order order) => canRequestCancellation(order);

  bool canSellerCancel(Order order) =>
      canRequestCancellation(order) || order.status == '취소요청';

  bool isProcessingOrder(String orderId) => _pendingOrders.contains(orderId);

  final Set<String> _pendingOrders = {};

  Future<void> changeOrder(
    Order order,
    String action, {
    String? reason,
    String? trackingNumber,
    String? shippingMemo,
  }) async {
    final auth = _auth;
    final uid = _userId;
    if (auth == null || uid == null) throw const CommerceException('로그인이 필요합니다.');
    if (!_pendingOrders.add(order.id)) {
      throw const CommerceException('이미 처리 중인 주문입니다.');
    }
    notifyListeners();
    try {
      await CommerceApi(auth).call('transitionCommerceOrder', {
        'orderId': order.id,
        'expectedStatus': order.status,
        'action': action,
        if (reason != null) 'reason': reason,
        if (trackingNumber != null) 'trackingNumber': trackingNumber,
        if (shippingMemo != null) 'shippingMemo': shippingMemo,
      });
      if (_userId == uid) {
        try {
          await _loadOrdersFromCollection();
          if (action == 'cancel') await reloadProducts();
        } catch (_) {
          throw const CommerceException('저장은 완료됐습니다. 주문 목록을 새로고침해 주세요.');
        }
      }
    } finally {
      _pendingOrders.remove(order.id);
      notifyListeners();
    }
  }

  Future<void> refreshOrders() async {
    try {
      if (_role == UserRole.user) {
        await refreshCommerce();
        if (_backendError != null) {
          throw const CommerceException('주문을 다시 불러오지 못했습니다.');
        }
      } else {
        await _loadOrdersFromCollection();
      }
    } catch (_) {
      throw const CommerceException('주문을 다시 불러오지 못했습니다.');
    }
    notifyListeners();
  }

  String _notificationTitleByStatus(String status) {
    switch (status) {
      case '결제완료':
        return '결제가 완료되었습니다';
      case '배송준비':
        return '상품이 배송 준비 중입니다';
      case '배송중':
        return '상품이 배송 중입니다';
      case '배송완료':
        return '배송이 완료되었습니다';
      case '취소요청':
        return '취소 요청이 접수되었습니다';
      case '취소완료':
        return '주문이 취소 처리되었습니다';
      default:
        return '주문 상태가 변경되었습니다';
    }
  }

  final List<Review> _reviews = [];
  List<Review> get reviews => _reviews;
  final List<MileageLog> _mileageLogs = [];
  List<MileageLog> get mileageLogs => _mileageLogs;

  void removeReviewAt(int index) {
    _reviews.removeAt(index);
    _reviewCount = _reviews.length;
    _persist();
    notifyListeners();
  }

  bool hasReview(String productId) {
    return _reviews.any((r) => r.productId == productId);
  }

  Review? getReview(String productId) {
    try {
      return _reviews.firstWhere((r) => r.productId == productId);
    } catch (e) {
      return null;
    }
  }

  Order? getLatestOrderForProduct(String productId) {
    Order? latest;
    for (final order in _orders) {
      final hasProduct =
          order.items.any((item) => item.product.id == productId);
      if (hasProduct) {
        if (latest == null || order.date.isAfter(latest.date)) {
          latest = order;
        }
      }
    }
    return latest;
  }

  void addReview(
      String productId, String productName, double rating, String comment,
      {String? imagePath}) {
    final createdReview = Review(
      productId: productId,
      productName: productName,
      rating: rating,
      comment: comment,
      date: DateTime.now(),
      imagePath: imagePath,
    );
    _reviews.add(createdReview);
    _upsertReview(createdReview);

    _reviewCount = _reviews.length;
    _persist();
    notifyListeners();
  }

  void updateReview(
      String productId, double rating, String comment, String? imagePath) {
    final index = _reviews.indexWhere((r) => r.productId == productId);
    if (index != -1) {
      _reviews[index] = Review(
        productId: productId,
        productName: _reviews[index].productName,
        rating: rating,
        comment: comment,
        date: DateTime.now(),
        imagePath: imagePath,
      );
      _upsertReview(_reviews[index]);
      _persist();
      notifyListeners();
    }
  }

  Future<void> _loadAddressesFromSubcollection() async {
    final uid = _userId;
    if (!_firebaseReady || _db == null || uid == null) return;
    final snapshot = await _db!
        .collection(FirestorePaths.users)
        .doc(uid)
        .collection(FirestorePaths.addresses)
        .get();
    if (_userId != uid) return;
    _addresses
      ..clear()
      ..addAll(snapshot.docs.map((doc) => _addressFromMap(doc.data())).toList());
  }

  Future<void> _loadPaymentMethodsFromSubcollection() async {
    final uid = _userId;
    if (!_firebaseReady || _db == null || uid == null) return;
    final snapshot = await _db!
        .collection(FirestorePaths.users)
        .doc(uid)
        .collection(FirestorePaths.paymentMethods)
        .get();
    if (_userId != uid) return;
    _paymentMethods
      ..clear()
      ..addAll(snapshot.docs.map((doc) => _paymentFromMap(doc.data())).toList());
  }

  Future<void> _loadReviewsFromSubcollection() async {
    final uid = _userId;
    if (!_firebaseReady || _db == null || uid == null) return;
    final snapshot = await _db!
        .collection(FirestorePaths.users)
        .doc(uid)
        .collection(FirestorePaths.reviews)
        .get();
    if (_userId != uid) return;
    _reviews
      ..clear()
      ..addAll(snapshot.docs.map((doc) => _reviewFromMap(doc.data())).toList());
  }

  Future<void> _loadCouponsFromSubcollection() async {
    final uid = _userId;
    if (!_firebaseReady || _db == null || uid == null) return;
    final snapshot = await _db!
        .collection(FirestorePaths.users)
        .doc(uid)
        .collection(FirestorePaths.userCoupons)
        .get();
    if (_userId != uid) return;
    final coupons = {for (final coupon in _defaultCoupons()) coupon.id: coupon};
    for (final doc in snapshot.docs) {
      coupons[doc.id] = _couponFromMap(doc.data());
    }
    _coupons
      ..clear()
      ..addAll(coupons.values);
  }

  Future<void> _loadMileageLogsFromSubcollection() async {
    final uid = _userId;
    if (!_firebaseReady || _db == null || uid == null) return;
    final snapshot = await _db!
        .collection(FirestorePaths.users)
        .doc(uid)
        .collection(FirestorePaths.mileageLogs)
        .orderBy('date', descending: true)
        .get();
    if (_userId != uid) return;
    _mileageLogs
      ..clear()
      ..addAll(snapshot.docs.map((doc) => _mileageLogFromMap(doc.id, doc.data())).toList());
  }

  Future<void> _loadPublicContent() async {
    if (!_firebaseReady || _db == null) return;
    await _loadPoliciesFromCollection();
    await _loadSupportFaqsFromCollection();
    notifyListeners();
  }

  Future<void> _loadPoliciesFromCollection() async {
    if (!_firebaseReady || _db == null) return;
    try {
      final snapshot = await _db!
          .collection(FirestorePaths.policies)
          .orderBy('updatedAt', descending: true)
          .get();
      if (snapshot.docs.isEmpty) return;
      _policyArticles
        ..clear()
        ..addAll(snapshot.docs.map((doc) => _policyFromMap(doc.id, doc.data())));
    } catch (_) {
      // fallback to bundled defaults
    }
  }

  Future<void> _loadSupportFaqsFromCollection() async {
    if (!_firebaseReady || _db == null) return;
    try {
      final snapshot = await _db!
          .collection(FirestorePaths.supportFaqs)
          .orderBy('order')
          .get();
      if (snapshot.docs.isEmpty) return;
      _supportFaqs
        ..clear()
        ..addAll(snapshot.docs.map((doc) => _faqFromMap(doc.id, doc.data())));
    } catch (_) {
      // fallback to bundled defaults
    }
  }

  Future<void> _upsertAddress(Address address) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.addresses)
        .doc(address.id)
        .set(_addressToMap(address), SetOptions(merge: true));
  }

  Future<void> _deleteAddress(String addressId) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.addresses)
        .doc(addressId)
        .delete();
  }

  Future<void> _upsertPaymentMethod(PaymentMethod payment) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.paymentMethods)
        .doc(payment.id)
        .set(_paymentToMap(payment), SetOptions(merge: true));
  }

  Future<void> _deletePaymentMethod(String paymentId) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.paymentMethods)
        .doc(paymentId)
        .delete();
  }

  Future<void> _upsertReview(Review review) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    final reviewId =
        '${review.productId}_${review.date.millisecondsSinceEpoch}';
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.reviews)
        .doc(reviewId)
        .set(_reviewToMap(review), SetOptions(merge: true));
  }

  Future<void> _upsertCoupon(Coupon coupon) async {
    if (!_firebaseReady || _db == null || _userId == null) return;
    await _db!
        .collection(FirestorePaths.users)
        .doc(_userId)
        .collection(FirestorePaths.userCoupons)
        .doc(coupon.id)
        .set(_couponToMap(coupon), SetOptions(merge: true));
  }


  void _ensureCheckoutDefaults() {
    if (_paymentMethods.isEmpty) {
      _paymentMethods
        ..clear()
        ..addAll(_defaultPaymentMethods());
    }

    if (_addresses.any((address) => address.id == _selectedAddressId)) {
      // keep current selection
    } else {
      _selectedAddressId = _addresses.isEmpty ? '' : _addresses.first.id;
    }

    if (_paymentMethods.any((payment) => payment.id == _selectedPaymentId)) {
      // keep current selection
    } else {
      _selectedPaymentId = _paymentMethods.isEmpty ? '' : _paymentMethods.first.id;
    }
  }

  Future<void> _loadFromBackend() async {
    final uid = _userId;
    if (!_firebaseReady || uid == null) return;
    try {
      final profile = _db!.collection(FirestorePaths.users).doc(uid);
      var doc = await profile.get();
      if (_userId != uid) return;
      if (!doc.exists) {
        await _db!.runTransaction((tx) async {
          if (!(await tx.get(profile)).exists) {
            tx.set(profile, {'userName': _userName, 'email': _userEmail, 'role': 'user'});
          }
        });
        doc = await profile.get();
        if (_userId != uid || !doc.exists) return;
      }
      final data = doc.data()!;
      _userName = data['userName'] ?? _userName;
      _userEmail = data['email'] ?? _userEmail;
      _profileBio = data['profileBio'] as String? ?? _profileBio;
      _profilePhone = data['profilePhone'] as String? ?? _profilePhone;
      _profileImageUrl = data['profileImageUrl'] as String? ?? _profileImageUrl;
      _mileage = (data['mileage'] as num?)?.toInt() ?? 1500;
      final roleStr = data['role'] as String? ?? 'user';
      _role = _roleFromString(roleStr);

      await _loadAddressesFromSubcollection();
      if (_userId != uid) return;
      if (_addresses.isEmpty) {
        _addresses
          ..clear()
          ..addAll((data['addresses'] as List<dynamic>? ?? [])
              .map((e) => _addressFromMap(Map<String, dynamic>.from(e))));
        for (final address in _addresses) {
          if (_userId != uid) return;
          await _upsertAddress(address);
        }
      }
      await _loadPaymentMethodsFromSubcollection();
      if (_userId != uid) return;
      if (_paymentMethods.isEmpty) {
        _paymentMethods
          ..clear()
          ..addAll((data['paymentMethods'] as List<dynamic>? ?? [])
              .map((e) => _paymentFromMap(Map<String, dynamic>.from(e))));
        if (_paymentMethods.isEmpty) _paymentMethods.addAll(_defaultPaymentMethods());
        for (final payment in _paymentMethods) {
          if (_userId != uid) return;
          await _upsertPaymentMethod(payment);
        }
      }
      await _loadReviewsFromSubcollection();
      if (_userId != uid) return;
      if (_reviews.isEmpty) {
        _reviews
          ..clear()
          ..addAll((data['reviews'] as List<dynamic>? ?? [])
              .map((e) => _reviewFromMap(Map<String, dynamic>.from(e))));
      }
      await _loadCouponsFromSubcollection();
      if (_userId != uid) return;
      await _loadMileageLogsFromSubcollection();
      if (_userId != uid) return;
      await _loadOrdersFromCollection();
      if (_userId != uid) return;

      _legacyOrders.clear();
      final embeddedOrders = data['orders'];
      if (_role == UserRole.user && embeddedOrders is List) {
        for (final entry in embeddedOrders.whereType<Map>()) {
          if (entry['buyerId'] != null && entry['buyerId'] != uid) continue;
          try {
            _legacyOrders.add(_orderFromMap(Map<String, dynamic>.from(entry)));
          } catch (_) {
            // An incomplete historical snapshot must not hide current orders.
          }
        }
      }

      {
        final usedCoupons = (data['usedCoupons'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toSet();
        for (final c in _coupons) {
          c.isUsed = c.isUsed || usedCoupons.contains(c.id);
        }
      }
      _selectedAddressId = (data['selectedAddressId'] as String?) ?? _selectedAddressId;
      _selectedPaymentId = (data['selectedPaymentId'] as String?) ?? _selectedPaymentId;
      _selectedCouponId = data['selectedCouponId'] as String?;
      _readNotificationIds
        ..clear()
        ..addAll((data['readNotificationIds'] as List<dynamic>? ?? [])
            .map((e) => '$e'));
      _ensureCheckoutDefaults();
      _reviewCount = _reviews.length;
      _backendError = null;
    } on FirebaseException catch (e) {
      _backendError = e.code;
    } catch (_) {
      _backendError = 'unknown';
    }
  }

  Future<void> _persist({bool creating = false}) async {
    if (!_firebaseReady || _userId == null) return;
    final data = {
      'userName': _userName,
      'email': _userEmail,
      'profileBio': _profileBio,
      'profilePhone': _profilePhone,
      'profileImageUrl': _profileImageUrl,
      'reviewCount': _reviews.length,
      if (creating) 'role': 'user',
      'selectedAddressId': _selectedAddressId,
      'selectedPaymentId': _selectedPaymentId,
      'selectedCouponId': _selectedCouponId,
      'readNotificationIds': _readNotificationIds.toList(),
    };
    try {
      await _db!
          .collection(FirestorePaths.users)
          .doc(_userId)
          .set(data, SetOptions(merge: true));
      _backendError = null;
    } on FirebaseException catch (e) {
      _backendError = e.code;
    } catch (_) {
      _backendError = 'unknown';
    }
  }

  Future<List<AdminUserSummary>> loadUsersForAdmin() async {
    if (!_firebaseReady || _db == null || !isAdmin) {
      throw const CommerceException('관리자 권한이 필요합니다.');
    }
    final snapshot = await _db!.collection(FirestorePaths.users)
        .get(const GetOptions(source: Source.server));
    final users = snapshot.docs.map((doc) {
      final data = doc.data();
      final role = _roleFromString(data['role'] as String?);
      return AdminUserSummary(
        id: doc.id,
        email: (data['email'] as String?) ?? '',
        userName: (data['userName'] as String?) ?? '사용자',
        role: role,
      );
    }).toList()
      ..sort((a, b) => a.userName.compareTo(b.userName));
    return users;
  }

  Future<void> updateUserRoleByAdmin({
    required String targetUserId,
    required UserRole role,
  }) async {
    if (!_firebaseReady || _db == null || !isAdmin) {
      throw const CommerceException('관리자 권한이 필요합니다.');
    }
    await _db!.collection(FirestorePaths.users).doc(targetUserId)
        .update({'role': _roleToString(role)});
  }

  Map<String, dynamic> _addressToMap(Address a) => {
        'id': a.id,
        'label': a.label,
        'recipient': a.recipient,
        'addressLine': a.addressLine,
        'phone': a.phone,
        'requestNote': a.requestNote,
      };

  Address _addressFromMap(Map<String, dynamic> m) => Address(
        id: m['id'],
        label: m['label'],
        recipient: m['recipient'],
        addressLine: m['addressLine'],
        phone: m['phone'],
        requestNote: m['requestNote'] ?? '',
      );

  Map<String, dynamic> _paymentToMap(PaymentMethod p) => {
        'id': p.id,
        'label': p.label,
        'type': p.type,
      };

  PaymentMethod _paymentFromMap(Map<String, dynamic> m) => PaymentMethod(
        id: m['id'],
        label: m['label'],
        type: m['type'],
      );

  Map<String, dynamic> _reviewToMap(Review r) => {
        'productId': r.productId,
        'productName': r.productName,
        'rating': r.rating,
        'comment': r.comment,
        'date': r.date.toIso8601String(),
        'imagePath': r.imagePath,
      };

  Review _reviewFromMap(Map<String, dynamic> m) => Review(
        productId: m['productId'],
        productName: m['productName'],
        rating: (m['rating'] as num).toDouble(),
        comment: m['comment'],
        date: DateTime.parse(m['date']),
        imagePath: m['imagePath'],
      );

  Map<String, dynamic> _couponToMap(Coupon c) => {
        'id': c.id,
        'title': c.title,
        'discountAmount': c.discountAmount,
        'minOrderAmount': c.minOrderAmount,
        'allowedCategories': c.allowedCategories,
        'allowedProductIds': c.allowedProductIds,
        'isUsed': c.isUsed,
      };

  Coupon _couponFromMap(Map<String, dynamic> m) => Coupon(
        id: m['id'] as String? ?? '',
        title: m['title'] as String? ?? '쿠폰',
        discountAmount: (m['discountAmount'] as num?)?.toInt() ?? 0,
        minOrderAmount: (m['minOrderAmount'] as num?)?.toInt() ?? 0,
        allowedCategories: (m['allowedCategories'] as List<dynamic>? ?? [])
            .map((e) => '$e')
            .toList(),
        allowedProductIds: (m['allowedProductIds'] as List<dynamic>? ?? [])
            .map((e) => '$e')
            .toList(),
        isUsed: m['isUsed'] as bool? ?? false,
      );

  MileageLog _mileageLogFromMap(String id, Map<String, dynamic> map) => MileageLog(
        id: id,
        title: map['title'] as String? ?? '마일리지',
        delta: (map['delta'] as num?)?.toInt() ?? 0,
        date: DateTime.tryParse(map['date'] as String? ?? '') ?? DateTime.now(),
        description: map['description'] as String? ?? '',
      );

  PolicyArticle _policyFromMap(String id, Map<String, dynamic> map) => PolicyArticle(
        id: id,
        title: map['title'] as String? ?? '정책',
        summary: map['summary'] as String? ?? '',
        content: map['content'] as String? ?? '',
        updatedAt: _dateFromUnknown(map['updatedAt']) ?? DateTime.now(),
      );

  SupportFaqEntry _faqFromMap(String id, Map<String, dynamic> map) => SupportFaqEntry(
        id: id,
        question: map['question'] as String? ?? '',
        answer: map['answer'] as String? ?? '',
      );

  DateTime? _dateFromUnknown(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  OrderItem _orderItemFromMap(Map<String, dynamic> m) => OrderItem(
        product: _productFromMap(Map<String, dynamic>.from(m['product'])),
        option: m['option'],
        quantity: m['quantity'],
        unitPrice: m['unitPrice'],
      );

  Order _orderFromMap(Map<String, dynamic> m) => Order(
        id: m['id'],
        items: (m['items'] as List<dynamic>)
            .map((e) => _orderItemFromMap(Map<String, dynamic>.from(e)))
            .toList(),
        totalAmount: m['totalAmount'],
        discountAmount: m['discountAmount'],
        mileageUsed: m['mileageUsed'],
        couponTitle: m['couponTitle'],
        addressSummary: m['addressSummary'],
        paymentMethodLabel: m['paymentMethodLabel'],
        paymentStatus: m['paymentStatus'],
        agreementAccepted: m['agreementAccepted'] ?? false,
        buyerId: m['buyerId'],
        sellerId: m['sellerId'],
        date: DateTime.parse(m['date']),
        status: m['status'],
        trackingNumber: m['trackingNumber'],
        shippingMemo: m['shippingMemo'],
        shippedAt: (m['shippedAt'] is String && (m['shippedAt'] as String).isNotEmpty)
            ? DateTime.parse(m['shippedAt'])
            : null,
        cancelReason: m['cancelReason'],
        canceledAt:
            (m['canceledAt'] is String && (m['canceledAt'] as String).isNotEmpty)
                ? DateTime.parse(m['canceledAt'])
                : null,
        statusLogs: (m['statusLogs'] as List<dynamic>)
            .map((e) => _orderLogFromMap(Map<String, dynamic>.from(e)))
            .toList(),
      );

  OrderStatusLog _orderLogFromMap(Map<String, dynamic> m) => OrderStatusLog(
        status: m['status'],
        date: DateTime.parse(m['date']),
        actor: m['actor'],
      );

  Product _productFromMap(Map<String, dynamic> m) => Product(
        id: m['id'],
        title: m['title'],
        subTitle: m['subTitle'],
        price: m['price'],
        image: m['image'],
        category: m['category'],
        salePrice: m['salePrice'],
        sellerId: m['sellerId'],
      );
}
