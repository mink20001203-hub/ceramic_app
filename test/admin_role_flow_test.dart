import 'package:ceramic_app/models/user_data_manager.dart';
import 'package:ceramic_app/screens/admin_role_management_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminManager extends UserDataManager {
  var failLoad = true;
  var failSave = true;
  var savedRole = UserRole.user;
  var saves = 0;

  @override
  bool get isAdmin => true;

  @override
  Future<List<AdminUserSummary>> loadUsersForAdmin() async {
    if (failLoad) throw StateError('offline');
    return [
      AdminUserSummary(
          id: 'buyer', email: '', userName: 'QA Buyer', role: savedRole)
    ];
  }

  @override
  Future<void> updateUserRoleByAdmin(
      {required String targetUserId, required UserRole role}) async {
    saves++;
    if (failSave) throw StateError('store unavailable');
    savedRole = role;
  }
}

void main() {
  testWidgets(
      'admin can retry failed list and role writes without reporting false success',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final manager = AdminManager();
    await tester.pumpWidget(ChangeNotifierProvider<UserDataManager>.value(
      value: manager,
      child: const MaterialApp(home: AdminRoleManagementScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('목록을 불러오지 못했습니다'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    manager.failLoad = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('QA Buyer'), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<UserRole>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('seller').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('권한 변경을 확인하지 못했습니다'), findsOneWidget);
    expect(find.textContaining('권한을 변경했습니다'), findsNothing);
    expect(manager.savedRole, UserRole.user);
    manager.failSave = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(manager.savedRole, UserRole.seller);
    expect(manager.saves, 2);
    expect(find.text('seller'), findsOneWidget);
  });
}
