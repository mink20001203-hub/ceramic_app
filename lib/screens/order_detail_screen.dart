import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/commerce_api.dart';
import '../models/user_data_manager.dart';
import 'order_refresh_button.dart';
import '../theme/app_tokens.dart';
import '../widgets/oud_components.dart';

class OrderDetailScreen extends StatefulWidget {
  final String orderId;

  const OrderDetailScreen({super.key, required this.orderId});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  bool _reordering = false;

  Future<void> _reorder(UserDataManager manager, Order order) async {
    setState(() => _reordering = true);
    var message = '상품을 장바구니에 담지 못했습니다.';
    var added = 0;
    try {
      final result = await manager.addOrderToCart(order);
      added = result.added;
      message = added == 0
          ? '판매 종료, 품절 또는 옵션 변경으로 담을 수 있는 상품이 없습니다.'
          : result.skipped > 0
              ? '$added개를 담았습니다. 재고가 부족하거나 구매할 수 없는 상품 ${result.skipped}개는 제외했습니다.'
              : '$added개를 장바구니에 담았습니다.';
    } on CommerceException catch (error) {
      message = error.message;
    } finally {
      if (mounted) setState(() => _reordering = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      action: added > 0 ? SnackBarAction(label: '장바구니 보기', onPressed: () {
        if (!mounted) return;
        manager.setTabIndex(2);
        Navigator.of(context).popUntil((route) => route.isFirst);
      }) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final priceFormat = NumberFormat('#,###', 'ko_KR');

    return Consumer<UserDataManager>(
      builder: (context, manager, _) {
        final order = manager.orders.where((o) => o.id == widget.orderId).firstOrNull;
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('주문 상세'), actions: const [OrderRefreshButton()]),
            body: const Center(child: Text('주문을 찾을 수 없습니다.')),
          );
        }
        final canBuyerRequestCancel =
            manager.isLoggedIn && !manager.isSeller && manager.canRequestCancellation(order);

        return Scaffold(
          appBar: AppBar(
            title: const Text('주문 상세'),
            centerTitle: true,
            actions: const [OrderRefreshButton()],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OudSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '주문번호 ${order.id}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('yyyy.MM.dd HH:mm').format(order.date)} · ${order.status}',
                        style: const TextStyle(color: OudColors.mutedText),
                      ),
                      const SizedBox(height: 10),
                      _statusPill(order.status),
                      if (manager.isLegacyOrder(order))
                        const Text('이전 주문 기록입니다. 상태를 변경할 수 없습니다.'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OudSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const OudSectionTitle(title: '상태 로그'),
                      const SizedBox(height: 8),
                      if (order.statusLogs.isEmpty)
                        const Text(
                          '아직 상태 로그가 없습니다.',
                          style: TextStyle(color: OudColors.mutedText),
                        )
                      else
                        ...order.statusLogs.map(
                          (log) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '${DateFormat('MM.dd HH:mm').format(log.date)} · ${log.status} · ${log.actor}',
                              style: const TextStyle(color: OudColors.mutedText),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Text(
                        '데모 주문 상태입니다. 실제 결제나 환불은 진행되지 않습니다.',
                        style: TextStyle(fontSize: 12, color: OudColors.mutedText, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (canBuyerRequestCancel)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: manager.isProcessingOrder(order.id) ? null :
                            () => _showCancelRequestDialog(context, manager, order),
                        child: const Text('취소 요청'),
                      ),
                    ),
                  ),
                OudSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const OudSectionTitle(title: '배송/결제 정보'),
                      const SizedBox(height: 8),
                      Text(order.addressSummary, style: const TextStyle(color: OudColors.mutedText)),
                      const SizedBox(height: 4),
                      Text('결제수단: ${order.paymentMethodLabel}', style: const TextStyle(color: OudColors.mutedText)),
                      Text('결제상태: ${order.paymentStatus}', style: const TextStyle(color: OudColors.mutedText)),
                      if (order.status == '취소요청' || order.status == '취소완료') ...[
                        const SizedBox(height: 8),
                        Text(
                          '취소 사유: ${order.cancelReason ?? '사유 없음'}',
                          style: const TextStyle(color: OudColors.mutedText),
                        ),
                        if (order.canceledAt != null)
                          Text(
                            '취소 완료 시각: ${DateFormat('yyyy.MM.dd HH:mm').format(order.canceledAt!)}',
                            style: const TextStyle(color: OudColors.mutedText),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _statusGuideCard(order.status),
                const SizedBox(height: 10),
                OudSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const OudSectionTitle(title: '주문 상품'),
                      const SizedBox(height: 6),
                      ...order.items.map(
                        (item) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.product.title),
                          subtitle: Text('옵션: ${item.option ?? '기본'} · 수량: ${item.quantity}'),
                          trailing: Text(
                            '${priceFormat.format(item.unitPrice * item.quantity)}원',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OudSectionCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Text('총 결제금액', style: TextStyle(fontWeight: FontWeight.w800)),
                          const Spacer(),
                          Text(
                            '${priceFormat.format(order.totalAmount)}원',
                            style: const TextStyle(
                              color: OudColors.primary,
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                            ),
                          ),
                        ],
                      ),
                      if (order.discountAmount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              const Text('할인', style: TextStyle(color: OudColors.mutedText)),
                              const Spacer(),
                              Text(
                                '-${priceFormat.format(order.discountAmount)}원',
                                style: const TextStyle(color: OudColors.mutedText),
                              ),
                            ],
                          ),
                        ),
                      if (order.couponTitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              const Text('쿠폰', style: TextStyle(color: OudColors.mutedText)),
                              const Spacer(),
                              Text(order.couponTitle!, style: const TextStyle(color: OudColors.mutedText)),
                            ],
                          ),
                        ),
                      if (order.mileageUsed > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              const Text('마일리지 사용', style: TextStyle(color: OudColors.mutedText)),
                              const Spacer(),
                              Text('${order.mileageUsed}P', style: const TextStyle(color: OudColors.mutedText)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _reordering || !manager.isLoggedIn || manager.isSeller
                        ? null : () => _reorder(manager, order),
                    child: Text(_reordering ? '상품 확인 중...' : '재주문(장바구니 담기)'),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '예외 안내: 품절/재고 부족 시 일부 품목은 재주문에서 제외될 수 있습니다.',
                  style: TextStyle(fontSize: 12, color: OudColors.mutedText),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statusPill(String status) {
    final isCancel = status.contains('취소');
    final bg = isCancel ? const Color(0xFFF6DDDA) : OudColors.surface;
    final fg = isCancel ? const Color(0xFF9D4A3E) : OudColors.text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: OudRadii.pill),
      child: Text(status, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }

  Widget _statusGuideCard(String status) {
    String message;
    Color tone;
    if (status == '결제완료' || status == '배송준비') {
      message = '현재 취소요청이 가능한 상태입니다. 상세 하단 버튼에서 바로 요청할 수 있습니다.';
      tone = const Color(0xFF5A6D46);
    } else if (status == '배송중') {
      message = '배송중 상태에서는 취소요청이 제한될 수 있습니다. 배송 완료 후 교환/반품 정책을 확인해 주세요.';
      tone = const Color(0xFF6A4A35);
    } else if (status == '취소요청') {
      message = '취소요청이 접수되었습니다. 판매자 확인 후 취소완료로 변경됩니다.';
      tone = const Color(0xFF8A4A3A);
    } else if (status == '취소완료') {
      message = '데모 주문 취소가 완료되었습니다. 실제 결제나 환불은 발생하지 않습니다.';
      tone = const Color(0xFF8A4A3A);
    } else {
      message = '주문 상태를 확인할 수 있습니다. 상태 로그를 기준으로 처리 진행 상황을 확인해 주세요.';
      tone = const Color(0xFF6A4A35);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F1E8),
        borderRadius: OudRadii.md,
        border: Border.all(color: const Color(0xFFE9D7C6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: OudColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: tone, height: 1.35, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCancelRequestDialog(
    BuildContext context,
    UserDataManager manager,
    Order order,
  ) async {
    var reason = '';
    final requested = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('주문 취소 요청'),
            content: TextField(
              onChanged: (value) => reason = value,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: '취소 사유를 입력해 주세요 (선택)',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('닫기'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('요청'),
              ),
            ],
          ),
        ) ??
        false;

    if (!requested || !context.mounted) return;
    var message = '취소요청이 접수되었습니다. 판매자 확인 후 처리됩니다.';
    try {
      await manager.changeOrder(order, 'requestCancel', reason: reason);
    } on CommerceException catch (error) {
      message = error.message;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
