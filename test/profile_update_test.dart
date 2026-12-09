import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inventory_plus/logic/inventory_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ProfileController extends InventoryController {
  _ProfileController(this.client);

  final SupabaseClient client;

  @override
  SupabaseClient get supabase => client;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  test('profile save uses the session RPC and publishes saved details', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/current_profile_update_v1');
        final params = jsonDecode(request.body) as Map<String, dynamic>;
        expect(params['p_session_token'], 'session-token');
        expect(params['p_email'], 'new@example.com');
        expect(params['p_phone'], '+639171234567');
        return http.Response(
          jsonEncode({
            'id': 7,
            'location_id': 'location-1',
            'name': 'New Admin',
            'role': 'admin',
            'email': 'new@example.com',
            'address': 'New address',
            'phone': '+639171234567',
            'must_change_password': false,
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    final controller = _ProfileController(client)
      ..setLoggedInUser(
        name: 'Old Admin',
        id: '7',
        role: 'admin',
        sessionToken: 'session-token',
        email: 'old@example.com',
      )
      ..setActiveLocation('location-1');
    final saved = controller.currentUserProfileSnapshots.first;

    await controller.updateProfile(
      userId: '7',
      name: 'New Admin',
      email: 'new@example.com',
      location: 'New address',
      phone: '+639171234567',
    );

    expect((await saved)?.email, 'new@example.com');
    expect(controller.currentUserProfileSnapshot?.phone, '+639171234567');
    expect(controller.currentUserName, 'New Admin');
    await client.dispose();
  });

  test('profile save rejects a response with unchanged details', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: MockClient((request) async => http.Response(
        jsonEncode({
          'id': 7,
          'location_id': 'location-1',
          'name': 'Old Admin',
          'role': 'admin',
          'email': 'old@example.com',
          'address': 'Old address',
          'phone': '+639180000000',
          'must_change_password': false,
        }),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      )),
    );
    final controller = _ProfileController(client)
      ..setLoggedInUser(
        name: 'Old Admin',
        id: '7',
        role: 'admin',
        sessionToken: 'session-token',
      )
      ..setActiveLocation('location-1');

    await expectLater(
      controller.updateProfile(
        userId: '7',
        name: 'New Admin',
        email: 'new@example.com',
        location: 'New address',
        phone: '+639171234567',
      ),
      throwsStateError,
    );
    expect(controller.currentUserName, 'Old Admin');
    await client.dispose();
  });
}
