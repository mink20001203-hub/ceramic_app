import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

const useCommerceEmulators = bool.fromEnvironment('OUD_USE_EMULATORS');
const commerceEmulatorHost = String.fromEnvironment(
  'OUD_EMULATOR_HOST',
  defaultValue: '127.0.0.1',
);

class CommerceException implements Exception {
  final String message;
  final bool retryable;

  const CommerceException(this.message, {this.retryable = false});
}

class CommerceApi {
  final FirebaseAuth auth;

  const CommerceApi(this.auth);

  Future<Map<String, dynamic>> call(String function, Map<String, dynamic> data) async {
    final user = auth.currentUser;
    if (user == null) throw const CommerceException('로그인이 필요합니다.');
    final project = auth.app.options.projectId;
    final uri = useCommerceEmulators
        ? Uri.http('$commerceEmulatorHost:5001', '/$project/us-central1/$function')
        : Uri.https('us-central1-$project.cloudfunctions.net', '/$function');

    http.Response response;
    try {
      final token = await user.getIdToken();
      response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'data': data}),
      ).timeout(const Duration(seconds: 25));
    } on Exception {
      throw const CommerceException(
        '서버 응답을 확인하지 못했습니다. 같은 내용으로 다시 시도해 주세요.',
        retryable: true,
      );
    }

    final Map<String, dynamic> envelope;
    try {
      envelope = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } on Object {
      throw const CommerceException('서버 응답을 확인하지 못했습니다.', retryable: true);
    }
    final error = envelope['error'];
    if (error is Map) {
      final status = error['status'];
      if (status == 'UNAUTHENTICATED') {
        throw const CommerceException('다시 로그인한 뒤 이전 주문을 확인해 주세요.', retryable: true);
      }
      final retryable = const {
        'INTERNAL', 'UNAVAILABLE', 'DEADLINE_EXCEEDED', 'UNKNOWN', 'RESOURCE_EXHAUSTED', 'ABORTED',
      }.contains(status);
      throw CommerceException(
        retryable ? '서버 응답을 확인하지 못했습니다. 같은 내용으로 다시 시도해 주세요.'
            : (error['message'] as String? ?? '요청을 처리하지 못했습니다.'),
        retryable: retryable,
      );
    }
    final result = envelope['result'];
    if (response.statusCode == 200 && result is Map) {
      return Map<String, dynamic>.from(result);
    }
    throw const CommerceException('서버 응답을 확인하지 못했습니다.', retryable: true);
  }
}
