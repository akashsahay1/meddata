// A lost phone: the owner sees every device signed in to the account and
// signs that one out from another device.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medikabiz/core/platform.dart';
import 'package:medikabiz/presentation/screens/signed_in_devices_screen.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/auth_service.dart';
import 'package:provider/provider.dart';

import '../support/reports_fixture.dart' show signedInAuth;
import '../support/test_app.dart';

void main() {
  test('logging in names the device', () async {
    final List<Map<String, dynamic>> sent = <Map<String, dynamic>>[];
    final ApiClient api = ApiClient(MockClient((http.Request r) async {
      sent.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response('{}', 200);
    }));
    await api.login(email: 'a@b.c', password: 'x', deviceId: 'phone-1');
    expect(sent.single, containsPair('platform', AppPlatform.name));
  });

  testWidgets('lists the devices and signs the lost phone out', (WidgetTester tester) async {
    usePhoneScreen(tester);
    final TestApp app = await TestApp.create();
    addTearDown(app.dispose);
    List<Map<String, Object?>> devices = <Map<String, Object?>>[
      <String, Object?>{'id': 7, 'platform': 'Windows', 'current': true, 'last_used_at': '2026-12-04T10:00:00Z'},
      <String, Object?>{'id': 3, 'platform': 'Android', 'current': false, 'last_used_at': '2026-11-20T08:00:00Z'},
    ];
    final List<String> calls = <String>[];
    final ApiClient server = ApiClient(MockClient((http.Request r) async {
      calls.add('${r.method} ${r.url.path}');
      if (r.method == 'DELETE') devices = devices.where((Map<String, Object?> d) => d['id'] != 3).toList();
      return http.Response(jsonEncode(<String, Object?>{'devices': devices, 'ok': true}), 200,
          headers: <String, String>{'content-type': 'application/json'});
    }));
    final AuthService auth = await signedInAuth(app, server);

    await tester.pumpWidget(ChangeNotifierProvider<AuthService>.value(
      value: auth,
      child: MaterialApp(home: SignedInDevicesScreen(api: server)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('This device'), findsOneWidget);
    expect(find.text('Android'), findsOneWidget);
    expect(find.textContaining('Last used 20 Nov 2026'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget, reason: 'this device signs out from Profile, not here');

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('must log in again'), findsOneWidget);
    await tester.tap(find.text('Sign it out'));
    await tester.pumpAndSettle();

    expect(calls.where((String c) => c.startsWith('DELETE')).single, endsWith('/auth/devices/3'));
    expect(find.text('Android'), findsNothing);
  });
}
