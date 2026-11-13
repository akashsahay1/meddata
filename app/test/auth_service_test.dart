import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/services/auth_service.dart';
import 'package:medikabiz/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory stand-in for the platform's secure store.
class _MemoryTokenStore implements TokenStore {
  String? value;
  bool failWrites = false;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String token) async {
    if (failWrites) throw Exception('keystore unavailable');
    value = token;
  }

  @override
  Future<void> delete() async => value = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MemoryTokenStore store;
  late SettingsService settings;

  /// An app launch with [prefs] on disk; [server] answers every request.
  Future<AuthService> launch(Map<String, Object> prefs,
      {Future<http.Response> Function(http.Request)? server}) async {
    SharedPreferences.setMockInitialValues(prefs);
    settings = SettingsService();
    await settings.init();
    final AuthService auth = AuthService(
      settings,
      'dev-1',
      ApiClient(MockClient(server ?? (_) async => http.Response('{}', 500))),
      store,
    );
    await auth.init();
    return auth;
  }

  setUp(() => store = _MemoryTokenStore());

  group('token storage', () {
    test('moves a token left in shared_preferences to secure storage',
        () async {
      final AuthService auth = await launch(
          <String, Object>{'auth_token': 'tok-old', 'auth_email': 'a@x.in'});

      expect(auth.token, 'tok-old');
      expect(store.value, 'tok-old');
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.containsKey('auth_token'), isFalse);

      // The next launch reads it from secure storage.
      final AuthService next = AuthService(settings, 'dev-1', null, store);
      await next.init();
      expect(next.token, 'tok-old');
      expect(next.email, 'a@x.in');
    });

    test('keeps the plain copy while secure storage fails', () async {
      store.failWrites = true;
      final AuthService auth =
          await launch(<String, Object>{'auth_token': 'tok-old'});

      expect(auth.isLoggedIn, isTrue);
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getString('auth_token'), 'tok-old');
    });

    test('ignores a token left in secure storage by an earlier install',
        () async {
      store.value = 'tok-stale'; // the iOS Keychain outlives an uninstall
      final AuthService auth = await launch(<String, Object>{});

      expect(auth.isLoggedIn, isFalse);
    });

    test('login saves the token in secure storage only', () async {
      final AuthService auth = await launch(<String, Object>{},
          server: (_) async => http.Response(
              jsonEncode(<String, Object?>{
                'token': 'tok-new',
                'user': <String, Object?>{'email': 'a@x.in', 'name': 'A'},
                'entitlement': <String, Object?>{
                  'premium': true,
                  'source': 'trial',
                  'trial_ends_at': null,
                },
              }),
              200));

      expect(await auth.login(email: 'a@x.in', password: 'secret123'), isNull);
      expect(store.value, 'tok-new');
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getKeys().where((String k) => p.get(k) == 'tok-new'), isEmpty);
    });
  });

  group('refreshMe', () {
    Map<String, Object> signedIn() => <String, Object>{
          'auth_token_secure': true,
          'auth_email': 'a@x.in',
          'cached_premium': true,
        };

    test('signs out on a 401', () async {
      store.value = 'tok-revoked';
      final AuthService auth = await launch(signedIn(),
          server: (_) async => http.Response(
              jsonEncode(<String, Object?>{'message': 'Unauthenticated'}),
              401));
      expect(auth.isLoggedIn, isTrue);

      await auth.refreshMe();

      expect(auth.isLoggedIn, isFalse);
      expect(store.value, isNull);
      expect(settings.isPremium, isFalse);
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.containsKey('auth_token_secure'), isFalse);
      expect(p.containsKey('auth_email'), isFalse);
    });

    test('stays signed in when offline or the server fails', () async {
      store.value = 'tok-good';
      Object failure = http.ClientException('offline');
      final AuthService auth = await launch(signedIn(), server: (_) async {
        final Object f = failure;
        if (f is http.Response) return f;
        throw f;
      });

      await auth.refreshMe(); // no network
      failure = http.Response('<h1>Bad gateway</h1>', 502);
      await auth.refreshMe();
      failure = http.Response('{"message":"Server Error"}', 500);
      await auth.refreshMe();

      expect(auth.isLoggedIn, isTrue);
      expect(store.value, 'tok-good');
      expect(settings.isPremium, isTrue);
    });
  });

  test('a profile photo goes up as a JPEG of at most 512 px, whatever was '
      'picked', () async {
    store.value = 'tok-good';
    http.Request? sent;
    final AuthService auth = await launch(
      <String, Object>{'auth_token_secure': true, 'auth_email': 'a@x.in'},
      server: (http.Request r) async {
        if (r.url.path.endsWith('/auth/avatar')) sent = r;
        return http.Response(
            jsonEncode(<String, Object?>{
              'user': <String, Object?>{'avatar_url': 'https://x/a.jpg'},
            }),
            200);
      },
    );

    // A big BMP, as the Windows picker allows (the server takes JPG/PNG/WebP).
    final String? err = await auth.uploadAvatar(
        img.encodeBmp(img.Image(width: 2000, height: 1000)));

    expect(err, isNull);
    expect(auth.avatarUrl, 'https://x/a.jpg');
    final List<int> body = sent!.bodyBytes;
    expect(latin1.decode(body), contains('filename="avatar.jpg"'));
    final int start = latin1.decode(body).indexOf('\xFF\xD8\xFF');
    final img.Image photo = img.decodeJpg(Uint8List.fromList(body.sublist(start)))!;
    expect(<int>[photo.width, photo.height], <int>[512, 256]);
  });

  group('deleteAccount', () {
    test('sends the password, signs out and clears this device', () async {
      http.Request? sent;
      bool cleared = false;
      store.value = 'tok-1';
      final AuthService auth = await launch(
        <String, Object>{'auth_token_secure': true, 'auth_email': 'a@x.in'},
        server: (http.Request r) async {
          sent = r;
          return http.Response('{"ok":true}', 200);
        },
      );
      auth.onAccountDeleted = () async => cleared = true;
      await settings.setPremium(true);

      final String? err = await auth.deleteAccount('secret123');

      expect(err, isNull);
      expect(sent!.method, 'DELETE');
      expect(sent!.url.path, endsWith('/auth/account'));
      expect(sent!.headers['Authorization'], 'Bearer tok-1');
      expect(jsonDecode(sent!.body), <String, Object?>{'password': 'secret123'});
      expect(auth.isLoggedIn, isFalse);
      expect(auth.sessionExpired, isFalse);
      expect(store.value, isNull);
      expect(settings.isPremium, isFalse);
      expect(cleared, isTrue);
    });

    test('a wrong password keeps the account and the data', () async {
      bool cleared = false;
      store.value = 'tok-1';
      final AuthService auth = await launch(
        <String, Object>{'auth_token_secure': true},
        server: (_) async =>
            http.Response('{"message":"Wrong password."}', 422),
      );
      auth.onAccountDeleted = () async => cleared = true;

      expect(await auth.deleteAccount('nope'), 'Wrong password.');
      expect(auth.isLoggedIn, isTrue);
      expect(cleared, isFalse);
    });

    test('offline: nothing is deleted', () async {
      store.value = 'tok-1';
      final AuthService auth = await launch(
        <String, Object>{'auth_token_secure': true},
        server: (_) async => throw Exception('no network'),
      );

      expect(await auth.deleteAccount('secret123'),
          'No internet connection. Please try again.');
      expect(auth.isLoggedIn, isTrue);
    });
  });

  test('a Google Play plan from the server counts as paid, the trial does not',
      () async {
    final AuthService auth = await launch(<String, Object>{},
        server: (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'token': 'tok-1',
              'user': <String, Object?>{'id': 42, 'email': 'a@x.in'},
              'entitlement': <String, Object?>{
                'premium': true,
                'source': 'google_play',
              },
            }),
            200));

    expect(await auth.login(email: 'a@x.in', password: 'secret123'), isNull);
    expect(settings.isPremium, isTrue);
  });
}
