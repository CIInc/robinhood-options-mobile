import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('brokerage token Keychain entries are available after first unlock', () {
    expect(
      PlatformSecureTokenStorage.brokerageIOSOptions.accessibility,
      KeychainAccessibility.first_unlock,
    );
  });

  test('migrates a legacy token before removing its preference value',
      () async {
    SharedPreferences.setMockInitialValues({'legacy_token': 'access-token'});
    final preferences = await SharedPreferences.getInstance();
    final secureStorage = _FakeSecureTokenStorage();

    final token = await migratePreferenceToSecureStorage(
      preferences: preferences,
      secureStorage: secureStorage,
      preferenceKey: 'legacy_token',
      secureKey: 'access.token',
    );

    expect(token, 'access-token');
    expect(await secureStorage.read(key: 'access.token'), 'access-token');
    expect(preferences.containsKey('legacy_token'), isFalse);
  });

  test('prefers the secure token and still deletes a stale preference value',
      () async {
    SharedPreferences.setMockInitialValues({'legacy_token': 'stale-token'});
    final preferences = await SharedPreferences.getInstance();
    final secureStorage = _FakeSecureTokenStorage()
      ..values['access.token'] = 'secure-token';

    final token = await migratePreferenceToSecureStorage(
      preferences: preferences,
      secureStorage: secureStorage,
      preferenceKey: 'legacy_token',
      secureKey: 'access.token',
    );

    expect(token, 'secure-token');
    expect(await secureStorage.read(key: 'access.token'), 'secure-token');
    expect(preferences.containsKey('legacy_token'), isFalse);
  });

  test('keeps the legacy value if secure migration fails', () async {
    SharedPreferences.setMockInitialValues({'legacy_token': 'access-token'});
    final preferences = await SharedPreferences.getInstance();
    final secureStorage = _FakeSecureTokenStorage()..failWrites = true;

    await expectLater(
      migratePreferenceToSecureStorage(
        preferences: preferences,
        secureStorage: secureStorage,
        preferenceKey: 'legacy_token',
        secureKey: 'access.token',
      ),
      throwsStateError,
    );

    expect(preferences.getString('legacy_token'), 'access-token');
  });

  test('deletes secure and legacy MCP tokens and connection metadata',
      () async {
    SharedPreferences.setMockInitialValues({
      'mcp_access_token': 'legacy-access-token',
      'mcp_refresh_token': 'legacy-refresh-token',
      'mcp_token_expiry_ms': 123,
      'mcp_client_id': 'client',
      'mcp_redirect_uri': 'redirect',
      'mcp_registration_endpoint': 'registration',
      'mcp_authorization_endpoint': 'authorization',
      'mcp_token_endpoint': 'token',
    });
    final preferences = await SharedPreferences.getInstance();
    final secureStorage = _FakeSecureTokenStorage()
      ..values['mcp.access_token'] = 'secure-access-token'
      ..values['mcp.refresh_token'] = 'secure-refresh-token';

    await deleteMcpTokens(secureStorage: secureStorage);

    expect(secureStorage.values, isEmpty);
    expect(preferences.getKeys(), isEmpty);
  });

  group('HardwareSecurityVerifier & HardwareBackedTokenStorage', () {
    test('reports Secure Enclave status and passes canary integrity check',
        () async {
      final storage = _FakeSecureTokenStorage();
      final verifier = HardwareSecurityVerifier(
        nativeProbe: () async => {
          'platform': 'ios',
          'storageBackend': 'iOS Keychain',
          'hardwareBacked': true,
          'strongBoxBacked': false,
          'securityLevel': 'secure_enclave',
        },
      );

      final status = await verifier.inspect(storage: storage);
      expect(status.hardwareBacked, isTrue);
      expect(status.strongBoxBacked, isFalse);
      expect(status.securityLevel, HardwareSecurityLevel.secureEnclave);
      expect(status.integrityVerified, isTrue);
      expect(status.summaryLabel, 'Secure Enclave (iOS Keychain)');
      // Canary key must be cleaned up after verification
      expect(storage.values, isEmpty);
    });

    test('reports Android StrongBox status accurately', () async {
      final verifier = HardwareSecurityVerifier(
        nativeProbe: () async => {
          'platform': 'android',
          'storageBackend': 'Android Keystore',
          'hardwareBacked': true,
          'strongBoxBacked': true,
          'securityLevel': 'strongbox',
        },
      );

      final status = await verifier.inspect();
      expect(status.hardwareBacked, isTrue);
      expect(status.strongBoxBacked, isTrue);
      expect(status.securityLevel, HardwareSecurityLevel.strongBox);
      expect(status.summaryLabel, 'StrongBox Hardware Keystore');
    });

    test('gracefully falls back when native probe is unavailable', () async {
      final storage = _FakeSecureTokenStorage();
      const verifier = HardwareSecurityVerifier();

      final status = await verifier.inspect(storage: storage);
      expect(status.hardwareBacked, isFalse);
      expect(status.securityLevel, HardwareSecurityLevel.unsupported);
      expect(status.integrityVerified, isTrue);
    });

    test(
        'HardwareBackedTokenStorage enforces hardware backing when requireHardwareBacked is true',
        () async {
      final delegate = _FakeSecureTokenStorage();
      final softwareOnlyVerifier = HardwareSecurityVerifier(
        nativeProbe: () async => {
          'platform': 'android',
          'storageBackend': 'Android Keystore',
          'hardwareBacked': false,
          'strongBoxBacked': false,
          'securityLevel': 'software',
        },
      );
      final strictStorage = HardwareBackedTokenStorage(
        delegate: delegate,
        verifier: softwareOnlyVerifier,
        requireHardwareBacked: true,
      );

      await expectLater(
        strictStorage.write(key: 'oauth.token', value: 'secret'),
        throwsA(isA<HardwareSecurityUnavailableException>()),
      );
      expect(delegate.values, isEmpty);

      final hardwareVerifier = HardwareSecurityVerifier(
        nativeProbe: () async => {
          'platform': 'ios',
          'storageBackend': 'iOS Keychain',
          'hardwareBacked': true,
          'strongBoxBacked': false,
          'securityLevel': 'secure_enclave',
        },
      );
      final verifiedStorage = HardwareBackedTokenStorage(
        delegate: delegate,
        verifier: hardwareVerifier,
        requireHardwareBacked: true,
      );

      await verifiedStorage.write(key: 'oauth.token', value: 'secret');
      expect(await verifiedStorage.read(key: 'oauth.token'), 'secret');
      await verifiedStorage.delete(key: 'oauth.token');
      expect(delegate.values, isEmpty);
    });
  });
}

class _FakeSecureTokenStorage implements SecureTokenStorage {
  final Map<String, String> values = {};
  bool failWrites = false;

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    if (failWrites) throw StateError('secure write failed');
    values[key] = value;
  }
}
