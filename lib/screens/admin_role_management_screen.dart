import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_data_manager.dart';

class AdminRoleManagementScreen extends StatefulWidget {
  const AdminRoleManagementScreen({super.key});

  @override
  State<AdminRoleManagementScreen> createState() =>
      _AdminRoleManagementScreenState();
}

class _AdminRoleManagementScreenState extends State<AdminRoleManagementScreen> {
  bool _loading = false;
  bool _saving = false;
  String? _error;
  VoidCallback? _retry;
  List<AdminUserSummary> _users = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    if (_loading || _saving) return;
    final manager = context.read<UserDataManager>();
    setState(() => _loading = true);
    try {
      final users = await manager.loadUsersForAdmin();
      if (!mounted) return;
      setState(() {
        _users = users;
        _error = null;
        _retry = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '사용자 목록을 불러오지 못했습니다. 연결과 관리자 권한을 확인해 주세요.';
        _retry = _reload;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeRole(AdminUserSummary user, UserRole role) async {
    if (_saving || _loading) return;
    final manager = context.read<UserDataManager>();
    setState(() {
      _saving = true;
      _error = null;
      _retry = null;
    });
    try {
      await manager.updateUserRoleByAdmin(targetUserId: user.id, role: role);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '${user.userName} 권한 변경을 확인하지 못했습니다.';
        _retry = () => _changeRole(user, role);
      });
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${user.userName} 권한을 변경했습니다.')));
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<UserDataManager>();
    if (!manager.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('판매자 권한 관리')),
        body: const Center(
          child: Text('관리자만 접근할 수 있습니다.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('판매자 권한 관리'),
        actions: [
          IconButton(
            tooltip: '사용자 목록 새로고침',
            onPressed: _loading || _saving ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_saving) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(_error!),
                  TextButton(
                      onPressed: _loading || _saving ? null : _retry,
                      child: const Text('다시 시도')),
                ],
              ),
            ),
          Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _users.isEmpty
                      ? (_error == null
                          ? const Center(child: Text('사용자 데이터가 없습니다.'))
                          : const SizedBox.shrink())
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemBuilder: (_, index) {
                            final user = _users[index];
                            return _UserRoleTile(
                              user: user,
                              onChanged: _saving || _error != null
                                  ? null
                                  : (nextRole) {
                                      if (nextRole == null ||
                                          nextRole == user.role) {
                                        return;
                                      }
                                      _changeRole(user, nextRole);
                                    },
                            );
                          },
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemCount: _users.length,
                        )),
        ],
      ),
    );
  }
}

class _UserRoleTile extends StatelessWidget {
  final AdminUserSummary user;
  final ValueChanged<UserRole?>? onChanged;

  const _UserRoleTile({
    required this.user,
    required this.onChanged,
  });

  static const Map<UserRole, String> _labels = {
    UserRole.user: 'user',
    UserRole.seller: 'seller',
    UserRole.admin: 'admin',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.userName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  user.email.isEmpty ? user.id : user.email,
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          DropdownButton<UserRole>(
            value: user.role,
            items: UserRole.values
                .map(
                  (role) => DropdownMenuItem<UserRole>(
                    value: role,
                    child: Text(_labels[role] ?? 'user'),
                  ),
                )
                .toList(),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
