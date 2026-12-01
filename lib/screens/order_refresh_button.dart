import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/commerce_api.dart';
import '../models/user_data_manager.dart';

class OrderRefreshButton extends StatefulWidget {
  const OrderRefreshButton({super.key});

  @override
  State<OrderRefreshButton> createState() => _OrderRefreshButtonState();
}

class _OrderRefreshButtonState extends State<OrderRefreshButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: '주문 새로고침',
        icon: const Icon(Icons.refresh),
        onPressed: _loading ? null : () async {
          setState(() => _loading = true);
          try {
            await context.read<UserDataManager>().refreshOrders();
          } on CommerceException catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
            }
          } finally {
            if (mounted) setState(() => _loading = false);
          }
        },
      );
}
