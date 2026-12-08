import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inventory_plus/services/staff_presence_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('logout continues when the presence update is rejected', () async {
    var presenceWrites = 0;
    final supabase = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/staff_presence_write_v1');
        presenceWrites++;
        return http.Response(
          jsonEncode({'code': '42501', 'message': 'permission denied'}),
          401,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final presence = StaffPresenceService(
      supabase: supabase,
      locationId: 'location-1',
      userId: 'user-1',
      userName: 'Admin User',
      userRole: 'admin',
      sessionToken: 'test-session-token',
    );

    await presence.stop();

    expect(presenceWrites, 1);
    expect(presence.isStarted, isFalse);
    presence.dispose();
    await supabase.dispose();
  });

  test('logout waits for an active presence read before revocation', () async {
    final listStarted = Completer<void>();
    final releaseList = Completer<void>();
    final requests = <String>[];
    final supabase = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        requests.add(path);
        if (path == '/rest/v1/rpc/staff_presence_list_v1') {
          listStarted.complete();
          await releaseList.future;
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        expect(path, '/rest/v1/rpc/staff_presence_write_v1');
        return http.Response(
          'null',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final presence = StaffPresenceService(
      supabase: supabase,
      locationId: 'location-1',
      userId: 'user-1',
      userName: 'Admin User',
      userRole: 'admin',
      sessionToken: 'test-session-token',
    );

    final start = presence.start(currentModule: 'Main Screen');
    await listStarted.future;
    final stop = presence.stop();
    await Future<void>.delayed(Duration.zero);
    expect(
      requests.where((path) => path.endsWith('staff_presence_write_v1')).length,
      1,
    );

    releaseList.complete();
    await Future.wait([start, stop]);
    await presence.refreshActiveStaff();
    expect(requests, [
      '/rest/v1/rpc/staff_presence_write_v1',
      '/rest/v1/rpc/staff_presence_list_v1',
      '/rest/v1/rpc/staff_presence_write_v1',
    ]);
    presence.dispose();
    await supabase.dispose();
  });
}
