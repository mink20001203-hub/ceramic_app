import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/product_card.dart';
import '../models/user_data_manager.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<UserDataManager>();
    final results = manager.products
        .where((product) => product.title.toLowerCase().contains(_searchQuery))
        .toList();
    return Scaffold(
      appBar: AppBar(
        // 검색창 UI
        title: TextField(
          autofocus: true, // 화면 들어오자마자 키보드 올리기
          decoration: const InputDecoration(
            hintText: '찾으시는 도자기를 검색하세요',
            border: InputBorder.none,
            hintStyle: TextStyle(color: Colors.grey),
          ),
          style: const TextStyle(fontSize: 18),
          onChanged: (value) => setState(() => _searchQuery = value.trim().toLowerCase()),
        ),
      ),
      body: _searchQuery.isEmpty
          ? const Center(child: Text('검색어를 입력해 주세요.'))
          : results.isEmpty
              ? const Center(child: Text('검색 결과가 없습니다.'))
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.68,
                    crossAxisSpacing: 15,
                    mainAxisSpacing: 15,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, index) =>
                      ProductCard(product: results[index]),
                ),
    );
  }
}
