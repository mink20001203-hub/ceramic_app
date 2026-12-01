import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/user_data_manager.dart';
import '../theme/app_tokens.dart';
import '../widgets/oud_components.dart';

class CouponListScreen extends StatelessWidget {
  const CouponListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<UserDataManager>();
    final coupons = manager.coupons;

    return Scaffold(
      appBar: AppBar(title: const Text('OUD')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text('마이베네핏', style: OudTypography.headingXl),
          const Text(
            '보유한 데모 쿠폰',
            style: TextStyle(color: OudColors.mutedText),
          ),
          const SizedBox(height: 12),
          OudSectionCard(
            child: _metric('사용 가능 쿠폰', '${manager.availableCouponCount}장', OudColors.primary),
          ),
          const SizedBox(height: 16),
          OudSectionTitle(
            title: '보유 쿠폰',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${coupons.length}',
                  style: const TextStyle(
                    color: OudColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _showCouponRegisterDialog(context),
                  child: const Text(
                    '쿠폰 등록하기',
                    style: TextStyle(color: OudColors.primary),
                  ),
                ),
              ],
            ),
          ),
          OudFadeSwitcher(
            child: coupons.isEmpty
                ? const SizedBox(
                    key: ValueKey('coupon-empty'),
                    height: 160,
                    child: OudEmptyState(
                      title: '쿠폰이 없습니다',
                      subtitle: '이벤트나 첫 구매 혜택을 확인해 보세요.',
                      icon: Icons.confirmation_number_outlined,
                    ),
                  )
                : Column(
                    key: const ValueKey('coupon-list'),
                    children: coupons.map((coupon) => _couponTile(coupon, context)).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  void _showCouponRegisterDialog(BuildContext context) {
    var code = '';
    showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('쿠폰 등록'),
        content: TextField(
          onChanged: (value) => code = value,
          decoration: const InputDecoration(
            hintText: '쿠폰 코드를 입력해 주세요 (예: WELCOME10)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('닫기'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, code),
            child: const Text('등록'),
          ),
        ],
      ),
    ).then((value) async {
      if (value == null || !context.mounted) return;
      var message = '쿠폰을 저장하지 못했습니다. 다시 시도해 주세요.';
      try {
        message = await context.read<UserDataManager>().redeemCouponCode(value);
      } catch (_) {
        // The registration result is only shown after the write completes.
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    });
  }

  Widget _metric(String title, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 11,
            color: OudColors.mutedText,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: color),
        ),
      ],
    );
  }

  Widget _couponTile(Coupon coupon, BuildContext context) {
    final format = NumberFormat('#,###', 'ko_KR');
    final used = coupon.isUsed;
    final amountText =
        coupon.discountAmount > 0 ? '₩${format.format(coupon.discountAmount)}' : '무료배송';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OudSectionCard(
        child: Row(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: used ? const Color(0xFFE4E4E4) : OudColors.primarySoft,
                borderRadius: OudRadii.md,
              ),
              alignment: Alignment.center,
              child: Text(
                used ? 'Used' : amountText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: used ? OudColors.mutedText : OudColors.primary,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(coupon.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    '${format.format(coupon.minOrderAmount)}원 이상 주문 시 사용 가능',
                    style: const TextStyle(color: OudColors.mutedText),
                  ),
                ],
              ),
            ),
            if (!used)
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(88, 38),
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: const Text('Use Now'),
              ),
          ],
        ),
      ),
    );
  }
}
