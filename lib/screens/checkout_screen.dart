import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/commerce_api.dart';
import '../models/product.dart';
import '../models/user_data_manager.dart';
import '../theme/app_tokens.dart';
import '../widgets/oud_components.dart';
import 'login_screen.dart';
import 'order_complete_screen.dart';

enum CheckoutMode { single, cart }

class CheckoutScreen extends StatefulWidget {
  final CheckoutMode mode;
  final Product? product;
  final String? selectedOption;
  final int quantity;
  final Set<String>? cartProductIds;

  const CheckoutScreen.single({
    super.key,
    required this.product,
    this.selectedOption,
    this.quantity = 1,
  }) : mode = CheckoutMode.single, cartProductIds = null;

  const CheckoutScreen.cart({super.key, this.cartProductIds})
      : mode = CheckoutMode.cart,
        product = null,
        selectedOption = null,
        quantity = 1;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutItem {
  final Product product;
  final String? option;
  final int quantity;
  final String? lineId;

  _CheckoutItem({
    required this.product,
    required this.quantity,
    required this.option,
    this.lineId,
  });
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String? _addressId;
  String? _paymentId;
  String? _couponId;
  int _mileageToUse = 0;
  bool _agreed = false;
  bool _submitting = false;
  Future<({int totalAmount, int itemCount})> Function()? _retryOrder;

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<UserDataManager>();
    final format = NumberFormat('#,###', 'ko_KR');

    final catalog = {for (final product in manager.products) product.id: product};
    final items = widget.mode == CheckoutMode.cart
        ? manager.items
            .where((item) => widget.cartProductIds?.contains(item.product.id) ?? true)
            .map(
              (item) => _CheckoutItem(
                product: catalog[item.product.id] ?? item.product,
                quantity: item.quantity,
                option: item.option,
                lineId: item.lineId,
              ),
            )
            .toList()
        : <_CheckoutItem>[
            _CheckoutItem(
              product: catalog[widget.product!.id] ?? widget.product!,
              quantity: widget.quantity,
              option: widget.selectedOption,
            ),
          ];

    if (widget.mode == CheckoutMode.cart && items.isEmpty) {
      return const Scaffold(
        body: OudEmptyState(
          title: '결제할 상품이 없습니다',
          subtitle: '장바구니에서 상품을 담은 뒤 다시 시도해 주세요.',
          icon: Icons.shopping_bag_outlined,
        ),
      );
    }

    if (!manager.addresses.any((a) => a.id == _addressId)) {
      _addressId = manager.selectedAddress?.id;
    }
    if (!manager.paymentMethods.any((p) => p.id == _paymentId)) {
      _paymentId = manager.selectedPayment?.id;
    }
    if (!manager.coupons.any((c) => c.id == _couponId && !c.isUsed)) {
      _couponId = null;
    }
    final hasAddresses = manager.addresses.isNotEmpty;
    final hasPayments = manager.paymentMethods.isNotEmpty;

    int subtotal = 0;
    for (final item in items) {
      final sale = item.product.isSale && item.product.salePrice != null;
      subtotal += (sale ? item.product.salePrice! : item.product.price) * item.quantity;
    }

    Coupon? selectedCoupon;
    if (_couponId != null) {
      for (final coupon in manager.coupons) {
        if (coupon.id == _couponId) {
          selectedCoupon = coupon;
          break;
        }
      }
    }

    final couponApplicable = selectedCoupon != null &&
        !selectedCoupon.isUsed &&
        subtotal >= selectedCoupon.minOrderAmount &&
        (selectedCoupon.allowedCategories.isEmpty ||
            items.any((item) => selectedCoupon!.allowedCategories.contains(item.product.category))) &&
        (selectedCoupon.allowedProductIds.isEmpty ||
            items.any((item) => selectedCoupon!.allowedProductIds.contains(item.product.id)));
    final couponDiscount = couponApplicable ? math.min(selectedCoupon.discountAmount, subtotal) : 0;
    final shippingFee = subtotal >= 50000 ? 0 : 3000;
    final maxMileage = math.max(0, math.min(manager.mileage, subtotal + shippingFee - couponDiscount));
    if (_mileageToUse > maxMileage) _mileageToUse = maxMileage;
    final finalAmount = subtotal + shippingFee - couponDiscount - _mileageToUse;
    final mixedSellers = items.map((line) => line.product.sellerId).toSet().length > 1;
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
      appBar: AppBar(
        title: const Text('결제'),
        centerTitle: true,
      ),
      body: IgnorePointer(
        ignoring: _submitting || _retryOrder != null,
        child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Checkout',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -0.6),
            ),
            const SizedBox(height: 4),
            const Text(
              '데모 주문입니다. 실제 결제나 배송은 진행되지 않습니다. 실제 개인정보를 입력하지 마세요.',
              style: TextStyle(color: OudColors.mutedText),
            ),
            const SizedBox(height: 10),
            const OudTag(label: '데모 배송비 · 50,000원 이상 무료'),
            if (!hasAddresses || !hasPayments) ...[
              const SizedBox(height: 10),
              _warnBanner(
                !hasAddresses ? '아래에서 테스트 배송지를 추가해 주세요.'
                    : '데모 결제 수단을 불러오지 못했습니다. 다시 로그인해 주세요.',
              ),
            ],
            if (mixedSellers) ...[
              const SizedBox(height: 10),
              _warnBanner('판매자별로 주문해 주세요. 장바구니에서 판매자별 주문을 선택할 수 있습니다.'),
            ],
            if (_retryOrder != null && !_submitting) ...[
              const SizedBox(height: 10),
              _warnBanner('주문 결과를 아직 확인하지 못했습니다. 아래 버튼으로 같은 주문을 다시 확인해 주세요.'),
            ],
            if (manager.backendError != null) ...[
              const SizedBox(height: 10),
              _warnBanner('백엔드 동기화 이슈가 감지되었습니다. 결제 후 주문내역을 꼭 확인해 주세요.'),
            ],
            const SizedBox(height: 16),
            const OudStepTitle(step: 1, title: '주문 상품'),
            OudSectionCard(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Column(
                children: items.map((item) {
                  final sale = item.product.isSale && item.product.salePrice != null;
                  final unit = sale ? item.product.salePrice! : item.product.price;
                  final lineSoldOut = item.product.stock == 0;
                  final lineOver = item.quantity > item.product.stock;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: OudRadii.sm,
                          child: SizedBox(
                            width: 58,
                            height: 58,
                            child: item.product.image == null
                                ? Container(color: OudColors.surface)
                                : Image.asset(
                                    item.product.image!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(color: OudColors.surface),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.product.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.option ?? '기본'} / ${item.quantity}개',
                                style: const TextStyle(color: OudColors.mutedText, fontSize: 12),
                              ),
                              if (lineSoldOut)
                                const Text(
                                  '품절 상품입니다.',
                                  style: TextStyle(color: OudColors.danger, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              if (!lineSoldOut && lineOver)
                                Text(
                                  '재고 부족: 최대 ${item.product.stock}개 주문 가능',
                                  style: const TextStyle(color: OudColors.danger, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '₩${format.format(unit * item.quantity)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),
            const OudStepTitle(step: 2, title: '배송 정보'),
            OudSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey(_addressId),
                    isExpanded: true,
                    initialValue: hasAddresses ? _addressId : null,
                    decoration: const InputDecoration(
                      labelText: '배송지 선택',
                      border: OutlineInputBorder(borderRadius: OudRadii.md),
                    ),
                    hint: const Text('등록된 배송지가 없습니다'),
                    items: manager.addresses
                        .map(
                          (address) => DropdownMenuItem<String>(
                            value: address.id,
                            child: Text('${address.recipient} | ${address.addressLine}', overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: hasAddresses ? (value) => setState(() => _addressId = value) : null,
                  ),
                  TextButton.icon(
                    onPressed: manager.isLoggedIn && !hasAddresses ? () => _addAddress(manager) : null,
                    icon: const Icon(Icons.add),
                    label: const Text('테스트 배송지 추가'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '배송비 규칙: 50,000원 미만 3,000원 / 이상 무료',
                    style: TextStyle(fontSize: 12, color: OudColors.mutedText),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const OudStepTitle(step: 3, title: '쿠폰 및 마일리지'),
            OudSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String?>(
                    key: ValueKey(_couponId),
                    isExpanded: true,
                    initialValue: _couponId,
                    decoration: const InputDecoration(
                      labelText: '쿠폰 적용',
                      border: OutlineInputBorder(borderRadius: OudRadii.md),
                    ),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('쿠폰 사용 안 함'),
                      ),
                      ...manager.coupons.where((coupon) => !coupon.isUsed).map(
                            (coupon) => DropdownMenuItem<String?>(
                              value: coupon.id,
                              child: Text('${coupon.title} (₩${format.format(coupon.discountAmount)})'),
                            ),
                          ),
                    ],
                    onChanged: (value) => setState(() => _couponId = value),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selectedCoupon == null
                        ? '쿠폰 조건: 최소 주문금액 충족 시 자동 반영'
                        : couponApplicable
                            ? '쿠폰 적용 가능: 할인 금액이 결제금액에 반영됩니다.'
                            : '쿠폰 미적용: 최소 금액 또는 대상 상품 조건을 확인해 주세요.',
                    style: TextStyle(
                      fontSize: 12,
                      color: couponApplicable || selectedCoupon == null ? OudColors.mutedText : OudColors.danger,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text('마일리지', style: OudTypography.label),
                      const Spacer(),
                      Text(
                        '${format.format(_mileageToUse)}P',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Slider(
                    value: _mileageToUse.toDouble(),
                    max: maxMileage.toDouble(),
                    onChanged: (value) => setState(() => _mileageToUse = value.toInt()),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() => _mileageToUse = maxMileage),
                      child: const Text('전액 사용'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const OudStepTitle(step: 4, title: '결제 수단'),
            OudSectionCard(
              child: DropdownButtonFormField<String>(
                initialValue: hasPayments ? _paymentId : null,
                decoration: const InputDecoration(
                  labelText: '결제 수단 선택',
                  border: OutlineInputBorder(borderRadius: OudRadii.md),
                ),
                hint: const Text('등록된 결제수단이 없습니다'),
                items: manager.paymentMethods
                    .map((payment) => DropdownMenuItem<String>(value: payment.id, child: Text(payment.label)))
                    .toList(),
                onChanged: hasPayments ? (value) => setState(() => _paymentId = value) : null,
              ),
            ),
            const SizedBox(height: 12),
            OudSectionCard(
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _agreed,
                onChanged: (value) => setState(() => _agreed = value ?? false),
                title: const Text(
                  '주문 정보를 확인했으며, 실제 결제·배송·환불이 없는 데모 주문에 동의합니다.',
                  style: TextStyle(fontSize: 13.5, height: 1.35),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: OudColors.panelDark,
                borderRadius: OudRadii.lg,
              ),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '결제 금액',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  OudAmountRow(label: '총 상품 금액', value: '₩${format.format(subtotal)}', dark: true),
                  OudAmountRow(label: '배송비', value: '₩${format.format(shippingFee)}', dark: true),
                  OudAmountRow(label: '쿠폰 할인', value: '-₩${format.format(couponDiscount)}', dark: true),
                  OudAmountRow(label: '마일리지 사용', value: '-₩${format.format(_mileageToUse)}', dark: true),
                  const Divider(color: OudColors.panelDarkDivider),
                  OudAmountRow(
                    label: '최종 결제 금액',
                    value: '₩${format.format(finalAmount)}',
                    emphasize: true,
                    dark: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          color: OudColors.bg,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: manager.isLoggedIn
              ? OudTapScale(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: _submitting || manager.isSeller || (mixedSellers && _retryOrder == null)
                        ? null
                        : () async {
                            if (_submitting) return;
                            if (_retryOrder == null) {
                              if (!hasAddresses || !hasPayments || !_agreed) {
                                _toast('배송지, 결제 수단, 주문 동의를 확인해 주세요.');
                                return;
                              }
                              final quantities = <String, int>{};
                              for (final line in items) {
                                final id = line.product.id;
                                quantities[id] = (quantities[id] ?? 0) + line.quantity;
                              }
                              if (items.any((line) => quantities[line.product.id]! > line.product.stock)) {
                                _toast('재고가 부족합니다. 장바구니에서 수량을 조정해 주세요.');
                                return;
                              }
                              try {
                                final requestId = manager.newOrderRequestId();
                                final addressId = _addressId!;
                                final paymentId = _paymentId!;
                                final couponId = couponApplicable ? _couponId : null;
                                final mileageUsed = _mileageToUse;
                                final uid = manager.userId;
                                _retryOrder = () {
                                  if (manager.userId != uid) {
                                    throw const CommerceException('주문을 시작한 계정으로 다시 로그인해 주세요.');
                                  }
                                  return manager.submitOrder(
                                    requestId: requestId,
                                    items: items.map((line) => CartItem(
                                      product: line.product, option: line.option, quantity: line.quantity, lineId: line.lineId,
                                    )).toList(),
                                    expectedTotal: finalAmount,
                                    mileageUsed: mileageUsed,
                                    couponId: couponId,
                                    addressId: addressId,
                                    paymentId: paymentId,
                                  );
                                };
                              } on CommerceException catch (error) {
                                _toast(error.message);
                                return;
                              }
                            }
                            setState(() => _submitting = true);
                            final uid = manager.userId;
                            try {
                              final receipt = await _retryOrder!();
                              if (!context.mounted || manager.userId != uid) return;
                              _retryOrder = null;
                              Navigator.pushReplacement(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => OrderCompleteScreen(
                                    finalAmount: receipt.totalAmount,
                                    itemCount: receipt.itemCount,
                                  ),
                                ),
                              );
                            } on CommerceException catch (error) {
                              if (!mounted) return;
                              _toast(error.message);
                              if (!error.retryable) {
                                _retryOrder = null;
                                await manager.refreshCommerce();
                              }
                            } finally {
                              if (mounted) setState(() => _submitting = false);
                            }
                          },
                    child: Text(manager.isSeller ? '구매자 계정으로 주문해 주세요'
                        : _submitting ? '처리 중...' : _retryOrder != null ? '주문 결과 다시 확인' : '데모 주문하기'),
                  ),
                )
              : OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                    if (!mounted || !manager.isLoggedIn) return;
                    if (widget.mode == CheckoutMode.cart) {
                      await manager.transferGuestCart(items.map((line) => line.product.id).toSet());
                    }
                    if (mounted) setState(() {});
                  },
                  child: Text(widget.mode == CheckoutMode.cart ? '로그인하고 이 장바구니로 주문' : '로그인 후 주문하기'),
                ),
        ),
      ),
      ),
    );
  }

  Future<void> _addAddress(UserDataManager manager) async {
    setState(() => _submitting = true);
    try {
      final address = Address(
        id: 'oud-demo-address',
        label: '테스트 배송지',
        recipient: 'OUD 테스트',
        addressLine: 'OUD 데모 배송지 (실제 배송 없음)',
        phone: '010-0000-0000',
      );
      await manager.addAddress(address);
      if (mounted) setState(() => _addressId = address.id);
    } catch (_) {
      if (mounted) _toast('테스트 배송지를 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _warnBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFCE8E3),
        borderRadius: OudRadii.md,
        border: Border.all(color: const Color(0xFFF1C5B7)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: OudColors.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF7B3B2A), height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
